---
project: Template
ruleset: 2
class: content
staging: none
production: none
summary: Canonical baseline every repository is retrofitted from — hooks, CI stubs, ADR format, tooling.
---

# Template — Project Rules

This repository is the **baseline**, not a service. Nothing here runs; the
artifacts here are copied into other repositories by `scripts/retrofit.sh`.

## What this is

- `AGENTS.template.md` — the skeleton a new repository gets as `AGENTS.md`.
  It is a template, which is why its front-matter carries placeholders
  (`project: <Project>`, `staging: test`). Do not mistake it for this
  repository's own rules.
- `.githooks/` — versioned hooks, including the signed-commit and budget guards.
- `.github/workflows/` — the OTS cron and the build/release/rollback set a
  container service inherits.
- `.github/protection-expected.{service,content}.json` — the contract
  `protection-audit.yml` compares the live GitHub settings against.
- `docs/adr/` — the v2 ADR format and its generated index.
- `scripts/` — `retrofit.sh`, `adr-index.sh`, release helpers.
- `tests/` — shell suites for the two scripts; they run in CI.

## Non-negotiables

- **Template is content class**: no staging, no production, no image. Adding a
  deploy contour here would require every repository that copies it to opt out.
- **`retrofit.sh` never rewrites prose.** It touches front-matter, files, hooks
  and empty retired directories only. A tool that edits rules it did not write
  destroys the one thing rules are for; the upgrade refuses instead.
- **Idempotent by test.** A second run must change nothing; the smoke test
  asserts it, because the upgrade runs unattended on old repositories.
- **Tooling is not vendored.** `context-budget.sh`, `repo-audit.sh` and
  `adr-index.sh` are copied from the `Agent` checkout through `TOOLS_DIR`.
  Two copies of one script drift exactly like two copies of one rule.

## Routing

| Before you… | Read |
|---|---|
| change what new repositories inherit | `scripts/retrofit.sh`, `tests/retrofit-smoke.test.sh` |
| change the ADR format or index | `docs/adr/README.md`, `scripts/adr-index.sh` |
| ask why the baseline looks like this | `docs/adr/INDEX.md` |
| upgrade an existing repository | `Agent/skills/repo-upgrade/SKILL.md` |

## Conventions

Commits are Conventional Commits, English, SSH-signed. Behaviour changes carry
a `## [Unreleased]` line in `CHANGELOG.md`. Bilingual `docs/en/` + `docs/ru/`
only for user-facing documentation, which this repository does not currently
carry.