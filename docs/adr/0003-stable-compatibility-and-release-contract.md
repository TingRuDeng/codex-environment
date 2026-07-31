# ADR-0003: Stabilize compatibility checks and verifiable source releases

- Status: Accepted
- Date: 2026-07-30
- Decision owners: codex-environment maintainers

## Context

After the Safe Observer and controlled managed-target transaction are in place,
the public project needs a stable upgrade boundary. Tool version, JSON document
schema, and local state layout are related but not identical. Treating every
tool release as a state migration would create churn, while an implicit
`git pull` or self-replacement path would widen the mutation and supply-chain
surface.

The initial public artifact is source code, not a compiled binary.

## Decision

1. Keep separate tool/contract, document schema, and state schema versions.
2. Declare the supported state range in a machine-readable compatibility
   manifest.
3. Keep v1.0 on state schema 1 because the layout does not require a real
   migration. Recognize valid v0.2 state as legacy schema 1 and add metadata on
   the next successful apply.
4. Register only real migrations, each with an explicit script and SHA-256.
   Unknown, damaged, symbolic-link, newer, or unreachable state fails closed.
5. Make `update --check` local and read-only. It compares an explicit candidate
   but never performs network access, Git mutation, self-replacement, or state
   migration.
6. Release only from a clean tagged commit whose version declarations agree.
   Package the tag tree deterministically and publish a SHA-256 checksum file.
7. Do not claim SBOM, attestation, signing, notarization, or GoReleaser support
   until compiled artifacts or additional supply-chain dependencies justify
   them.

## Consequences

Users can tell whether a downloaded release understands their local state
before replacing a checkout. The project has a stable migration insertion
point without inventing an unnecessary first migration.

Installation remains an explicit external operation. A repository host or
package manager may distribute the source archive, but the core tool does not
silently alter its own code.

The first GitHub Release still requires a real commit and tag. Workflow files
and local gates do not themselves prove that a remote release has been
published.

## Alternatives considered

- **Implicit `git pull` update.** Rejected because it mutates branch state and
  conflates source control with product installation.
- **Force state schema 2 for v1.0.** Rejected because no state structure needs
  transformation.
- **Publish from an arbitrary working tree.** Rejected because the artifact
  would not be traceable to an immutable Git object.
- **Require binary supply-chain tooling for a source-only release.** Deferred
  until the project produces binaries.
