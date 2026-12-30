#!/bin/sh
# Exercises retrofit.sh against throwaway repositories: initial baseline,
# idempotency, ruleset upgrade, and the refusal that protects hand-written prose.
set -eu

HERE=$(cd "$(dirname "$0")" && pwd)
RETROFIT="$HERE/../scripts/retrofit.sh"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

pass=0
fail=0

ok() { pass=$((pass + 1)); printf '  ok   %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf '  FAIL %s\n' "$1"; }

# retrofit refuses without a signing key; the smoke test supplies a throwaway
# HOME so it never touches the real one.
export HOME="$TMP/home"
# The tooling ships from Agent; the test supplies stand-ins so it does not
# depend on a second checkout being present at a particular path.
export TOOLS_DIR="$TMP/tools"
mkdir -p "$TOOLS_DIR"
for s in context-budget.sh repo-audit.sh adr-index.sh; do
    printf '#!/bin/sh\nexit 0\n' > "$TOOLS_DIR/$s"
    chmod +x "$TOOLS_DIR/$s"
done
mkdir -p "$HOME/.ssh"
ssh-keygen -q -t ed25519 -N '' -f "$HOME/.ssh/danya-git" >/dev/null

new_repo() {
    dir="$TMP/$1"
    mkdir -p "$dir"
    (cd "$dir" && git init -q . && git config user.email t@t && git config user.name t)
    printf '%s\n' "$dir"
}

echo "retrofit-smoke.test.sh"

repo=$(new_repo fresh)
"$RETROFIT" "$repo" --class content >/dev/null
[ -f "$repo/AGENTS.md" ] && ok "AGENTS.md created" || bad "AGENTS.md missing"
[ -f "$repo/docs/adr/template.md" ] && ok "ADR template copied" || bad "ADR template missing"
[ -f "$repo/scripts/context-budget.sh" ] && ok "budget script copied" || bad "budget script missing"
[ -x "$repo/.githooks/pre-commit" ] && ok "hook installed" || bad "hook missing"
[ -d "$repo/docs/ideas" ] && bad "retired ideas/ was scaffolded" || ok "no ideas/ scaffold"
[ -f "$repo/.github/protection-expected.json" ] && ok "protection contract copied" || bad "protection contract missing"
[ -f "$repo/LICENSE" ] && ok "baseline LICENSE copied" || bad "baseline LICENSE missing"
[ -f "$repo/.allowed_signers" ] && ok "signature trust list copied" || bad "signature trust list missing"
[ -f "$repo/.gitignore" ] && ok "baseline .gitignore copied" || bad "baseline .gitignore missing"
grep -q '^ruleset: 2$' "$repo/AGENTS.md" && ok "ruleset marker present" || bad "ruleset marker missing"
[ "$(git -C "$repo" config ots.sourceref)" = "refs/heads/main" ] \
    && ok "OTS source ref pinned to main" || bad "OTS source ref not pinned"

# second run changes nothing (files, not git state, since the repo is uncommitted)
before=$(find "$repo" -path "$repo/.git" -prune -o -type f -print | sort | xargs md5sum | md5sum)
"$RETROFIT" "$repo" --class content >/dev/null
after=$(find "$repo" -path "$repo/.git" -prune -o -type f -print | sort | xargs md5sum | md5sum)
[ "$before" = "$after" ] && ok "second run is idempotent" || bad "second run changed files"

# upgrade mode bumps the marker without touching prose
repo=$(new_repo legacy)
{
    printf -- '---\nproject: legacy\nruleset: 1\n---\n\n# Legacy rules\n'
    printf 'This sentence must survive the upgrade.\n'
} > "$repo/AGENTS.md"
mkdir -p "$repo/docs/ideas" "$repo/docs/architecture"
"$RETROFIT" "$repo" --upgrade-ruleset --ruleset 2 >/dev/null
grep -q '^ruleset: 2$' "$repo/AGENTS.md" && ok "ruleset bumped" || bad "ruleset not bumped"
grep -q 'This sentence must survive' "$repo/AGENTS.md" && ok "body preserved" || bad "body rewritten"
[ -d "$repo/docs/ideas" ] && bad "empty ideas/ kept" || ok "empty ideas/ removed"
[ -d "$repo/docs/architecture" ] && bad "empty architecture/ kept" || ok "empty architecture/ removed"

# a retired directory holding content is never deleted
repo=$(new_repo keep-content)
printf -- '---\nproject: keep\nruleset: 1\n---\n\n# Rules\n' > "$repo/AGENTS.md"
mkdir -p "$repo/docs/ideas"
printf '# real work\n' > "$repo/docs/ideas/proposal.md"
"$RETROFIT" "$repo" --upgrade-ruleset >/dev/null
[ -f "$repo/docs/ideas/proposal.md" ] && ok "non-empty ideas/ preserved" || bad "content deleted"

# an upgrade never overwrites a project's own pipeline, but does refresh the
# infrastructure workflows that carry no project knowledge
repo=$(new_repo keep-pipeline)
printf -- '---\nproject: keep\nruleset: 1\n---\n\n# Rules\n' > "$repo/AGENTS.md"
printf 'FROM scratch\n' > "$repo/Containerfile"
mkdir -p "$repo/.github/workflows"
printf 'name: real pipeline\njobs:\n  gitleaks: {}\n' > "$repo/.github/workflows/build.yml"
printf 'name: stale cron\n' > "$repo/.github/workflows/ots-cron.yml"
mkdir -p "$repo/docs/adr"
printf '# ADR-[NUMBER]: Old v1 template\n\n* **Status**: Proposed\n' > "$repo/docs/adr/template.md"
printf '# Custom ADR README\n' > "$repo/docs/adr/README.md"
"$RETROFIT" "$repo" --upgrade-ruleset >/dev/null
grep -q 'gitleaks' "$repo/.github/workflows/build.yml" && ok "project pipeline preserved" || bad "project pipeline overwritten"
grep -q 'name: stale cron' "$repo/.github/workflows/ots-cron.yml" && bad "owned workflow not refreshed" || ok "owned workflow refreshed"
grep -q '^id: ADR-0000$' "$repo/docs/adr/template.md" && ok "stale ADR template refreshed" || bad "stale ADR template not refreshed"
grep -q 'Custom ADR README' "$repo/docs/adr/README.md" && ok "existing ADR README preserved" || bad "existing ADR README overwritten"
[ -f "$repo/.github/workflows/release.yml" ] && ok "missing workflow added" || bad "missing workflow not added"

# an existing licence is a project decision and is never overwritten
repo=$(new_repo keep-license)
printf 'Proprietary. All rights reserved.\n' > "$repo/LICENSE"
"$RETROFIT" "$repo" >/dev/null
grep -q 'Proprietary' "$repo/LICENSE" && ok "existing LICENSE preserved" || bad "existing LICENSE overwritten"

# upgrade refuses to invent front-matter for a prose file
repo=$(new_repo no-fm)
printf '# Rules without front-matter\n\nSomething long enough to be prose.\n' > "$repo/AGENTS.md"
status=0
"$RETROFIT" "$repo" --upgrade-ruleset >/dev/null 2>&1 || status=$?
[ "$status" -eq 1 ] && ok "upgrade refuses an unframed rules file" || bad "upgrade guessed instead of refusing"

# localization is opt-in
repo=$(new_repo loc)
"$RETROFIT" "$repo" >/dev/null
[ -d "$repo/docs/en" ] && bad "docs/en created without the flag" || ok "no docs/en by default"
repo=$(new_repo loc2)
"$RETROFIT" "$repo" --with-localization >/dev/null
[ -d "$repo/docs/en" ] && [ -d "$repo/docs/ru" ] && ok "localization created on request" || bad "localization flag ignored"

printf '\n%s passed, %s failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]