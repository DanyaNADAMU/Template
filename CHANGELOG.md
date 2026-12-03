# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added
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
