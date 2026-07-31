# ADR-0004: Keep external research optional and outside the runtime

- Status: Accepted
- Date: 2026-07-31
- Decision owners: codex-environment maintainers

## Context

Multi-repository engineering decisions sometimes need current, multi-source
evidence that cannot be derived from the local checkout. ChatGPT Deep Research
can produce structured reports with citations, but its availability depends on
an external account, plan, region, workspace, and network. Research inputs may
also cross a privacy boundary.

The public project must remain fully useful to people who cannot use ChatGPT
Pro or Deep Research. It must not turn into an AI workflow orchestrator or let
an external report bypass the existing plan, ownership, approval, verification,
Git, and release contracts.

## Decision drivers

- Preserve a deterministic, offline-capable local core.
- Make external research routing and privacy boundaries auditable.
- Require source traceability without treating citations as automatic truth.
- Avoid credentials, browser automation, private APIs, and provider state.
- Keep ADRs as the decision authority and research as supporting evidence.

## Decision

1. Add a strict, versioned research contract, a redacted request template, and
   user documentation.
2. Treat ChatGPT Deep Research as the current reference implementation of an
   optional external-evidence method, not as a required provider or fixed
   advisor role.
3. Invoke research only explicitly, when an external evidence gap is
   multi-step and multi-source. Use Search for quick or single-source facts.
4. Never route local code analysis, local runtime diagnosis, or work requiring
   sensitive context to external research.
5. Require citations, source links, freshness context, contradictions, missing
   evidence, uncertainty, and limitations. All output remains advisory-only and
   must be verified by Codex or a maintainer.
6. Use the Pro architecture advisor only when the evidence creates a material
   project-specific tradeoff. It is not a mandatory hop.
7. Do not add a research CLI, ChatGPT API integration, automatic browser
   control, credentials, conversation identifiers, raw transcripts, or uploaded
   materials to v1.
8. Include the contract and schema in Doctor, compatibility, update, release,
   and test gates without adding ChatGPT or Deep Research to the Brewfile.

## Consequences

The repository gains a reusable and reviewable way to request external
research while preserving the same behavior for users without ChatGPT. A
downloaded release can prove that its research boundary is intact without
contacting any online service.

Research remains a manual external step. The project cannot promise service
availability, report quality, or freshness. Maintainers must still inspect
material sources and record actual decisions in ADRs.

## Alternatives considered

- **Make ChatGPT Deep Research a runtime dependency.** Rejected because it
  introduces account, network, cost, privacy, and availability dependencies.
- **Add automatic browser or private API integration.** Rejected because it
  expands the security surface without improving the local contract.
- **Treat Deep Research as a fourth fixed advisor.** Rejected because research
  gathers evidence; it does not own project-specific decisions.
- **Require every research report to pass through the Pro advisor.** Rejected
  because simple facts and implementation evidence do not need an architecture
  hop, and Pro must remain optional.
- **Store complete transcripts in Git.** Rejected because they can contain
  private context and create a second, noisy decision system.

## Re-evaluation triggers

- A stable, provider-neutral research artifact standard becomes available.
- Users need to manage a large volume of reusable, sanitized research reports.
- The project gains an explicitly approved online integration with a separate
  credential and threat model.
- External research is proposed as an input to automated mutation.

## References

- [Deep Research in ChatGPT](https://help.openai.com/en/articles/10500283-deep-research-in-chatgpt)
- [Search and Deep Research](https://openai.com/academy/search-and-deep-research/)
- [Introducing deep research](https://openai.com/index/introducing-deep-research/)
