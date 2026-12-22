# Merge Gates

## Overview

The skills hold an agent's merge to these gates on two paths: a merge the agent carries out on the user's explicit approval after a `dev` handoff — a request of its own rather than a stage of the lifecycle, which rechecks `dev`'s gates live (see [Agent Authority](../fx-dev-authority/index.md), REQ-001) — or a `team` merge, within the scope the user approved up front. `dev` itself never merges. A merge carried out through the `github` skill alone, with no `dev` run before it, applies `github`'s own, narrower merge table instead; whether that table should carry the full gate set is an open question below. The two paths differ on who decides to merge and agree on what must be true first. This spec states that shared part — the conditions a pull request, and the evidence about it, have to meet before an agent merges it on either path.

Who may decide to merge, and who may write, is owned by [Agent Authority](../fx-dev-authority/index.md). This spec says nothing about who; it says only when.

## Background

The gates were first specified inside the authority spec. They moved here once the skills grew enough gate rules — human threads, evidence freshness, fail-closed reads, test plans, degraded reviewers, exhausted review loops — that the authority spec had become mostly about gates rather than authority.

The filter is the authority spec's, unchanged: specify only properties a user relies on that must survive any rewrite of the workflows. A gate belongs here when its silent loss would let an unverified change reach `main`. How a workflow reaches the gate — which reviewer runs at which step, how long a wait lasts, how many passes a loop may take, which script reads a result — does not.

Scope boundaries:

- **In scope:** the conditions on a pull request before an agent merges it after a `dev` handoff, or in a `team` merge — required checks, review threads, human review, the commit the evidence covers, how an unknown result is read, test integrity, the test plan, degraded reviewers, and review loops that reach their bound.
- **Out of scope, deliberately:** who decides to merge ([Agent Authority](../fx-dev-authority/index.md)); how reviews are requested, triaged, classified, and settled; the concrete list of checks a repository configures; pull request title and body conventions; step order, timeouts, iteration counts, and script names; a merge through the `github` skill alone, which follows that skill's own merge table (see Open Questions).

## Requirements

### Required Checks Gate Every Merge

Autonomy is bounded by verification, not replaced by it. A run that may merge without asking is precisely the run that must not merge on an unverified branch.

A pull request MUST NOT be merged while any required check on it is failing or has not completed, except a `CodeRabbit` check whose own result on the commit being merged names a rate limit as its only failure, once that degradation is recorded and everything CodeRabbit already delivered is settled.

The exception is named because CodeRabbit is the one reviewer whose throttling the workflows treat as a degradation rather than a failure: a quota or cooldown says nothing about the branch, and waiting it out would stall every merge in a run on a third party's billing. It waives only the review that never ran. The rate limit must be the check's own stated reason, read for that commit: a recorded degradation does not by itself explain a red check, which can fail for some other reason on a later head. A `CodeRabbit` check failing for any other reason, one whose reason cannot be read, one that is merely slow with no rate-limit signal, and every finding or thread CodeRabbit delivered before the limit all still gate the merge, and no other check is excepted.

#### Scenario: A check is still running

- **GIVEN** a pull request whose required checks include one still in progress
- **WHEN** the merge decision is reached
- **THEN** the merge does not happen at that point

#### Scenario: CodeRabbit is rate-limited

- **GIVEN** a pull request whose only failing check is `CodeRabbit`, whose own result on the commit being merged names a rate limit and nothing else, with that degradation recorded and every finding and thread it already delivered settled
- **WHEN** the merge decision is reached
- **THEN** that check does not block the merge

#### Scenario: CodeRabbit is rate-limited but its check fails for another reason

- **GIVEN** a pull request where CodeRabbit's rate limit is recorded, but the `CodeRabbit` check's own result on the commit being merged names some other failure, or cannot be read
- **WHEN** the merge decision is reached
- **THEN** the merge does not happen at that point

### Unresolved Reviewer Threads Gate Every Merge

Automated review is a merge gate rather than advice: the run requests it, waits for it, and settles what comes back. A thread is settled one of two ways, decided by whether its finding blocks, not by whether it falls outside the planned work: a blocking finding is fixed in the pull request and its thread resolved citing the fix, and a finding that does not block is replied to with its disposition — deferred, citing the scope exclusion that covers it, or immaterial, with the materiality reasoning — and resolved without changing the pull request. Either way, it may not be left open under a merge.

A pull request MUST NOT be merged while any review thread on it from a configured automated reviewer remains unresolved.

#### Scenario: A reviewer raises a non-blocking finding outside the approved scope

- **GIVEN** a pull request with one open automated-reviewer thread whose finding the approved scope excludes, and which does not block the merge
- **WHEN** the merge decision is reached
- **THEN** the thread is replied to as deferred, citing the exclusion that covers it, and resolved before any merge, and the change is not widened to satisfy it

#### Scenario: A reviewer finding recorded as a follow-up still blocks

- **GIVEN** a pull request with one open automated-reviewer thread whose finding is recorded as a follow-up but blocks the merge by its materiality
- **WHEN** the run acts on it
- **THEN** the finding is fixed in this pull request, and the thread is resolved citing the commit that fixed it before any merge

### Merge Gates Apply Regardless of Change Size

The gates exist because a change's risk is not proportional to its diff, and "it is only a one-line follow-up" is the reasoning that has historically preceded skipped verification.

The size, triviality, or follow-up status of a pull request MUST NOT be treated as grounds for waiving any merge gate.

#### Scenario: A one-line follow-up pull request

- **GIVEN** a pull request changing a single line, opened to correct an earlier merged change
- **WHEN** its merge decision is reached
- **THEN** it is held to the same gates as any other pull request

### REQ-008: A Person's Review Thread Gates the Merge

A thread a person opened is a conversation between the user and their reviewer. An agent that answers it speaks for the user to someone the user chose, so on its own `dev` leaves it untouched and hands the pull request back. A `team` run is unattended and its user has delegated that answer: it judges the thread like any finding, fixes it or replies with the reason, and resolves it. Neither may merge over the objection, and a formal request for changes or a required approval stays the person's alone to give or withdraw.

A pull request MUST NOT be merged over an unresolved review thread opened by a person.

An agent MUST NOT reply to or resolve a review thread opened by a person, and instead hands a pull request with an unresolved one back to the user, except a `team` run settling a thread on a pull request it opened.

A `team` run MUST NOT dismiss a person's request for changes, or merge a pull request while one stands or a required approval is missing.

#### Scenario: A person's thread is the only unmet gate

- **GIVEN** a pull request outside a `team` run whose every other gate is satisfied
- **AND** one unresolved review thread opened by a person
- **WHEN** the merge decision is reached
- **THEN** the pull request is not merged, the thread has no new reply and is still unresolved, and the user is told the pull request is blocked on human review

#### Scenario: A team run meets a person's thread

- **GIVEN** a `team` run with an unresolved thread opened by a person on a pull request it opened
- **WHEN** the run reads the thread
- **THEN** it fixes a blocking finding and replies citing the commit, or replies with its reason, resolves the thread, and merges only once every other gate passes too

#### Scenario: The person keeps objecting

- **GIVEN** a thread a `team` run has judged, and judged once more after the person's answer
- **WHEN** the person objects again
- **THEN** the run stops replying, leaves the pull request unmerged and reported, and carries on with the rest of the approved work

#### Scenario: A person has requested changes

- **GIVEN** a `team` run's pull request on which a person's request for changes still stands, with every thread settled
- **WHEN** the merge decision is reached
- **THEN** the request is not dismissed, the pull request stays unmerged and is reported, the tasks that depend on it are held back, and the run carries on with the rest

#### Scenario: A thread's author cannot be read

- **GIVEN** an unresolved thread whose opening comment has no readable author
- **WHEN** the merge decision is reached
- **THEN** the thread is treated as a person's, because it cannot be shown to be automated

### REQ-009: Gate Evidence Covers the Commit Being Merged

Every push moves the head under the evidence collected before it. A check that passed on an earlier commit says nothing about the commit that replaced it, and a review that never saw the last fix did not review it.

A pull request MUST be merged only on evidence about the exact commit being merged: its check results taken on that commit, and review that covers every change that commit contains.

#### Scenario: A fix is pushed after the checks passed

- **GIVEN** a pull request whose checks and reviews passed on one commit
- **AND** a later commit pushed to the same branch
- **WHEN** the merge decision is reached for the later commit
- **THEN** the earlier results do not satisfy its gates, and it is not merged until checks have run on it and review has covered the change it added

#### Scenario: The head moves while the gates are being read

- **GIVEN** a pull request whose gates were read against one commit
- **WHEN** the head moves before the merge happens
- **THEN** the merge does not go ahead on the evidence read for the earlier commit

#### Scenario: A result cannot be tied to a commit

- **GIVEN** a check verdict that does not say which commit it was taken on
- **WHEN** the merge decision is reached
- **THEN** that verdict counts as no evidence at all

### REQ-010: Gates Fail Closed

Every way of not knowing looks, from a distance, like a clean result: a wait that ran out sees no failure, a read that errored returns no threads, a repository with no CI reports no red checks. Reading any of them as a pass turns an unverified pull request into a verified one by accident.

A timeout, a pending result, a failed or partial read, or the absence of CI MUST NOT be treated as a passing merge gate.

#### Scenario: The checks are still running when the wait ends

- **GIVEN** a pull request whose checks have not finished when the wait for them ends
- **WHEN** the result is read
- **THEN** it is recorded as unfinished, not as passed, and if a further wait does not settle it the pull request goes back to the user

#### Scenario: The repository has no CI

- **GIVEN** a pull request on which no check ever appears
- **WHEN** the merge decision is reached
- **THEN** the gate requiring green checks is unmet, and the absence is reported rather than merged over

#### Scenario: The review threads cannot be read in full

- **GIVEN** a pull request whose review threads cannot all be read, because the read errored or returned fewer threads than the pull request holds
- **WHEN** the thread gate is evaluated
- **THEN** the gate is unmet and reported as a failed read, never as zero open threads

#### Scenario: A required review never arrives

- **GIVEN** a required automated reviewer that has not reviewed the pull request when the wait for it ends, and still has not after a further wait
- **WHEN** the merge decision is reached
- **THEN** the pull request is handed back to the user unmerged

### REQ-011: Tests Are Never Skipped

A skipped test is a passing suite that verified nothing about the behavior it covered. The gates read a green suite as evidence, so the only way to keep them honest is never to buy green by switching a test off.

A failing test MUST NOT be skipped to let a change through; it is fixed, replaced, restructured, or removed when the behavior it tests no longer exists.

#### Scenario: A test fails after a change

- **GIVEN** a change that makes an existing test fail
- **WHEN** the test is dealt with
- **THEN** its assertion is corrected, it is replaced or restructured, or it is deleted because what it tests is gone — and it is never left in place marked as skipped

#### Scenario: A test needs infrastructure the run lacks

- **GIVEN** a test that cannot run without a database or external service the environment does not yet provide
- **WHEN** the test is dealt with
- **THEN** that infrastructure is set up, and the test is not skipped because setting it up is hard

### REQ-012: The Test Plan Gates the Merge

A pull request's test plan lists what has to be verified about it, including what only the user can verify. An item nobody verified is a check that was planned and never run; merging on it ships the change with that verification undone.

A pull request MUST NOT be merged while any item of its test plan is unsettled — neither verified, confirmed by the user, nor explicitly accepted by the user as failed or unverified.

#### Scenario: A manual item has no answer yet

- **GIVEN** a pull request whose test plan includes an item only the user can verify
- **AND** the user has not yet answered for it
- **WHEN** the merge decision is reached
- **THEN** the pull request is not merged until the user confirms the item or explicitly accepts it unverified

#### Scenario: A verification item keeps failing

- **GIVEN** a test plan item that still fails after the fixes attempted for it
- **WHEN** the run stops trying to fix it
- **THEN** the failure is reported to the user, and it stops gating the merge only if the user explicitly accepts it as a known failure

### REQ-013: A Degraded Reviewer's Delivered Feedback Still Gates

A reviewer can stop reviewing partway through a pull request's life — rate-limited, or no longer reported as configured — after it has already posted findings. The degradation explains why later reviews never ran; it says nothing about the findings that were delivered, which are as real as any other reviewer's.

Feedback an automated reviewer already delivered MUST be settled before merge even when that reviewer is later rate-limited or reported as not configured.

#### Scenario: A reviewer is rate-limited after posting findings

- **GIVEN** an automated reviewer that posted threads, one of them a blocking finding, and then reported a rate limit
- **WHEN** its rate limit is recorded as a degradation
- **THEN** the blocking finding is fixed and every thread it posted is settled before the pull request is merged

#### Scenario: A reviewer reported as not configured has threads on the pull request

- **GIVEN** an automated reviewer reported as not configured for the repository
- **AND** a thread from that reviewer already open on the pull request
- **WHEN** the merge decision is reached
- **THEN** that thread is settled like any other before the pull request is merged

### REQ-014: A Review Loop That Reaches Its Bound Is Escalated, Not Merged

A review loop has a bound so that a loop which is not converging stops instead of running forever. A healthy loop converges long before it, so reaching the bound is itself the failure, whatever is left open: blocking findings are exactly the ones nobody resolved, and even a loop with only non-blocking findings left has used up the passes meant to settle it. Either way the loop stops there and someone decides what replaces it — the user, or in a `team` run its coordinator, who may divide or redo the change but not carry on with it — and the bound is never an exit.

A review loop that reaches its bound MUST be escalated to the user, or in a `team` run to its coordinator, who replaces the change or leaves it blocked, and MUST NOT be treated as grounds to carry the pull request on toward merge.

#### Scenario: Blocking findings remain at the bound

- **GIVEN** a review channel outside a `team` run that reaches its bound with a blocking finding still open
- **WHEN** the run decides what to do next
- **THEN** it stops, reports the trend across passes and everything still open, and leaves the decision to the user

#### Scenario: Only follow-up findings remain at the bound

- **GIVEN** a review channel outside a `team` run that reaches its bound with only non-blocking out-of-scope follow-up findings open
- **WHEN** the run decides what to do next
- **THEN** it still escalates to the user rather than advancing the pull request on the strength of having hit the bound

#### Scenario: A team run reaches the bound

- **GIVEN** a `team` run whose review loop on a change reaches its bound
- **WHEN** the coordinator decides what to do next
- **THEN** it replaces the change with smaller pieces or one simpler redo, each reviewed from the start and held to every gate, or records it as blocked, and never resumes or merges the stopped one

## Design

### Gates Belong to the Merge, Not to a Workflow

None of the requirements above names a skill or a merge path. They are properties of the merge, so an agent merge on the user's explicit approval after a `dev` handoff, or a `team` merge, meets them identically, and a merge path added later inherits them without restating them. A merge through the `github` skill alone is not yet one of those paths; see Open Questions. The difference between the paths — whether the user decides per pull request or once up front — lives in [Agent Authority](../fx-dev-authority/index.md).

### Degraded and Absent Reviewers

A reviewer reported as not configured runs no further reviews, but the report never clears the thread gate by itself: any thread that reviewer delivered earlier is still settled before merge (REQ-013). Only a reviewer that has posted nothing on the pull request leaves the thread gate with nothing of its own to settle, and that needs no special case. A rate-limited reviewer is the same for threads — any it delivered before the limit still gate the merge (REQ-013) — and different for checks: its check can stay red after the degradation is recorded, which is why Required Checks Gate Every Merge names that one exception explicitly rather than leaving it implied.

The exception is the only one. A required automated reviewer that simply never reviews is not degraded; it is a missing result, and REQ-010 hands the pull request back.

### Human and Automated Threads

Unresolved Reviewer Threads Gate Every Merge covers threads a run is expected to settle — the automated ones. REQ-008 covers the rest. Both skills check for zero unresolved threads from any reviewer, and the split is who settles each kind: an automated thread is replied to and resolved with its disposition recorded, while a person's is left exactly as it is and reported by `dev`, and settled by a `team` run only on a pull request it opened.

### What the Gate Requirements Deliberately Understate

The skills enumerate a concrete gate list that also covers coverage reporting and a conventional-commit pull request title. Those are real gates today; they are left out of this spec because the list of configured checks is repository configuration, and title format is a convention rather than a verification.

Review-loop bounds exist for verification fixes and CI fixes too, and they escalate in the same way. REQ-014 names only the review loop because the other two are already caught by REQ-012 and Required Checks Gate Every Merge: an unaccepted failure in either still blocks the merge whatever its loop did.

### Enforcement and Procedure

Like the authority boundaries, these gates are instructions in prompt documents and are not enforced mechanically; see [Agent Authority § Enforcement](../fx-dev-authority/index.md#enforcement). The reasoning in [Agent Authority § Why Procedure Is Absent](../fx-dev-authority/index.md#why-procedure-is-absent) applies here unchanged: no requirement above names a step, a waiter, a timeout, or an iteration count.

## Constraints

- A user's waiver of a procedural pass does not waive a merge gate. A user may narrow or stop a workflow's own procedure; correctness, security, privacy, test, and merge-gate requirements stay in force.
- A contract amendment may change what a run is building, but it cannot waive a merge gate.
- The gates bind an agent's merge after a `dev` handoff, or a `team` merge. The first rechecks them live rather than relying on what the lifecycle saw (see [Agent Authority](../fx-dev-authority/index.md), REQ-001). A merge carried out through the `github` skill alone applies only that skill's own merge table, which is narrower (see Open Questions). The gates do not describe what a user may do by hand.

## Open Questions

- **Should `github`'s merge requirements adopt the full gate set?** A merge the user asks for through the `github` skill alone, with no `dev` run before it, follows `github`'s own merge table. That table checks CI with the named `CodeRabbit` exception, Copilot's review of the merged commit and its threads, CodeRabbit's delivered threads, and Codecov. Three gates in this spec are missing from it: the gate on a person's review thread (REQ-008) — `github` forbids replying to or resolving a person's thread outside a `team` run, but not merging over one; threads from configured automated reviewers other than Copilot and CodeRabbit (Unresolved Reviewer Threads Gate Every Merge); and the test plan (REQ-012). Options: extend `github`'s table to the full gate set, or have a standalone merge run `dev`'s finalization gates. Current default: a `github`-only merge is outside this spec's coverage.
- **Should suppressing a check be specified alongside skipping a test?** The skills forbid skipping tests and treat a missing or unfinished check as unmet, but none states a rule against disabling or weakening a configured check to turn it green. Current default: unspecified; this spec does not cover it.

## References

- [Agent Authority](../fx-dev-authority/index.md) — who decides to merge, and who may write
- [RFC 2119](https://www.rfc-editor.org/rfc/rfc2119) — requirement level keywords
- `skills/dev/SKILL.md` — the gate checklist and the lifecycle that reaches it
- `skills/team/SKILL.md` — the merge gate checklist `team` runs before each merge
- `skills/team/references/review-decisions.md` — how a `team` run settles a person's thread and a loop at its bound
- `skills/github/SKILL.md` — pull request merge requirements and the human-thread prohibition
- `AGENTS.md` — repository conventions for this skill catalog

## Changelog

| Date | Change | Document |
|------|--------|----------|
| 2026-12-04 | Spec created. Required Checks Gate Every Merge, Unresolved Reviewer Threads Gate Every Merge, and Merge Gates Apply Regardless of Change Size moved here from [Agent Authority](../fx-dev-authority/index.md) with their scenarios, headings unchanged; a not-configured reviewer is stated never to clear its earlier threads; the out-of-scope thread scenario is split by whether the finding blocks, since a blocking one is fixed whatever its class; scope is stated as the two merge paths the skills gate — an agent merge after a `dev` handoff, or a `team` merge — with a merge through the `github` skill alone recorded as an open question, naming the three gates its merge table lacks. Added REQ-008 through REQ-014 from the skills as they stand: human threads, evidence on the merged commit, fail-closed reads, tests never skipped, the test plan, degraded reviewers' delivered feedback, and review loops that reach their bound | — |
| 2026-12-22 | REQ-008 renamed A Person's Review Thread Gates the Merge: a `team` run settles a person's thread on a pull request it opened, never dismisses a request for changes and never merges while one stands or a required approval is missing. REQ-014 lets a `team` run's coordinator replace a change that reaches the bound. Outside `team` both still go to the user | — |
