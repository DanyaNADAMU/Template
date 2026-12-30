# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Fixed
- **`retrofit.sh` copies `.allowed_signers` and a baseline `.gitignore`.** It
  already pointed `gpg.ssh.allowedSignersFile` at `.allowed_signers` and then
  never copied the file, so a repository bootstrapped from the template accepted
  signatures it could not verify ("No principal matched") and committed build
  output on its first build. Found while creating the `Design` repository; the
  smoke test now asserts both files exist after an initial baseline.

### Added
- **`LICENSE`: MIT.** The baseline ships no licence, so every repository
  retrofitted from it started unclassified. `retrofit.sh` copies files rather
  than licences, so the text is a starting point a repository of another class
  replaces — the classes are fixed in `Agent` ADR-0009.
- **`staging-gate` and `changelog-guard` jobs in `build.yml`**: "only tested
  code reaches `main`" and "document the change when you make it" were
  documented invariants with no enforcement. Both are now required status
  checks; the gate is keyed to the PR head SHA, so a later push cannot inherit
  an earlier commit's staging proof.
- **`rollback.yml`**: manual, tag-pinned restore of a previous production
  release, invoked from the Actions UI with the incident reference.
- **Two protection contracts** (`.github/protection-expected.service.json` and
  `.github/protection-expected.content.json`): a service must require
  `staging-gate` and `changelog-guard`; a content repository has nothing to
  deploy and requiring them would wedge every PR. Retrofit copies the matching
  preset to the live `protection-expected.json`.
- **`tests/retrofit-smoke.test.sh`**: initial baseline, idempotency, ruleset
  upgrade and the refusal to rewrite prose are now tested instead of assumed.
  The upgrade path is the one that will run unattended on repositories that
  predate the standard.

### Fixed
- **Template `build.yml` grants `checks: read` and pins `staging-gate.yml@v1.3.0`**:
  rules-only PRs need `checks: read` on `GITHUB_TOKEN` to query `check-runs`
  without HTTP 403 (`Workflows#19`, tag `v1.3.0`).
- **ADR template upgraded to v2 front-matter and owned by `retrofit.sh`**:
  `docs/adr/template.md` now matches the single-line front-matter format read by
  `scripts/adr-index.sh` (`id`, `title`, `status`, `date`, `deciders`, `tags`,
  `supersedes`, `superseded_by`, `decision`, `rejected`, `revisit_if`), and
  `retrofit.sh` refreshes it unconditionally during upgrades so stale v1
  templates no longer break `adr-index.sh --check` on new records.
- **The template repository no longer runs its own service pipeline.** The
  caller `build.yml`/`release.yml`/`rollback.yml` lived under
  `.github/workflows/` here, which made this content repository trigger a
  container build for a `Containerfile` that does not exist. They moved to
  `templates/workflows/` and `retrofit.sh` copies them from there.

### Changed
- **`AGENTS.template.md` is a ≤80-line project skeleton**: front-matter carries
  `class`, `staging` and `production`, so the pipeline can tell a service from
  a content repository and choose the right protection contract instead of
  guessing. The three non-negotiables stay; the rest is routing, not prose.
- **`retrofit.sh` only scaffolds `docs/adr` and `docs/plans`**: `docs/ideas/`
  and `docs/architecture/` were promises with nothing in them, and a scaffold
  that creates empty directories teaches the wrong lesson. Localization is
  opt-in (`--with-localization`).
- **`retrofit.sh --upgrade-ruleset`**: bumps the marker, removes retired empty
  directories, refreshes hooks and tooling, and refuses to invent front-matter
  for a prose file — a mechanical tool must not rewrite rules it did not write.
  Idempotent: a second run changes nothing.
- **Tooling is copied from `Agent`, never duplicated into `Template`**: two
  copies of a budget script drift exactly like two copies of a rule. `TOOLS_DIR`
  points at the Agent checkout.
- **`pre-commit` enforces context budgets and the ADR index.**

### Added
- **ADR v2 format and a generated index**: the decision corpus had a template
  that restated the same options twice and no index, so a reader had to open
  every file to learn what was rejected and why. The format now carries
  `decision`, `rejected` and `revisit_if` as mandatory one-liners in
  front-matter (single-line `key: value`, parseable by shell tooling), merges
  the duplicated pros/cons section, and adds supersede pointers.
- **`scripts/adr-index.sh`**: generates `docs/adr/INDEX.md` and validates the
  corpus — unique IDs, status vocabulary, dates, supersede symmetry, and index
  freshness. Hand-maintained indexes drift on the first busy day, and a stale
  index certifies decisions that no longer exist.

### Changed
- **`build.yml` no longer skips `pull_request` events for docs**: a required
  check that never runs stays "Expected" and blocks the merge forever. The
  docs-only case is classified inside `staging-gate` instead, so the check
  always reports a conclusion.
- **Deploys declare their environment**: `environment: staging` on the staging
  roll (with `evidence: true`) and `environment: production` on the release
  roll. Without it GitHub records no deployment, which is what the gate and
  `last_good` are built on.

### Changed
- Workflow skeletons build images through the shared
  `Workflows/container-build.yml` catalog (lowercase GHCR name, layer
  cache, provenance + SBOM, Trivy severity gate) and gate releases
  through `Workflows/release-precheck.yml` (strict SemVer, CHANGELOG
  section, SSH tag-signature verification, ancestry from `main`).
- Skeletons now call for a `test`/`lint` job ahead of the build job and
  carry concurrency groups, `ubuntu-24.04` runners, and SHA-pinned
  actions; the `ots-cron.yml` stub grants `contents: write` explicitly.

## [v1.0.0] - 2026-11-09

### Added
- Standard project baseline with OpenTimestamps cryptographic anchoring.
- Dual-language living documentation structure (`docs/architecture/`, `docs/adr/`, `docs/plans/`, `docs/ru/`, `docs/en/`).
- Automated Bitcoin timestamping workflow in `.github/workflows/ots-cron.yml`.
- Standard versioned Git hooks in `.githooks/`.
- Release gate verification toolchain (`scripts/release-check.sh`, `scripts/release.sh`).
