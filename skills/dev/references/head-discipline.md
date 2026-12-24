# Head Discipline

Canonical rules for **when to push**, **what a review or CI result is evidence of**, and **what order to wait in**.

**These rules are defined here and referenced elsewhere, never restated** (`AGENTS.md` § Writing style; `scope-contract.md` § Blocking states the same principle for its own rules — a copied rule drifts, and the stale copy is reliably the narrower one). A skill applying one of them at its point of use writes the imperative it needs and names the section: *"launch the CI waiter last (§ Waiter scheduling order)"*, not a paraphrase of why. If a skill needs different behaviour, change it here, for everyone.

One failure motivates all of it: **every push invalidates the head-scoped evidence gathered before it.** A workflow that pushes between collecting evidence and using it pays for the same wait twice. Observed on a 19-hour `team` run: roughly 70% of wall clock spent waiting on CI, most of it on runs a later push had already superseded.

## The candidate head

The **candidate head** is the commit you intend to merge. Everything that can still change the tree happens *before* it exists; everything expensive and head-scoped happens *after*.

Per PR, in this order:

1. Implement.
2. Run every **local** check and reviewer available — tests and `fx-review with local`, the only local reviewer.
3. Batch every local finding, classify, and fix in **one** pass (§ Batch findings — one fix pass per push).
4. Run the verification that does not need a PR to exist — browser and programmatic test-plan items.
5. Confirm everything else that would otherwise force a later commit **is already committed** — task-tracking docs, change-doc and index status flips, generated files, recorded test-plan results. These ride with the implementation in step 1, not in a finalizing commit of their own; this step is the check that none is outstanding, and finding one here means step 1 missed it.
6. Push. **Record that SHA as the candidate head.**
7. Open the PR as a draft, or update it, set its metadata, then start Copilot (§ Draft until Copilot converges).
8. Batch every hosted blocking finding, and every review-rule entry (`fx-review` Step 6), into **one** fix push. That push creates a new candidate head — return to step 7 for the delta only, unless a no-change escalation is in force for the PR (`scope-contract.md` § Convergence): then only the firing round's rules push, with no blocking finding — nothing, where that round has none — and no later round pushes at all.
9. Once Copilot has converged, mark the PR ready, wait for CI on the current candidate head, then settle CodeRabbit where it is configured (§ Draft until Copilot converges, which also gives the order for a PR opened ready).
10. Verify the merge gates against that same SHA, then merge.

**Every push after step 6 re-enters at step 7, whatever produced it.** A hosted-review fix, a CI-remediation fix, a late verification fix, a missing tracking commit — each creates a new candidate head, and the steps after 7 are the ones whose evidence it just invalidated. Re-entering means re-covering the delta with the reviewers that do not re-review a push on their own, then reaching CI and the gates on the new SHA. Skipping back in — jumping from a CI fix straight to another CI wait, say — ships a commit no reviewer has read, and finalization then discovers a reviewed SHA that is not the head.

**A no-change escalation overrides all of this** (`scope-contract.md` § Convergence): while one is in force for a PR, nothing further pushes to it and nothing re-enters at step 7 until the user decides, and a push made anyway resumes nothing. The push that lands the firing round's rules, where it has any, batches no blocking finding: a blocker stays unfixed, its thread open, until the user decides.

**Nothing between step 9 and the merge may push.** A gate that needs a commit is a defect in an earlier step — fix it there. If one slips through anyway, it is a push like any other: re-enter at step 7 rather than merging on evidence collected for its parent — never while a no-change escalation is in force for the PR (`scope-contract.md` § Convergence).

CI that ignores draft state starts by itself the moment you push, and that is fine — it may well be green by the time you reach step 9. CI that skips drafts starts when the PR becomes ready. The rule is not "stop CI from running", it is **do not spend a coordinator turn, or a concurrency slot, watching a run you are about to invalidate**.

## Draft until Copilot converges

**Open every PR as a draft (`gh pr create --draft`), converge Copilot on the draft, and only then mark it ready.** A repository whose CI skips drafts then runs its full CI on settled code, not once per review fix.

**The exception is a PR opened ready**: because the request explicitly asks for that, or because the repository refuses drafts (some plans do not offer them on private repositories) — then say so. Nothing below applies to it, and its order is this: launch the Copilot and CodeRabbit waiters together; start the CI wait once both have converged — CodeRabbit by any outcome its merge gate accepts, its threads resolved — or earlier, when there is genuinely nothing else to advance: no other PR, no other work in flight. A fix push repeats that order on the new head.

- **A draft is a stage, never an end state or a reason to skip a step.** Every reviewer wait, feedback resolution, CI wait and merge gate still runs; drafts have been used as an excuse to skip them. A draft cannot be merged, and one whose checks are absent or skipped has not passed CI.
- **Mark it ready** — `gh pr ready <N>` — once Copilot has converged on the current head (`fx-review` → `references/copilot.md` Step 4, all three conditions) and no blocking finding is open, not before. Confirm that `gh pr view <N> --json isDraft` says `false`. Where the command fails twice, hand back; never merge around it.
- **Then wait for CI, then for CodeRabbit.** Becoming ready is what starts CI that skips drafts, and CodeRabbit, which skips them by default and may post a passing check on one. Take the CI verdict and CodeRabbit's findings as one batch. Some repositories also start another Copilot review at this point: one that is not clean is a late finding like any other.
- **A fix needed on a ready PR puts it back to draft first**, whatever found it — CI, CodeRabbit, a late review, a person, a base conflict, a missing tracking update. Run `gh pr ready <N> --undo` *before* spawning the fix agent, because its push is what would start CI. After the push, converge Copilot on the new head, mark the PR ready and wait for CI again. If nothing needed changing because the finding did not hold, mark it ready again at once; a finding still open is still to be fixed. The coordinator runs both commands, never the implementer.
- **Without convergence, a PR leaves the draft state in one case:** the Copilot loop ended and the change still goes on — its review never arrived (the `PENDING` hand-back), or whoever decides an escalation let the change proceed without another round. Mark it ready then, and leave the review gate exactly as unmet or decided as that procedure says.
- **A PR stays a draft only while an open escalation or a recorded block holds the change before Copilot has converged**, and the report then says that it is a draft and why. A replaced change's PR is closed as its own procedure says.
- **Convert only a PR this run opened, or one the user asked it to carry on.** The state of anyone else's PR is theirs. `resolve-pr-feedback` invoked standalone converts none: it runs one round and never waits, so it could not mark the PR ready again.

## Evidence is SHA-scoped

**Every review result and every CI result is evidence about exactly one commit.** Record the SHA next to every result in the ledger; a result with no SHA is not evidence.

When the head changes:

- Outstanding CI waits for the previous SHA are **superseded**. Do not keep waiting on them, do not read their eventual verdict as merge evidence, and do not treat their failure as this head's failure. Where the waiter is a child process or teammate, stop it and reclaim the slot.
- Review results for the previous SHA remain valid **for the code that did not change**; re-review the delta only. That is the existing bounded-delta rule, unchanged.
- Re-launch the waiters whose evidence the delta invalidated, and only those. A head change is never by itself a reason to restart every reviewer — but it is always a reason to re-cover the code that changed, so a reviewer that does not re-review a push on its own (Copilot) must be relaunched explicitly or the new commits ship unreviewed by it. While a no-change escalation is in force for the PR (`scope-contract.md` § Convergence), relaunch none of them.

**A verdict whose SHA you cannot confirm is not a pass.** The CI waiter prints `PR_HEAD_SHA=` beside its verdict for exactly this comparison, and `PR_HEAD_SHA=unknown` when it could not read it; the Copilot waiter prints `REVIEWED_COMMIT_ID=` and `PR_HEAD_SHA=`, which must be equal.

## Batch findings — one fix pass per push

**Collect → classify → deduplicate → fix once → push once.**

Never run `finding → fix → push`, then `next finding → fix → push`. Each push restarts CI and every push-triggered reviewer, so serializing N findings buys N convergence cycles for work that fits in one.

Before spawning a fix agent, drain everything already on the table: local reviewer output, every hosted reviewer that has reported, browser and test-plan verification results, and CI failures already known for this head. Classify all of it in the ledger, deduplicate by fingerprint, sweep each finding's class (`scope-contract.md` § Fix the class, not the instance), then hand the whole blocking set to **one** fix agent.

**Review-rule entries join the batch** (`fx-review` Step 6), and a batch holding nothing but review-rule entries is still fixed and pushed once — a rule stops the next false positive only once it is on the head branch. That push moves the head like any other and re-enters at step 7 of § The candidate head: Copilot is relaunched on the new head, and CI and CodeRabbit follow per § Draft until Copilot converges — except the push that lands an escalated round's rules, which relaunches nothing (`scope-contract.md` § Convergence). After that push, a later round's entries are held for the report: no fix agent, no push.

**Do not hold the batch open for a channel that has not reported.** Batching means "take everything currently available", not "wait for everyone". A reviewer that reports after the fix push is simply the next batch, against the new head.

## Waiter scheduling order

Where a wait costs a concurrency slot (waiter children on Codex) or a coordinator wake, order the launches by what actually unblocks work:

0. **Never start a hosted reviewer on a head you already know must change.** A blocking finding you are holding — from a local pass, an integration check, a failed verification — is a diff that will not survive, and every reviewer launched against it spends a full cycle reviewing it anyway. Fix and push first; that costs only the push it already needed. This orders *against* the rest of the list rather than within it: waiting is cheap to start and expensive to waste.
1. **Copilot's waiter first**, on the draft. Its findings change the tree, so its result decides whether the current head survives at all.
2. **Keep at least one slot for coding or fix work** while they run. A coordinator whose every slot holds a waiter cannot advance anything.
3. **Launch the CI waiter once the PR is ready** (§ Draft until Copilot converges); it refuses a draft. Watching CI on a head a pending review is about to invalidate is a wait you pay for twice.
4. **CodeRabbit's waiter after the CI verdict**, so both results make one batch.

Items 1, 3 and 4 order the waiters of a PR that was a draft. For a PR opened ready: § Draft until Copilot converges.

Order them even where waits are free background jobs: an early waiter then costs a wasted wake rather than a lost slot, and the wake is not free either.

## Reviewer availability is cached for the run

A reviewer's configuration is a property of the **repository**, not of the PR. The first `STATUS=NOT_CONFIGURED` for a reviewer settles it for every remaining PR in the run: record it in the ledger and skip that reviewer's waiter from then on, without launching the script again.

Re-establishing the same absence once per PR costs a process launch, the discovery grace period, and a coordinator wake, every time, for a fact that cannot have changed in between. Re-check only if the configuration visibly changes — the App is installed mid-run, or the reviewer posts on a PR regardless.

This caching applies to `NOT_CONFIGURED` only. `PENDING`, `TERMINAL_PASS`, `TERMINAL_FAIL`, and `ERROR` are per-PR, per-SHA facts and are never carried across PRs.
