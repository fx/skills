# Change-doc Status flip: who flips it, and when

Part of `team`: the detail of § PRE-MERGE: Change-Doc Status Flip. Read it before spawning any implementer for a change in an fx-adopted repo (final or not), at PR inspection, and whenever the flip is missing or was made early at the gates.

## Whose job is it?

**The implementer is responsible for the flip** when they are shipping the final piece of a change: they MUST include the Status flip in the same commit series as the code. The PR body — which you write — notes "this completes 0094".

**Verify the flip is in the PR's diff as early as you can** — at PR inspection, not at the merge gate. A flip added after the gates have run is a new head, and it invalidates the CI and review evidence those gates just collected (`[SKILLS_DIR]/dev/references/head-discipline.md` § The candidate head). Fold it into the same batch as the reviewer findings if any are still open.

If the flip is missing when you reach the gates anyway:

1. **Do NOT merge.**
2. **Put the PR back to draft** (`[SKILLS_DIR]/dev/references/head-discipline.md` § Draft until Copilot converges), then **spawn a focused fix agent** to flip both files, its prompt carrying the `WRITE TARGETS` line verbatim. Never commit it yourself — SKILL.md § Coordinator Rules: the coordinator writes no code and creates no commits. Commit message: `docs(changes): mark <NNNN> complete`.
3. Record the resulting SHA as the new candidate head and **re-enter at step 7 of `[SKILLS_DIR]/dev/references/head-discipline.md` § The candidate head**, exactly as any other post-candidate push does: re-cover the delta with Copilot first — it does not re-review a push on its own — then mark the PR ready, then the CI wait and CodeRabbit, then the gates. Going straight to CI merges a commit no required reviewer has read. While a no-change escalation is in force for the PR (`[SKILLS_DIR]/dev/references/scope-contract.md` § Convergence), do neither step 2 nor this one: the change is being replaced or is blocked, and a replacement carries the flip.
   <!--
   duvet= docs/specs/merge-gates/index.md#req-009-gate-evidence-covers-the-commit-being-merged
   duvet= type=implication
   duvet# A pull request MUST be merged only on evidence about the exact commit being merged: its check results taken on that commit, and review that covers every change that commit contains.
   -->
4. Then merge.

This MUST NOT become a follow-up PR. Doing it post-merge means main spent some window in a wrong state, and the user sees a stale `draft` for every change you ship.

## Multi-PR changes

When a change decomposes into multiple PRs (e.g., 0090 split into 0090A and 0090B): only the LAST implementing PR flips Status. Earlier sub-PRs MUST leave Status as `draft`. The coordinator decides which PR is "last" — typically the final task in the change doc's task list. Tell THAT implementer explicitly in their spawn prompt to include the Status flip; tell every other implementer to leave Status alone (multi-PR rebases against a flipped Status field create spurious conflicts).

If you mis-identified which PR was last and you've already merged a sub-PR with `Status: complete` flipped early, the doc is wrong on main until the remaining PRs land — open a tiny corrective PR flipping it back to `draft` until the real final PR lands.

## Partial implementations

If a single PR is only a partial implementation of its change doc (more PRs to come), the PR MUST leave Status as `draft`. The Status flip rides only with the final piece.
