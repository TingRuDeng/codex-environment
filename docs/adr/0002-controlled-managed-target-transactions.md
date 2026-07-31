# ADR-0002: Use digest-bound transactions for managed targets

- Status: Accepted
- Date: 2026-07-30
- Decision owners: codex-environment maintainers
- Supersedes: the v0.1 mutation hold in ADR-0001
- Amended by: ADR-0006 for user-owned `raw-copy` materialization

## Context

The v0.1 Safe Observer established a public desired-state contract without
writing to a user's machine. The next stage needs to materialize opt-in policy
without turning the repository into an owner of every Codex file.

The dangerous cases are pre-existing user files, stale observations, concurrent
runs, symbolic links, partial writes, failed verification, and rollback after a
user has edited an applied target. A generic `chezmoi apply` would make the
write boundary wider than the ownership contract.

## Decision

v0.2 introduces a controlled reconciler with these constraints:

1. Only targets declared `managed` and selected by an enabled profile are
   writable. `merged`, `imported`, `ignored`, credential, runtime, and
   machine-specific paths remain read-only.
2. A write requires a persisted apply-mode plan and an approval matching its
   exact SHA-256 digest.
3. After acquiring an exclusive XDG state lock, the tool reconstructs the plan.
   Any changed input, observation, adoption decision, or rendered output makes
   the submitted plan stale and denies the run.
4. Existing regular files require explicit per-resource adoption. Symbolic
   links and non-regular files are never adopted.
5. Every target is rendered with chezmoi, backed up when it exists, and bound to
   a checksummed backup manifest before the first target write.
6. Target replacement uses a same-directory temporary file and atomic rename.
   The applied digest and a post-apply Doctor run are both required before
   `last-success` is recorded.
7. A failed run automatically restores only resources already written by that
   run and only while their current digest still equals the applied digest.
8. Manual rollback requires the original plan digest and also fails closed when
   a managed target has drifted since the successful run.

State is local, permission-restricted, excluded from Git, and referenced in
portable output only as `xdg:codex-environment`.

## Consequences

The write surface is small, reviewable, and recoverable. Existing user content
cannot be replaced through an implicit first run, and concurrent tool
invocations cannot interleave.

The transaction is not a filesystem-wide ACID transaction. POSIX shell cannot
eliminate a same-user process racing path components between validation and
rename, and a machine failure can still interrupt a multi-resource run. The run
state and immutable backup manifest make those failures diagnosable; v0.2
currently exposes one managed target, which keeps the first write set minimal.

Semantic merge remains deliberately blocked. It requires a source-preserving
merge driver and conflict model rather than a broader overwrite exception.

## Alternatives considered

- **Run `chezmoi apply` directly.** Rejected because its materialization scope is
  wider than this project's ownership and adoption contract.
- **Overwrite after a confirmation prompt.** Rejected because a prompt is not a
  reproducible, stale-resistant approval artifact.
- **Automatically force rollback after drift.** Rejected because it could
  destroy user changes made after a successful apply.
- **Implement semantic merge in v0.2.** Deferred until provenance and conflict
  behavior can be tested independently.
