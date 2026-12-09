# Contributing

## Branches and integration
- `main` is the only permanent integration branch and stays buildable.
- Start a small `feature/`, `fix/`, `refactor/`, `docs/` or `chore/` branch from current main. Aim to merge within one or two development sessions; split long work into independently safe changes.
- Use a concise PR, inspect the diff, run relevant checks, then squash merge and delete the merged branch. A solo maintainer does not need another reviewer. Agent permission to develop does not itself authorize merging.
- No standing develop/release branches. Record released versions with immutable tags; create a temporary maintenance branch from a released tag only when needed, then bring the fix back to main.
- Existing long-lived branches must first be reviewed and integrated deliberately. Never reset main to a feature branch or bulk-delete unmerged work.

## Issues, commits and PRs
- Use English types and Korean descriptions: `feat: 기록 동기화 추가`.
- Append `(#number)` / `Closes #number` when an issue exists; do not create an issue solely to satisfy formatting.
- Keep commits atomic, no emojis or generated-agent attribution / Co-Authored-By trailers.
- Prefer PRs under 500 changed lines; explain behavior, reason and verification using the repository template where applicable.

## Delivery
Merging integrates code; production delivery is explicitly initiated. Follow `docs/engineering/delivery.md` and the `runningdiary-deploy` skill. Main runs relevant CI automatically. TestFlight upload, App Store submission, public release and GitHub release publication are explicit separate milestones. Server policy belongs to its own repository and maintainer.


## PR visual evidence

For each changed scenario, put Red (base SHA) and Green (head SHA) side by side in the PR body.

- For static UI changes such as spacing, color or alignment, attach a full-screen image for each version. For UX or flow changes, attach a video on each side showing the interaction through its outcome, including when static UI also changed.
- Use the same ticket simulator sequentially, device/OS, initial state and data. Label each scenario and its real or fixture data/server. Keep secrets and personal records out of captures.
- For a new path, show its former entry point and available action on Red. If no counterpart exists, explain that in the Red cell and show the actual new result on Green.
- Upload using the PR editor. Embed images in the cells. For video use a playable attachment link per cell (optionally with a poster frame). Verify display or playback from the PR. Keep the PR Draft if required evidence is blocked and state the remaining action.
- For nonvisual changes replace the table with one sentence explaining applicability. These rules apply to manual and agent-created PRs.

## Review handling and transition
- Review comments require a proposed solution and user approval before edits/push; existing approval covers the agreed solution.
- During the one-time transition, keep #32 and #33 stacked until the existing release history has entered main. Follow the adoption sequence in `docs/engineering/delivery.md`; do not retarget a PR if doing so folds unrelated historical changes into its diff.
- A PR merge does not authorize delivery. Do not start paid trials or additional paid AI features.
