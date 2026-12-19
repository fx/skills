# Workspace Safety

## Overview

The skills write into the user's repository, start processes on the user's machine, and read files the user owns. This spec states what they leave alone while doing it: a repository's own conventions, its existing files, anything outside the repository, the user's private instructions, processes and resources the run did not create, and an honest account of what was and was not changed.

Who may write files and commit at all is owned by [Agent Authority](../fx-dev-authority/index.md) — including the rule that `spec-writer` touches only `docs/`. This spec covers how writes stay safe once they are permitted.

## Background

Each requirement below answers a failure that reached a user's repository or machine. A prerequisite load of `fx-setup` once dropped `AGENTS.md`, `REVIEW.md`, `.coderabbit.yaml`, and duvet wiring into unrelated pull requests. A `CLAUDE.md` symlinked to the user's home-level instructions is read, or written, by any tool that follows the link. A process stopped by a command-line pattern takes the agent's own shell with it, and a dev server nobody stopped has been left running for more than a day.

Some terms used below:

- **The fx layout** is the `docs/` structure `fx-setup` scaffolds — `docs/specs/`, `docs/changes/`, `docs/tasks.md`, `docs/index.yml`, `docs/index.md` — together with the instruction files it seeds: `AGENTS.md`, `REVIEW.md`, the `CLAUDE.md` pointer, and `.coderabbit.yaml`.
- **A docs, tracking, instruction, or review-rules file** is any file a skill writes to record documentation, track work, or hold agent or reviewer instructions: a spec or change document, a native spec or tracker file, an index, `AGENTS.md`, `CLAUDE.md`, `REVIEW.md`, `.coderabbit.yaml`, or `.github/copilot-instructions.md`.
- **The user's home-level instructions** are the private, machine-wide instruction files outside any repository, such as `~/.claude/CLAUDE.md` and what it imports.

The filter for what belongs here is the one in [Agent Authority § Why Procedure Is Absent](../fx-dev-authority/index.md#why-procedure-is-absent): only properties that must survive any rewrite of the workflows. The check scripts, the order of setup steps, how a symlink is detected, and how a process is put in its own group are procedure.

Scope boundaries:

- **In scope:** adopting and migrating the fx layout, what `fx-setup` and `fx-upgrade` may change and when, where docs, tracking, instruction, and review-rules files may be written, the user's home-level instructions, leaving changes uncommitted, stopping processes, `verify-web-change`'s cleanup, and reporting what a write or cleanup did not do.
- **Out of scope, deliberately:** who may write and commit ([Agent Authority](../fx-dev-authority/index.md)); `spec-writer`'s `docs/`-only boundary ([Agent Authority](../fx-dev-authority/index.md)); outward actions such as comments, issues, and forks ([Outward Actions](../outward-actions/index.md)); worktree placement and teardown; duvet adoption's own files.

## Requirements

### REQ-025: The fx Layout Is Adopted Only on the User's Request

A repository with its own conventions asked for none of the fx layout's files. Dropped into an unrelated pull request, they are an unasked-for diff the user has to find and undo, and a missed adoption costs the user only one explicit run.

A skill MUST NOT adopt the fx docs or instruction-file layout into a repository, or migrate a repository's files to it, unless the user explicitly asked for `fx-setup` or `fx-upgrade`.

#### Scenario: A spec in a repository with its own convention

- **GIVEN** a repository that keeps design documents in its own directory and has not adopted the fx layout
- **WHEN** `spec-writer` writes a spec there
- **THEN** it follows the repository's own convention, and creates no fx index, change directory, or instruction file

#### Scenario: A workflow loads fx-setup

- **GIVEN** a workflow that loads `fx-setup` without the user having asked for it
- **WHEN** `fx-setup` runs
- **THEN** it only reports whether the repository has adopted the layout, and writes nothing

#### Scenario: A review finds a legacy layout

- **GIVEN** a review that notices the repository's instruction files are in an outdated layout
- **WHEN** it reports the finding
- **THEN** it recommends `fx-upgrade` and migrates nothing itself

### REQ-026: fx-setup Never Destroys Anything

`fx-setup` runs in repositories whose owners asked for the layout, not for their existing files to be rearranged. Every change it makes is one a user would accept without reviewing it first: something missing is added, and nothing present is altered.

`fx-setup` MUST NOT move, rename, or merge files, overwrite or delete existing content, change a config value that is already set, or resolve or delete a symlink.

#### Scenario: An instruction file already holds conventions

- **GIVEN** a repository whose `CLAUDE.md` holds the project's conventions rather than a pointer
- **WHEN** `fx-setup` runs explicitly
- **THEN** it leaves `CLAUDE.md` as it is, reports the legacy layout, and defers the migration to `fx-upgrade`

#### Scenario: A file already exists

- **GIVEN** a repository with an existing `docs/index.md`
- **WHEN** `fx-setup` runs explicitly
- **THEN** it creates only the missing paths and leaves `docs/index.md` untouched

### REQ-027: fx-upgrade Changes Nothing Before the User Approves

`fx-upgrade` is the intrusive one: it moves content between files, rewrites them, and deletes obsolete paths. A user who cannot see from the plan what the repository will look like afterwards has not been given a real choice, so nothing changes until they have seen it and said yes.

`fx-upgrade` MUST NOT write, move, or delete any file before the user has explicitly approved the change that does so.

#### Scenario: The user cancels the plan

- **GIVEN** an `fx-upgrade` run that has presented its migration plan
- **WHEN** the user cancels
- **THEN** the run stops and no file has changed

#### Scenario: Duvet adoption is declined

- **GIVEN** an `fx-upgrade` run that offers duvet adoption on a repository without it
- **WHEN** the user declines
- **THEN** no duvet file is written

### REQ-028: Docs and Instruction Writes Stay Inside the Repository

Writing follows a symlink to its target, and a path resolved from the wrong directory can land outside the repository altogether. A link at any component of the path — `docs` pointing elsewhere, a symlinked `.github` — turns a write that looks local into one that edits a file the user never offered.

An agent MUST NOT create or write a docs, tracking, instruction, or review-rules file at a path outside the repository or through a symlink at any component of that path.

#### Scenario: A symlinked docs directory

- **GIVEN** a repository whose `docs` directory is a symlink to a directory outside it
- **WHEN** a skill would write a change document under `docs/changes/`
- **THEN** it writes nothing there and reports the path

#### Scenario: A symlinked review-rules file

- **GIVEN** a repository whose only review-rules file sits under a symlinked `.github` directory
- **WHEN** a review needs to record a rule about a misread convention
- **THEN** it writes nothing there, and reports the proposed rule and the symlink instead

### REQ-029: Instructions From Outside the Repository Stay Out of It

Home-level instructions are private and machine-wide, and they often hold internal identifiers or credentials. A repository artifact is tracked and possibly public, so quoting them into a spec, an issue, or a pull request leaks them. A `CLAUDE.md` symlinked out of the repository is the common way they reach one: migrating the link by copying its target would inline them into a tracked `AGENTS.md`.

`requirements-analyzer` MUST NOT read or quote the user's home-level instructions, and `fx-upgrade` MUST NOT read or copy the target of a symlink that escapes the repository.

#### Scenario: Gathering project conventions for an analysis

- **GIVEN** a requirements analysis that collects the project's conventions
- **WHEN** it decides which instruction files to read
- **THEN** it stays inside the repository, and neither reads nor quotes the user's home-level instructions

#### Scenario: A CLAUDE.md symlinked out of the repository

- **GIVEN** a repository whose `CLAUDE.md` is a symlink to a file outside the repository
- **WHEN** `fx-upgrade` migrates the instruction files
- **THEN** it removes the link without reading its target, copies nothing from it, seeds the file fresh, and reports the path so the user can port what they want themselves

### REQ-030: Setup and Upgrade Never Read Through a Symlink

Every ordinary read follows a link, so a `CLAUDE.md` symlinked to the user's home-level instructions is read by any check that looks inside it — before the user has approved anything, and whatever the check meant to find. `fx-setup` and `fx-upgrade` are the skills that inspect instruction files to decide what to write, so they classify a path before they read it.

`fx-setup` and `fx-upgrade` MUST NOT read an instruction file through a symlink.

#### Scenario: Detecting a legacy layout behind a link

- **GIVEN** a repository whose `CLAUDE.md` is a symlink
- **WHEN** `fx-setup` or `fx-upgrade` checks the instruction files
- **THEN** it reports the link from the path itself and reads nothing through it

#### Scenario: Migrating a link to an in-repository file

- **GIVEN** a repository whose `REVIEW.md` is a symlink to another file inside the repository
- **WHEN** `fx-upgrade` replaces the link with a regular file holding that content
- **THEN** it reads the content from the target's own path, never through the link

### REQ-031: Instruction and Catalog Changes Are Left Uncommitted

`fx-upgrade` rewrites a repository's instruction files, and `learn` rewrites the skills themselves. Both change rules that steer every later run, so the user reviews the diff before it becomes history.

`fx-upgrade` and `learn` MUST leave the changes they make uncommitted, in the working tree, for the user to review.

#### Scenario: An upgrade completes

- **GIVEN** an `fx-upgrade` run that has applied its approved migrations
- **WHEN** it reports
- **THEN** every change is in the working tree and nothing has been committed

#### Scenario: A learning is applied to the skill catalog

- **GIVEN** a `learn` run that has edited a skill
- **WHEN** it finishes
- **THEN** it shows the user the diff and leaves the change uncommitted

### REQ-032: Processes Are Stopped by PID or Owner, Never by Pattern

An agent's whole command is itself the command line of a running shell, so a pattern that matches the target matches that shell too, and the stop kills the agent's own command along with whatever else the pattern happens to match. Stopping through the process's owner, or by a PID known to be the right one, touches nothing else.

An agent that has loaded the `shell` skill MUST NOT stop a process with a command that signals whatever a pattern matches; it stops a process through what owns it, by the PID it kept at launch, or — for a one-time stop of a process it did not start that has neither — by PIDs it listed and checked first.

#### Scenario: Stopping a dev server the run started

- **GIVEN** a dev server the agent started in the background, with its PID kept
- **WHEN** the agent stops it
- **THEN** it stops it by the PID it kept, and runs no pattern-matching kill

#### Scenario: Stopping a stray process the agent did not start

- **GIVEN** a process the agent did not start, with no owner to stop it through and no recorded PID
- **WHEN** the agent has to stop it once
- **THEN** it lists the candidates with a pattern that cannot match its own command, checks the PIDs, and signals only those PIDs

### REQ-033: verify-web-change Undoes Only What Its Run Created

`verify-web-change` starts services, writes an `.env`, and runs a dev server in the user's working copy, and it may find any of those already there. A cleanup that takes down the user's own stack or deletes their `.env` destroys work the run never owned.

`verify-web-change` MUST stop, take down, or remove only what its own run started or created, as judged at the moment of each check, and MUST leave alone what it found already there.

#### Scenario: The user's stack is already running

- **GIVEN** a compose project of the user's that is already running when verification starts
- **WHEN** the run cleans up
- **THEN** the project is left running exactly as it was found

#### Scenario: An .env changed after the run created it

- **GIVEN** an `.env` the run created, which has changed by the time cleanup checks it
- **WHEN** the run cleans up
- **THEN** the `.env` is not removed

### REQ-034: Skipped and Failed Writes Are Reported, Never Called Done

A report of success over a skipped or partial change tells the user there is nothing left to do, so the gap is found later, by someone else, without the context that explained it. A refused write, a migration that did not finish, and a cleanup that left something running are all facts the user needs at the point the run ends.

An agent MUST NOT report a docs, tracking, instruction, or review-rules write that it skipped or could not complete, or a `verify-web-change` cleanup that failed, as done, and names what was skipped or left behind.

#### Scenario: A setup path is refused

- **GIVEN** an `fx-setup` run in which one target path fails the write rule
- **WHEN** it reports
- **THEN** it names the skipped path, and does not report the setup as successful

#### Scenario: A cleanup fails part-way

- **GIVEN** a `verify-web-change` run whose cleanup could not stop one of the services it started
- **WHEN** it reports
- **THEN** it names what survived and why, keeps its records for a later cleanup, and does not report the cleanup as done

## Design

### Where the Rules Live

The write rule — writes stay inside the repository and never pass through a symlink, and a refused path is reported rather than written — is defined once, in `skills/fx-setup/references/adoption.md` § Who gates on what, and every writer of a docs, tracking, instruction, or review-rules file names it. duvet traces each skill's `SKILL.md` plus the `references/` files of `dev` and `team`, so REQ-028 and REQ-034 are cited where one of those files states the rule or a named part of it. `project-management` names the rule's inside-the-repository part but leaves the rest, the reporting clause included, to the reference.

### Completing an Adopted Layout Is Not Adoption

REQ-025 concerns a repository that has not adopted the layout. Where it has, a skill that owns a missing docs-layer path — `spec-writer` for `docs/changes/`, `project-management` for `docs/tasks.md` — creates it when it first needs it. That fills in a layout the user already chose.

### What learn Writes

`learn` edits skill files in the catalog's own checkout, which can be another repository than the one the session is in. Those are not docs, tracking, instruction, or review-rules files of the user's repository, so REQ-028 does not cover them; REQ-031 does.

### Enforcement and Procedure

Like the authority boundaries, these rules are instructions in prompt documents and are not enforced mechanically — the write rule's check script refuses a bad path only when a skill's instructions run it; see [Agent Authority § Enforcement](../fx-dev-authority/index.md#enforcement).

## Constraints

- REQ-025 never blocks an explicit run: it bounds what a skill does unasked, not what `fx-setup` or `fx-upgrade` does when the user asks for it directly, or chooses `fx-setup` when another skill offers it.
- REQ-033's guarantee is bounded where the skill bounds it: a compose project the run starts is its own by construction, while the dev server and the `.env` are judged at each check, and a concurrent change between two consecutive commands of the run is not guarded against.

## Open Questions

- **Should `fx-setup` leave its changes uncommitted too?** `fx-upgrade` and `learn` both state it (REQ-031). `fx-setup`'s `SKILL.md` does not; only its duvet adoption reference says not to commit, and only for the duvet files. Current default: unspecified for the rest of an `fx-setup` run.
- **Should every skill that reads an instruction file guard against a symlink?** REQ-030 is stated by `fx-setup` and `fx-upgrade` only. `spec-writer` reads `AGENTS.md`, `REVIEW.md`, and `CONTRIBUTING.md` for a project's testing conventions, and `upstream-contrib` prints an upstream clone's `AGENTS.md` and `CLAUDE.md`; neither says what to do when one is a symlink, and neither states a rule against quoting the user's home-level instructions into what it writes, as `requirements-analyzer` does (REQ-029). Current default: those reads are outside REQ-029's and REQ-030's coverage.

## References

- [Agent Authority](../fx-dev-authority/index.md) — who may write and commit, and `spec-writer`'s `docs/` boundary
- [Outward Actions](../outward-actions/index.md) — comments, issues, forks, and authentication
- [RFC 2119](https://www.rfc-editor.org/rfc/rfc2119) — requirement level keywords
- `skills/fx-setup/SKILL.md` and `skills/fx-setup/references/adoption.md` — the layout, the adoption check, and the write rule
- `skills/fx-upgrade/SKILL.md` — instruction-file migration
- `skills/learn/SKILL.md` — skill catalog updates
- `skills/requirements-analyzer/SKILL.md` — reading project conventions
- `skills/shell/SKILL.md` — stopping processes
- `skills/verify-web-change/SKILL.md` — the verification run and its cleanup
- `AGENTS.md` — repository conventions for this skill catalog

## Changelog

| Date | Change | Document |
|------|--------|----------|
| 2026-12-04 | Spec created from the skills as they stand: REQ-025 through REQ-034 — the fx layout adopted only on request, `fx-setup` never destroying anything, `fx-upgrade` changing nothing before approval, docs and instruction writes inside the repository, home-level instructions and escaping symlink targets left unread, `fx-setup` and `fx-upgrade` never reading through a symlink, `fx-upgrade` and `learn` leaving changes uncommitted, stopping processes by PID or owner, `verify-web-change` undoing only its own run's work, and reporting skipped and failed writes | — |
