#!/bin/sh
# Bring a repository up to the standard baseline.
#
# Deliberately mechanical. A tool that silently rewrites prose it did not write
# destroys the one thing a rules file is for, so this script only touches
# structure: files, hooks, front-matter fields, and empty directories.
#
# Usage:
#   retrofit.sh <repo> [--class service|artifact|content] [--with-localization]
#   retrofit.sh <repo> --upgrade-ruleset [--ruleset N]
#
# Modes:
#   (default)          initial baseline for a repository that has no rules yet
#   --upgrade-ruleset  bump an existing repository to the current ruleset
set -eu

TARGET=""
MODE="init"
CLASS="content"
LOCALIZATION=0
RULESET=2

while [ $# -gt 0 ]; do
    case "$1" in
        --class) CLASS=$2; shift 2 ;;
        --with-localization) LOCALIZATION=1; shift ;;
        --upgrade-ruleset) MODE="upgrade"; shift ;;
        --ruleset) RULESET=$2; shift 2 ;;
        -*) echo "retrofit: unknown option $1" >&2; exit 2 ;;
        *) TARGET=$1; shift ;;
    esac
done

# `.git` is a directory in a primary checkout and a `gitdir:` file in a linked
# worktree. Both are the repository; refusing the worktree would force the
# upgrade into the one place the rules forbid writing.
[ -n "$TARGET" ] && [ -e "$TARGET/.git" ] || {
    echo "Usage: $0 <repo> [--class service|artifact|content] [--with-localization]" >&2
    echo "       $0 <repo> --upgrade-ruleset [--ruleset N]" >&2
    exit 2
}

TEMPLATE_DIR=$(cd "$(dirname "$0")/.." && pwd)

# The measurement tooling lives in Agent (its source of truth) and is copied
# from there, never duplicated into Template: two copies of a budget script
# would drift exactly like two copies of a rule.
if [ -z "${TOOLS_DIR:-}" ]; then
    for candidate in "$TEMPLATE_DIR/../Agent/scripts" "/Projects/Agent/scripts" "$HOME/Projects/Agent/scripts"; do
        [ -d "$candidate" ] && { TOOLS_DIR=$candidate; break; }
    done
    TOOLS_DIR=${TOOLS_DIR:-}
fi

# --- git identity, hooks and signing ---------------------------------------

install_git_config() {
    # Three layouts exist: a bare `~/.ssh`, a public/ sibling beside private/
    # (the agent image), and a workstation where only the public half was copied.
    key=""
    for candidate in "${HOME}/.ssh/danya-git.pub" \
                     "${HOME}/.ssh/public/danya-git.pub" \
                     "${HOME}/.ssh/private/danya-git.pub"; do
        if [ -f "$candidate" ]; then key="$candidate"; break; fi
    done
    if [ -z "$key" ]; then
        echo "ERROR: danya-git public key not found under ~/.ssh" >&2
        exit 1
    fi
    (
        cd "$TARGET"
        git config core.hooksPath .githooks
        git config commit.gpgsign true
        git config tag.gpgsign true
        git config gpg.format ssh
        # SSH signing reads the *private* key directly; a `.pub` path only works
        # when an agent holds the key, and in the agent image it does not — the
        # upgrade then wrote a config whose next commit failed to sign.
        case "$key" in
            *.pub)
                # `~/.ssh/public/x.pub` -> `~/.ssh/private/x`; any other layout
                # keeps the public path, which an agent-based setup expects.
                private=$(printf '%s' "${key%.pub}" | sed 's#/public/#/private/#')
                if [ -f "$private" ]; then
                    git config user.signingkey "$private"
                else
                    git config user.signingkey "$key"
                fi
                ;;
            *) git config user.signingkey "$key" ;;
        esac
        git config gpg.ssh.allowedSignersFile .allowed_signers
        # Proofs are only ever created for a commit on `main` (ADR-0007). The
        # default is HEAD, so a stray `git ots run` inside a feature worktree
        # would attest a commit that a squash-merge replaces — the proof then
        # can never verify. Repo-local so a checkout outside the agent image
        # gets the same protection.
        git config ots.sourceref refs/heads/main
    )
}

# --- mechanical content -----------------------------------------------------

copy_hooks() {
    mkdir -p "$TARGET/.githooks"
    cp "$TEMPLATE_DIR/.githooks/"* "$TARGET/.githooks/"
    chmod +x "$TARGET/.githooks/"*
}

# Workflows this script owns outright: pure infrastructure that carries no
# project knowledge, so a stale copy is a defect rather than a local decision.
WF_OWNED="ots-cron.yml protection-audit.yml"

wf_owned() {
    for owned in $WF_OWNED; do
        [ "$owned" = "$1" ] && return 0
    done
    return 1
}

copy_wf() {
    # In an upgrade the repository already has a pipeline that its own jobs
    # depend on — gitleaks, tests, a resolve step, a hand-written deploy.
    # Overwriting it with the skeleton deletes real work and cannot be undone
    # by a second run, so only the owned workflows are refreshed; the rest are
    # added when absent and otherwise left alone.
    dest="$TARGET/.github/workflows/$1"
    if [ "$MODE" = "upgrade" ] && [ -f "$dest" ] && ! wf_owned "$1"; then
        echo "  [=] $1 kept (project pipeline, not a template file)"
        return 0
    fi
    # Caller workflows live under templates/workflows: this repository is a
    # content repo, and a build.yml at its own .github/workflows would run a
    # container build for a Containerfile that does not exist here.
    if [ -f "$TEMPLATE_DIR/templates/workflows/$1" ]; then
        cp "$TEMPLATE_DIR/templates/workflows/$1" "$TARGET/.github/workflows/"
        return 0
    fi
    # Repo-local workflows (ots-cron, protection-audit) execute here too.
    if [ -f "$TEMPLATE_DIR/.github/workflows/$1" ]; then
        cp "$TEMPLATE_DIR/.github/workflows/$1" "$TARGET/.github/workflows/"
    fi
    return 0
}

copy_workflows() {
    mkdir -p "$TARGET/.github/workflows"
    copy_wf ots-cron.yml
    # Container services build and release; everything else only anchors time.
    if [ -f "$TARGET/Containerfile" ] || [ -f "$TARGET/Dockerfile" ] || [ -d "$TARGET/container" ]; then
        copy_wf build.yml
        copy_wf release.yml
        copy_wf rollback.yml
        echo "  [+] build/release/rollback workflows (container service)"
    else
        echo "  [+] ots-cron workflow only (no container image)"
    fi
    # Protection contract matching the project class: requiring a staging gate
    # on a content repository would wedge every PR that has nothing to stage.
    preset="$TEMPLATE_DIR/.github/protection-expected.${CLASS}.json"
    if [ -f "$preset" ] && [ ! -f "$TARGET/.github/protection-expected.json" ]; then
        cp "$preset" "$TARGET/.github/protection-expected.json"
        echo "  [+] protection contract ($CLASS profile)"
    fi
    [ -f "$TARGET/.github/workflows/protection-audit.yml" ] || copy_wf protection-audit.yml
}

copy_scripts() {
    mkdir -p "$TARGET/scripts"
    for s in context-budget.sh repo-audit.sh adr-index.sh; do
        if [ -f "$TOOLS_DIR/$s" ]; then
            cp "$TOOLS_DIR/$s" "$TARGET/scripts/"
        else
            echo "  [!] $s not found in $TOOLS_DIR (set TOOLS_DIR)" >&2
        fi
    done
    for s in release-check.sh release.sh; do
        [ -f "$TEMPLATE_DIR/scripts/$s" ] && cp "$TEMPLATE_DIR/scripts/$s" "$TARGET/scripts/"
    done
    chmod +x "$TARGET/scripts/"*.sh 2>/dev/null || true
}

copy_docs() {
    mkdir -p "$TARGET/docs/adr" "$TARGET/docs/plans"
    # The ADR template is an owned baseline file: a stale v1 template produces
    # records that fail `adr-index.sh --check` at commit time, so upgrades
    # refresh it outright (same rule as WF_OWNED workflows).
    cp "$TEMPLATE_DIR/docs/adr/template.md" "$TARGET/docs/adr/"
    [ -f "$TARGET/docs/adr/README.md" ] || cp "$TEMPLATE_DIR/docs/adr/README.md" "$TARGET/docs/adr/"
    [ -f "$TARGET/docs/plans/README.md" ] || printf '# Active plans\n\nOne file per multi-step change: `YYYY-MM-DD-<slug>.md`.\n' > "$TARGET/docs/plans/README.md"
    if [ "$LOCALIZATION" -eq 1 ]; then
        mkdir -p "$TARGET/docs/en" "$TARGET/docs/ru"
    fi
}

remove_empty_retired_dirs() {
    for d in ideas architecture; do
        dir="$TARGET/docs/$d"
        [ -d "$dir" ] || continue
        # Only when empty: a directory holding real content is someone's work.
        if [ -z "$(find "$dir" -type f ! -name README.md 2>/dev/null)" ]; then
            rm -rf "$dir"
            echo "  [-] removed retired docs/$d (empty)"
        else
            echo "  [!] kept docs/$d: it still holds files"
        fi
    done
}

copy_changelog_if_absent() {
    [ -f "$TARGET/CHANGELOG.md" ] && return 0
    cp "$TEMPLATE_DIR/CHANGELOG.md" "$TARGET/CHANGELOG.md"
    echo "  [+] initial CHANGELOG.md"
}

# A repository with no licence file is all-rights-reserved by default while
# reading as an oversight, and GitHub cannot classify it. The baseline answer is
# MIT; a repository of another class replaces the file, and an existing licence
# is never overwritten (Agent ADR-0009).
copy_license_if_absent() {
    [ -f "$TARGET/LICENSE" ] && return 0
    cp "$TEMPLATE_DIR/LICENSE" "$TARGET/LICENSE"
    echo "  [+] initial LICENSE (MIT) — replace it if this repository is private or a network service"
}

# `install_git_config` points `gpg.ssh.allowedSignersFile` at `.allowed_signers`
# and `core.hooksPath` at `.githooks`. Both are only true if the files are there:
# a fresh repository whose trust list is missing shows every signature as
# "No principal matched" while still accepting it, which is the worst of both
# outcomes. The trust anchors are therefore owned baseline files, copied on init
# and refreshed on upgrade.
copy_trust_anchors() {
    [ -f "$TEMPLATE_DIR/.allowed_signers" ] || {
        echo "ERROR: $TEMPLATE_DIR/.allowed_signers is missing" >&2
        exit 1
    }
    cp "$TEMPLATE_DIR/.allowed_signers" "$TARGET/.allowed_signers"
    echo "  [+] .allowed_signers (commit signature trust list)"
    # A repository with no ignore file commits build output on its first build.
    # Unlike the trust list this is never refreshed: what to ignore is a local
    # decision once the repository exists.
    if [ ! -f "$TARGET/.gitignore" ] && [ -f "$TEMPLATE_DIR/.gitignore" ]; then
        cp "$TEMPLATE_DIR/.gitignore" "$TARGET/.gitignore"
        echo "  [+] .gitignore (baseline)"
    fi
}

# --- ruleset front-matter ---------------------------------------------------

ruleset_state() {
    f="$TARGET/AGENTS.md"
    [ -f "$f" ] || { echo "absent"; return; }
    if ! head -n 1 "$f" | grep -qx -- '---'; then
        echo "unframed"
        return
    fi
    awk '
        NR == 1 { inside = 1; next }
        inside && $0 == "---" { exit }
        inside && /^ruleset:/ { found = 1 }
        END { exit (found ? 0 : 1) }
    ' "$f" && echo "marked" || echo "unmarked"
}

bump_ruleset() {
    f="$TARGET/AGENTS.md"
    # Replace in place when the field exists, insert before the closing fence
    # when it does not. Appending at the end would reorder the front-matter and
    # make every second run look like a change.
    awk -v n="$RULESET" '
        NR == 1 { inside = ($0 == "---"); print; next }
        inside && /^ruleset:/ && !seen { print "ruleset: " n; seen = 1; next }
        inside && $0 == "---" && !closed {
            if (!seen) print "ruleset: " n
            closed = 1; print; next
        }
        { print }
    ' "$f" > "$f.new"
    # Only replace when something actually changed, so a second run is a no-op
    # and the "idempotent" promise is testable rather than aspirational.
    if cmp -s "$f" "$f.new"; then
        rm -f "$f.new"
    else
        mv "$f.new" "$f"
    fi
}

# --- modes ------------------------------------------------------------------

echo "==> Retrofitting $TARGET ($MODE, class=$CLASS)"

case "$(ruleset_state)" in
    marked)
        bump_ruleset
        echo "  [~] ruleset bumped to $RULESET"
        ;;
    unmarked)
        # Front-matter exists but has no ruleset: safe to add a field.
        bump_ruleset
        echo "  [~] ruleset added to existing front-matter"
        ;;
    unframed|absent)
        if [ "$MODE" = "upgrade" ]; then
            echo "ERROR: $TARGET/AGENTS.md has no front-matter and this mode" >&2
            echo "       refuses to guess. Rewrite it against the template first" >&2
            echo "       (see skills/repo-upgrade), then rerun the upgrade." >&2
            exit 1
        fi
        ;;
esac

copy_hooks
copy_scripts
copy_docs
copy_workflows
copy_changelog_if_absent
copy_license_if_absent
copy_trust_anchors
remove_empty_retired_dirs
install_git_config

if [ "$MODE" = "init" ] && [ ! -f "$TARGET/AGENTS.md" ]; then
    sed "s/^project: <Project>$/project: $(basename "$TARGET")/" \
        "$TEMPLATE_DIR/AGENTS.template.md" > "$TARGET/AGENTS.md"
    echo "  [+] AGENTS.md skeleton — fill in the bracketed sections"
fi

echo "==> Done. Review the diff, then commit."
if [ "$MODE" = "upgrade" ]; then
    echo "    Second run must report no changes (idempotent)."
fi