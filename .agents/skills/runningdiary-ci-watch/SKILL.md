---
name: runningdiary-ci-watch
description: RunningDiary 앱 PR 생성, 코드 push, 머지 또는 CI 재실행을 실제 수행한 뒤 기존 CI 감시를 자동으로 켜고 결과·차단·예산에 따라 끈다. 예약 감시 실행에도 사용한다. 서버 작업과 CI를 유발하지 않는 문서 변경은 제외한다.
---

# RunningDiary CI watch

This is an agent action hook, not a GitHub webhook. Apply immediately after an authorized app PR creation, code push, merge or rerun succeeds, or when explicitly asked to watch. Do not arm on plans, failed pushes, local-only changes or skill installation. A paused heartbeat cannot detect unrelated external GitHub events. Do not add paid services, API keys, workflow changes or background daemons.

## Binding

- Repository: `KimBaebae/RunningDiary`.
- Existing heartbeat: `runningdiary-ci`; default `PAUSED`, hourly.
- Use the shared state path specified in the existing heartbeat prompt and preserve its configured destination thread across chats and worktrees. Read the local automation configuration to resolve these bindings.
- The existing prompt names a canonical RunningDiary checkout and a sibling `outputs/ci-watch-state.json`. Resolve that relative state path from the parent of the checkout named in the prompt, even when operating from another worktree. Run the helper beside this skill.

Read [references/operations.md](references/operations.md) for the state commands and scheduler update contract before an arm/check/stop operation.

## After the actual event

1. Verify event evidence and latest immutable SHA against GitHub. Inspect workflow triggers at the actual pushed revision, including event, branch and path filters. Derive only expected workflows. PR checks can use a synthetic merge SHA: correlate PR head SHA and check suite explicitly. Manual delivery `candidate_sha` may differ from the run's dispatch-ref SHA: verify the input/checkout candidate. Do not use an unrelated green run.
2. Query current matching run metadata once. Upsert a target keyed by PR (`pr:123`) or post-merge branch (`branch:main`) with its real head/candidate SHA, event evidence and expected workflows. Store run ID and attempt once discovered. A merge ends the PR target as superseded and creates a target for the merge SHA's actual push/release workflows; old PR success does not satisfy it. Multiple PRs remain independent.
3. Record completed observations before enabling anything. Keep undiscovered expected runs pending for two hourly discovery checks; an immediate missing lookup is not a failure. Include a follow-up Testflight only when workflow configuration guarantees it for this event or an authorized dispatch actually happened. Register it before declaring the chain successful. Never dispatch delivery as a monitoring side effect.
4. Reconcile the ledger, then **the agent performing the event** updates the existing heartbeat to the helper's desired status using the automation tool. No targets means PAUSED, even if a PR is open. Deduplicate repeat calls and retain the original six-hour deadline and two-fix budget across repair pushes. Do not restart an exhausted/blocked episode just to reset its budget; a new explicit resume or independently authorized event is required.

## Each heartbeat / completion

Read the state first and reconcile deadlines. If no live targets remain, pause the heartbeat without scanning GitHub. Otherwise query only current target run metadata. Read logs/diffs only for a newly failed run attempt; unchanged queued/running state needs no browser, repository scan, subagent or repeated polling.

Track all expected CI and actual/guaranteed Testflight follow-ups to completion. Mark a target success only when all succeed. Close/supersede obsolete PR targets; cancel only when no relevant work remains. Block on credentials, permissions, certificates, external/server changes, review/merge approval, two failed repair attempts, two missing hourly discoveries, or the original six-hour deadline. Retain another live target when one finishes or blocks. **The heartbeat agent** calls the automation tool to PAUSE when the last live target ends; ending the chat alone does not stop scheduling.

A new failure allows at most an initial minimal fix and one corrective fix, counted before work begins. Reuse one fix PR for the same failure. Continue that repair under the original ledger key (update its `pr`, branch and SHA to the fix PR) so a new PR cannot reset the original deadline or attempt budget. Deduplicate by workflow + SHA + run ID/attempt + error fingerprint. Once a fix PR's CI finishes, report review waiting and stop that target. At most one safe transient failed-job rerun; never retry uncertain partial delivery/upload. The helper counts fixes; record rerun evidence and one-use retry marker in the failure investigation before invoking GitHub. Follow the existing heartbeat prompt's repair constraints and repository `AGENTS.md`: preserve unrelated edits and SwiftData data, do not bypass tests or expose secrets. No automatic merge, main/release direct push, deployment dispatch, server change, or certificate/permission mutation is authorized by this skill.

Report only a new PR, success, new blocker, exhausted budget or deadline. Do not claim activation/pause if the automation tool failed or was unavailable: retain the ledger and report the exact pending scheduler action once. A collaborator without the tool can prepare the state and ask the parent agent with tool access to perform the update; do not claim that handoff succeeded before confirmation.
