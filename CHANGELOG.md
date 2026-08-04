# Changelog

All notable changes follow semantic versioning. The project starts its stable
public contract at 1.0.0.

## [Unreleased]

## 1.8.1 - 2026-08-04

### Added

- Added shareable `systematic-debugging` and `verification-before-completion`
  skills to the Codex skill manifest.

### Changed

- Replaced stale `superpowers:*` references in the shared debugging skill with
  current Codex skill naming and an inline bugfix regression-test rule.
- Extended `skill-audit` to reject legacy `superpowers:` references in shared
  skill sources.

## 1.8.0 - 2026-08-03

### Added

- Added the first repository-managed, shareable Codex skills under
  `skills/codex`, covering local Codex doctor, advisor routing, lessons capture,
  repository analysis, review gate and sequential planning/execution workflows.
- Added local source-tree SHA-256 binding to `manifests/skills.json`; `skill-audit`
  now rejects source drift even in audit mode.
- Added the New Mac Agent setup packet to the tracked release payload, including
  Codex custom-instruction and shared-skill migration boundaries.

### Changed

- Bound shared skill files into `update --check` release input digests, Doctor
  validation and release-smoke payload checks.
- Sanitized `codex-local-doctor` for public distribution by removing fixed
  machine paths and making the optional external-volume check explicit.

## 1.7.2 - 2026-08-02

### Fixed

- Anchored the high-cost MCP process probe to actual `node_repl` and CodeGraph
  service commands instead of counting names found only in sandbox, worker or
  configuration arguments.
- Added a deterministic regression snapshot proving four services are not
  inflated to the YELLOW threshold by three unrelated command arguments.

## 1.7.1 - 2026-08-02

### Added

- Added best-effort, read-only process observation to `mcp-admission status`,
  separating total observed processes from PID-lease-managed processes.

### Changed

- Narrowed the MCP admission contract to configured stdio launches that
  explicitly use the wrapper. ChatGPT App code-mode host `node_repl` is now
  documented and reported as observe-only.
- Extended Doctor and release smoke checks to validate the managed/unmanaged
  boundary without killing processes or manufacturing leases.

## 1.7.0 - 2026-08-02

### Added

- Added an audit-only `resource-admission` command and exact `PreToolUse`
  Hook contract for observable subagent resource recommendations.
- Added deterministic GREEN/YELLOW/RED/UNKNOWN resource fixtures and a public
  resource-admission contract, schema and ADR.
- Added an optional bounded `mcp-admission` launch wrapper for root-session
  `node_repl` and CodeGraph, with atomic PID leases, strict contracts and
  concurrent fail-closed tests.

### Changed

- Capped the intended MultiAgentV2 topology at one root plus two children and
  made delegation resource-budget driven.
- Required user-owned default-agent sources that disable `node_repl` and
  CodeGraph MCP to redeclare each complete transport; the portable template
  omits machine paths instead of shipping invalid enabled-only MCP tables.
- Kept swap pressure diagnostic-only so historical swap use cannot alone hold
  resource admission below GREEN after memory and load recover.

## 1.6.1 - 2026-08-01

### Added

- Added exact `global-agents` marker examples and a stepwise onboarding path
  that distinguishes safe opt-in from keeping complex existing rules user-owned.
- Added regression assertions for actionable missing-target, absent-marker,
  invalid-marker and conflicting-content remediation.

### Changed

- Plan remediation now presents explicit opt-out and proof-gated opt-in choices
  without creating files, inserting markers or claiming unknown content.
- Refined the public `AGENTS.md` template with compact progress reporting,
  clearer execution gates and explicit observable fallback constraints.

## 1.6.0 - 2026-08-01

### Added

- Added explicit empty or byte-matching adoption for the `global-agents`
  managed section, with strict ownership proof v2 and immutable adoption
  history.
- Added backup manifest v2 for ordered managed-target and ownership-proof
  transaction members while retaining v1 backup compatibility.
- Added isolated release-archive consumer smoke tests and candidate/archive
  rejection for credential-like content and personal absolute paths.

### Changed

- Upgraded `global-agents` from detect-only to `proof-gated-write`; active
  proof updates preserve marker-external bytes and increment proof revision.
- Apply now writes the managed target before its proof and performs reverse
  compensating recovery under the same lock, run and backup manifest.

### Security

- Invalid, drifted, unsafe or cross-field-inconsistent proofs, stale or
  replayed plans, target/source races and scan read errors fail closed.
- Repository and candidate release text is scanned for common credential
  shapes and personal machine paths before packaging or acceptance.

## 1.5.0 - 2026-07-31

### Added

- Added an optional provider-neutral advisor reliability runtime with an atomic
  local ledger, strict request state machine, per-project/advisor single-flight
  and explicit `UNKNOWN` reconciliation before resend.
- Added runtime and ledger schemas, a public adapter protocol, state Doctor,
  recovery guidance and ADR-0009.
- Bound update candidates to the complete behavior-relevant public command and
  contract tree; same-version content drift now fails closed.

### Changed

- Kept Codex App native conversation transport first while making browser
  fallback conditional on an explicit remote-absence reconciliation.

### Security

- Persist only request/response digests, a hashed route key and bounded status
  metadata. Raw prompts, raw responses, project labels, personal paths,
  credentials and provider conversation identifiers remain forbidden.

## 1.4.0 - 2026-07-31

### Added

- Added a provider-neutral external advisor contract with three stable advisor
  types, exact project-label title binding, request/response fields and offline
  Doctor/update/release validation.
- Added a redacted advisory request template, user-facing guidance and ADR-0008.

### Changed

- Replaced ambiguous global `Codex-*` advisor titles with
  `<PROJECT_LABEL>-<ADVISOR_TYPE>`; old titles are migration-only and retain
  their existing conversation history.

### Security

- Kept provider execution, network, browser control, credentials and
  conversation state outside the core release. External advice remains
  `advisory-only` and cannot authorize local mutation, Git or release actions.

## 1.3.0 - 2026-07-31

### Added

- Added the `managed-section-v1` detect-only contract for `global-agents`,
  including exact marker classification and a future XDG ownership-proof
  schema.
- Added regression coverage for absent, valid, one-sided, duplicate, nested,
  and reversed marker structures.

### Security

- Kept every merged-target outcome non-writable. Detection does not modify
  `~/.codex/AGENTS.md`, create ownership state, enable adoption, or authorize
  apply.

## 1.2.0 - 2026-07-31

### Added

- Added a fixed logical XDG source for the complete user-owned
  `default-agent.toml`, without storing its content or absolute path in Git,
  plans, state, or release assets.
- Added `raw-copy` materialization with source path, permission, digest, size,
  snapshot, stale-plan, backup, atomic-install, and rollback checks.
- Added regression coverage for unknown TOML keys, multiline instructions,
  source drift, symbolic links, unsafe permissions, traversal, and v1.1
  selected-profile compatibility.

### Changed

- Re-enabled `default-agent` as default-off `managed + raw-copy`; existing
  targets still require explicit adoption and exact plan-digest approval.
- Made chezmoi a conditional dependency used only by selected chezmoi targets.
- Kept profile, plan document, and local state schema versions at 1; no state
  migration is required.

### Security

- Apply now installs raw-copy content only from a permission-restricted
  temporary snapshot whose digest matches the approved desired bytes.
- Missing, unreadable, non-regular, symbolic-link, group/world-accessible-file,
  group/world-writable-path, or path-escaping user sources fail closed without
  target writes.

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
