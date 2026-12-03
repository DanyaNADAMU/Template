# Architectural Decision Records

An ADR records **why** the project is the way it is, and — just as important —
**what was rejected and why**. Specs describe what was chosen; ADRs keep the
road not taken, so a future reader does not re-litigate a settled question
from memory.

## When to write one

Write an ADR when a future agent could plausibly ask "why is it like this, and
why not the obvious alternative?" and the answer is not visible in the code.
Concretely:

- a choice between two or more viable options with lasting consequences;
- anything that touches a global invariant (secrets, deploy path, build order);
- anything expensive to reverse;
- **anything that was tried and failed** — the most valuable case, because
  failures otherwise leave no trace anywhere;
- a reversal of an earlier decision.

Do **not** write one for naming, formatting, or anything a linter can settle.
A corpus nobody reads has negative value.

## Immutability

An accepted ADR is never edited. A change of mind is a **new** ADR with
`supersedes: ADR-XXXX`, and the old one gets `status: Superseded` plus
`superseded_by: ADR-YYYY`. Rewriting history is exactly how the "why did we
abandon this?" question becomes unanswerable.

`Deprecated` means the decision no longer applies and nothing replaced it.
`Frozen` means the record belongs to a project that is deliberately dormant.

## Format

Front-matter is the machine-readable part and is restricted to **single-line
`key: value` pairs** so shell tooling can parse it without a YAML library.

| Key | Meaning |
|---|---|
| `id` | `ADR-NNNN`, must match the filename prefix |
| `title` | short, human-readable |
| `status` | `Proposed` · `Accepted` · `Superseded` · `Deprecated` · `Frozen` |
| `date` | `YYYY-MM-DD` |
| `deciders` | who owns the decision |
| `tags` | searchable areas |
| `supersedes` / `superseded_by` | must be symmetric and resolve to real files |
| `decision` | one line: what was chosen |
| `rejected` | one line: the most plausible alternative and why it lost |
| `revisit_if` | an observable condition that invalidates the choice |

`decision` and `rejected` are the two lines that make `INDEX.md` useful at a
glance; they are mandatory.

## Numbering and index

Sequential four-digit numbering, `NNNN-short-title.md`. One decision lives in
exactly one repository; a fork or a copy is `Deprecated` with a pointer, never
a second source of truth.

`docs/adr/INDEX.md` is **generated**:

```sh
scripts/adr-index.sh          # regenerate
scripts/adr-index.sh --check  # fail if the index is stale or inconsistent
```

Never edit `INDEX.md` by hand. The `--check` mode also validates unique IDs,
status vocabulary, dates, and supersede symmetry, so a broken link is caught at
commit time instead of during an incident.

## Reading before deciding

Before proposing a structural change, search this directory and
`docs/plans/`. If an accepted ADR governs the area, cite it. Disagreeing is
allowed — silently reversing it is not: reopen it with a superseding ADR and
new evidence, not a new preference.