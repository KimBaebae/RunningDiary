# State and scheduler operations

Use Python 3 and `scripts/watch_state.py --state <absolute shared state path>`; provide one JSON command on stdin (a quoted heredoc avoids shell substitution). The helper locks the state file, preserves unrelated top-level data such as `knownUnresolved`, writes atomically, and prints the desired scheduler status. It never contacts GitHub or changes the scheduler. `--dry-run` and `--now <ISO timestamp>` are for isolated validation; do not use a fake time against live state.

Commands (replace illustrative identifiers with verified evidence):

```json
{"op":"arm","key":"pr:123","pr":123,"branch":"feature/example","sha":"<actual head SHA>","expected":["build-and-test.yml"],"evidence":"<actual successful PR/push/rerun URL or commit>"}
{"op":"observe","key":"pr:123","sha":"<same SHA>","workflow":"build-and-test.yml","status":"in_progress","runId":123456,"runAttempt":1}
{"op":"observe","key":"pr:123","sha":"<same SHA>","workflow":"build-and-test.yml","status":"missing","scheduledCheck":true}
{"op":"attempt","key":"pr:123","sha":"<same SHA>","fingerprint":"build-and-test.yml:<SHA>:123456:1:<error hash>"}
{"op":"observe","key":"pr:123","sha":"<same SHA>","workflow":"build-and-test.yml","status":"success","runId":123456,"runAttempt":2}
{"op":"finish","key":"pr:123","sha":"<same SHA>","status":"blocked","reason":"CI complete; fix PR awaiting review"}
{"op":"reconcile"}
```

`finish` accepts blocked/closed/cancelled/superseded only, requires a watching target and a reason, and cannot manufacture success. A successful target is already terminal; report review waiting without trying to finish it twice. `observe` also accepts queued/failure/skipped/cancelled. Missing discoveries count only when at least an hour has elapsed since activation or the previous counted miss. At a SHA replacement the helper clears old workflow observations, retains superseded SHA evidence, and preserves budget/deadline. Keep the original target key when creating a repair PR; update `pr`, `branch` and SHA through `arm` while the original target is watching, preserving its attempt budget and deadline. Same-SHA arm calls can add actual follow-ups before final success. A rerun of a completed target is a new episode only when it is an actual authorized event. For overlapping independent delivery dispatches use distinct keys, e.g. `delivery:<runId>`; do not overwrite an active candidate.

The helper trusts the agent's GitHub correlation: never supply stale runs, synthetic PR SHA as the app candidate without mapping, or manual dispatch-ref SHA in place of `candidate_sha`. Run IDs are opaque; run attempt numbers must reflect GitHub. Record known run metadata immediately after arming. For cancellation, first check that no other relevant work is still running; otherwise keep observing that work and finish cancelled only after all relevant runs end. Missing/cancelled/skipped is never success.

## Scheduler synchronization (required after each state change)

1. Read the existing automation using `automation_update` view and, if necessary for full fields, its TOML read-only at `$CODEX_HOME/automations/runningdiary-ci/automation.toml`. Never edit TOML manually. This is an update to `runningdiary-ci`, not a create. Keep the existing name, full prompt, hourly rrule, destination, kind, notification policy and target thread. Preserve other existing supported fields.
2. Re-read/reconcile shared state immediately before the scheduler call so a second live target is not accidentally paused. Only change status when it differs. Use `automation_update` with `mode: "update"`, `id: "runningdiary-ci"`, `kind: "heartbeat"`, `destination: "thread"`, the full preserved fields and the saved `targetThreadId`; set status to the helper's desired value. Do not substitute a subagent thread ID. Never add notification instructions to the prompt when the tool supports notificationPolicy.
3. Check the tool result, then re-read the ledger. If another agent changed live targets meanwhile, reconcile and correct the status once. If repeated contention occurs, ask the parent/coordinating agent to serialize scheduler updates. State-file locking alone cannot make an external tool call atomic.
4. On error, do not claim success or keep retrying unchanged permission errors. Preserve the ledger and report activation/pause failed once, including the required action. Keep pending targets visible for an authorized later resume.

A heartbeat may be ACTIVE while a target runs, but default/setup/empty state remains PAUSED. User-authorized monitoring consumes ordinary account usage; no new service or API credential is required. External GitHub events cannot wake this paused thread through this skill.

## Verify the scheduler, not only the ledger

An `arm` result never proves a scheduled task exists or is running. A view card without metadata is not existence evidence. Verify the saved configuration read-only and the actual tool result. The confirmed binding created on 2026-10-23 is `runningdiary-ci`, named `RunningDiary CI 실패 수정`.

For every status update provide `mode`, `id`, `kind`, `name`, full `prompt`, `rrule`, `status`, `destination`, and `targetThreadId`, preserving the current saved fields. Do not send status-only updates. After a successful update verify the saved status and record `scheduler.verifiedStatus` and `scheduler.verifiedAt` in the shared ledger under its lock. On a missing scheduler report a setup blocker; recreating it requires a user request to restore/setup automation. Do not render a view card for a known missing ID.

At the start of an actual scheduled execution record `scheduler.lastExecution` with the UTC time and observed run IDs/statuses. A manual check must instead be recorded as `scheduler.lastManualCheck`; it does not prove a timer fired. Distinguish configuration verified, manually exercised, and first scheduled execution verified in status reports.

For existing authorized app PR repairs, push to that PR's head branch and track the resulting synchronize run. Only create a separate repair PR for main failures or where an existing branch cannot be safely updated. Preserve the target key, deadline and budget. GitHub writes must use the verified personal account khyeji98; Hyeji Chrome is a fallback, never silently use the company gh account. A missing unattended write path is a blocker, not a successful repair.
