# Agent Authority

## Overview

Three skills in this catalog act on a repository with materially different powers. `dev` drives a single change to a merge-ready pull request and hands it back to the user unmerged. `team` runs unattended across a backlog the user approved up front and merges its own pull requests within that approved scope. `spec-writer` writes documentation and nothing else.

`dev` is also loaded in a second role. A coordinator — `dev` itself, `team`, or another workflow — delegates implementation to a sub-agent that loads `dev` in its **Implementer** role; that delegate writes code and commits for the coordinator, and holds none of either coordinator's merge authority or pull request ownership. `resolve-pr-feedback` likewise runs under a coordinator and leaves every change to the branch to it.

This spec states the **authority boundaries** of those skills: who decides to merge a pull request, which pull requests no agent merges, and who may write files and commit — including the approved contract that bounds what gets written at all. What must be true before anyone merges is a separate question, owned by [Merge Gates](../merge-gates/index.md).

## Background

The skills are prompt documents under `skills/`, and they are edited continuously — `learn` exists specifically to tune their wording, ordering, and step composition in response to observed misbehavior. A spec that pinned down *how* they work would be falsified by routine maintenance, and every such falsification would force a spec edit that adds no information.

So this spec deliberately specifies only the properties that must survive any rewrite of the workflows: **what an agent is and is not permitted to do to the user's repository.** Those are the properties a user actually relies on when choosing between `/dev` and `/team`, and they are the ones whose silent loss would be a real incident.

The merge gates were specified here until 2026-12-04, when they moved to [Merge Gates](../merge-gates/index.md) with their headings unchanged.

Scope boundaries:

- **In scope:** merge authority and write authority for `dev` (in both its roles), `team`, `spec-writer`, and `resolve-pr-feedback` under a coordinator; release pull requests; the approved contract that bounds implementation.
- **Out of scope, deliberately:** the conditions a pull request must meet before merge ([Merge Gates](../merge-gates/index.md)); the order, names, numbering, or composition of workflow steps; which sub-agent or skill is invoked when; iteration caps, timeouts, retry bounds, and polling intervals; prompt wording and the field list of the Scope Brief; worktree mechanics; every other skill in this catalog.

## Requirements

### Dev Runs Require User Approval Before Merge

`dev` is the attended workflow. It exists to bring one change to the point of decision and hand that decision back, so the user remains the one who chooses to move `main`.

A `dev` run MUST obtain explicit approval from the user before merging any pull request it produced.

#### Scenario: Every gate passes on an unattended dev run

- **GIVEN** a `dev` run whose pull request has every merge gate satisfied
- **AND** the user has not approved a merge in this conversation
- **WHEN** the run reaches its finalization step
- **THEN** the run reports the pull request as ready and stops without merging

### REQ-001: Dev Hands Off at an Unmerged Pull Request

The approval above is not given inside the lifecycle. `dev` goes no further than its handoff, and the user's later "merge it" is a request of its own: the lifecycle's orchestration does not resume, and the merge rests on the gates as they stand when the user asks, not on what the lifecycle saw when it handed off. A lifecycle can stop earlier than the handoff — at an escalation, or an unanswered question — and when `team` runs the lifecycle, `team`'s own merge replaces the handoff.

A `dev` lifecycle that `team` is not running MUST go no further than handing an unmerged pull request back to the user, and a later request to merge it MUST be handled as a standalone request that rechecks the live merge gates before merging.

#### Scenario: The user approves after the handoff

- **GIVEN** `dev` has reported a verified pull request and handed it back to the user
- **WHEN** the user later says "merge it"
- **THEN** the merge gates are read again on the pull request's current head, and it is merged only if they still pass

#### Scenario: Something changed after the handoff

- **GIVEN** a pull request `dev` handed back with every gate passing
- **AND** a new unresolved review thread or a new commit arrived on it since
- **WHEN** the user says "merge it"
- **THEN** the merge goes ahead only if the gates pass on the pull request as it now stands, never on the evidence read at the handoff

### Team Runs May Merge Within Approved Scope

`team` is the unattended workflow. The user approves a body of work up front — a spec, a change document, a task list, an explicit set of pull requests — and the run's value is that it executes all of it without further check-ins. Autonomous merge is therefore a permission, not an obligation: a run that stops for a genuine out-of-contract question is behaving correctly.

A `team` run MAY merge a pull request it produced without seeking further user approval, provided that pull request's work falls within the scope the user already approved.

#### Scenario: A backlog item completes mid-run

- **GIVEN** a `team` run started from a user instruction covering several changes
- **AND** one of its pull requests has every merge gate satisfied
- **WHEN** the run reaches that pull request's merge decision
- **THEN** it merges without pausing to ask the user

### REQ-002: Release Pull Requests Are the User's to Merge

A release pull request controls versioning: merging it can publish a new version, which cannot be taken back. That decision belongs to the user or the maintainer, whatever write access the agent happens to hold and whatever merge authority its workflow otherwise has.

An agent MUST NOT merge a release pull request, whatever merge authority its workflow otherwise holds.

#### Scenario: A release pull request is open during a team run

- **GIVEN** a `team` run whose approved scope is an explicit list of pull requests to merge
- **AND** one of them was created by a release bot
- **WHEN** the run reaches it
- **THEN** it does not merge it, and tells the user it is theirs to merge

#### Scenario: Work waits on an upstream release

- **GIVEN** a workflow that needs a dependency's new version, which only a pending release pull request would publish
- **WHEN** it finds that release pull request
- **THEN** it stops and reports that a person — the user or that repository's maintainer — has to merge it, and does not merge it even with write access to that repository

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

### REQ-003: The Team Coordinator Never Commits

The separation above would leak if the coordinator could still commit "just a small correction" to a branch it is about to merge. A documentation-only commit is the case that most invites the exception, and it is the case the skills close: even a missing status flip goes to a spawned agent.

The `team` coordinator MUST NOT create a commit itself, including a documentation-only correction.

#### Scenario: A required tracking update is missing at the gates

- **GIVEN** a `team` pull request that reaches its merge gates without the documentation update it was required to carry
- **WHEN** the coordinator acts on it
- **THEN** it does not merge, spawns an agent to make the commit, and treats the resulting commit as a new head to verify

### Implementer Delegates Hold No Merge Authority

Coordinators keep merge authority because they did not write the code they merge (see the two delegation requirements above). The agent that did write it is the one place that separation could leak: an implementer spawned by `team` loads the same skill as `dev`'s coordinator and works for a run that may merge, so it must be stated that neither authority passes down to it.

An agent acting in the `dev` Implementer role MUST NOT merge a pull request, whichever coordinator spawned it.

#### Scenario: A team implementer finishes on a branch whose gates would pass

- **GIVEN** an implementer spawned by a `team` run that is permitted to merge its pull requests
- **AND** the pull request for the implementer's branch has every merge gate satisfied
- **WHEN** the implementer completes its job
- **THEN** it reports its commits to the coordinator and does not merge; the merge decision stays with the coordinator

### REQ-004: Implementer Delegates Do Not Drive the Pull Request

The coordinator that spawned an implementer owns everything outward-facing about its pull request: what the pull request says, which reviewers read it, and how its CI result is read. An implementer that opened its own pull request or waited on its own reviewers would run a second lifecycle under the coordinator's, with conventions the coordinator loaded and the delegate did not.

An agent acting in the `dev` Implementer role MUST NOT create or edit a pull request, or launch or wait on reviewers or CI.

#### Scenario: An implementer finishes its fix list

- **GIVEN** an implementer handed a list of blocking findings to fix
- **WHEN** it has committed the fixes
- **THEN** it reports its commits to its coordinator, and the coordinator — not the implementer — updates the pull request and launches the reviewers and the CI wait

### REQ-005: A Resolver Under a Coordinator Leaves the Branch Alone

A coordinator batches every channel's blocking findings into one fix and one push. A resolver that fixed its own source's findings on the same branch would be a second fix path racing that one, and each of its pushes would spend a review and CI cycle the coordinator did not plan. The resolver still replies to and resolves the automated threads it settles; what it leaves to the coordinator is every change to the branch.

When `resolve-pr-feedback` runs under a lifecycle coordinator, it MUST NOT edit files, commit, or push.

#### Scenario: A coordinator hands the resolver failing checks

- **GIVEN** a `dev` coordinator that invokes `resolve-pr-feedback` for a pull request's failing checks
- **WHEN** the resolver has diagnosed them
- **THEN** it returns the diagnosed set to the coordinator and has changed nothing on the branch

#### Scenario: A blocking thread arrives unfixed

- **GIVEN** a coordinator that passes the resolver a blocking thread that has not yet been fixed
- **WHEN** the resolver settles that source's threads
- **THEN** it hands the thread back to the coordinator unfixed rather than fixing it itself

### REQ-006: Implementation Requires an Approved Contract

A change document is what the user approves before implementation starts; implementing one they have not approved skips the approval step entirely. When the request names no document, the user's request itself, captured as the Scope Brief, is the contract.

Implementation MUST NOT begin against a contract document whose approval for implementation cannot be confirmed.

#### Scenario: A change document with no recorded approval

- **GIVEN** a request that names a change document
- **AND** neither the conversation nor the document's recorded state shows it approved for implementation
- **WHEN** the run reaches implementation
- **THEN** it stops and asks the user before implementing anything

#### Scenario: No document is named

- **GIVEN** a request that names no change document or design document
- **WHEN** the run freezes its contract
- **THEN** the user's request, as captured in the Scope Brief, is the contract it implements against

### REQ-007: Scope Growth Needs the User's Approval

An approved contract is only a bound if the run keeps to it. Work that needs materially more than the request or contract implies is work the user never approved, however reasonable it looks from inside the run, so the run delivers what is in scope, stops, and reports the rest. Where the contract is a change document, the approval it needs takes the form of an amendment to that document.

Growth is measured against what the request's own framing implies, so the threshold moves with it: a request framed as narrow stops at any overrun, and one framed as open-ended has already authorized depth and stops only at an architectural fork or an irreversible action. For `team`, the only trigger is work outside the approved spec, change document, or task list — never duration, task count, or effort. Nor is it growth for `team` to divide approved work among more pull requests than the request implied, unless the user explicitly asked for a single one: the same work lands, through the same gates.

Work inside the request's natural boundary is not growth and needs no approval: tests for the code the change writes, documentation the change invalidates, fixing a build or test the change broke, following an approved document to completion, and fixing every blocking review finding — including one in the out-of-scope class that blocks by its materiality, which is fixed without an amendment.

Work that needs materially more than the request or approved contract implies — such as a subsystem the user never named, a migration, dependency, or breaking change, several pull requests where one was implied (except where a `team` run divides work already approved), or an architectural decision the user has not made — MUST NOT be implemented without the user's approval.

#### Scenario: A task reaches beyond the approved scope

- **GIVEN** a `team` run whose next task requires work no approved document covers
- **WHEN** the run reaches that task
- **THEN** it completes the tasks that are covered and reports the uncovered one as blocked rather than deciding for the user

#### Scenario: A team run divides a change that review cannot settle

- **GIVEN** a `team` run whose pull request keeps drawing new blocking findings because it is too large
- **WHEN** the run divides that approved work into smaller pull requests
- **THEN** it does so without asking the user, and each one meets every merge gate before it merges

#### Scenario: A dev change turns out to need a migration

- **GIVEN** a `dev` run on a request of ordinary size whose approved contract does not mention a data migration
- **WHEN** implementation shows that one is needed
- **THEN** the run delivers what is in scope, stops, and reports the migration to the user instead of writing it

#### Scenario: A blocking review finding outside the planned work

- **GIVEN** a reviewer finding in the out-of-scope class that nonetheless blocks the merge by its materiality
- **WHEN** the run acts on it
- **THEN** it is fixed in the same pull request, with no amendment and no stop

#### Scenario: Work inside the natural boundary

- **GIVEN** a change that breaks an existing test and makes a paragraph of documentation wrong
- **WHEN** the run finds both
- **THEN** it fixes the test and updates the documentation without stopping to ask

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

`dev` and `team` differ on **who decides to merge** and agree on **what must be true to merge**. After a `dev` handoff the user approves each merge explicitly, and the agent carries it out as a standalone request that rechecks the gates live (REQ-001); in `team` the user approves up front and once, and the run merges within that scope. The verification a pull request must pass is identical on both paths — after a `dev` handoff, or a `team` merge — and is specified once, in [Merge Gates](../merge-gates/index.md), without naming either skill. A merge through the `github` skill alone applies that skill's own, narrower merge table; Merge Gates records the gap as an open question.

Release pull requests sit outside both models. No agent merges one, whichever model it runs under (REQ-002).

A delegate in `dev`'s Implementer role sits beneath both models and holds neither: it never decides to merge, and it never drives the pull request, whichever coordinator spawned it. `resolve-pr-feedback` under a coordinator sits beneath them in the same way: it settles threads, but returns every fix to the coordinator rather than touching the branch.

`spec-writer` sits outside both models. It never opens or merges a pull request; its output is a document that a later `dev` or `team` run implements. Its only authority boundary that needs stating is the write boundary.

### The Contract Bounds Write Authority

Delegation decides *which* agent writes; the approved contract decides *what* may be written at all (REQ-006, REQ-007), with the request's natural boundary and every blocking review finding inside it. The two are independent: a correctly delegated implementer still has no authority to build what the contract does not cover, and a contract amendment widens what is built without changing who builds it. An amendment changes product scope only; it cannot waive a merge gate.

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

- **Does `dev`'s approval requirement bind once or per pull request?** The skill requires approval before merging and, for multi-pull-request work, does not start the next pull request until the user has approved the previous one. Whether a user's blanket "merge them as they go" converts a `dev` run into a `team`-style run is not stated anywhere. Current default: unspecified; a run that treats blanket approval as covering later pull requests is not violating the requirement as written.
- **May the `team` coordinator commit at all?** Resolved: no. The skill's coordinator rules forbid it to create commits, and its pre-merge instructions now route even a missing documentation update through a spawned agent. See REQ-003.

## References

- [Merge Gates](../merge-gates/index.md) — what must be true before any merge
- [RFC 2119](https://www.rfc-editor.org/rfc/rfc2119) — requirement level keywords
- `skills/dev/SKILL.md` — the attended SDLC workflow and its Implementer role
- `skills/team/SKILL.md` — the unattended coordinator workflow
- `skills/spec-writer/SKILL.md` — the documentation-only spec lifecycle
- `skills/resolve-pr-feedback/SKILL.md` — the one-round feedback resolver
- `skills/github/SKILL.md` — the release pull request prohibition
- `AGENTS.md` — repository conventions for this skill catalog

## Changelog

| Date | Change | Document |
|------|--------|----------|
| 2026-08-09 | Initial spec created — merge and write authority for `dev`, `team`, and `spec-writer`, transcribed from the current skill documents | — |
| 2026-10-09 | Added Implementer Delegates Hold No Merge Authority — `dev` gains an Implementer role that replaces the removed `coder` skill as the delegate every coordinator sends implementation to | — |
| 2026-12-03 | Required Checks Gate Every Merge names its one exception — a `CodeRabbit` check whose own result on the merged commit names a rate limit as its only failure, once the degradation is recorded and its delivered feedback is settled — with a scenario; the human-thread open question is resolved (an open human thread hands the pull request back to the user in both `dev` and `team`) | — |
| 2026-12-04 | Trimmed to authority. Required Checks Gate Every Merge, Unresolved Reviewer Threads Gate Every Merge, and Merge Gates Apply Regardless of Change Size moved to [Merge Gates](../merge-gates/index.md) with their scenarios, as did the human-thread design note and its resolved open question. Added REQ-001 through REQ-007: the `dev` handoff, release pull requests, the `team` coordinator never committing, Implementer delegates not driving the pull request, `resolve-pr-feedback` leaving the branch alone under a coordinator, the approved contract, and scope growth needing the user's approval. The "user approves the merge" scenario was replaced by REQ-001's post-handoff scenarios, and "A task reaches beyond the approved scope" moved under REQ-007. The `team` coordinator-commit open question is resolved by REQ-003 | — |
| 2026-12-22 | REQ-007 lets a `team` run divide already approved work among more pull requests than the request implied, unless the user explicitly asked for a single one, with a scenario for a change that review cannot settle | — |
