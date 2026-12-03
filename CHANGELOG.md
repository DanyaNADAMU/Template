# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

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
- **ADR lifecycle documented as immutable**: an accepted record is never
  edited; a reversal is a new record with `supersedes`, and the old one keeps
  a pointer. Rewriting history is how "why did we abandon this?" becomes
  unanswerable — the exact question this directory exists for.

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
