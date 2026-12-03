#!/bin/sh
# Tests for scripts/adr-index.sh: generation, staleness, and the validation
# rules that keep the corpus trustworthy.
set -eu

HERE=$(cd "$(dirname "$0")" && pwd)
INDEX="$HERE/../scripts/adr-index.sh"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

pass=0
fail=0

check() {
    desc=$1
    expected=$2
    shift 2
    status=0
    "$@" >"$TMP/out" 2>&1 || status=$?
    if [ "$status" -eq "$expected" ]; then
        pass=$((pass + 1)); printf '  ok   %s\n' "$desc"
    else
        fail=$((fail + 1)); printf '  FAIL %s (exit %s, expected %s)\n' "$desc" "$status" "$expected"
        sed 's/^/       /' "$TMP/out"
    fi
}

adr() {
    # adr <dir> <id> <status> <extra-lines>
    dir=$1; id=$2; status=$3; extra=${4:-}
    num=${id#ADR-}
    {
        printf -- '---\n'
        printf 'id: %s\ntitle: Demo %s\nstatus: %s\ndate: 2026-12-03\n' "$id" "$id" "$status"
        printf 'deciders: [owner]\ndecision: "chose A"\nrejected: "B, because it cannot work offline"\n'
        printf 'supersedes: null\nsuperseded_by: null\n'
        printf -- '---\n\n# %s\n' "$id"
        if [ -n "$extra" ]; then printf '%s\n' "$extra"; fi
    } > "$dir/$num-demo.md"
}

ROOT="$TMP/repo"
mkdir -p "$ROOT/docs/adr" "$ROOT/scripts"
cp "$INDEX" "$ROOT/scripts/adr-index.sh"
chmod +x "$ROOT/scripts/adr-index.sh"

echo "adr-index.test.sh"

# empty corpus is not an error
check "empty ADR dir passes" 0 "$ROOT/scripts/adr-index.sh" --root "$ROOT"

adr "$ROOT/docs/adr" ADR-0001 Accepted
adr "$ROOT/docs/adr" ADR-0002 Accepted
check "generate succeeds" 0 "$ROOT/scripts/adr-index.sh" --root "$ROOT"
check "fresh index passes --check" 0 "$ROOT/scripts/adr-index.sh" --root "$ROOT" --check
grep -q '| ADR-0001 |' "$ROOT/docs/adr/INDEX.md" && { pass=$((pass+1)); echo "  ok   index lists the record"; } || { fail=$((fail+1)); echo "  FAIL index missing record"; }

# stale index is caught
adr "$ROOT/docs/adr" ADR-0003 Proposed
check "stale index fails --check" 1 "$ROOT/scripts/adr-index.sh" --root "$ROOT" --check

# duplicate id
cp "$ROOT/docs/adr/0003-demo.md" "$ROOT/docs/adr/0004-demo.md"
sed -i 's/^id: ADR-0003$/id: ADR-0003/' "$ROOT/docs/adr/0004-demo.md"
check "duplicate id fails" 1 "$ROOT/scripts/adr-index.sh" --root "$ROOT"
rm "$ROOT/docs/adr/0004-demo.md"

# invalid status
sed -i 's/^status: Proposed$/status: Accepted-ish/' "$ROOT/docs/adr/0003-demo.md"
check "invalid status fails" 1 "$ROOT/scripts/adr-index.sh" --root "$ROOT"
sed -i 's/^status: Accepted-ish$/status: Proposed/' "$ROOT/docs/adr/0003-demo.md"

# missing rejected one-liner
sed -i '/^rejected:/d' "$ROOT/docs/adr/0003-demo.md"
check "missing rejected line fails" 1 "$ROOT/scripts/adr-index.sh" --root "$ROOT"
adr "$ROOT/docs/adr" ADR-0003 Proposed

# superseded without superseded_by
sed -i 's/^status: Accepted$/status: Superseded/' "$ROOT/docs/adr/0002-demo.md"
check "Superseded without superseded_by fails" 1 "$ROOT/scripts/adr-index.sh" --root "$ROOT"
sed -i 's/^status: Superseded$/status: Accepted/' "$ROOT/docs/adr/0002-demo.md"

# supersede symmetry
sed -i 's/^status: Accepted$/status: Superseded/; s/^superseded_by: null$/superseded_by: ADR-0003/' "$ROOT/docs/adr/0001-demo.md"
check "asymmetric supersede fails" 1 "$ROOT/scripts/adr-index.sh" --root "$ROOT"
sed -i 's/^supersedes: null$/supersedes: ADR-0001/' "$ROOT/docs/adr/0003-demo.md"
check "symmetric supersede passes" 0 "$ROOT/scripts/adr-index.sh" --root "$ROOT"

# multiline front-matter is refused
printf -- '---\nid: ADR-0005\ntitle: x\ntags:\n  - one\n---\n' > "$ROOT/docs/adr/0005-bad.md"
check "multiline front-matter fails" 1 "$ROOT/scripts/adr-index.sh" --root "$ROOT"

printf '\n%s passed, %s failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]