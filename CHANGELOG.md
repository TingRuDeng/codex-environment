# Changelog

All notable changes follow semantic versioning. The project starts its stable
public contract at 1.0.0.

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
