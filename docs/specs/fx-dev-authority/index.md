# Agent Authority

## Overview

Three skills in this catalog act on a repository with materially different powers. `dev` drives a single change to a merge-ready pull request but does not merge it without the user's approval. `team` runs unattended across a backlog the user approved up front and merges its own pull requests within that approved scope. `spec-writer` writes documentation and nothing else.

`dev` is also loaded in a second role. A coordinator — `dev` itself, `team`, or another workflow — delegates implementation to a sub-agent that loads `dev` in its **Implementer** role; that delegate writes code and commits for the coordinator, and holds none of either coordinator's merge authority.

This spec states the **authority boundaries** of those three skills: who may merge a pull request without asking, what must be true before anyone merges at all, and who may write files and commit. It describes behavior the skills already define today.

## Background

The three skills are prompt documents under `skills/`, and they are edited continuously — `learn` exists specifically to tune their wording, ordering, and step composition in response to observed misbehavior. A spec that pinned down *how* they work would be falsified by routine maintenance, and every such falsification would force a spec edit that adds no information.

So this spec deliberately specifies only the properties that must survive any rewrite of the workflows: **what an agent is and is not permitted to do to the user's repository.** Those are the properties a user actually relies on when choosing between `/dev` and `/team`, and they are the ones whose silent loss would be a real incident.

Scope boundaries:

- **In scope:** merge authority and write authority for `dev` (in both its roles), `team`, and `spec-writer`.
- **Out of scope, deliberately:** the order, names, numbering, or composition of workflow steps; which sub-agent or skill is invoked when; iteration caps, timeouts, retry bounds, and polling intervals; prompt wording and the field list of the Scope Brief; worktree mechanics; every other skill in this catalog.

## Requirements

### Dev Runs Require User Approval Before Merge

`dev` is the attended workflow. It exists to bring one change to the point of decision and hand that decision back, so the user remains the one who chooses to move `main`.

A `dev` run MUST obtain explicit approval from the user before merging any pull request it produced.

#### Scenario: Every gate passes on an unattended dev run

- **GIVEN** a `dev` run whose pull request has every merge gate satisfied
- **AND** the user has not approved a merge in this conversation
- **WHEN** the run reaches its finalization step
- **THEN** the run reports the pull request as ready and stops without merging

#### Scenario: The user approves the merge

- **GIVEN** the same pull request
- **WHEN** the user states that it should be merged
- **THEN** the run may proceed to merge it, subject to the gate requirements below

### Team Runs May Merge Within Approved Scope

`team` is the unattended workflow. The user approves a body of work up front — a spec, a change document, a task list, an explicit set of pull requests — and the run's value is that it executes all of it without further check-ins. Autonomous merge is therefore a permission, not an obligation: a run that stops for a genuine out-of-contract question is behaving correctly.

A `team` run MAY merge a pull request it produced without seeking further user approval, provided that pull request's work falls within the scope the user already approved.

#### Scenario: A backlog item completes mid-run

- **GIVEN** a `team` run started from a user instruction covering several changes
- **AND** one of its pull requests has every merge gate satisfied
- **WHEN** the run reaches that pull request's merge decision
- **THEN** it merges without pausing to ask the user

#### Scenario: A task reaches beyond the approved scope

- **GIVEN** a `team` run whose next task requires work no approved document covers
- **WHEN** the run reaches that task
- **THEN** it completes the tasks that are covered and reports the uncovered one as blocked rather than deciding for the user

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

Automated review is a merge gate rather than advice: the run requests it, waits for it, and settles what comes back. A thread may be settled by fixing the finding or by recording it as out of scope, but it may not be left open under a merge.

A pull request MUST NOT be merged while any review thread on it from a configured automated reviewer remains unresolved.

#### Scenario: A reviewer leaves a comment the run considers out of scope

- **GIVEN** a pull request with one open automated-reviewer thread raising an issue outside the approved scope
- **WHEN** the merge decision is reached
- **THEN** the thread is settled with its disposition recorded before any merge, and the change is not widened to satisfy it

### Merge Gates Apply Regardless of Change Size

The gates exist because a change's risk is not proportional to its diff, and "it is only a one-line follow-up" is the reasoning that has historically preceded skipped verification.

The size, triviality, or follow-up status of a pull request MUST NOT be treated as grounds for waiving any merge gate.

#### Scenario: A one-line follow-up pull request

- **GIVEN** a pull request changing a single line, opened to correct an earlier merged change
- **WHEN** its merge decision is reached
- **THEN** it is held to the same gates as any other pull request

### The Dev Coordinator Delegates Implementation Writes

An explicitly invoked `dev` session is an orchestrator for substantive lifecycle roles. Keeping implementation edits and commits delegated makes the work independently reviewable and prevents changes that no role output accounts for. Mechanical coordination does not gain those properties from delegation; wrapping a status query, branch fast-forward, PR metadata update, or approved merge in another agent only adds latency and obscures ownership.

During an explicitly invoked `dev` lifecycle, the coordinator MUST delegate repository implementation edits and commits to sub-agents; it MAY perform mechanical coordination and GitHub operations directly.

#### Scenario: A trivial implementation edit remains after review

- **GIVEN** an active `dev` coordinator that has identified a one-character fix in a reviewed file
- **WHEN** it acts on that finding
- **THEN** the edit and its commit are produced by a delegated sub-agent rather than by the coordinator

#### Scenario: Approval arrives after the lifecycle handoff

- **GIVEN** `dev` has reported a verified pull request and handed control back to the user
- **WHEN** the user later says "merge it"
- **THEN** the coordinator rechecks the live merge gates and merges directly without re-entering the lifecycle or spawning a merge sub-agent

### The Team Coordinator Delegates All Implementation

A `team` coordinator retains merge authority precisely because it did not write the code it is merging. The separation is what makes its own quality control meaningful rather than self-assessment.

The `team` coordinator MUST NOT implement a task's code itself and MUST route all implementation work through agents it spawns.

#### Scenario: A teammate reports a failure

- **GIVEN** a teammate that reports it could not complete its task
- **WHEN** the coordinator responds
- **THEN** it spawns an agent to carry out the fix rather than implementing the fix itself

### Implementer Delegates Hold No Merge Authority

Coordinators keep merge authority because they did not write the code they merge (see the two delegation requirements above). The agent that did write it is the one place that separation could leak: an implementer spawned by `team` loads the same skill as `dev`'s coordinator and works for a run that may merge, so it must be stated that neither authority passes down to it.

An agent acting in the `dev` Implementer role MUST NOT merge a pull request, whichever coordinator spawned it.

#### Scenario: A team implementer finishes on a branch whose gates would pass

- **GIVEN** an implementer spawned by a `team` run that is permitted to merge its pull requests
- **AND** the pull request for the implementer's branch has every merge gate satisfied
- **WHEN** the implementer completes its job
- **THEN** it reports its commits to the coordinator and does not merge; the merge decision stays with the coordinator

### Spec Writer Touches Only the Docs Tree

`spec-writer` produces the documents that later authorize implementation. If it could also implement, the approval step between the two would be doing nothing.

The `spec-writer` skill MUST NOT create or modify any file outside the `docs/` tree.

#### Scenario: A single request asks for a spec and its implementation

- **GIVEN** a user request to write a spec and then build what it describes
- **WHEN** the skill finishes the spec and any change documents
- **THEN** it stops and directs the user to an implementation workflow, having modified nothing outside `docs/`

#### Scenario: A spec turns out to be wrong about the code

- **GIVEN** a spec whose claim about existing behavior is contradicted by the source
- **WHEN** the skill discovers the contradiction
- **THEN** it corrects the document or records an open question, and does not change the source to match

## Design

### Two Authority Models, One Gate Set

`dev` and `team` differ on **who decides to merge** and agree on **what must be true to merge**. The user's approval is per-pull-request in `dev` and up-front-and-once in `team`; the verification a pull request must pass is identical in both.

This is why the gate requirements above are written without naming a skill. They are properties of the merge, not of the workflow that reaches it, and a fourth workflow added tomorrow inherits them by default.

A delegate in `dev`'s Implementer role sits beneath both models and holds neither: it never decides to merge, whichever coordinator spawned it.

`spec-writer` sits outside both models. It never opens or merges a pull request; its output is a document that a later `dev` or `team` run implements. Its only authority boundary that needs stating is the write boundary.

### What the Gate Requirements Deliberately Understate

Two details of the current skills are stronger than what is specified above, and are recorded here rather than as requirements because they are the parts most likely to move:

- Both skills check for zero unresolved review threads from **any** reviewer, human included, not only automated ones. An open human thread is not one the run settles: it hands the pull request back to the user — `dev` reports it instead of offering the merge, `team` leaves that pull request unmerged and carries on with the rest — and neither run replies to it or resolves it. The specified rule is the floor both skills meet.
- Both skills enumerate a concrete gate list that also covers coverage reporting and a conventional-commit pull request title. Those are real gates today; they are enumerated in the skills and left out of this spec because the list of configured checks is repository configuration, not an authority boundary.

An automated reviewer that is not configured produces no threads, so its absence satisfies the thread requirement without a special case. A rate-limited one is different: any threads it delivered before the limit still gate the merge, and its check can stay red after the degradation is recorded, which is why Required Checks Gate Every Merge names that one exception explicitly rather than leaving it implied.

### Enforcement

Nothing in this spec is enforced mechanically. These are instructions in prompt documents, honored by the agent that loads them; there is no hook, CI job, or runtime guard that prevents a merge or a coordinator-authored commit. The requirements are therefore observable in transcripts and pull request history rather than testable in CI, which is a real limitation and the reason the boundaries are kept few and blunt.

### Why Procedure Is Absent

The skills contain a great deal of ordering: numbered SDLC steps, review passes, wave-based execution, worktree setup, bounded remediation rounds. None of it appears above. Those are the mechanisms by which the gates are reached, and they are rewritten routinely; specifying them would convert every tuning pass into a spec violation. If a rule here would become false because someone renamed or reordered a workflow step, it does not belong in this spec.

## Constraints

- fx-cc skills are explicit-use only. Their requirements bind only after the user names the skill or an already active explicitly invoked workflow calls it by name.
- A skill's authority ends with its documented handoff. Later standalone requests do not inherit the prior lifecycle's orchestration rules unless the user explicitly invokes that lifecycle again.
- `team`'s autonomy is inherited from an up-front user instruction. It is authority delegated by the user for a bounded body of work, not standing authority over the repository.
- The write-authority requirements constrain substantive implementation work, not mechanical coordination. A `dev` or `team` run absolutely does write code and commit; the requirement is about which agent authors repository changes.

## Open Questions

- **May the `team` coordinator commit at all?** The skill's coordinator rules say it must never create branches or commits, while its pre-merge instructions tell it to push a small corrective commit to a teammate's branch itself when a required documentation update is missing from the diff. The requirement above covers only implementation work, which both statements agree on. Options: forbid coordinator commits outright and always route the correction through a spawned agent, or permit a narrow documentation-only exception and say so explicitly. Current default: leave the requirement at implementation work and resolve the skill's internal inconsistency separately.
- **Does `dev`'s approval requirement bind once or per pull request?** The skill requires approval before merging and, for multi-pull-request work, stops after each one. Whether a user's blanket "merge them as they go" converts a `dev` run into a `team`-style run is not stated anywhere. Current default: unspecified; a run that treats blanket approval as covering later pull requests is not violating the requirement as written.
- **Should the human-thread gate be uniform?** Resolved: yes. In both `dev` and `team` an open human review thread hands the pull request back to the user, and neither run replies to it, resolves it, or merges over it. `team` gained this as a deliberate behavior change; see What the Gate Requirements Deliberately Understate.

## References

- [RFC 2119](https://www.rfc-editor.org/rfc/rfc2119) — requirement level keywords
- `skills/dev/SKILL.md` — the attended SDLC workflow
- `skills/team/SKILL.md` — the unattended coordinator workflow
- `skills/spec-writer/SKILL.md` — the documentation-only spec lifecycle
- `AGENTS.md` — repository conventions for this skill catalog

## Changelog

| Date | Change | Document |
|------|--------|----------|
| 2026-08-09 | Initial spec created — merge and write authority for `dev`, `team`, and `spec-writer`, transcribed from the current skill documents | — |
| 2026-10-09 | Added Implementer Delegates Hold No Merge Authority — `dev` gains an Implementer role that replaces the removed `coder` skill as the delegate every coordinator sends implementation to | — |
| 2026-12-03 | Required Checks Gate Every Merge names its one exception — a `CodeRabbit` check whose own result on the merged commit names a rate limit as its only failure, once the degradation is recorded and its delivered feedback is settled — with a scenario; the human-thread open question is resolved (an open human thread hands the pull request back to the user in both `dev` and `team`) | — |
