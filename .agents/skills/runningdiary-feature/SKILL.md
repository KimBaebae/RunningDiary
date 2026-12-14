---
name: runningdiary-feature
description: RunningDiary iOS 기능 추가와 버그 수정을 flow·module 명세와 작업별 plan으로 범위를 정한 뒤 구현·검증하고 PR로 준비한다. 프로젝트의 TCA, SwiftData 보존 및 API 계약 규칙을 적용한다.
---

# RunningDiary feature

Read root `AGENTS.md`, `CONTRIBUTING.md` and applicable repository rules. Paths below are repository-root relative.

1. Inspect git status, remote and branch. Preserve unrelated edits. Use a short task branch from main; when explicitly continuing an existing branch, keep that base and report the integration dependency.
2. Resolve the affected [flows](../../../docs/product/flows/README.md) and [modules](../../../docs/modules/README.md). Compare their specs with current implementation and tests. Before planning, update the owning tech spec, TC rows and any affected screens or transitions. Use the templates linked in the indexes for missing documents. A fix that restores an existing rule can cite it directly and add a missing regression case. Identify proposed behavior separately from implemented behavior.
3. Create or resume the request's [implementation plan](../../../docs/plans/README.md). Link rule and TC IDs, set scope and completion criteria, and select checks. For visible changes, identify a reproducible starting state and capture Red from the base before implementation. Follow the plan as the authority for this change. If behavior changes, revise the spec first and then the plan. If only execution changes, revise the plan.
4. Break work into small changes that can safely enter main. Implement TCA state/actions/effects and struct Clients with dependency mocks. Keep existing regression tests running. Use the separate respec skill only when asked to rewrite existing test specifications.
5. For persistence/sync: preserve legacy SwiftData schemas and data, use stable diary identities, account-scoped sync state and retry-safe uploads. Compare app request/response DTOs with the actual server branch; unknown timezone, optional weather, shoes and memo must not be silently discarded. A 409 alone does not prove successful sync.
6. Build and run relevant tests using the actual scheme/destination. For UI work apply existing Preview rules when present and verify affected UI states. For network/storage changes test meaningful failures such as retry, partial success and auth expiry. Update only relevant docs; add an ADR for consequential decisions.
7. Before opening a PR, run a local Codex review of the full change against the intended PR base only if the implementation changes a user flow (entry, transitions, return, cancel or retry behavior) or data behavior (reading, writing, mapping, persistence, migration or sync contracts). Decide from the actual behavior change, including in mixed PRs. Skip this review for static UI, documentation, tests or refactors alone when flow and data behavior stay the same. Give the reviewer the relevant spec, plan and TC IDs to check for regressions and missing cases. Record findings or execution limitations in the PR verification section and follow the repository's review-handling rules.
8. Match the implementation and actual checks to the plan's completion criteria. Update the plan status and link available results and PRs. Follow [PR visual evidence](../../../CONTRIBUTING.md#pr-visual-evidence) for side-by-side Red/Green images (static UI) or videos (UX/flow). Review the diff, remove temporary debug/record modes (retain documented isolated UI-test fixtures), and prepare a concise Korean PR with verification and remaining limitations. Commit/push/open a PR when part of the requested delivery; merge only when authorized and checks pass. Never deploy as an implicit side effect of feature completion.

Completion report: behavior changed, verification performed, branch/PR and unresolved limitations. If CI cannot run, report why; never label it passed.

After actual PR/push/merge/rerun events, apply the installed `runningdiary-ci-watch` skill when available; monitor only workflows expected for that event. No automatic delivery. For new review comments, propose a solution and obtain user approval before changing code; do not ask again for the approved solution. Follow the no-paid-AI constraint in AGENTS.md.
