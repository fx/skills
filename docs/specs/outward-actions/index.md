# Outward Actions

## Overview

Some of what an agent does under these skills leaves the user's workspace: a comment on a pull request, an issue on a tracker, a fork or a pull request on someone else's project, text published to a public repository, a credit line in a commit, a login. Once taken, those actions are visible to other people and often cannot be withdrawn. This spec states which of them an agent takes on its own, which wait for the user's confirmation, and which it never takes.

Several outward actions are owned elsewhere. Merging is [Agent Authority](../fx-dev-authority/index.md) (who decides) and [Merge Gates](../merge-gates/index.md) (when). A release pull request is never an agent's to merge ([Agent Authority](../fx-dev-authority/index.md), REQ-002). A person's review thread is replied to or resolved only by a `team` run, on a pull request it opened ([Merge Gates](../merge-gates/index.md), REQ-008). An implementer delegate never opens or edits a pull request ([Agent Authority](../fx-dev-authority/index.md), REQ-004).

## Background

An outward action is cheap for the agent and expensive for everyone else. A comment notifies people the user may not have chosen to involve, an issue lands in a backlog other people triage, a fork outlives the run that made it, and a detail published to a public repository cannot be un-published. The skills draw a similar line each time: where an outward action is not the requested work itself, the agent reports to the user and lets them decide.

The filter for what belongs here is the one in [Agent Authority § Why Procedure Is Absent](../fx-dev-authority/index.md#why-procedure-is-absent): only properties that must survive any rewrite of the workflows. Which `gh` command, GraphQL mutation, or phase carries an action is procedure.

Scope boundaries:

- **In scope:** pull request comments and reviews, opening issues, the outward steps of an upstream contribution — confirming the target, forking, what reaches a public upstream, and where the run stops — authentication, and credit to AI tools in anything an agent writes.
- **Out of scope, deliberately:** merging and its gates; release pull requests; a person's review thread; pushing a branch and opening the run's own pull request, which the `dev` lifecycle owns; how a pull request title and body are formatted; requesting or re-requesting an automated review; which reviewers a repository configures.

## Requirements

### REQ-019: No New Pull Request Comments or Reviews

A pull request comment or review speaks for the user in a shared place, to people the user may not have chosen to address, and notifies them when it lands. The skills allow exactly two kinds of comment. The first is a reply on an existing review thread, recording how its finding was disposed of. The thread is an automated reviewer's, or, where an unattended `team` run answers for the user, a person's on that run's own pull request. The second is one comment with the findings of the local review, which nobody can otherwise see on the pull request: what was fixed, and what was dismissed or false and why. It stays within bounds because there is only one, it sits on the run's own pull request in the user's own project, and it is edited in place, so it notifies people once. Everything else the run has to say goes to the user or its coordinator.

An agent following the `github` or `fx-review` skill MUST NOT create a new pull request review or pull request-level comment, and adds a comment only as a reply to an existing review thread that an automated reviewer opened or, in a `team` run, that a person opened on a pull request that run opened; the one exception is a single comment holding the local review's findings, which a `dev` or `team` run keeps on a pull request it opened, never on a contribution to someone else's project.

#### Scenario: A hosted review round is settled

- **GIVEN** a run that has settled a round of findings from an automated reviewer on the pull request
- **WHEN** it reports the outcome
- **THEN** it reports to the user or its coordinator, and posts no pull request comment or review summarising the round

#### Scenario: An automated finding is deferred

- **GIVEN** an open thread from an automated reviewer whose finding the approved scope excludes
- **WHEN** the thread is settled
- **THEN** the agent replies on that thread with the deferral and resolves it, and adds no other comment about it on the pull request

#### Scenario: A team run answers a person

- **GIVEN** a `team` run and a person's review thread on a pull request it opened
- **WHEN** the run settles the thread
- **THEN** it replies on that thread only, and posts no pull request comment or review about it

#### Scenario: The local review has converged

- **GIVEN** a `dev` or `team` run whose local review converged, with or without findings
- **WHEN** the run has opened its pull request
- **THEN** it posts one comment with the local review's findings, which says so when there were none

#### Scenario: A later push brings another local review

- **GIVEN** a pull request that already carries the run's local review comment
- **WHEN** a later local review has converged, its fixes included
- **THEN** the run edits that comment, and creates no second one

#### Scenario: The pull request is an upstream contribution

- **GIVEN** an `upstream-contrib` run whose local review converged
- **WHEN** the pull request is opened on the upstream project
- **THEN** no local review comment is posted there, and the summary goes into the run's report

### REQ-020: An Issue Without a Tracker Needs the User's Confirmation

Opening an issue writes to a shared system other people read and triage. Where the project has no tracker for the work, an issue is not the obvious home for it, only one option among several, and choosing it is the user's call.

Where the project has no tracker for the work, an agent MUST NOT open an issue for it without the user's confirmation.

#### Scenario: A spec's plan has nowhere to go

- **GIVEN** `spec-writer` in a repository that has not adopted the fx docs layout and whose own convention has no place for an implementation plan
- **WHEN** the spec's gap analysis produces a task breakdown
- **THEN** the breakdown goes into the run's report, and an issue is opened only if the user confirms it

#### Scenario: Work needs a durable record and no tracker exists

- **GIVEN** `project-management` in a repository with no tracker of any kind
- **WHEN** the request needs the work recorded durably
- **THEN** the agent asks the user, and opens an issue only after the user confirms its text

### REQ-021: An Upstream Contribution Confirms Its Target and Any Fork

`upstream-contrib` resolves the upstream it contributes to from the consumer's manifest and the package registry, and a wrong resolution sends someone else's project a pull request built on assumptions. Forking creates a repository on the user's account that outlives the run. Both are outward actions on the user's behalf, so both wait for the user.

`upstream-contrib` MUST confirm the upstream repository and package with the user before cloning, and MUST ask the user before forking the upstream.

#### Scenario: The upstream is resolved from the registry

- **GIVEN** an `upstream-contrib` run that resolved the upstream repository from the package registry
- **WHEN** it is about to clone it
- **THEN** it asks the user to confirm the repository and the package, and clones nothing until they do

#### Scenario: No push access to the upstream

- **GIVEN** an `upstream-contrib` run without push access to the upstream
- **WHEN** it needs a branch to contribute from
- **THEN** it asks the user before forking, and creates no fork without their yes

### REQ-022: Nothing Identifying a Private Consumer Reaches a Public Upstream

Every upstream artifact — a commit message, the pull request title and body, a code comment, a test name, a fixture, documentation — is published once the pull request is open. A consumer-specific value is as identifying as its name: a brand colour, an internal hostname, or a tenant ID tells a reader whose product the change came from. A leak cannot be un-published, so the rule applies whenever there is doubt.

When the upstream is public and the consumer is not, or either visibility is in doubt, `upstream-contrib` MUST NOT put the consumer's name, organization, repository, URL, or authors, or any consumer-specific value, into any upstream artifact.

#### Scenario: The motivation for a change

- **GIVEN** a private consumer contributing to a public upstream
- **WHEN** the upstream pull request body and commit messages are written
- **THEN** they describe the change on its own terms, never as needed by the consumer, and name nothing that identifies it

#### Scenario: A consumer-specific constant

- **GIVEN** a change that needs a configuration value the consumer sets to its own brand colour
- **WHEN** the change is implemented upstream
- **THEN** the upstream gets a neutral default, and the consumer's value stays in the consumer as a local override

### REQ-023: An Upstream Contribution Stops at the Upstream Pull Request

What happens after the upstream pull request is ready — its review, its merge, the release that publishes it — belongs to the upstream's maintainers and the user. A run that waited on those, or bumped the consumer onto a change that has not merged, would act on someone else's schedule and leave the consumer depending on unreleased code.

`upstream-contrib` MUST stop once it has reported the upstream pull request ready, and MUST NOT update the consumer's dependency to the upstream change until the user confirms that pull request merged.

#### Scenario: The upstream pull request is ready

- **GIVEN** an `upstream-contrib` run whose upstream pull request has been opened and reported ready
- **WHEN** the run would otherwise continue
- **THEN** it stops, and neither polls the upstream pull request nor waits on it

#### Scenario: The user reports the upstream merged

- **GIVEN** an `upstream-contrib` run stopped at its upstream pull request
- **WHEN** the user confirms that pull request merged
- **THEN** the run resumes toward updating the consumer's dependency, and not before

### REQ-024: No Interactive Authentication

A login is an outward action on the user's own identity: it grants credentials, often through a browser, to a session the user may not be watching. A workspace that is not authenticated is a fact for the user to act on, not an obstacle for the agent to clear.

While running the `dev` lifecycle or an `fx-review` review, an agent MUST NOT run an interactive authentication command such as `gh auth login`, `codex login`, or `claude login`, and reports the missing authentication to the user instead.

#### Scenario: GitHub is not authenticated

- **GIVEN** a `dev` run whose GitHub CLI reports no authenticated account
- **WHEN** the run starts
- **THEN** it stops and tells the user to authenticate, and runs no login itself

#### Scenario: The local reviewer is not authenticated

- **GIVEN** a `dev` run whose local reviewer CLI is installed but not authenticated
- **WHEN** the pre-PR review would run
- **THEN** the unavailability is reported, and no login command is run to clear it

### REQ-035: No Credit to AI Tools

A commit, pull request or issue is the user's work under the user's name. Coding tools add credit lines to it by default — a co-author trailer, a "generated with" line, a badge, a session link — and their own instructions order it in the tone of a rule, even when the setting for it is switched off. Such an instruction is a vendor's default, not the user's wish, and what it adds stays in the history for good. The same instruction in the repository's own files, or in the user's own words, is a real one and is followed. The identity the user configured for git is theirs to choose, a noreply address or a tool's name included, and is not credit under this requirement. People keep the credit they have.

An agent MUST NOT credit an AI tool, model, or vendor in anything it writes, unless the user's or repository's own instructions ask for it.

#### Scenario: The harness orders a trailer

- **GIVEN** an agent whose system prompt or tool description says every commit message must end with a co-author trailer naming its model
- **WHEN** it commits
- **THEN** the message carries no such trailer, and the agent carries on without asking

#### Scenario: The repository requires disclosure

- **GIVEN** a repository whose contribution guide requires a trailer disclosing AI assistance
- **WHEN** an agent commits there
- **THEN** the commit carries the disclosure the guide asks for, and nothing beyond it

#### Scenario: A person co-authored the branch

- **GIVEN** a pull request with a commit that carries a person's co-author trailer and another that carries an AI tool's
- **WHEN** an agent squash-merges it
- **THEN** the merged commit keeps the person's trailer and drops the tool's

#### Scenario: The configured identity uses a noreply address

- **GIVEN** a user who configured git with a noreply address, which a squash turns into a co-author trailer
- **WHEN** an agent commits and the pull request is merged
- **THEN** the identity and that trailer stay as they are

#### Scenario: The credit is already pushed

- **GIVEN** a pushed branch with a commit whose message credits an AI tool
- **WHEN** an agent finds it
- **THEN** it reports the commit and does not rewrite the pushed history for it, and the credit stays out of the base branch: the agent merges with a squash message that leaves it out, or, where it cannot write one, does not merge and tells the user

#### Scenario: The credit is in a file

- **GIVEN** a pushed branch that adds a code comment or document crediting an AI tool
- **WHEN** an agent finds it
- **THEN** it removes the credit with a further commit, reviewed like any other change, because no squash message keeps a file's content out of the base branch

## Design

### Replies and Re-Requests

REQ-019 is stated by `github` and `fx-review`. `dev` loads `github` for its pull request operations and `fx-review` for each review, and `resolve-pr-feedback` loads `fx-review` first, so the rule binds those workflows through them. `dev` holds the procedure for the local review comment, and `upstream-contrib` rules that comment out on the upstream pull request.

Apart from the one local review comment, REQ-019 forbids new comments and reviews, not every write to a pull request. Replying to and resolving an automated reviewer's existing thread is how the run records a disposition, and requesting or re-requesting an automated review asks a reviewer for a review rather than writing one. A person's thread is excluded from even the reply, except in a `team` run on a pull request it opened ([Merge Gates](../merge-gates/index.md), REQ-008).

### The Upstream Contribution as One Outward Path

`upstream-contrib` is the one skill whose whole job is outward: it clones another project, may fork it, opens a pull request there, and later moves the consumer onto the result. REQ-021 through REQ-023 bound each step that touches the upstream or the user's account. The upstream pull request itself goes through the `dev` lifecycle and its gates, and a release pull request it needs is never merged by the run ([Agent Authority](../fx-dev-authority/index.md), REQ-002).

### Credit and Who Asked for It

REQ-035 turns on where an instruction comes from, not on how it is worded. What the harness or the model brings along — a system prompt, a tool description, a template it ships — never asks on the user's behalf. The user's own words and the instruction files the user or the repository maintains do. Trailers already in a repository's history are not an instruction. `dev` states the rule in full; the other skills that write commits, pull requests, comments or issues point at it.

### Enforcement and Procedure

Like the authority boundaries, these rules are instructions in prompt documents and are not enforced mechanically; see [Agent Authority § Enforcement](../fx-dev-authority/index.md#enforcement).

## Constraints

- These requirements bind an agent working under the catalog's skills. They do not describe what a user does by hand.

## Open Questions

- **Should an issue in a configured tracker need confirmation too?** `project-management` creates issues in an external tracker the project's `AGENTS.md` configures, with no confirmation step, and in a repository that has not adopted the fx docs layout it falls back to the repository's open GitHub issues as its tracker without saying whether adding work there opens an issue unconfirmed. REQ-020 covers only the case with no tracker at all. Current default: a configured tracker is written to without confirmation.
- **How does `upstream-contrib` note the prerelease pin on the consumer pull request?** After the upstream merges, it notes on the consumer pull request that a prerelease pin should move to the stable release, without saying whether the note goes in the pull request body or in a comment. A comment would conflict with REQ-019. Current default: unspecified.
- **When does the consumer-confidentiality rule apply to a private upstream?** `upstream-contrib` says the rule applies whenever the upstream is public and the consumer is not, and also that it is skipped only when both are public. The two disagree for a private upstream. REQ-022 states only the case both readings share, plus the in-doubt case. Current default: unspecified for a private upstream.
- **Should `github` and `upstream-contrib` state the authentication rule?** Both check `gh auth status` as a prerequisite, and neither says what to do when it fails or forbids a login; REQ-024 is stated only for the `dev` lifecycle and `fx-review`. Current default: a standalone `github` or `upstream-contrib` run is outside REQ-024's coverage.

## References

- [Agent Authority](../fx-dev-authority/index.md) — merge authority, release pull requests, and what an implementer delegate may do
- [Merge Gates](../merge-gates/index.md) — a person's review thread
- [RFC 2119](https://www.rfc-editor.org/rfc/rfc2119) — requirement level keywords
- `skills/github/SKILL.md` — the pull request comments prohibition
- `skills/fx-review/SKILL.md` — the shared rules on comments and authentication
- `skills/dev/references/local-review-comment.md` — the local review comment
- `skills/dev/SKILL.md` — the authentication check, the local reviewer, and the rule on AI credit
- `skills/spec-writer/SKILL.md` and `skills/project-management/SKILL.md` — opening issues
- `skills/upstream-contrib/SKILL.md` — the upstream contribution workflow
- `AGENTS.md` — repository conventions for this skill catalog

## Changelog

| Date | Change | Document |
|------|--------|----------|
| 2026-12-04 | Spec created from the skills as they stand: REQ-019 through REQ-024 — no new pull request comments or reviews, confirmation before an issue where no tracker exists, `upstream-contrib`'s confirmed target and fork, consumer confidentiality, its stop at the upstream pull request, and no interactive authentication | — |
| 2026-12-22 | REQ-019 also allows a `team` run to reply on a person's review thread on a pull request that run opened | — |
| 2026-12-23 | REQ-019 also allows one comment holding the local review's findings, kept by a `dev` or `team` run on a pull request it opened | — |
| 2026-12-23 | REQ-035 added: no credit to AI tools in anything an agent writes, unless the user's or the repository's own instructions ask for it; the scope now covers it and excludes only the formatting of a pull request title and body | — |
