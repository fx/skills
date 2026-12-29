# Review Loop

Part of `dev` Step 6. Step numbers, and § sections this file does not hold, are `dev` SKILL.md's; `references/<x>.md` paths are relative to the `dev` skill directory. `[SKILLS_DIR]` and `[AGENT_DIR]` are the placeholders `dev` SKILL.md defines under its H1; substitute them the same way.

## The Step 6 loop

**The sub-step numbers are stable identifiers other skills reference, not a running order.** This step runs as a loop, and 6.2 is entered from a wake, never from the clock:

**The non-convergence stop reads as a no-change escalation in force from its own firing round** (`references/scope-contract.md` § Convergence): wherever this step or Step 8 names the no-change escalation, it covers that stop too, always as `(in force)` — never `(fired)`, so its firing round pushes nothing, re-requests nothing and fixes nothing. Check its triggers on every pass right after classifying it — at each reviewer wake, before item 4 enters 6.2, and before Step 4.5's or 6.1's fix pass — and where they fire, enter no fix pass and hand the resolver `escalation: no-change (in force)`. Under `team` the coordinator settles every such stop before any fix pass or resolver call (that section, **Who decides**), so neither `escalation:` value is ever passed there.

1. **6.1** — the head, metadata and integration check costs no push and needs nobody, so it runs first. Record its findings in the ledger.
2. **If 6.1 produced a blocking finding, fix it now** — one **6.2** pass, one push, and that SHA becomes the candidate head. Do this **before** launching anything in 6.3: a hosted review started on a head you already know must change is a full reviewer cycle spent on a diff that will not survive. Nothing is waiting yet, so this fix costs nothing but the push it was always going to need.
3. **6.3's waiter launch**, on a head with no known blocking finding — and where 2 pushed, **6.1's material-change test** applies to that push first, because the launch is a hosted waiter starting on a moved head like any other. On a draft that is Copilot's waiter alone (6.3). The hosted reviewers are the long pole, so from here on nothing waits on them that could have gone first.
4. **On each reviewer wake** — read that log and classify its threads (6.3, per-reviewer steps 1–2). **If the table now holds any blocking entry or review-rule entry**, re-enter **6.2 once** for everything currently on it across every channel, and push once. If it holds neither, there is nothing to fix and nothing to push — go straight to 5. While a no-change escalation is in force for this PR, the push that landed the firing round's rules — none, where that round had no rule entry, or under the non-convergence signal — is the last until the user decides: no blocking entry is fixed, and a later round's rules are held for the report (`references/scope-contract.md` § Convergence).
5. **Settle threads on every wake, push or no push** — invoke `resolve-pr-feedback` scoped to the woken reviewer's source (`sources: copilot` or `sources: coderabbit`), never by hand (6.3, per-reviewer step 3). A wake that produced only `immaterial` and `deferred` findings still has threads to settle, and leaving them for a later push that may never come is what stalls the 6.3 convergence gate. The only ordering constraint is that a `blocking` entry is fixed in 4 before its thread is dispatched, so it arrives annotated `already fixed in <sha>` (`references/scope-contract.md` § Resolver dispositions) rather than coming back to you unfixed — and a review-rule entry, likewise, lands in 4 before its thread is dispatched, annotated `review rule in <sha>`. Under a no-change escalation a blocking entry is never fixed in 4: it is dispatched un-annotated and its thread stays open; under `(in force)` a review-rule entry is held, not landed, so its thread goes without `review rule in <sha>` (6.3, per-reviewer step 3).
6. **If 4 pushed, that created a new head, so re-cover it** — apply **6.1's material-change test** to that push, then 6.3, per-reviewer step 4, applying `references/head-discipline.md` § Evidence is SHA-scoped — before repeating from 4 on the next wake. A wake that pushed nothing invalidates no evidence and needs no relaunch — except Copilot: a wake whose newest head review was not clean (opened threads, was Changes recommended, or had an unrecognised headline not judged clean per its Step 2b) re-requests it (`fx-review` → `references/copilot.md` Step 5). Once `references/scope-contract.md` § Convergence's no-change signal fires, its escalation governs instead: nothing is relaunched or re-requested on this PR until the user decides.

If a wake arrives while nothing else is outstanding and its channel is the only one with findings, 6.2 still runs once for that channel — a batch of one is not a violation — except on a round past a no-change escalation's firing round — `(in force)` — when it does not run (6.3, per-reviewer step 3). What is forbidden is fixing channel A, pushing, and then fixing channel B (`references/head-discipline.md` § Batch findings).

> **The 6.1/6.2/6.3 numbering here deliberately diverges from the upstream `fx-cc` catalog this one derives from**, which renumbered its automated-reviewer wait to 6.1 after deleting its own 6.1 and 6.2. These numbers are the stable identifiers the paragraph above describes, and other skills in this catalog reference them by number. A later upstream sync must not "correct" them.

## 6.1 Head, metadata, and integration check

**The branch was already reviewed at Step 4.5. Do not restart a generic code-quality review here.** The local reviewer read this same code with the same Scope Brief at Step 4.5; a second broad pass rediscovers the same ground, costs a full cycle, and its findings are indistinguishable from new ones.

**This is a coordinator-run check with no delegate.** It verifies only the three things that Step 4.5 could not:

1. **The pushed diff matches the reviewed SHA** — the candidate head from Step 4.7 is what the PR actually contains:
   ```bash
   git rev-parse HEAD
   gh pr view [NUMBER] --json headRefOid --jq '.headRefOid'   # must equal the candidate head
   ```
2. **PR metadata is accurate** — title, body, linked spec/change docs, and the test plan describe what the diff does. After a rebase or force-push, file links in the body and in the run's local review comment that name a replaced commit point at the new head (`github` § PR conventions block, FILE LINKS).
3. **No integration-only issue appeared** — conflicts with `main` merged since the branch started, cross-PR interactions in a multi-PR change, or anything only visible with the change in its target context.

Where the diff changed **materially** since Step 4.5 converged — a fix push that touched new files or new behaviour, not a one-line correction — re-enter **Step 4.5's local review pass on the delta** before any hosted waiter starts, and count that invocation against `references/scope-contract.md` § The iteration bound. The trigger is a material change to the diff, **not** a head move: a head that moved without changing what the reviewed code does needs no re-run, and there is no other local reviewer to reach for. A delta that only appends review-rules entries (`fx-review` Step 6) changes no reviewed behaviour, so it is never material.

**"On the delta" is carried by the prompt, never by a flag.** `codex review` rejects a scope flag passed together with a prompt, and the Scope Brief prompt is mandatory, so the prompt-only form is the only correct invocation — which reviews the whole branch against its base every time (`fx-review` → `references/codex.md` § Scope flags and a custom prompt are mutually exclusive). The Claude script likewise always names the whole `<base>...HEAD` range (`fx-review` → `references/claude.md`). There is no flag that narrows either, and the reviewer re-reading the whole branch is expected rather than a defect. Scope the re-run in the prompt, with two things:

1. **The boundary** — the revision Step 4.5 recorded when it ran ("record the revision it reviewed"), named in the prompt as the last reviewed SHA, so the reviewer can tell which commits are new. Where an earlier re-run already fired, the boundary is the revision *it* recorded, not the original Step 4.5 one.
2. **The convergence prefix** — `fx-review` § The external-reviewer block, **Part 1**, which lists every prior finding with its disposition and the classes swept closed since the last pass. That is the mechanism that keeps the pass delta-scoped: it is what stops the re-run re-reporting ground the previous pass already settled. A re-run sent without it is a second broad pass wearing a delta's name, whatever the boundary says.

Record the revision each re-run reviewed, the same way Step 4.5 does, so the next one has a boundary.

**Write each re-run's round notes before 6.2, also where the pass fires an escalation, then update the local review comment when and as `references/local-review-comment.md` says.**

**This is the material-change test, and it is universal: any push that moves the candidate head applies it before any hosted waiter is launched or relaunched** — 6.3's first launch included, not only the re-covers. **Never restate it as a list of push sites.** An enumeration goes stale the moment a site is added, and the omission is silent: the missed path hands the hosted reviewers a materially changed head with no local pass behind it. Stated universally, a push site added later inherits the rule for free. It is stated here and only here; those sites reference it. Applying it costs nothing at the common case, because the wording above already lets a push that did not change what the reviewed code does fall straight through.

**Where the delta-scoped pass this test triggers reports a blocking finding, that finding goes through one 6.2 pass and its push before any hosted waiter is launched or relaunched, and the resulting push re-applies this test to its own delta.** A blocking finding in hand is a head you already know must change, and `references/head-discipline.md` § Waiter scheduling order **rule 0** forbids starting a hosted reviewer on one — the reviewer would spend a full cycle on a diff that will not survive. This consequence travels with the test: it holds at every site that applies it, it is stated here with the test and nowhere else, and a site added later inherits it for the same reason the test itself is stated universally.

The coordinator MUST classify and deduplicate these findings — the integration findings above, and anything a delta-scoped local re-run reported — in the Step 2.5 ledger before invoking an implementer. Pass every **blocking** entry to implementation and nothing else (`references/scope-contract.md` § Blocking) — which includes a `follow-up/out-of-scope` entry blocking by tier, and excludes an entry that is not blocking. Select on blocking, never on the tier: `n/a` marks a contract blocker (filter 2 stopped before the bar) just as it marks a filter-1 exclusion, so dropping every `n/a` entry drops every mandatory rule violation.

## 6.2 Batched Fix Pass

**Run this once per head, after draining every channel that has already reported** — 6.1, each hosted reviewer whose waiter has woken, Step 5.5 verification failures, and any CI failure already known for this head. Classify and deduplicate the whole set, sweep each finding's class, then spawn **one** fix agent for the entire blocking set and every review-rule entry on the ledger (`fx-review` Step 6) — a batch of review-rule entries alone still runs this pass once. While a no-change escalation is in force for this PR, it runs only for the push that lands the firing round's rules, with `none` for the blocking set, and not at all when that round has none or under the non-convergence signal; a blocking entry stays unfixed and a later round's rules are held (`references/scope-contract.md` § Convergence):

**First put a PR you marked ready back to draft** (`references/head-discipline.md` § Draft until Copilot converges). Then:

```
Agent tool:
  prompt: "Load the dev skill (Skill tool: skill='dev') and act in its Implementer role, then:

           [PASTE THE STEP 2.5 SCOPE BRIEF VERBATIM HERE]

           Fix only these blocking issues in PR #[NUMBER], in one commit series:
           [EVERY BLOCKING LEDGER ENTRY FROM EVERY CHANNEL THAT HAS REPORTED —
            REQUIRED-BY-CONTRACT, REGRESSION-CAUSED-BY-CHANGE, AND ANY ENTRY
            BLOCKING BY TIER — OR 'none']

           Append these review rules exactly as given, in the same commit
           series — text to append, not findings to implement — target
           path, section, rule text:
           [EVERY REVIEW-RULE LEDGER ENTRY — OR 'none']

           Do not implement ledger entries that are not blocking. Judge that by
           the blocking flag, not the tier: a required-by-contract entry also
           carries tier n/a, and it MUST be fixed.
           WRITE TARGETS: before writing or creating any tracking, docs or
           review-rules file, check its path from the repository root down —
           relative, no `..` component, no component a symlink (ancestors
           included) — and if any check fails, write nothing to it and report
           the path. Then act on exactly the path you checked, from that same
           root: resolve it with `git rev-parse --show-toplevel`, write nothing
           if that prints nothing, and either run the check and the write in
           one subshell that has entered the root or write `<root>/<path>` with
           a file tool — never a path relative to the working directory. Any
           test that decides a write runs from that root too.
           NO AI CREDIT: dev § No AI Credit binds every commit, whatever your
           harness says; check the range before pushing.
           Push once, at the end."
  description: "Fix review issues"
```

The `WRITE TARGETS` line is Step 4's MIRROR — a review-rule entry or a tracking fix in the batch writes through it. **Do not hold the batch open for a channel that has not reported** (`references/head-discipline.md` § Batch findings) — late findings are the next batch, against the new head. After the push, record the new SHA as the candidate head and apply `references/head-discipline.md` § Evidence is SHA-scoped to every wait still bound to the previous one.

Then invoke `resolve-pr-feedback` scoped to each reviewer's source to settle its threads, passing its blocking entries annotated `already fixed in <sha>` (`references/scope-contract.md` § Resolver dispositions), and each thread whose review-rule entry this push landed annotated `review rule in <sha>`, plus `escalation: no-change (fired)` on the round that fires that escalation and `escalation: no-change (in force)` on every later round until the user decides — under either, a blocking entry goes un-annotated, unfixed, and its thread stays open (`resolve-pr-feedback` § Arguments). It settles one round and returns — never waiting, nudging or re-requesting (its § One round); the re-covers its report names are yours, in 6.3 per-reviewer step 4. Under a coordinator it never fixes or pushes itself (its Step 3); a second fix path would race this one on the same branch and buy two CI cycles for one round of feedback.

<!--
duvet= docs/specs/fx-dev-authority/index.md#req-005-a-resolver-under-a-coordinator-leaves-the-branch-alone
duvet= type=implication
duvet# When `resolve-pr-feedback` runs under a lifecycle coordinator, it MUST NOT edit files, commit, or push.
-->

## 6.3 Automated Reviewer Wait (Copilot + CodeRabbit)

**MANDATORY: Wait for and resolve EVERY automated reviewer configured on the repo.** **Copilot and CodeRabbit are the only two this step *requests*** — that roster is closed (`references/scope-contract.md` § Injecting the brief into reviews), so do not add a pass for another reviewer — in particular no in-session pass (`/code-review`, `/simplify`, a reviewing sub-agent), and no second run of the local CLI reviewer, which belongs to Step 4.5 and 6.1's delta re-entry only. But *requesting* and *settling* are different obligations: if the repo has some other automated reviewer configured and it posts threads anyway, those threads are triaged and settled like any others, because no thread from a configured automated reviewer may be left open under a merge (Step 8.1's checklist, and the spec behind it). **A reviewer outside `resolve-pr-feedback`'s § Supported Reviewers table has no waiter and no resolver, so settle it by hand** — triage against the brief, reply with the disposition, land any `fx-review` Step 6 entry through the 6.2 batch, resolve via `resolveReviewThread` (`github`), except a blocking thread whose fix is not on the branch, and under a no-change escalation a blocking thread at all, which gets no reply and stays open, reported with the escalation (`references/scope-contract.md` § Injecting the brief into reviews) — and do not read a clean `resolve-pr-feedback` report as covering it; that skill categorises by author login and covers only the three in its own § Supported Reviewers table — Copilot, CodeRabbit, Codecov (`references/scope-contract.md` § Injecting the brief into reviews). Reviewers are **independent feedback channels** with different latencies (Copilot 85 s to 12 m 42 s observed — do not budget for it being quick; CodeRabbit 2–10+ min and re-runs after every push).

> **CodeRabbit is PR-level only.** There is no local CodeRabbit pass — Step 4.5 runs the local reviewer alone. CodeRabbit applies here when the repo's GitHub App auto-reviews PRs, and its waiter reports `STATUS=NOT_CONFIGURED` when it does not, which is the common case and is terminal. Prefer a passing check and resolve received feedback; if CodeRabbit rate-limits, resolve what it already delivered — blocking findings fixed, every posted thread settled — then record `skipped (rate-limited)` and continue without blocking.

### Reviewer by reviewer

| Reviewer | Invocation | Notes |
|----------|-------|-------|
| GitHub Copilot | `fx-review with copilot` | Auto-reviews; we explicitly request via API as a defensive belt. Does NOT re-review on push by default. |
| CodeRabbit | `fx-review with coderabbit` | PR-level only — there is no local pass. Applies when the GitHub App auto-reviews PRs: re-reviews after pushes and exposes state via the `CodeRabbit` check. Classify new feedback in the shared ledger and settle its threads within the bounds below. `STATUS=NOT_CONFIGURED` means the App is absent — report once and skip. |

### Launch the waiters

**⛔ Launch the Copilot wait script on the draft, and the CodeRabbit one once the PR is marked ready; on a PR opened ready, both concurrently** (`references/head-discipline.md` § Draft until Copilot converges). They are the only two that exist. Redirect each to its own log file (`references/background-waits.md` holds the wait discipline in full, including why a hand-rolled poll is never the answer). Take the shape of the wait from `references/host-adapters.md` § Long waits. **Where the row makes each waiter a child, those children spend the host's concurrency slots** — Codex has three for teammates, so two reviewer waiters already take two of them. That is the other reason the CI wait is Step 7 rather than a third child launched here: it would leave no slot for the fix work its own result might require. Launch at most three waiters at a time and reconcile between batches; a spawn past the limit queues, and a queued waiter looks exactly like a hung one.

**Reviewer waiters go first; the CI waiter is Step 7 and waits its turn** (`references/head-discipline.md` § Waiter scheduling order).

**Skip a reviewer whose absence this run already established** (`references/head-discipline.md` § Reviewer availability is cached for the run). It matters most under `team`, which runs many PRs against one repository.

```bash
# Claude Code spelling: run_in_background: true (PR opened ready: both in ONE message).
# On another host, same two waiters, that host's shape (references/host-adapters.md § Long waits).
# Headless session: foreground, per host-adapters.md § Headless sessions.
mkdir -p [AGENT_DIR]/team/waits && \
bash [SKILLS_DIR]/fx-review/scripts/wait-for-copilot-review.sh [PR_NUMBER] \
     > [AGENT_DIR]/team/waits/copilot-[PR_NUMBER].log 2>&1

mkdir -p [AGENT_DIR]/team/waits && \
bash [SKILLS_DIR]/fx-review/scripts/wait-for-coderabbit-review.sh [PR_NUMBER] \
     > [AGENT_DIR]/team/waits/rabbit-[PR_NUMBER].log 2>&1
```

#### Then, per reviewer, on its wake

1. Read the log and branch on its `STATUS=` line (each tool's `fx-review` reference documents its own table; the five states are shared):
   - `TERMINAL_PASS` / `TERMINAL_FAIL` — settled. Do **not** re-run for a better answer.
   - `PENDING` — not a verdict and not a failure. Re-run once if you still need it — never while a no-change escalation is in force for this PR (`references/scope-contract.md` § Convergence); `PENDING` again is a hand-back to the user. **Never** record it as "no findings" or "CI passed".
     <!--
     duvet= docs/specs/merge-gates/index.md#req-010-gates-fail-closed
     duvet= type=implication
     duvet# A timeout, a pending result, a failed or partial read, or the absence of CI MUST NOT be treated as a passing merge gate.
     -->
   - `NOT_CONFIGURED` — that reviewer does not apply to this repo. Terminal: report once, proceed without it, never retry. A CodeRabbit thread already on the PR still goes through step 2 and `resolve-pr-feedback` (`fx-review` → `references/coderabbit.md`'s `NOT_CONFIGURED` row).
     <!--
     duvet= docs/specs/merge-gates/index.md#req-013-a-degraded-reviewer-s-delivered-feedback-still-gates
     duvet= type=implication
     duvet# Feedback an automated reviewer already delivered MUST be settled before merge even when that reviewer is later rate-limited or reported as not configured.
     -->
   - `ERROR` — the wait never started. Report it — a hand-back to the user, never step 2. Before a Copilot hand-back, this one or `PENDING`'s, mark a draft ready (`references/head-discipline.md` § Draft until Copilot converges).
2. Read its unresolved threads and classify them in the shared ledger **before** invoking `resolve-pr-feedback`. A CodeRabbit `TERMINAL_FAIL` with no unresolved CodeRabbit thread goes through `fx-review` → `references/coderabbit.md` Step 1c instead: its review-body findings enter the ledger like threads, and its hand-back is that reviewer's outcome for this head — reported, and an unmet 8.1 gate for the user, never a re-wait. Neither Copilot nor the CodeRabbit GitHub App accepts a scope prompt, so the brief cannot reach them — you apply it at triage. Record the SHA each result observed; a result with no SHA is not evidence (`references/head-discipline.md` § Evidence is SHA-scoped). **For each finding settled with no change — a false premise, `immaterial` or `deferred` — decide whether `fx-review` Step 6 applies**, and where it does, record a review-rule entry in the ledger: the target that step resolves, read from the docs-layout output Step 2.5 recorded, and the exact rule text. Where it resolves no target, record the `Proposed review rule` block for the Step 8.4 report instead.
3. **Fix before you dispatch.** Take every blocking entry and review-rule entry this wake produced, together with every other channel's outstanding ones, through **one** Step 6.2 pass, and push once. Under `references/scope-contract.md` § Convergence's no-change escalation the paths split: on the round that fires it — `(fired)` — the 6.2 pass carries only that round's review-rule entries, with `none` for the blocking set, and pushes once, or, where that round has none, does not run and nothing pushes (`references/scope-contract.md` § Convergence); on every later round — `(in force)` — skip 6.2, push nothing, and record that round's review-rule entries as held for the Step 8.4 report. Then invoke `resolve-pr-feedback` scoped to that reviewer's source (`sources: copilot` or `sources: coderabbit`), passing a disposition for every thread that carries a finding — `blocking` annotated `already fixed in <sha>`, `immaterial`, or `deferred` (`references/scope-contract.md` § Resolver dispositions) — and `review rule in <sha>` on every thread whose review-rule entry that push landed, plus `escalation: no-change (fired)` on the round where `references/scope-contract.md` § Convergence's no-change signal fires and `escalation: no-change (in force)` on every later round until the user decides (`resolve-pr-feedback` § Arguments). Under either, the Step 6.2 pass fixes no blocking entry: pass it as `blocking` without `already fixed in <sha>`, and its thread stays open, reported with the escalation in Step 8.4; under `(in force)` no thread carries `review rule in <sha>` for a rule that round held. A thread whose premise you verified and rejected is listed as undisposed with the reason, not forced into one of the three. An un-fixed `blocking` disposition only comes back to you unfixed: fixing is always Step 6.2's one batched pass. **Settle the threads of every reviewer in `resolve-pr-feedback`'s § Supported Reviewers through it, never with hand-run GraphQL:** its premise handling and the `fx-review` Step 6 entry live there, and a thread closed by hand skips both.
4. **After the Step 6.2 push** — that push — `resolve-pr-feedback` never pushes under a coordinator — is what moves the head under this ordering — record the new SHA as the candidate head and re-cover it:
   - **Apply 6.1's material-change test to the delta first — including its blocking-finding consequence, which fixes and pushes before any relaunch below.** Where it fires, its delta-scoped local-review re-entry runs *before* the relaunches, so a materially changed diff never reaches Copilot or CodeRabbit with no local pass behind it. Most pushes fall straight through.
   - **Relaunch the waiter of every reviewer whose evidence the delta invalidated**, and only those. Do not restart a reviewer the delta did not touch merely because `HEAD` changed. **Copilot does not re-review a push on its own** — its waiter must be relaunched, or the fix you just pushed ships unreviewed by it; CodeRabbit re-reviews by itself and its waiter is relaunched, once the PR is ready again, only to observe that. While a no-change escalation is in force for this PR, relaunch none of them (`references/scope-contract.md` § Convergence).
   - On the next wake, inspect only feedback added or changed since that reviewer's previously reviewed SHA, and classify and deduplicate it in the shared ledger.
   - **Any CI wait outstanding for the prior SHA is superseded** (`references/head-discipline.md` § Evidence is SHA-scoped) — stop it and reclaim its slot for the relaunches above (`references/head-discipline.md` § Waiter scheduling order).
5. Stop when the channel has **converged** per `references/scope-contract.md` § Convergence — no blocking finding left unresolved, ledger-wide — confirmed by one latest-delta pass, and every required reviewer thread is settled. When Copilot's channel converges on a draft, mark the PR ready and launch CodeRabbit's waiter, if it is configured (`references/head-discipline.md` § Draft until Copilot converges).

Never let a reviewer's findings reach an implementer before you have classified them.

### Bounded delta review

<!--
duvet= docs/specs/review-protocol/index.md#req-018-a-blocking-finding-is-discharged-only-by-changing-the-artifact
duvet= type=implication
duvet# A blocking review finding MUST be discharged by a change to the reviewed artifact; a reply explaining it, or resolving its thread, does not discharge it.
-->

Fix every **blocking** finding and only those (`references/scope-contract.md` § Blocking), whatever its ledger class — under a no-change escalation, none until the user decides (step 3 above). Record the non-blocking remainder without implementing it, and settle its thread with the disposition that actually fits (`references/scope-contract.md` § Resolver dispositions): `deferred` — citing the exclusion — for a finding excluded by scope, and `immaterial` — replying with the materiality reasoning — for an in-scope observation that fails the bar. Both are no-edit — the review-rule entry `fx-review` Step 6 requires is not an edit for the finding — and they are not interchangeable: citing a scope exclusion for an in-scope observation invents an exclusion that does not exist. Each reviewer channel caps at the canonical bound in `references/scope-contract.md` § The iteration bound, which counts the initial pass as iteration 1 and which no local instruction restates or overrides. Convergence, not the bound, is what should end it: the early signals (converged, the same disagreement in successive passes, non-convergence, and — for a reviewer whose gate needs a clean review — repeated no-change rounds, all per `references/scope-contract.md` § Convergence) fire in single digits, as does a rising blocking count of one class — which is a cause to fix and continue, not an exit, and an escalation only where that cause is a design choice — unless `references/scope-contract.md` § Convergence's non-convergence signal has fired, which is checked first and stops the loop.
<!--
duvet= docs/specs/merge-gates/index.md#req-014-a-review-loop-that-reaches-its-bound-is-escalated-not-merged
duvet= type=implication
duvet# A review loop that reaches its bound MUST be escalated to the user, or in a `team` run to its coordinator, who replaces the change or leaves it blocked, and MUST NOT be treated as grounds to carry the pull request on toward merge.
-->
Reaching the bound is a failure to converge, not an exit you may take: STOP, report the per-pass trend and what remains, and hand the decision to whoever decides (`references/scope-contract.md` § Convergence). Do not advance to the next workflow step on the strength of having hit it, even when only follow-up/out-of-scope entries remain. Do not seek zero suggestions or restart unrelated review channels.

### Skip rules

- If a reviewer is **not configured** for the repo (its waiter reports `STATUS=NOT_CONFIGURED` — e.g. no `CodeRabbit` check ever appears), report this once and proceed without that reviewer. That status is terminal: never retry or wait it out.
- If **CodeRabbit reports a rate/quota limit or cooldown**, report it once, mark CodeRabbit `skipped (rate-limited)`, and proceed immediately. Do not raise timeouts, sleep, poll, or retry for CodeRabbit throttling. **The degradation waives only the review passes that never ran** (`fx-review` → `references/coderabbit.md` § CodeRabbit is optional when rate-limited): anything CodeRabbit already delivered still counts — fix its blocking findings and settle every thread it already posted before recording the skip, or the PR carries an open thread past a gate that requires none.
  <!--
  duvet= docs/specs/merge-gates/index.md#req-013-a-degraded-reviewer-s-delivered-feedback-still-gates
  duvet= type=implication
  duvet# Feedback an automated reviewer already delivered MUST be settled before merge even when that reviewer is later rate-limited or reported as not configured.
  -->
- Do not apply this exception to Copilot or other reviewers. A merely slow CodeRabbit check with no rate-limit signal still follows the normal timeout behavior.
