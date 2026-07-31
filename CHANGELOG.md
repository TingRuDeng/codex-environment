# Changelog

All notable changes follow semantic versioning. The project starts its stable
public contract at 1.0.0.

## 1.1.0 - 2026-07-31

### Changed

- Demoted the built-in `default-agent` target to `imported + observe-only`
  because the public template cannot losslessly preserve user model pins,
  unknown TOML keys, or custom instructions.
- Kept the controlled transaction engine covered by an isolated managed test
  contract while exposing no writable built-in target.
- Preserved rollback for valid, non-drifted v1.0 `default-agent` runs after the
  target ownership demotion.
- Added metadata-only inventory evidence for optional project tools, project
  context, existing CodeGraph indexes, and explicit Stop Hook opt-in markers.

### Security

- `--adopt default-agent` and apply plans targeting the built-in default agent
  now fail closed and leave user-owned content byte-for-byte unchanged.

## 1.0.0 - 2026-07-30

### Added

- Explainable environment, profile, plan, inventory and Skill provenance
  contracts.
- Safe read-only discovery and Doctor commands.
- Managed-only apply with exact digest approval, exclusive locking, stale-plan
  denial, verified backups, atomic replacement and post-apply validation.
- Explicit adoption and drift-safe manual/automatic rollback.
- Machine-readable release/state compatibility and migration registry.
- Optional external research contract, redacted Deep Research request template,
  evidence-quality rules and ADR boundary without an online runtime dependency.
- Read-only local candidate update and state migration checks.
- GitHub CI, tag release workflow, deterministic source archive and
  `SHA256SUMS` gate.
- MIT license, security policy, contribution guide, code of conduct and ADRs.

### Security

- Credentials, sessions, runtime databases, browser state, personal paths and
  local observed state are excluded from the public contract.
- Symbolic links, non-regular targets, unknown state schema and unowned
  resources fail closed.
