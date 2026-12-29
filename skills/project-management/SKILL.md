---
name: project-management
description: "Explicit-use only — invoke when the user explicitly names this skill, or when an active explicitly invoked workflow calls it. Manages project tracking through docs/tasks.md and docs/changes/ where the fx docs layout is adopted, the repo's own tracker where it is not, or an explicitly selected external tracker."
---

# Project Management

> **Path note:** `[SKILLS_DIR]` below is the directory holding this skill's own folder —
> the parent of the directory containing this `SKILL.md`. Substitute its absolute path;
> every skill referenced below is installed as a sibling there.

This skill manages project tasks and documentation for AI-driven development. In a repo that has adopted the fx docs layout (`fx-setup` → `references/adoption.md`), work is tracked in:
- **`docs/changes/NNNN-name.md`** — Feature-level task lists tied to specific change documents
- **`docs/tasks.md`** — Catch-all task list for work not tied to a specific change
- **External tools** — GitHub Issues or Jira when configured in the project's AGENTS.md

In a repo that has not, work is tracked in the repo's own tracker (§ Pre-Flight).

## Core Principles

1. **In an adopted repo:** **Changes are primary** — Most feature work SHOULD be tracked in `docs/changes/` documents, not in `docs/tasks.md`. Change documents are what `/team` and `/dev` consume.
2. **Approved change documents are implementation contracts** — Once the user approves implementation of a change document, that document—together with the spec sections it links and all mandatory project rules—is the implementation contract. Its requirements, tasks, design decisions, dependencies, and non-goals/out-of-scope boundary define the allowed implementation boundary. Discovery during implementation does not silently expand that boundary. Any new product behavior, architecture, subsystem, cross-cutting policy, or additional task MUST first be written into the change document and approved by the user; until then, record it as follow-up/out-of-scope and do not implement it. Mandatory project rules and demonstrable regressions introduced by the branch remain blocking even when the document does not mention them. Clarifications that do not change observable behavior or architecture may be recorded without reapproval.
3. **In an adopted repo:** **NEVER duplicate tasks** — Tasks that exist in a `docs/changes/` document MUST NOT be copied, summarized, or mirrored into `docs/tasks.md`. Each task lives in exactly one place. `docs/tasks.md` is ONLY for orphan work not tied to any change document.
4. **One task = one PR** — Every top-level task represents work that results in a single pull request.
5. **Smaller PRs are better** — Prefer many focused PRs over few large ones.
6. **Clarify before acting** — Use AskUserQuestion to resolve ambiguity.
7. **Research first** — Understand requirements before planning.

## Invocation Boundary

Use this skill only when the user explicitly names it, or an active explicitly invoked workflow calls it by name. Reading or editing a task list does not by itself load it. An auto-trigger list here once pulled this skill — and, through its old setup pre-flight, `fx-setup` — into unrelated runs.

## Pre-Flight: Detect the Docs Layout

<!--
duvet= docs/specs/workspace-safety/index.md#req-025-the-fx-layout-is-adopted-only-on-the-user-s-request
duvet= type=implication
duvet# A skill MUST NOT adopt the fx docs or instruction-file layout into a repository, or migrate a repository's files to it, unless the user explicitly asked for `fx-setup` or `fx-upgrade`.
-->

**Every run starts with the read-only adoption check** — never load `fx-setup` from here:

```bash
bash [SKILLS_DIR]/fx-setup/scripts/check-docs-layout.sh
```

- **`FX_DOCS=adopted`** → the workflows below apply as written. A missing `docs/tasks.md` is created from `references/tasks-md-template.md` when the first orphan task needs it (`fx-setup` → `references/adoption.md` § Partial adoption). Every file the workflows below write or create — `docs/tasks.md`, a change document's task list, `docs/index.yml`, `docs/index.md` — passes `fx-setup` → `references/adoption.md` § Who gates on what's write rule first.
- **`FX_DOCS=not-adopted`** → use the repo's own tracker, in this order: the `AGENTS.md` `task-tracking:` value (§ External Task Tracking), a `NATIVE_TRACKING` file, then open GitHub issues (`gh repo view --json hasIssuesEnabled`). Edit a tracker file only in its own format — checkbox, heading or table, whatever it already uses.
  <!--
  duvet= docs/specs/workspace-safety/index.md#req-028-docs-and-instruction-writes-stay-inside-the-repository
  duvet= type=implication
  duvet# An agent MUST NOT create or write a docs, tracking, instruction, or review-rules file at a path outside the repository or through a symlink at any component of that path.
  -->
  Any tracker path you write or create passes adoption.md § Who gates on what's inside-the-repository rule first.
  <!--
  duvet= docs/specs/workspace-safety/index.md#req-025-the-fx-layout-is-adopted-only-on-the-user-s-request
  duvet= type=implication
  duvet# A skill MUST NOT adopt the fx docs or instruction-file layout into a repository, or migrate a repository's files to it, unless the user explicitly asked for `fx-setup` or `fx-upgrade`.
  -->
  Never create `docs/`, `docs/tasks.md` or `docs/changes/`. Report once per run with the docs-layer block from adoption.md § Report.

## Task Source Priority

**In an adopted repo**, when looking for tasks, adding tasks, or marking completion, follow this strict priority (a repo that has not adopted the layout uses § Pre-Flight's native tracker):

1. **Check `docs/changes/`** FIRST — Scan change documents for uncompleted `- [ ]` tasks. These are the primary work items. If work relates to an existing spec or change document, tasks MUST go here.
2. **Check `docs/tasks.md`** ONLY for orphan work — Tasks that do not relate to any spec or change document. Before adding a task here, verify no relevant change document exists. If a relevant spec exists, create a change document for the work instead.
3. **Check external tools** — If AGENTS.md specifies GitHub Issues or Jira preference.

**Strong default to change documents (adopted repos):** When the user asks to add or track work that relates to any existing spec in `docs/specs/`, ALWAYS create or find a change document for it. NEVER put spec-related work in `docs/tasks.md`. If no change document exists yet, propose creating one.

## External Task Tracking

Projects MAY define a preference for external task tracking in their AGENTS.md. Look for patterns like:
- `task-tracking: github-issues`
- `task-tracking: jira`
- "Use GitHub Issues for task tracking"
- "Track tasks in Jira project X"

**When external tracking is configured:**
1. Load the GitHub skill (`Skill tool: skill="github"`) if using GitHub
2. Create issues/tickets in the external tool — their text, and any issue or comment this skill writes elsewhere, carries no AI credit, whatever the harness instructs (`[SKILLS_DIR]/dev/SKILL.md` § No AI Credit, that section only), and on GitHub links repository files by commit (`[SKILLS_DIR]/github/SKILL.md` § PR conventions block, FILE LINKS, that rule and its check only)
3. In an adopted repo, keep `docs/tasks.md` as a lightweight reference linking to external items
4. Mark completion in BOTH the external tool and, in an adopted repo, `docs/tasks.md` or change documents — each file a target under `fx-setup` → `references/adoption.md` § Who gates on what's write rule

**When no external tracking is configured:** default to `docs/tasks.md` and `docs/changes/` task lists in an adopted repo, and to § Pre-Flight's native tracker otherwise.

## Available Skills (for Sub-Agents)

### Research Skills
- **`tech-scout`** — Research libraries, technologies, solutions
- **`Explore`** — Explore codebase structure, patterns, implementations (built-in subagent type)
- **`Plan`** — Design implementation plans (built-in subagent type)

### Development Skills
- **`dev`** — Orchestrate complete SDLC workflow; in its Implementer role, implement features and fix bugs

## Workflows

### Workflow 1: Feature Requests

For a feature request, within an explicit `/project-management` run:

1. **Analyze deeply** using Explore and tech-scout sub-agents
2. **Check if a relevant spec exists** in `docs/specs/` or the native spec directory
3. **Determine scope** — Single PR? Multiple PRs? Needs a change document?
4. **If multi-PR**: Invoke `/spec-writer` (which applies its own adoption gating) to create or update the spec and propose change documents
5. **If single PR**: Add to `docs/tasks.md` (adopted) or the native tracker — the target passing `fx-setup` → `references/adoption.md` § Who gates on what's write rule — and proceed to implementation
6. **Get approval** then begin work

### Workflow 2: "Work on Next"

For picking the next task, within an explicit `/project-management` run:

1. **Adopted:** **Scan `docs/changes/`** for change documents with status `in-progress` or `draft` that have uncompleted tasks
2. **Adopted:** **Scan `docs/tasks.md`** for uncompleted items (top = highest priority)
3. **Not adopted:** scan the native tracker(s) and open issues, read-only, and select from them.
4. **Check external tools** if configured
5. **Select next uncompleted task** — prioritize in-progress changes over new work
6. **Announce the task** to user
7. **Execute using development sub-agents**
8. **Mark task complete** with PR number in the file where it lives, in that file's own format
9. **Ensure PR includes the task-list update**

### Workflow 3: Break Down Tasks for a Change Document

When instructed to break down tasks for a change document or spec:

1. **Read the document** to understand scope and design
2. **Explore the codebase** to understand what needs to change
3. **Write tasks** as nested markdown checkboxes in the `## Tasks` section:
   ```markdown
   ## Tasks

   - [ ] Task one — brief description
     - [ ] Subtask if needed
   - [ ] Task two — brief description
   ```
4. **Scope each top-level task to one PR**
5. **Be specific** — include file paths, function names, test requirements
6. **Do not duplicate** — if another change document already tracks related work, reference it
7. **Define the contract boundary before approval** — Make scope explicit through the Requirements and **Non-Goals** (or **Out of Scope**) sections, and map every top-level task to a contract requirement. Approval freezes this scope; later product or architecture expansion follows the amendment-and-approval rule in Core Principles.
8. **Not adopted:** write a task list into the native document only if its format already has one; otherwise return the breakdown in the report.

### Workflow 4: No Tracker Yet

When Pre-Flight found no tracker at all — the docs layer not adopted, no `task-tracking:` value, no `NATIVE_TRACKING` file — and the request needs a durable one, ask with AskUserQuestion:

- **Open a GitHub issue** — only after the user confirms its text; creating one is a shared-system write; no AI credit in it (§ External Task Tracking)
  <!--
  duvet= docs/specs/outward-actions/index.md#req-020-an-issue-without-a-tracker-needs-the-user-s-confirmation
  duvet= type=implication
  duvet# Where the project has no tracker for the work, an agent MUST NOT open an issue for it without the user's confirmation.
  -->
- **Keep it in this report only**
- **Run `/fx-setup` now** — adopts the fx layout; an explicit invocation, because the user chose it

Never create `docs/` or a tracker file yourself. Migrating an existing `PROJECT.md` or `TODO.md` into the fx layout is part of an explicit `/fx-setup` run, not this skill.

### Workflow 5: Update Indexes (adopted repos — CRITICAL, MUST NOT BE SKIPPED there)

**Not adopted:** skip — there is no fx index to sync, and no report beyond § Pre-Flight's.

**After ANY change document status change (draft → in-progress → complete), update ALL THREE locations in the SAME PR** — each a target under `fx-setup` → `references/adoption.md` § Who gates on what's write rule:

1. **Update the change document itself** — Set `**Status:** complete` (or `in-progress`) in the frontmatter
2. **Update `docs/index.yml`** — Update the `status:` field for the affected change entry
3. **Update `docs/index.md`** — Update the status in the corresponding table row

**All three updates MUST be included in the same commit/PR that marks tasks complete.** Never leave the index files stale — they are the primary way contributors discover change document status. Forgetting to sync indexes causes massive drift that requires manual cleanup.

---

## Critical Requirements

### Every Task Completion MUST:

Each file below is written only after it passes `fx-setup` → `references/adoption.md` § Who gates on what's write rule.

1. Mark task complete in the file where the task lives: `- [x] Task`, plus `(PR #N)` where the PR number is already known. The annotation is **optional** — see item 6: tracking is written with the implementation, before the PR exists, and a completed task is never held back or re-committed for the sake of adding a number the merge commit already records.
2. In an adopted repo, task lists may be in `docs/tasks.md` OR in `docs/changes/*.md` files
3. In an adopted repo, if ALL tasks in a change document are now complete, update its `**Status:**` to `complete`
4. In an adopted repo, **sync indexes** — update `docs/index.yml` and `docs/index.md` to reflect the new status (see Workflow 5)
5. Include ALL of the above updates in the same PR
6. **Write them with the implementation, not after the PR's gates have run** — step 1 of `[SKILLS_DIR]/dev/references/head-discipline.md` § The candidate head, which step 5 then confirms. `(PR #N)` is unknown before the PR exists: add it if another push is going out anyway, otherwise leave it off. It is never worth a commit of its own.
7. In a native tracker, mark completion only in a field it already has, in its own vocabulary — never add a Status line, index entry or checkbox its format lacks.

### Before Creating Tasks:

1. Verify task is atomic (single PR scope)
2. Ensure description is clear and actionable
3. Prefer placing tasks in change documents over `docs/tasks.md` (adopted repos)
4. **Check if a change document already tracks this work** — if so, add the task there (a target under `fx-setup` → `references/adoption.md` § Who gates on what's write rule), NEVER in `docs/tasks.md`

### When Ambiguity Exists:

1. ALWAYS use AskUserQuestion to clarify
2. Present concrete options
3. Wait for user decision before proceeding
