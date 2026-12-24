# Non-Convergence

Part of `team` STEP 3. `[SKILLS_DIR]` is the placeholder `team` SKILL.md defines under its H1.

`[SKILLS_DIR]/dev/references/scope-contract.md` § Convergence defines the non-convergence signal and stops the change it fires on. On their own, `dev` and `fx-review` then ask the user. **Under `team` you decide: divide the change, carry every piece through to merge, and go on with the run, without asking.** The same approved work lands through the same gates, so this is not scope growth.

## When it is not yours

Record the change as blocked instead, with or without a PR, keep its branch and worktree, and carry on with the rest (`team` § The sprawl STOP rule for autonomous runs), where:

- the PR is one this run did not open, or the user explicitly asked for a single PR; or
- a person blocks it: their request for changes stands, or `references/review-decisions.md` § A person's review thread recorded it blocked on human review, even on a resolved thread. A new PR would bypass them. A missing required approval does not count here: each new PR needs its own.

## Divide the change

1. **Choose the pieces.** Measure the change and write the proposal `[SKILLS_DIR]/dev/references/pr-size.md` § The split proposal describes, then act on it. Split along the independent concerns. Where there is only one, make the smallest useful part the first piece and the rest later pieces. Record each piece's planned size: its changed lines, tests included. Every piece is planned smaller than the change it came from.
2. **Lose nothing.** Every part of the stopped change, and of the approved scope behind it, belongs to a named piece, recorded as a task with its dependencies. "Deferred" here means a later piece of this run, never dropped work.
3. **Carry the findings.** Every open blocking finding, and every held review-rule entry, goes to the piece that holds its code — to every one of them where it spans several, so no piece merges with the defect live — and into the implementer's prompt with its thread link. Only a fix discharges a blocker. Give the piece's reviewers the findings already settled on its code too, with their dispositions.

## Carry each piece to merge

- Each piece is a change of its own: a new branch and worktree off the base, an implementer spawned with the template that takes the piece's code from the stopped branch, its own review counts, the full `dev` lifecycle, and the MERGE GATE CHECKLIST. Order the pieces per `pr-size.md` § How to split. A task that depended on the stopped change waits for the pieces it needs.
- Of all the PRs the original change needs, these pieces included, only the last one, merged after every other, flips its Status (`status-flip.md`) or closes its issue.
- **The stopped PR is never pushed to, force-pushed or merged, no reviewer is relaunched and no resolver called on it, and its automated threads stay exactly as they are.** Settle a person's thread on it per `references/review-decisions.md`; a blocking one travels with its code, and is resolved, with a reply naming the piece's PR, once the fix is on that piece's pushed branch. Once the first piece's PR is open, edit the stopped PR's description to link it and name the pieces still to come, and add each later PR's link as it opens. Never mark it ready. Close it, with no comment, once every person's thread on it is resolved.
- **Read the stopped PR's threads and reviews again before closing it and before merging any piece, whether it is open or closed** — and those of every stopped PR that one came from — as `references/review-decisions.md` reads them. While a person blocks it (§ When it is not yours), no piece merges: leave it as it is and record it and its unmerged pieces as blocked on human review. A thread only waiting for the piece that carries its fix holds back no other piece. Where a piece holding a person's finding ends blocked, the report names that finding.
- Keep the stopped branch, local and remote. Where the signal fired before any PR existed, there is nothing else to close.
- Local review notes, counts and the comment across the stopped change and its pieces: `[SKILLS_DIR]/dev/references/local-review-comment.md` § When a change replaces another.

## When a piece stops converging

Divide it again the same way, each new piece planned smaller than the one that fired was planned, whatever it has grown to since. Where no such division leaves pieces that can ship on their own (`pr-size.md` § How to split) — the first time or any later one — a change another signal sent here goes back to `references/review-decisions.md` (§ The iteration bound's redo, else § When nothing here is left). Otherwise record that change alone as `blocked on review non-convergence — reported, not merged`, with or without a PR: keep its branch and worktree, leave its blocking findings open, block only the tasks that depend on it, and carry on with the rest.

## Report it

Say what you divided and why in your progress updates and again in the final summary: the stopped PR and its findings per pass, each piece with its PR and outcome, and the branch you kept. That is information, never a question.
