# Review Protocol

## Overview

Every reviewer in this catalog — the local CLI reviewer, Copilot, CodeRabbit, a reviewer a user runs by hand — feeds its findings into one triage. `fx-review` defines it, `dev` and `team` apply it to their finding ledger, and `resolve-pr-feedback` applies it to the threads it settles. This spec states the properties of that triage a user relies on: what a Scope Brief can and cannot exclude, which findings block whatever their size, the order in which a finding is judged, and what discharges a blocking one.

Whether review has to happen before a merge, and what an unsettled thread does to a merge, is owned by [Merge Gates](../merge-gates/index.md). Who may widen the work a run delivers is owned by [Agent Authority](../fx-dev-authority/index.md), REQ-007.

## Background

The triage exists because review produces two kinds of noise, and each costs a full review cycle to filter by hand: findings about work the request deliberately left out, and findings too small to change anything. The Scope Brief filters the first and the materiality bar the second. Each filter is also a way to lose a real defect, so the skills bound both: the brief cannot excuse a defect in the work that was done, and the bar cannot demote a rule the project wrote down.

The filter for what belongs here is the one in [Agent Authority § Why Procedure Is Absent](../fx-dev-authority/index.md#why-procedure-is-absent): only properties that must survive any rewrite of the workflows. Pass counts, the iteration bound, convergence tests, ledger fields and fingerprints, the materiality tiers, the prompt sent to a CLI reviewer, and how the brief reaches each kind of reviewer are all procedure, and none of them appears below.

Scope boundaries:

- **In scope:** what a Scope Brief may exclude from review, written-rule violations, the order of the triage filters, and what discharges a blocking finding — for every review the catalog's skills run or settle.
- **Out of scope, deliberately:** the materiality bar's tiers and wording; a review loop that reaches its bound ([Merge Gates](../merge-gates/index.md), REQ-014); whether review threads gate a merge ([Merge Gates](../merge-gates/index.md)); a person's review thread ([Merge Gates](../merge-gates/index.md), REQ-008); growth of the work beyond the request ([Agent Authority](../fx-dev-authority/index.md), REQ-007); how each reviewer is invoked, waited on, or re-requested; review-rules file entries.

## Requirements

### REQ-015: The Scope Brief Never Excuses a Defect in the Change

The brief tells a reviewer what was deliberately not done, so that missing work is not reported as a defect. It describes the request, not the quality of what was delivered. A brief that could exclude a defect in the delivered work would let the request's own framing hide a leak or a bug inside it.

Security, privacy, data-loss, and correctness problems inside the change MUST be treated as in scope for review, whatever the Scope Brief excludes.

#### Scenario: A documentation-only change leaks a credential

- **GIVEN** a Scope Brief stating that the change is documentation only and that implementation and tests are out of scope
- **AND** an example in the changed documentation that contains a real-looking credential
- **WHEN** the review's findings are triaged
- **THEN** the credential is an in-scope finding, and is not deferred under the brief's exclusions

#### Scenario: A documentation-only change has no implementation

- **GIVEN** the same Scope Brief
- **AND** a reviewer finding that the documented behaviour has no implementation
- **WHEN** the review's findings are triaged
- **THEN** the finding is deferred citing the exclusion, because it describes work deliberately not done rather than a defect in the work that was done

### REQ-016: A Written-Rule Violation Blocks Whatever Its Size

The materiality bar exists to stop review spending cycles on observations that would change nothing if they shipped. A rule the project wrote down is a decision already made about what matters, so weighing a violation of it against the bar would let a run re-decide it one finding at a time. A reviewer's own severity label is an input to the triage, never its verdict, so a label cannot demote a violation either.

A review finding within the change's scope that violates a rule the project wrote down — a project rule, a security or privacy invariant, or another mandatory requirement it recorded, including a change document or a spec it links — MUST be treated as blocking, whatever its direct behavioural impact and whatever severity label its reviewer gave it.

#### Scenario: A rule violation that changes no behaviour

- **GIVEN** an in-scope change that breaks a formatting rule the project's instructions state, and behaves exactly as it would without the violation
- **WHEN** the finding is triaged
- **THEN** it is blocking, and "it changes no behaviour" does not demote it

#### Scenario: A rule violation labelled as a nitpick

- **GIVEN** a reviewer that reports an in-scope violation of a written project rule under its `[nitpick]` label
- **WHEN** the finding is triaged
- **THEN** it is blocking, whatever the label says

### REQ-017: Findings Are Judged by Scope, Then Contract, Then Materiality

The three filters give different verdicts depending on their order. Judged by materiality first, a material-looking finding about excluded work would be pulled back into a change that never set out to do it, and a rule violation with no behavioural impact would be ranked immaterial and dropped. Judging scope first, then the written contract, and only then materiality is what lets the bar filter noise without touching either.

A review finding MUST be judged first against the change's scope, then against the rules and documents the project wrote down, and only then against the materiality bar.

#### Scenario: A material-looking finding outside the scope

- **GIVEN** a finding about work the Scope Brief excludes, which would rank material if it were in scope, and which is not a security, privacy, data-loss, or correctness problem inside the change
- **WHEN** the finding is triaged
- **THEN** it is deferred citing the exclusion that covers it, and its materiality is never assessed

#### Scenario: An in-scope rule violation that would rank immaterial

- **GIVEN** an in-scope finding that violates a written project rule and would rank immaterial on the bar
- **WHEN** the finding is triaged
- **THEN** it is blocking as a rule violation, and the bar is never applied to it

### REQ-018: A Blocking Finding Is Discharged Only by Changing the Artifact

A review thread ends resolved whether its finding was fixed or merely answered, so a resolved thread proves nothing about the defect behind it. A reply that explains a blocking finding leaves the defect in place while the thread, and any count of open threads, reads clean.

A blocking review finding MUST be discharged by a change to the reviewed artifact; a reply explaining it, or resolving its thread, does not discharge it.

#### Scenario: A blocking thread answered with an explanation

- **GIVEN** a blocking finding on an open automated-reviewer thread
- **WHEN** it is settled
- **THEN** the artifact is changed to fix it, and the thread is resolved citing that fix rather than with an explanation alone

#### Scenario: A blocking finding from a local review

- **GIVEN** a local review that reports a blocking finding and opens no thread
- **WHEN** the review loop decides whether it has converged
- **THEN** the finding counts as unresolved until a commit changes the artifact to fix it

## Design

### Where the Rules Live

`skills/dev/references/scope-contract.md` holds the definitions — the Scope Brief, the materiality bar, the three filters, what blocking means — and `fx-review` holds the procedure every reviewer follows. duvet traces each skill's `SKILL.md` plus the `references/` files of `dev` and `team`, so each requirement above is cited where one of those files states it: `fx-review` for all four, `dev` (in `references/local-review.md` and `references/review-loop.md`) and `team` where they restate the rule for their finding ledger, and `resolve-pr-feedback` where it settles a blocking thread.

### Reviewers That Cannot Receive the Brief

Copilot and the CodeRabbit GitHub App accept no prompt, so the Scope Brief never reaches them. The requirements above are properties of the triage, not of the reviewer: their findings are judged against the brief when they come back, exactly as a CLI reviewer's are, and REQ-015 bounds what that triage may defer.

### What Is Not a Disposition

A finding whose premise does not hold — it describes code that no longer exists, or misreads a deliberate convention — is not a finding at all, and none of the requirements above applies to it. It is rejected with the evidence. That is procedure, and its handling is left to the skills.

### Enforcement and Procedure

Like the authority boundaries, these rules are instructions in prompt documents and are not enforced mechanically; see [Agent Authority § Enforcement](../fx-dev-authority/index.md#enforcement).

## Constraints

- A user may narrow, waive, or stop a procedural review pass. The correctness, security, and privacy requirements behind REQ-015 and REQ-016 stay in force when they do.
- A finding the triage defers is recorded for later, not implemented; widening the change to absorb it is governed by [Agent Authority](../fx-dev-authority/index.md), REQ-007.

## Open Questions

None recorded. The rules above are stated in `fx-review` and applied, without disagreement, by `dev`, `team`, and `resolve-pr-feedback`.

## References

- [Merge Gates](../merge-gates/index.md) — what an unsettled thread, or a review loop at its bound, does to a merge
- [Agent Authority](../fx-dev-authority/index.md) — who may widen the work a run delivers
- [RFC 2119](https://www.rfc-editor.org/rfc/rfc2119) — requirement level keywords
- `skills/fx-review/SKILL.md` — the canonical review procedure
- `skills/dev/SKILL.md` — how the lifecycle applies the triage
- `skills/dev/references/finding-ledger.md` — the finding ledger
- `skills/team/SKILL.md` — the coordinator's reviewer policy
- `skills/resolve-pr-feedback/SKILL.md` — the one-round thread resolver
- `skills/dev/references/scope-contract.md` — the definitions the triage applies
- `AGENTS.md` — repository conventions for this skill catalog

## Changelog

| Date | Change | Document |
|------|--------|----------|
| 2026-12-04 | Spec created from the skills as they stand: REQ-015 through REQ-018 — the Scope Brief never excuses a defect in the change, a written-rule violation blocks whatever its size, the triage order, and discharging a blocking finding only by changing the artifact | — |
