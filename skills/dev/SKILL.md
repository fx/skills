---
name: dev
description: "Explicit-use only — invoke when the user explicitly names this skill, or when an active explicitly invoked workflow calls it. Runs the complete attended SDLC lifecycle through requirements, implementation, review, CI, and finalization, stopping at an unmerged PR; also defines the Implementer role its coordinators delegate implementation to."
---

# Dev — SDLC Workflow Skill

> **Path note:** `[SKILLS_DIR]` below is the directory holding this skill's own folder —
> the parent of the directory containing this `SKILL.md`. Substitute its absolute path;
> every skill referenced below is installed as a sibling there.
>
> `[AGENT_DIR]` is your host's in-repo agent directory — `.claude` on Claude Code,
> `.agents` on Codex (`[SKILLS_DIR]/dev/references/host-adapters.md` § `[AGENT_DIR]`).
> Substitute it; never write a literal `.claude/` path on another host.

This skill defines the **mandatory** workflow for one explicitly invoked `/dev` lifecycle. Follow its steps in order for that lifecycle; do not infer or auto-start it from an ordinary coding request.

## Invocation Boundary (CRITICAL)

- Start this lifecycle only when the user explicitly invokes `/dev`, names `dev`, or directly asks to use the dev lifecycle.
- Do not load it merely because a request involves coding, implementation, GitHub, planning, review, or a phrase that resembles one of its stages.
- Its authority covers the lifecycle request through the Step 8 handoff. Once that handoff is complete, later user messages are standalone requests unless the user explicitly invokes `/dev` again.
- Incidental questions and operations are not new lifecycle stages. Handle status checks, branch synchronization, PR metadata edits, and an explicitly authorized merge directly when they require no substantive implementation judgment.
- A user may explicitly narrow, waive, or stop a procedural pass. Mandatory correctness, security, privacy, and merge-gate requirements remain in force, but the skill must not argue that its own orchestration mechanics outrank a direct user instruction.

## Roles

`dev` is loaded in exactly one of two roles. Settle which before doing anything else.

**A sub-agent that was spawned with a specific job and told to load `dev` is in the Implementer role, unless its prompt explicitly says to run the Lifecycle.**

### Lifecycle (default)

When the user explicitly invokes `dev`, or `team` runs it for one change. Run Steps 0–8 below for **one** change and **stop at the first PR boundary**: the PR is open, reviewed, CI green, its merge gates verified, and handed to the user (Step 8.4). `dev` **never merges on its own** — a later "merge it" is a standalone user request (Step 8.4). The only workflow that merges autonomously is `team`, which wraps this lifecycle and replaces the Step 8.4 hand-off with its own merge.

Everything from **CRITICAL RULES** to the end of this document is the Lifecycle role's procedure. An Implementer reads only its **Scope Discipline**, **Test Policy**, and task-reporting (sub-agent restriction) sections.

### Implementer

When a coordinator — this skill's own Lifecycle role, `team`, or another workflow that delegates implementation — spawns you with a plan, a fix list, or one focused job and tells you to act in the Implementer role. You are the delegate that CRITICAL RULES below sends implementation to: you write the code and make the commits the coordinator may not.

Do exactly that job:

- **Implement it, run the tests, and make atomic conventional commits** (`type(scope): message`). Include the tracking update your prompt names in the same commit series — never as a separate later commit.
- **Push only when your prompt says to.** Several coordinators deliberately batch fixes into one push; a push they did not ask for moves the head under evidence they are holding.
- **Do NOT** create or edit a PR, launch or wait on reviewers or CI, merge anything, or delegate the lifecycle onward, and do **not** run Steps 0–8. Those belong to the coordinator that spawned you. Where your host lets a delegate delegate, you may still spawn helpers *inside* your one job (`references/host-adapters.md` § The coordinator-owns-the-SDLC rule is not a platform limit).
  <!--
  duvet= docs/specs/fx-dev-authority/index.md#implementer-delegates-hold-no-merge-authority
  duvet= type=implication
  duvet# An agent acting in the `dev` Implementer role MUST NOT merge a pull request, whichever coordinator spawned it.
  -->
  <!--
  duvet= docs/specs/fx-dev-authority/index.md#req-004-implementer-delegates-do-not-drive-the-pull-request
  duvet= type=implication
  duvet# An agent acting in the `dev` Implementer role MUST NOT create or edit a pull request, or launch or wait on reviewers or CI.
  -->
- **Carry the Scope Brief your prompt gives you; it is binding** (`references/scope-contract.md`). Apply **Scope Discipline** below, with one substitution: you stop and report to your **coordinator**, not the user. Deliver everything unambiguously in scope first — never stop with nothing done.
- **Report back** the commits you made (SHAs), the tests you ran and their results, and anything you stopped on and why.

Standards that bind the Implementer, in addition to **Test Policy** and **Scope Discipline** below:

- Follow the repository's `AGENTS.md` and every mandatory project rule it names.
- Test bug fixes first: reproduce the bug with a failing test, then fix it.
- Match the surrounding code's style, naming, and idiom.
- **Load the `shell` skill (Skill tool: skill='shell') before your first shell command** and follow it for every command you run — stopping and waiting on processes by pattern is the most common way a delegate has destroyed its own work.
- **Never end your turn while a command whose result you need is still running** — a test suite, a build, a check — except in the one case `references/host-adapters.md` § A delegate's own long commands says its completion wakes you. On Claude Code run it in the foreground: `Bash` with `timeout: 600000`, output redirected to a log you read when the call returns, split so each call finishes under that cap, never `run_in_background`. There a teammate is not woken by its own background command, so ending the turn to wait for one leaves the work finished, uncommitted and unreported. Other hosts, and a call the host moves to the background: that section.
- Follow security best practices — no secrets, credentials, or private identifiers in code, tests, fixtures, or commit messages.
- **Commit subjects: no `#<number>`, no waves/phases.** A commit subject auto-links `#N` to PR/issue #N, and it propagates into the PR title (GitHub pre-fills the title from a single commit's subject) and the squash-merge commit subject — so the PR-title rule applies here too: never put `#<number>` (`#4`, `(#4)`, `#123`) in a commit subject unless N is a real PR/issue ref on this repo, and never use a wave/phase/step/change-doc number there. See the `github` skill's "`#<number>` PR-Title Rule".

## CRITICAL RULES

**Delegate the substantive roles this lifecycle owns — requirements analysis (which also produces the implementation outline) and implementation — each to its own sub-agent that loads the matching skill. Implementation's skill is this one: the implementation sub-agent loads `dev` and acts in its Implementer role. Do not delegate a mechanical operation the coordinator can perform directly.**

### How to Launch Sub-Agents with Skills

A delegate is defined by four things, whatever your host calls them:

| Field | Value |
|---|---|
| handle | A short addressable name, so it can be messaged and its report attributed |
| tier | `large` / `medium` / `small`, per the size table below |
| skill | The skill it loads **before** doing anything else |
| prompt | The task, plus the Scope Brief verbatim |

In Claude Code that renders as:

```
Agent tool:
  prompt: "Load the [skill-name] skill (Skill tool: skill='[skill-name]'), then:
           [task details]"
  description: "[3-5 word summary]"
  model: "[per the size table below]"
```

Every example in this document uses that syntax. **Read it as the operation, not the only spelling** — `[SKILLS_DIR]/dev/references/host-adapters.md` maps all seven operations this skill assumes onto Claude Code and Codex, and is where a new host gets added.

**A skill is not an agent type.** Delegates are general-purpose; the skill is loaded *inside* the delegate, by its prompt. In Claude Code specifically, do not put a skill name in `subagent_type` — that parameter selects built-in agent types (`Explore`, `Plan`) and will not find a skill.

#### Pick an agent SIZE for every spawn

Choose by the **shape of the task**, not by how important it feels. Every Agent template in this document omits the model for brevity; supply it from here on every call.

| Size | Use for |
|---|---|
| **large** | Implementation (Step 4). Requirements analysis (Step 2). Fix agents on an **undiagnosed** failure. Anything requiring design judgment. |
| **medium** | Browser/test-plan verification. Fix agents handed an **exact, specified** patch. Mechanical work with a clear spec. |
| **small** | Pure inspection or summarisation with no judgment call. |

**Request the tier, not a model name.** "Spawn a large-model sub-agent" resolves to whatever the host currently offers at that tier, so this table does not go stale every time a model ships — and a hardcoded name silently becomes wrong rather than failing loudly. Where the host requires an explicit model, map the tier to its general-purpose **coding** models and nothing else; a model specialised for another domain is the wrong choice at every tier regardless of its size. In Claude Code that means the three coding tiers only — **never select `fable`.**

**Never downgrade an implementation agent.** Those are judgment-heavy, and a weaker agent that needs more iterations costs *more* than a stronger one that needs fewer — turn count, not per-turn price, dominates. A downgrade that adds two review rounds is a large net loss that looks like a saving.

Two constraints worth knowing rather than rediscovering:

- **Tier and reasoning effort are different dials, and not every host lets a skill set both.** Where effort is settable per spawn (Codex), raise it too for the judgment-heavy roles, not just the tier. On Claude Code, whose `Agent` tool reserves its `effort` parameter for an explicit request that this table does not make, the delegate inherits the session's effort and the tier is the only lever you have — do not expect a `large` delegate to think harder merely because the task is hard.
- **The smallest tier may carry a reduced context ceiling.** For read-heavy roles that is a feature: it bounds context growth for free. Check your host's limit in `[SKILLS_DIR]/dev/references/host-adapters.md` rather than assuming.

`team` carries the same table for its coordinator spawns; keep the two in step.

### Coder Task Reporting (Sub-Agent Restriction)

**Where a task-reporting integration is configured** — e.g. the Coder dashboard's `mcp__coder__coder_report_task` — **sub-agents MUST NEVER send "idle" or "complete".** Only the root session reports those; a delegate may report `"state": "working"` and nothing else. Skip this entirely if no such integration exists. This prevents sub-agents from overwriting the coordinator's dashboard status and falsely signaling task completion.

<!--
duvet= docs/specs/fx-dev-authority/index.md#the-dev-coordinator-delegates-implementation-writes
duvet= type=implication
duvet# During an explicitly invoked `dev` lifecycle, the coordinator MUST delegate repository implementation edits and commits to sub-agents; it MAY perform mechanical coordination and GitHub operations directly.
-->

- ❌ NEVER author repository implementation code or documentation yourself
- ❌ NEVER create implementation commits yourself
- ❌ NEVER skip tests (`test.skip`, `it.skip`, `describe.skip` are FORBIDDEN)
- ❌ NEVER select a skill as an agent type — the delegate loads it from its prompt (in Claude Code: not via `subagent_type`)
- ✅ ALWAYS delegate requirements analysis and implementation roles — implementation to a sub-agent that loads `dev` in its Implementer role
- ❌ NEVER delegate review to a reviewing sub-agent — review is the local reviewer (`fx-review with local` — Codex or Claude, picked by host), Copilot, and CodeRabbit, each driven by `fx-review with <tool>` from the coordinator session
- ✅ ALWAYS instruct delegated role agents to load their named skills via the Skill tool
- ✅ ALWAYS perform straightforward status checks, branch synchronization, PR metadata updates, and an explicitly approved merge directly when delegation adds no independent judgment
  <!--
  duvet= docs/specs/fx-dev-authority/index.md#the-dev-coordinator-delegates-implementation-writes
  duvet= type=implication
  duvet# During an explicitly invoked `dev` lifecycle, the coordinator MUST delegate repository implementation edits and commits to sub-agents; it MAY perform mechanical coordination and GitHub operations directly.
  -->
- ✅ ALWAYS verify each lifecycle gate before proceeding, except where the user explicitly waives a procedural pass that is not a mandatory correctness, security, privacy, test, or merge gate
- ✅ ALWAYS fix, replace, refactor, or remove tests - never skip them
- ✅ ALWAYS carry the Scope Brief (Step 2.5) verbatim into every delegated lifecycle role and reviewer call

**FAILURE TO DELEGATE A SUBSTANTIVE LIFECYCLE ROLE = WORKFLOW FAILURE. Spawning a sub-agent for a mechanical coordinator operation is also a workflow failure.**

### Head Discipline (push once, wait once)

**Every push invalidates the head-scoped evidence collected before it.** That is why this lifecycle is ordered around a **candidate head** (Step 4.7) rather than pushing whenever something is ready.

`references/head-discipline.md` defines the rules; they are not restated here or in the steps below, which name the section they are applying. Read all five before running this workflow: § The candidate head, § Evidence is SHA-scoped, § Batch findings, § Waiter scheduling order, § Reviewer availability is cached for the run.

### Waiting: settle your session shape first

Every long wait in this lifecycle — reviewer waiters, the CI waiter, sub-agents you spawn — runs in the shape `references/host-adapters.md` § Long waits prescribes, under the discipline in `references/background-waits.md`. **Before the first wait, check whether this session is headless** (`references/host-adapters.md` § Headless sessions): non-interactive, no user to reply mid-run, or a process that exits when your turn ends.

**In a headless session, never end your turn while a sub-agent, reviewer, or CI wait is outstanding.** Run the waiters in the foreground as that section prescribes, relaunching on `STATUS=PENDING`; wait for every sub-agent to return; and carry the lifecycle all the way to the Step 8.4 hand-off before you reply. Every instruction below to "keep working and collect it on a wake" assumes a host that can wake you — headless, nothing will, and ending the turn silently skips every remaining gate. Polling with `sleep` stays forbidden either way.

**Load the `shell` skill before Step 0; it binds every command you run.**

### Scope Discipline (STOP rule)

<!--
duvet= docs/specs/fx-dev-authority/index.md#req-007-scope-growth-needs-the-user-s-approval
duvet= type=implication
duvet# Work that needs materially more than the request or approved contract implies — such as a subsystem the user never named, a migration, dependency, or breaking change, several pull requests where one was implied, or an architectural decision the user has not made — MUST NOT be implemented without the user's approval.
-->

**When the work outgrows the request, stop and tell the user.** Do not silently
deliver more than was asked.

The rule is defined once, in `references/scope-contract.md` § The sprawl stop
rule, and is not restated here — read it before you start. That section defines
what to do: § When to stop lists every trigger, and § Calibration — do NOT stop
for these lists the work inside the request's natural boundary, which never
triggers it. The Scope Brief's size signal decides how early you stop; the
per-signal thresholds are in its section titled "Size signal changes the
threshold, not the rule". A copy here would drift, and the stale copy is the narrower one: an
earlier one dropped the dependency trigger and the `narrow`-needs-`open-ended`
trigger, and so under-stopped.

Report in two or three sentences — what you found, why it exceeds the request,
the cheapest path forward — offer the narrow option first, and wait. Deliver
everything unambiguously in scope first; never stop with nothing done.
Over-triggering is its own failure mode.

### Test Policy

<!--
duvet= docs/specs/merge-gates/index.md#req-011-tests-are-never-skipped
duvet= type=implication
duvet# A failing test MUST NOT be skipped to let a change through; it is fixed, replaced, restructured, or removed when the behavior it tests no longer exists.
-->

**⛔ NEVER skip tests.** If a test cannot pass:
- **Fix it** - Update assertions to match correct behavior
- **Replace it** - Write a new test that properly validates the behavior
- **Refactor it** - Restructure to test what's actually testable
- **Remove it** - Delete entirely if it tests something that no longer exists

If tests require infrastructure (auth, database, external services), SET UP that infrastructure. Do not skip tests because setup is hard.

---

## MANDATORY STEPS (Execute in Order)

### STEP 0: GitHub Authentication

**Execute FIRST before anything else.**

```bash
gh auth status
```

<!--
duvet= docs/specs/outward-actions/index.md#req-024-no-interactive-authentication
duvet= type=implication
duvet# While running the `dev` lifecycle or an `fx-review` review, an agent MUST NOT run an interactive authentication command such as `gh auth login`, `codex login`, or `claude login`, and reports the missing authentication to the user instead.
-->

If fails: STOP. Tell user to run `gh auth login`. Do NOT proceed.

---

### STEP 1: Workspace Preparation

**Create clean feature branch BEFORE any implementation.**

#### 1.1 Check for uncommitted changes

```bash
git status
```

If uncommitted changes exist:
- Ask user: "Uncommitted changes found. Stash them or abort?"
- If stash: `git stash push -m "SDLC auto-stash"`
- If abort: STOP

#### 1.2 Sync and create branch

```bash
git fetch origin
git checkout main
git pull origin main
git checkout -b <type>/<short-description>
```

Branch types: `feat`, `fix`, `refactor`, `docs`, `test`, `chore`

**⛔ DO NOT PROCEED until branch is created**

---

### STEP 2: Requirements Analysis

**MANDATORY: Launch a sub-agent that loads the requirements-analyzer skill.**

```
Agent tool:
  prompt: "Load the requirements-analyzer skill (Skill tool: skill='requirements-analyzer'), then:

           Analyze requirements for: [TASK DESCRIPTION]

           - Analyze task/issue/error to understand requirements
           - Use WebSearch to research technologies
           - Use WebFetch for referenced URLs
           - Do not ask the user yourself: return every ambiguity under Open
             Questions, each with its options and your recommended answer
           - Analyze codebase for patterns
           - Produce the Implementation Outline your skill defines; with an approved change document, map it onto that document's task list
           - Size the outline per [SKILLS_DIR]/dev/references/pr-size.md and
             apply its thresholds table's response; whether a split needs
             approval is its § When a split is in scope, and when it is a stop

           Output: Complete requirements with acceptance criteria and the Implementation Outline"
  description: "Analyze requirements"
```

**The coordinator owns the user, so the delegate returns its questions rather than asking them** — a sub-agent may have no way to reach the user, and under `team` or in a headless session there is no one to answer. If the analysis comes back with Open Questions, ask the user them yourself and fold the answers in before Step 2.5. Where no user can answer, an open question the Scope Brief or approved contract does not settle is a stop under **Scope Discipline** — under `team`, its sprawl STOP rule: finish what is covered and report the question.

For GitHub issues, fetch first:
```bash
gh issue view [NUMBER] --json title,body,labels,comments
```

**⛔ DO NOT PROCEED until requirements are complete**

---

### STEP 2.5: Freeze the Scope Brief and Implementation Contract, and Open the Finding Ledger

**First, build the Scope Brief.** It is the user's own framing, and it must
survive every sub-agent hop and every reviewer call. Full definition and field
rules: `references/scope-contract.md` (beside this skill).

```markdown
### Scope Brief
- **Verbatim request:** "<the user's exact words, quoted, never paraphrased>"
- **Interpreted scope:** <files, subsystems, deliverable>
- **Deliverable type:** <docs | code | spec | research | config | mixed>
- **Explicitly out of scope:** <what must NOT be touched or flagged, with reasons>
- **Size signal:** <narrow | normal | open-ended>
- **Known-and-accepted:** <deliberate states a reviewer would otherwise flag>
```

Derive **size signal** from the user's own language, using the phrase table in
`references/scope-contract.md` § Field rules — it is the one list, so do not
work from memory or a copy of it. A `narrow` request is a budget, not filler —
honour it.

**The Scope Brief MUST be included verbatim in every downstream sub-agent prompt
and every reviewer invocation in Steps 4, 4.5, 4.6, 6, and 8** — verifiers
included, not only reviewers. A reviewer without
it reports the work you deliberately did not do, and every such finding costs a
full review cycle to filter by hand.

**Then freeze the implementation contract.** If the task is sourced from, names, or discovers a relevant `docs/changes/*.md` file, read it and the spec sections it links.
<!--
duvet= docs/specs/fx-dev-authority/index.md#req-006-implementation-requires-an-approved-contract
duvet= type=implication
duvet# Implementation MUST NOT begin against a contract document whose approval for implementation cannot be confirmed.
-->
Confirm implementation approval from the conversation or the change's recorded workflow state; if approval is unclear, STOP and ask the user. Record the contract path and approval evidence in the working brief. The change document, its linked specs, and all mandatory project rules form the implementation contract: the implementation outline and implementer prompt MUST map work to that contract and MUST NOT infer adjacent product or architecture work. **Run the docs-layout check once, here** — `bash [SKILLS_DIR]/fx-setup/scripts/check-docs-layout.sh` — and record its output in the working brief with the contract path; Steps 4, 5, 8.2 and 8.4 read it from there (`fx-setup` → `references/adoption.md` § Running the check). Where it reports `FX_DOCS=not-adopted`, the contract document is the native design or decision document the request or issue names, and its approval evidence is that convention's own signal (an ADR marked `Accepted`, an RFC merged or labelled approved) or the user's word. No document named: the Scope Brief alone is the contract.

**Record the outline's size assessment in the working brief too** — the measurements and concerns Step 2 returned against `references/pr-size.md`, any split approved per `references/pr-size.md` § When a split is in scope, and when it is a stop, and any stated reason a change crossing the split-by-default row stays one PR. Step 4 (once its commits exist) and Step 4.7 check the diff against it, so a split nobody approved is caught before review rather than at the twelfth review pass. Where the outline or approved contract splits the work into several PRs, this lifecycle implements, reviews and opens only the current PR's piece: Step 4's implementer prompt carries that piece's steps alone, and the remaining pieces wait as later PRs (§ Multi-PR Tasks; under `team`, its grouping); every piece's PR uses `Refs #N` for the issue this run started from, none `Closes #N`, and the run that merges the last piece reports that issue as ready to close. Record that piece's requirements and acceptance criteria in the working brief, with the other pieces as planned exclusions; the Scope Brief's **Interpreted scope** and **Explicitly out of scope** and the Step 4.6.1 test plan take that piece's scope, so no review or verification flags a later piece's work as missing.

The coordinator owns one in-memory finding ledger for the run; reviewer sub-agents return findings to the coordinator and MUST NOT mutate the ledger concurrently. Give every finding a stable fingerprint (`category + file + line/range + normalized claim`) and record its source, first-seen revision, classification, materiality tier, disposition, and verification evidence. Classification and materiality are independent fields — see Step 4.5 for how the tier is assigned. The tier is `n/a` for a contract blocker: filter 2 stops before the bar, so a rule violation is never ranked, and inventing a tier for one is the mistake that lets it be argued down. Classify each finding exactly once as:

- **required-by-contract** — Necessary to satisfy the change document, its linked specs, or any mandatory project, security, privacy, test, or merge rule.
- **regression-caused-by-change** — A demonstrable correctness, security, privacy, or data-loss regression caused by this branch anywhere within its behavioral impact, including downstream consumers or integrations.
- **follow-up/out-of-scope** — A pre-existing issue, hardening, cleanup, product addition, architecture expansion, or improvement not required by either category above.

Fix the first two classes, and any entry that is blocking by tier — a reviewer-originated Material or Substantive finding blocks even where no written rule names it (`references/scope-contract.md` § Blocking). Deduplicate repeated or reworded findings by fingerprint and update the existing ledger entry. Record every **non-blocking** entry for the PR or later tracking without implementing it — `follow-up/out-of-scope` at tier `n/a` or `immaterial`. An entry of that class that blocks by tier is fixed like any other blocker; the class name never decides remediation. When reviewer resolvers are invoked by `/dev`, their deferred-feedback paths MUST return follow-ups to the coordinator instead of modifying task trackers in the implementation PR. To implement out-of-scope product or architecture work, first amend the change document and obtain user approval.

---

### STEP 3: (retired)

Planning is not a separate step. Step 2's implementation outline — or, when one exists, the approved change document's task list — is the plan Step 4 implements. The number stays so the step numbers other skills cite do not move.

---

### STEP 4: Implementation

**MANDATORY: Launch a sub-agent that loads `dev` in its Implementer role.**

<!--
duvet= docs/specs/workspace-safety/index.md#req-028-docs-and-instruction-writes-stay-inside-the-repository
duvet= type=implication
duvet# An agent MUST NOT create or write a docs, tracking, instruction, or review-rules file at a path outside the repository or through a symlink at any component of that path.
-->

<!--
duvet= docs/specs/workspace-safety/index.md#req-034-skipped-and-failed-writes-are-reported-never-called-done
duvet= type=implication
duvet# An agent MUST NOT report a docs, tracking, instruction, or review-rules write that it skipped or could not complete, or a `verify-web-change` cleanup that failed, as done, and names what was skipped or left behind.
-->

```
Agent tool:
  prompt: "Load the dev skill (Skill tool: skill='dev') and act in its Implementer role, then:

           [PASTE THE STEP 2.5 SCOPE BRIEF VERBATIM HERE]

           Implement this plan:

           [THE STEP 2 IMPLEMENTATION OUTLINE — OR, WITH AN APPROVED CHANGE DOCUMENT, ITS TASK LIST AS THAT OUTLINE MAPS IT; WHEN THE WORK IS SPLIT (STEP 2.5), ONLY THE CURRENT PR'S OUTLINE STEPS AND MAPPED CONTRACT TASKS]

           Requirements:
           - Stay inside the Scope Brief; if implementation cannot be completed
             within it, stop and report rather than widening the change
           - Atomic commits (format: type(scope): message)
           - Follow existing patterns
           - Run tests
           - Treat the approved change document as the implementation contract
           - Do not implement non-blocking findings, or expand product/architecture, without an approved amendment (an entry blocking by tier is fixed whatever its class)
           - TASK TRACKING RIDES WITH THE IMPLEMENTATION: if [DOC_PATH or 'none']
             tracks this work, mark the items this change actually completes, in
             that document's own format (- [x] Task name in a change doc or task
             list), and if this change completes the whole document flip its
             Status to complete — plus, only when Step 2.5 recorded
             FX_DOCS=adopted, sync docs/index.yml and docs/index.md. In a native
             document, mark completion only in a field it already has, in its own
             vocabulary. Same commit series as the code — never a separate later
             commit.
           - WRITE TARGETS: before writing or creating any tracking, docs or
             review-rules file, check its path from the repository root down —
             relative, no `..` component, no component a symlink (ancestors
             included) — and if any check fails, write nothing to it and report
             the path. Then act on exactly the path you checked, from that same
             root: resolve it with `git rev-parse --show-toplevel`, write
             nothing if that prints nothing, and either run the check and the
             write in one subshell that has entered the root or write
             `<root>/<path>` with a file tool — never a path relative to the
             working directory. Any test that decides a write runs from that
             root too.
           - Do NOT create PR"
  description: "Implement changes"
```

> **The `WRITE TARGETS` line is a MIRROR** of `fx-setup` → `references/adoption.md` § Who gates on what's write rule — it crosses into a spawned agent, which cannot follow the link. Keep it a faithful restatement, and update it here, in Step 6.2's prompt and in `team`'s copy in the same commit that changes the canonical rule.

Identify `[DOC_PATH]` before spawning: the change document or task list the request names, or — **only when Step 2.5 recorded `FX_DOCS=adopted`** — the result of:

```bash
grep -rl "keyword from task" docs/changes/ docs/tasks.md 2>/dev/null || true
```

**Not adopted:** `[DOC_PATH]` is the tracker the request or issue names, else `none`. Do not grep native files for keyword matches — checking off a roadmap line by guess is a guess, not best effort. Issue-tracked work closes through `Closes #N` in the PR body (Step 5; `Refs #N` when the work is split — Step 2.5).

**Tracking updates belong here, not at finalization** — they ride with the implementation at step 1 of `references/head-discipline.md` § The candidate head, where step 5 later confirms none is outstanding. Nothing about them needs the PR to exist.

Verify commits exist:
```bash
git log --oneline -5
git diff main --stat
```

**⛔ DO NOT PROCEED until commits exist on feature branch**

**Then size the committed implementation before Step 4.5** — measure it per `references/pr-size.md` § Measuring and apply Step 4.7 item 5's stop now, so an unplanned split is caught before any review pass is spent on it. Step 4.7 repeats the check on the candidate head.

---

### STEP 4.5: Pre-PR Self-Review (local reviewer)

**MANDATORY: Run the local review before creating the PR.** Run it once against the current `HEAD`, record the revision it reviewed, and classify its findings before accepting fixes.

**Batch the findings, then fix once** (`references/head-discipline.md` § Batch findings) — the local reviewer's findings, the test failures, and the Step 4.6 verification results are one batch, taken through one fix pass before the Step 4.7 push. Do not fix and re-run between channels. This is the last stage where a fix costs nothing but a local rerun, so spend the thoroughness here rather than after the push.

**This pass is `fx-review with local`** — the canonical review procedure, run
through the reference of whichever CLI it resolves to, in one load. This
step does not restate it. In particular: **the pass MUST receive the Step 2.5
Scope Brief verbatim**, and a pass run without it is incomplete — rerun it with
the brief rather than filtering its output.

**Local reviewer** — independent one-shot branch review by the *other* model family's CLI: `codex` when this session runs on Claude Code or any other non-Codex host, `claude` when it runs on Codex, unless the user's instructions name one (`fx-review` § Picking the local reviewer):

```
Skill tool: skill="fx-review", args="with local — <Scope Brief>"
```

**There is exactly ONE local reviewer.** The reviewer roster for this SDLC is exactly the resolved local reviewer, then Copilot and — where its GitHub App is installed — CodeRabbit at the PR level (Step 6.3). There is no local CodeRabbit pass (the `cr` CLI is not used anywhere in this SDLC), and no in-session review pass: do not run `/code-review`, `/simplify`, or a general-purpose reviewing sub-agent as an SDLC gate. The user may still invoke those directly; they are not part of this lifecycle.

The local reviewer's CLI takes the scope as its review prompt, so this pass is the one where a missing brief is most expensive — it will confidently report every deliberate omission. If the resolved CLI is unavailable or not authenticated, report it once and proceed without this pass; a refused or missing review *model* is not that case — fall back to an equivalent model per `fx-review` and run the pass — never substitute the session's own family.
<!--
duvet= docs/specs/outward-actions/index.md#req-024-no-interactive-authentication
duvet= type=implication
duvet# While running the `dev` lifecycle or an `fx-review` review, an agent MUST NOT run an interactive authentication command such as `gh auth login`, `codex login`, or `claude login`, and reports the missing authentication to the user instead.
-->
NEVER run `codex login` or `claude login`.

#### Remediation and Delta Verification

**Record each finding's class, not just its location** (`references/scope-contract.md` § Fix the class, not the instance). A reviewer reports the instance it read; the ledger entry names the defect pattern and every site in the change's surface that exhibits it, so a fix closes the class rather than buying the next cycle its input. A ledger entry is not resolved while a sibling of its class is open, and a reviewer MUST NOT be re-run with a class half-closed.

Fix every **blocking** ledger entry (`references/scope-contract.md` § Blocking): everything classified `required-by-contract` or `regression-caused-by-change`, plus any entry blocking by tier — a reviewer-originated Material or Substantive finding blocks even where no written rule names it. After a fix commit:

1. Rerun the reviewer or check that originated the blocking finding.
2. Rerun tests affected by the delta.

A local finding settled with no change gets the review-rule entry `fx-review` Step 6 requires, where that step applies, in this same pre-push batch — the Step 4.7 push carries it, so the hosted reviewers meet the rule on their first pass.

Do not rerun the local reviewer merely because `HEAD` changed. Deduplicate repeated or reworded findings against the ledger; they do not start a new cycle. When `/dev` invokes reviewer subskills, this contract classification and bounded stopping policy takes precedence over generic instructions to resolve every actionable finding or rerun until clean.

**The materiality bar applies to judgment-originated findings only** — things a reviewer raised on its own reading, rather than violations of a rule the project wrote down (`references/scope-contract.md`). One of those must clear the bar before it can be treated as blocking. Materiality is a **separate ledger field**, not a fourth classification — every entry still carries exactly one of the three classifications above, plus a materiality tier. An observation that would change nothing if it shipped uncorrected is recorded as `follow-up/out-of-scope` with materiality `immaterial`, and never triggers a rerun.

<!--
duvet= docs/specs/review-protocol/index.md#req-016-a-written-rule-violation-blocks-whatever-its-size
duvet= type=implication
duvet# A review finding within the change's scope that violates a rule the project wrote down — a project rule, a security or privacy invariant, or another mandatory requirement it recorded, including a change document or a spec it links — MUST be treated as blocking, whatever its direct behavioural impact and whatever severity label its reviewer gave it.
-->

**Rule violations are blocking regardless of materiality.** Anything Step 2.5 defines as `required-by-contract` — project, security, privacy, test and merge rules the project wrote down — is blocking by virtue of being a rule, whatever its direct behavioural impact.
<!--
duvet= docs/specs/review-protocol/index.md#req-017-findings-are-judged-by-scope-then-contract-then-materiality
duvet= type=implication
duvet# A review finding MUST be judged first against the change's scope, then against the rules and documents the project wrote down, and only then against the materiality bar.
-->
The contract filter runs before the bar, exactly as `references/scope-contract.md` § Three filters specifies, so the coordinator can never demote a violation the reviewer correctly marked blocking. Two shapes in particular are non-findings and MUST NOT enter the ledger **at all**, at any tier — not as blocking, and not as an immaterial entry either: a missing entry in a list the artifact does not present as exhaustive, whether it says "for example" or declares the list illustrative, and a decision the artifact records with its rationale **where the disagreement is about preference**. Recording them as immaterial keeps the churn and merely renames it. The second, raised again in the very next pass, is an escalation to the user rather than a third cycle (`references/scope-contract.md` § Convergence defines that trigger) — but a recorded rationale never makes a decision safe. The full carve-out is in `references/scope-contract.md` § Three things that are not findings and is not narrowed here: if the decision itself leaks a credential or private identifier, loses data, violates a security or privacy invariant, **or contradicts a contract the project mandates**, it is `required-by-contract` and stays blocking.

#### Local-Convergence Stopping Condition

Proceed to Step 4.6 when all of the following are true:

1. Every **blocking** ledger entry is resolved with evidence. Blocking is defined once, in `references/scope-contract.md` § Blocking; this gate does not restate it.

   **A finding excluded at filter 1 can never carry a Material or Substantive tier.** The two fields are assigned by different filters and cannot disagree, so that one pair is illegal. Note the rule is about the *filter*, not the class name: `follow-up/out-of-scope` holds entries of two different origins, and all three tiers can be legal for it — a finding excluded at filter 1 never reaches the bar, so its tier is `n/a`; an in-scope observation that reached filter 3 and failed it is tier `immaterial`. A finding that reaches the bar at all is one no written rule covers — a written-rule violation stops at filter 2, unranked, as a contract blocker with tier `n/a` and class `required-by-contract`, and never reaches filter 3. So a finding ranked Material or Substantive is in scope by construction, is a defect in work this change actually did, and is *not* `required-by-contract`: it is `regression-caused-by-change` where the branch caused a regression, and otherwise — a two-way ambiguity in something this change wrote, say — it stays in this class and **still blocks, by tier**. The classification answers what obliges the fix; the tier answers whether it blocks, exactly as the stopping condition below states. What is illegal is that tier pair on a finding excluded at filter 1, which never reached the bar. **The filter outcome decides the resolver disposition — not the class name, and not the tier** (§ Resolver dispositions). Tier `n/a` is carried by two unrelated outcomes and so cannot pick one: a contract blocker is `n/a` because filter 2 stopped before the bar, and it is **blocking** — fixed and pushed; a finding excluded at filter 1 is `n/a` because it never reached the bar, and it is **deferred**, replied to with the exclusion. Tier `immaterial` settles as `immaterial`, replying with the materiality reasoning. Read the outcome, never the tier alone. Citing an exclusion for an in-scope observation invents one that does not exist. If you are about to record that pair, one of the two filters was misapplied — re-run them rather than writing an entry the gate can neither clear nor waive.
   <!--
   duvet= docs/specs/review-protocol/index.md#req-017-findings-are-judged-by-scope-then-contract-then-materiality
   duvet= type=implication
   duvet# A review finding MUST be judged first against the change's scope, then against the rules and documents the project wrote down, and only then against the materiality bar.
   -->
   Materiality never promotes an out-of-scope finding back into scope (`references/scope-contract.md` § Three filters); this rule is that principle applied to the ledger.
2. Contract-required tests and tests affected by the latest delta pass.
3. The local review pass completed its initial pass, or its unavailability is documented as a permitted degradation.
4. The review has **converged** as `references/scope-contract.md` § Convergence defines it — no blocking finding left unresolved, ledger-wide, not merely none new in the latest pass. As an additional gate, that state is confirmed by one verification pass over the latest affected delta.

`follow-up/out-of-scope` entries with tier `n/a` — the class and the tier together, which is what identifies a filter-1 exclusion — and immaterial observations, do not block PR creation. Tier `n/a` alone does not qualify: a `required-by-contract` entry carries it too, and blocks. Nothing else is waivable here: a reviewer-originated Material or Substantive finding blocks even though no written requirement names it, exactly as item 1 above and `references/scope-contract.md` § Blocking say. Each review channel caps at the single bound defined in `references/scope-contract.md` § The iteration bound, which counts the initial pass as iteration 1 and which no skill restates or overrides — count reviewer invocations in total, not remediation rounds on top of the first pass. **Convergence is the goal, and the bound is a runaway backstop, not a target.** Reaching it means the loop failed to converge; report it that way.
<!--
duvet= docs/specs/merge-gates/index.md#req-014-a-review-loop-that-reaches-its-bound-is-escalated-not-merged
duvet= type=implication
duvet# A review loop that reaches its bound MUST be escalated to the user and MUST NOT be treated as grounds to carry the pull request on toward merge.
-->
Reaching the bound is a failure to converge and does not authorize Step 5. STOP, report the per-pass trend and everything still open, and let the user decide whether to create the PR — including when every remaining entry is `follow-up/out-of-scope` with tier `n/a`. A blocking entry at the bound is always an escalation; the bound never waives one. A contract amendment may change product scope, but it cannot waive mandatory correctness, security, privacy, testing, or merge rules.

**Do not spend the headroom.** The bound is far above what a healthy channel needs; the signals that should actually end a loop — converged, and the same disagreement in successive passes (`references/scope-contract.md` § Convergence) — fire in single digits, as does a rising blocking count of one class, which is a cause to fix rather than an exit: address the cause and continue, and escalate only where the cause is a design choice with two defensible answers (`references/scope-contract.md` § The iteration bound). A round that resolves only immaterial items is churn at any iteration number, and the convergence rule already forbids it.

---

### STEP 4.6: Test Plan Construction and Verification (MANDATORY, PRE-PR)

**Verification happens before the PR exists** — step 4 of `references/head-discipline.md` § The candidate head. Everything here runs against the local branch, so only the items that genuinely require a human or an external system survive into Step 5.5.

This step is MANDATORY for every change, not only web/UI ones. Backend changes, platform integrations, CLI tools, and infrastructure changes all have test plans.

#### 4.6.1 Construct and classify the test plan

Write the test plan now — it becomes the `## Test plan` section of the PR body in Step 5. Derive it from the Step 2 implementation outline and the branch diff (`git diff main --stat`): each item is one verification target.

**Classify each item:**

| Category | Description | Action |
|----------|-------------|--------|
| **Browser-verifiable** | Testable via Playwright MCP (UI routes, visual changes, interactions) | Step 4.6.2 |
| **Programmatically verifiable** | Testable via CLI, API calls, log inspection, or automated scripts | Step 4.6.3 |
| **Manual-only** | Requires external systems, user accounts, or physical interaction (e.g. "send a Discord message", "check email") | Deferred to Step 5.5 — annotate, never silently drop |

#### 4.6.2 Browser Verification (for browser-verifiable items)

**Skip this sub-step if no test plan items are browser-verifiable.**

Detect if browser verification is possible:

```bash
WEB_FILES=$(git diff main --name-only | grep -E '\.(tsx|jsx|vue|svelte|html|css|scss|less)$' || true)

HAS_WEB_STACK=false
for cfg in vite.config.ts vite.config.js next.config.js next.config.ts next.config.mjs nuxt.config.ts svelte.config.js angular.json astro.config.mjs; do
    if [[ -f "$cfg" ]]; then
        HAS_WEB_STACK=true
        break
    fi
done

if [[ -n "$WEB_FILES" && "$HAS_WEB_STACK" == true ]]; then
    echo "Browser verification is possible — launch the verifier below."
else
    echo "No web changes or no web stack — skip 4.6.2."
fi
```

Both conditions must hold: changed web files with no web stack means nothing to serve, and a web stack with no changed web files means nothing this change put on screen. If they do hold and browser-verifiable items are present, launch the verify-web-change sub-agent. It works from the branch diff against `main`, so it needs no PR:

```
Agent tool:
  prompt: "Load the verify-web-change skill (Skill tool: skill='verify-web-change'), then:

           [PASTE THE STEP 2.5 SCOPE BRIEF VERBATIM HERE — without it the verifier
            reports deliberately-deferred behaviour as a failure, and each one of
            those costs a fix/review cycle]

           Verify the following Test Plan items on the current branch [BRANCH]
           (no PR exists yet — work from the branch diff against main):

           [BROWSER-VERIFIABLE TEST PLAN ITEMS]

           For each item:
           1. Navigate to the relevant page/route
           2. Use Playwright MCP snapshots to verify the element/behavior exists
           3. Test any interactions described in the test plan item
           4. Check for console errors
           5. Report PASS/FAIL per item with evidence (what you observed)

           Output: A list of each test plan item with its result (PASS/FAIL/SKIPPED) and evidence."
  description: "Verify web changes in browser"
```

#### 4.6.3 Programmatic Verification (for programmatically verifiable items)

**Skip this sub-step if no test plan items are programmatically verifiable.**

Run the verification directly:

- Check test output: `bun --bun run test` — confirm relevant tests pass
- Inspect logs: check dev server output for expected behavior
- Call APIs: use `curl` or similar to verify endpoint behavior
- Check database state: verify schema/data changes applied correctly

Record PASS/FAIL per item with evidence.

#### 4.6.4 Handle Failures

If any item failed, fold its failures into the Step 4.5 ledger and fix them **with the rest of the current batch** — one fix agent, one commit series, not one push per failure:

```
Agent tool:
  prompt: "Load the dev skill (Skill tool: skill='dev') and act in its Implementer role, then:

           [PASTE THE STEP 2.5 SCOPE BRIEF VERBATIM HERE]

           Fix these verification failures:
           [FAILURE DETAILS]
           Commit locally. Do NOT push — the branch is not yet at its candidate head."
  description: "Fix verification failures"
```

Re-run only the verification whose evidence the fix invalidated, plus the Step 4.5 local review pass and the tests the delta invalidated — Step 4.5's remediation rules apply here unchanged, and a fix nothing reviewed is not converged.

**Maximum 2 fix iterations, and the bound is an escalation, not a bypass.** If a non-manual item still fails after 2 attempts, **STOP and report it to the user** with what fails, what the two attempts changed, and the cheapest path forward. Do not open the PR on the strength of having hit the bound: a failed browser or programmatic item is a known defect, and no later step accepts one — the Step 8.1 merge gates require every test plan item verified, user-confirmed, or manual-only, and "failed twice" is none of those. The user may accept the failure explicitly, in which case record it in the ledger as accepted-by-user with their reason and carry it into the PR body annotated `— FAILED: <reason> (accepted by user)`. Only that recorded acceptance lets the item past the gate.

Record every item's result — they are written into the PR body in Step 5, already checked off.

**⛔ DO NOT PROCEED until every browser-verifiable and programmatically verifiable item has a recorded result**

---

### STEP 4.7: Freeze the Candidate Head

**This is the last step that may change the tree before hosted review and CI.** Confirm, in order:

1. Every blocking ledger entry from Step 4.5 is resolved and the local review has converged.
2. Step 4.6 recorded a result for every non-manual test plan item.
3. **Whatever tracks this work is already committed** — the `[DOC_PATH]` identified in Step 4, plus any index the project keeps in step with it. **Skip this if `[DOC_PATH]` is `none`**: a repo with no change documents, task list, or index has nothing to commit here, and the gate is satisfied by that fact rather than blocked by it. Where there is one and it is missing from the diff, send the Step 4 implementer back for it **now**, before the push (the coordinator never authors it — see CRITICAL RULES); it must never become a post-gate commit.
4. **Whatever the project generates is regenerated and committed** — lockfiles, snapshots, generated sources. Same conditional: a project that generates none of these skips this too.
5. **The diff is a size one PR can converge at** (`references/head-discipline.md` § The candidate head, step 5). Measure it per `references/pr-size.md` § Measuring. Apply the thresholds to the current PR's own diff: the plan covers a split only where its piece boundary is the one the table calls for, so any further split the table calls for, after its documented exceptions, is unplanned. Where its § Soft thresholds table calls for a split the Step 2.5 plan did not already make, **STOP before the push** and report a split proposal in the shape its § The split proposal gives — under `team`, record the change blocked with the proposal and carry on with other work.

Then push and record the SHA:

```bash
git push -u origin HEAD
git rev-parse HEAD    # ← the CANDIDATE HEAD; every review and CI result is evidence about this SHA and no other
```

Record the candidate head in the ledger. From here on `references/head-discipline.md` § Evidence is SHA-scoped and § Batch findings govern every result you read and every fix you push; each later push replaces the candidate head.

---

### STEP 5: Pull Request Creation

**MANDATORY: Create the PR yourself, in the coordinator session, with `gh pr create`.** Load `github` first (Skill tool: `skill="github"`): its **PR conventions block** is the rule set for the title and the body, and its **Mechanical body check** runs before and after creation. Do not spawn a sub-agent to push a branch or create/edit PR metadata. **ALL PRs MUST be created READY FOR REVIEW — never as drafts.**

**⛔ NEVER use the `--draft` flag. NEVER create draft PRs.** Draft PRs have repeatedly been used as an excuse to skip downstream steps (reviewer waits, CI monitoring, CodeRabbit/Copilot resolution). The SDLC ALWAYS executes the full review/CI cycle from PR creation onward — opening as draft defeats this. If the work isn't ready for review, don't open the PR yet.

**Take the related contract and spec paths from the working brief** — Step 2.5 recorded them, whatever convention they follow — and link them in the body.

**Before `gh pr create`, confirm every item** — this is the checklist the old preparer prompt carried:
- **The head.** The branch is already pushed at its candidate head (Step 4.7). Commit or amend nothing; the PR is created on that exact SHA.
- **The title** follows the PR conventions block: a conventional-commit subject whose type comes from the dominant change; lowercase after the colon, imperative, no trailing period; no `#<number>` unless N is a real PR or issue on this repo that the PR references, and never a `(#N)` suffix; no wave, phase, step, or change-doc number, slug or path — even when the PR finalizes a change doc, reference the doc by path in the body only (`github` § The `#<number>` PR-Title Rule). A title taken from the task, an issue or the branch name is reformed, never passed through.
- **The body** follows the block: why; `Closes #N` for the issue this run started from, if any (`Refs #N` when the work is split — Step 2.5); the contract and spec paths Step 2.5 recorded, as repo-relative paths; breaking changes and non-obvious decisions; and the Step 4.6 **Test plan with its recorded results** — verified items `- [x]`, failures the user accepted `- [ ] … — FAILED: <reason> (accepted by user)`, manual-only items `- [ ] … — requires manual testing`. An unaccepted failure never reaches here; Step 4.6.4 escalates it instead.
- **No draft language** — no "draft", "WIP" or "for review" anywhere in the title or body.

Write the body to a file, run the Mechanical body check against that file, then create the PR:

```bash
BODY_FILE=$(mktemp)    # write the body here — one line per prose paragraph
gh pr create --title "<type(scope): description>" --body-file "$BODY_FILE"   # NO --draft
```

After creating: re-check the title against every TITLE rule, run the Mechanical body check against the live body, fix with `gh pr edit`, and confirm `gh pr view <N> --json headRefOid` equals the candidate head.

**Capture the PR number for remaining steps.**

**⛔ DO NOT PROCEED until PR is created (as ready for review)**

---

### STEP 5.5: Test Plan Reconciliation (MANDATORY)

Step 4.6 already verified everything verifiable without a PR, and Step 5 wrote those results into the PR body. This step handles only what a PR is actually needed for, and it must not produce a push.

#### 5.5.1 Confirm the body matches the recorded results

```bash
gh pr view [PR_NUMBER] --json body --jq '.body'
```

Every browser-verifiable and programmatically verifiable item must already carry its Step 4.6 result. If the section is missing or does not match, fix it with `gh pr edit` — a PR-body edit does not change the head, so it costs nothing.

#### 5.5.2 Manual-only items

**⛔ NEVER silently skip manual-only test plan items.**

For items requiring external services, physical devices, or user accounts, you MUST:

1. **Tell the user** which items require their manual verification
2. **Explain what to test** — be specific about the steps
3. **Ask them to confirm** each item passes or fails
4. **Collect their response before the Step 8.1 merge gates** — see below; do not idle on it, but do not reach the gates without it either

Example:
```
The following test plan items require manual verification:
- [ ] Send a message to the Discord bot and verify the typing indicator appears immediately
- [ ] Confirm the typing indicator stays active for responses > 10 seconds

Please test these and let me know the results.
```

**Post the request, then keep working.** Launch Step 6.3's reviewer waiters and continue; collect the user's answer on a wake rather than idling for it, so their reply and the reviewers' latency overlap instead of stacking. Items still unanswered are annotated `— requires manual testing`, and the user's confirmation is collected before the Step 8.1 merge gates.

**Headless, there is no one to answer mid-run** (`references/host-adapters.md` § Headless sessions). Do not stop the run for it: leave those items `— requires manual testing`, carry on through Step 7, and list them in the Step 8.4 report as what the user must verify before merging. They still block the merge gates.

#### 5.5.3 Update the PR body

```bash
BODY=$(gh pr view [PR_NUMBER] --json body --jq '.body')
```

Per item:
- **Verified (pass)**: `- [x]`
- **Verified (fail)**: leave `- [ ]` and append `— FAILED: [reason]`. A failure the user has not explicitly accepted **blocks the merge gates** — it is not an annotation you may ship past them (Step 4.6.4)
- **Verified (fail), accepted by user**: leave `- [ ]` and append `— FAILED: [reason] (accepted by user)`
- **Manual — confirmed by user**: `- [x]` and append `(manually verified)`
- **Manual — not yet verified**: leave `- [ ]` and append `— requires manual testing`. This is a *pending* state, not a settled one: it is fine to proceed through Steps 6 and 7 while the user tests, and it **blocks the Step 8.1 merge gates** until they answer or explicitly accept it unverified
- **Manual — user accepted it unverified**: leave `- [ ]` and append `— not verified (accepted by user)`

```bash
gh pr edit [PR_NUMBER] --body "$UPDATED_BODY"
```

#### 5.5.4 Handle failures

A failure here is a defect that escaped Step 4.6, so treat it as one more input to the current batch rather than its own cycle: record it in the ledger and let it ride with the Step 6.2 fix push (`references/head-discipline.md` § Batch findings). Only a failure that blocks every other channel justifies a push of its own. **Maximum 2 fix iterations**, counted together with Step 4.6's — and as there, reaching the bound is an escalation: STOP, report the failing item to the user, and let them decide. An item they explicitly accept is annotated `— FAILED: <reason> (accepted by user)`; an unaccepted failure blocks the merge gates.

Re-verify only the item that failed, on the new head.

<!--
duvet= docs/specs/merge-gates/index.md#req-012-the-test-plan-gates-the-merge
duvet= type=implication
duvet# A pull request MUST NOT be merged while any item of its test plan is unsettled — neither verified, confirmed by the user, nor explicitly accepted by the user as failed or unverified.
-->

**⛔ DO NOT REACH THE STEP 8.1 MERGE GATES until every test plan item is settled**, which means exactly one of: verified; confirmed by the user as a manual pass; a failure the user explicitly accepted; or a manual item the user explicitly accepted as unverified. `— requires manual testing` with no answer yet is **not** settled — it is the pending state, and merging on it ships the only verification that change had unperformed. A non-manual item that simply failed is not settled either.

Waiting on a manual answer never blocks **Steps 6 and 7** — post the request, launch the reviewers, and carry on. It blocks only the gates, by which point the user is present anyway: Step 8.4 hands them the PR for merge approval, so asking for their test result costs no extra round trip.

---

### STEP 6: Review & Quality

**MANDATORY: Execute ALL sub-steps.**

**The sub-step numbers are stable identifiers other skills reference, not a running order.** This step runs as a loop, and 6.2 is entered from a wake, never from the clock:

1. **6.1** — the head, metadata and integration check costs no push and needs nobody, so it runs first. Record its findings in the ledger.
2. **If 6.1 produced a blocking finding, fix it now** — one **6.2** pass, one push, and that SHA becomes the candidate head. Do this **before** launching anything in 6.3: a hosted review started on a head you already know must change is a full reviewer cycle spent on a diff that will not survive. Nothing is waiting yet, so this fix costs nothing but the push it was always going to need.
3. **6.3's waiter launch**, on a head with no known blocking finding — and where 2 pushed, **6.1's material-change test** applies to that push first, because the launch is a hosted waiter starting on a moved head like any other. The hosted reviewers are the long pole, so from here on nothing waits on them that could have gone first.
4. **On each reviewer wake** — read that log and classify its threads (6.3, per-reviewer steps 1–2). **If the table now holds any blocking entry or review-rule entry**, re-enter **6.2 once** for everything currently on it across every channel, and push once. If it holds neither, there is nothing to fix and nothing to push — go straight to 5. While a no-change escalation is in force for this PR, the push that landed the firing round's rules — none, where that round had no rule entry — is the last until the user decides: no blocking entry is fixed, and a later round's rules are held for the report (`references/scope-contract.md` § Convergence).
5. **Settle threads on every wake, push or no push** — invoke `resolve-pr-feedback` scoped to the woken reviewer's source (`sources: copilot` or `sources: coderabbit`), never by hand (6.3, per-reviewer step 3). A wake that produced only `immaterial` and `deferred` findings still has threads to settle, and leaving them for a later push that may never come is what stalls the 6.3 convergence gate. The only ordering constraint is that a `blocking` entry is fixed in 4 before its thread is dispatched, so it arrives annotated `already fixed in <sha>` (`references/scope-contract.md` § Resolver dispositions) rather than coming back to you unfixed — and a review-rule entry, likewise, lands in 4 before its thread is dispatched, annotated `review rule in <sha>`. Under a no-change escalation a blocking entry is never fixed in 4: it is dispatched un-annotated and its thread stays open; under `(in force)` a review-rule entry is held, not landed, so its thread goes without `review rule in <sha>` (6.3, per-reviewer step 3).
6. **If 4 pushed, that created a new head, so re-cover it** — apply **6.1's material-change test** to that push, then 6.3, per-reviewer step 4, applying `references/head-discipline.md` § Evidence is SHA-scoped — before repeating from 4 on the next wake. A wake that pushed nothing invalidates no evidence and needs no relaunch — except Copilot: a wake whose newest head review was not clean (opened threads, was Changes recommended, or had an unrecognised headline not judged clean per its Step 2b) re-requests it (`fx-review` → `references/copilot.md` Step 5). Once `references/scope-contract.md` § Convergence's no-change signal fires, its escalation governs instead: nothing is relaunched or re-requested on this PR until the user decides.

If a wake arrives while nothing else is outstanding and its channel is the only one with findings, 6.2 still runs once for that channel — a batch of one is not a violation — except on a round past a no-change escalation's firing round — `(in force)` — when it does not run (6.3, per-reviewer step 3). What is forbidden is fixing channel A, pushing, and then fixing channel B (`references/head-discipline.md` § Batch findings).

> **The 6.1/6.2/6.3 numbering here deliberately diverges from the upstream `fx-cc` catalog this one derives from**, which renumbered its automated-reviewer wait to 6.1 after deleting its own 6.1 and 6.2. These numbers are the stable identifiers the paragraph above describes, and other skills in this catalog reference them by number. A later upstream sync must not "correct" them.

#### 6.1 Head, metadata, and integration check

**The branch was already reviewed at Step 4.5. Do not restart a generic code-quality review here.** The local reviewer read this same code with the same Scope Brief at Step 4.5; a second broad pass rediscovers the same ground, costs a full cycle, and its findings are indistinguishable from new ones.

**This is a coordinator-run check with no delegate.** It verifies only the three things that Step 4.5 could not:

1. **The pushed diff matches the reviewed SHA** — the candidate head from Step 4.7 is what the PR actually contains:
   ```bash
   git rev-parse HEAD
   gh pr view [NUMBER] --json headRefOid --jq '.headRefOid'   # must equal the candidate head
   ```
2. **PR metadata is accurate** — title, body, linked spec/change docs, and the test plan describe what the diff does.
3. **No integration-only issue appeared** — conflicts with `main` merged since the branch started, cross-PR interactions in a multi-PR change, or anything only visible with the change in its target context.

Where the diff changed **materially** since Step 4.5 converged — a fix push that touched new files or new behaviour, not a one-line correction — re-enter **Step 4.5's local review pass on the delta** before any hosted waiter starts, and count that invocation against `references/scope-contract.md` § The iteration bound. The trigger is a material change to the diff, **not** a head move: a head that moved without changing what the reviewed code does needs no re-run, and there is no other local reviewer to reach for. A delta that only appends review-rules entries (`fx-review` Step 6) changes no reviewed behaviour, so it is never material.

**"On the delta" is carried by the prompt, never by a flag.** `codex review` rejects a scope flag passed together with a prompt, and the Scope Brief prompt is mandatory, so the prompt-only form is the only correct invocation — which reviews the whole branch against its base every time (`fx-review` → `references/codex.md` § Scope flags and a custom prompt are mutually exclusive). The Claude script likewise always names the whole `<base>...HEAD` range (`references/claude.md`). There is no flag that narrows either, and the reviewer re-reading the whole branch is expected rather than a defect. Scope the re-run in the prompt, with two things:

1. **The boundary** — the revision Step 4.5 recorded when it ran ("record the revision it reviewed"), named in the prompt as the last reviewed SHA, so the reviewer can tell which commits are new. Where an earlier re-run already fired, the boundary is the revision *it* recorded, not the original Step 4.5 one.
2. **The convergence prefix** — `fx-review` § The external-reviewer block, **Part 1**, which lists every prior finding with its disposition and the classes swept closed since the last pass. That is the mechanism that keeps the pass delta-scoped: it is what stops the re-run re-reporting ground the previous pass already settled. A re-run sent without it is a second broad pass wearing a delta's name, whatever the boundary says.

Record the revision each re-run reviewed, the same way Step 4.5 does, so the next one has a boundary.

**This is the material-change test, and it is universal: any push that moves the candidate head applies it before any hosted waiter is launched or relaunched** — 6.3's first launch included, not only the re-covers. **Never restate it as a list of push sites.** An enumeration goes stale the moment a site is added, and the omission is silent: the missed path hands the hosted reviewers a materially changed head with no local pass behind it. Stated universally, a push site added later inherits the rule for free. It is stated here and only here; those sites reference it. Applying it costs nothing at the common case, because the wording above already lets a push that did not change what the reviewed code does fall straight through.

**Where the delta-scoped pass this test triggers reports a blocking finding, that finding goes through one 6.2 pass and its push before any hosted waiter is launched or relaunched, and the resulting push re-applies this test to its own delta.** A blocking finding in hand is a head you already know must change, and `references/head-discipline.md` § Waiter scheduling order **rule 0** forbids starting a hosted reviewer on one — the reviewer would spend a full cycle on a diff that will not survive. This consequence travels with the test: it holds at every site that applies it, it is stated here with the test and nowhere else, and a site added later inherits it for the same reason the test itself is stated universally.

The coordinator MUST classify and deduplicate these findings — the integration findings above, and anything a delta-scoped local re-run reported — in the Step 2.5 ledger before invoking an implementer. Pass every **blocking** entry to implementation and nothing else (`references/scope-contract.md` § Blocking) — which includes a `follow-up/out-of-scope` entry blocking by tier, and excludes an entry that is not blocking. Select on blocking, never on the tier: `n/a` marks a contract blocker (filter 2 stopped before the bar) just as it marks a filter-1 exclusion, so dropping every `n/a` entry drops every mandatory rule violation.

#### 6.2 Batched Fix Pass

**Run this once per head, after draining every channel that has already reported** — 6.1, each hosted reviewer whose waiter has woken, Step 5.5 verification failures, and any CI failure already known for this head. Classify and deduplicate the whole set, sweep each finding's class, then spawn **one** fix agent for the entire blocking set and every review-rule entry on the ledger (`fx-review` Step 6) — a batch of review-rule entries alone still runs this pass once. While a no-change escalation is in force for this PR, it runs only for the push that lands the firing round's rules, with `none` for the blocking set, and not at all when that round has none; a blocking entry stays unfixed and a later round's rules are held (`references/scope-contract.md` § Convergence):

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
           Push once, at the end."
  description: "Fix review issues"
```

The `WRITE TARGETS` line is Step 4's MIRROR — a review-rule entry or a tracking fix in the batch writes through it. **Do not hold the batch open for a channel that has not reported** (`references/head-discipline.md` § Batch findings) — late findings are the next batch, against the new head. After the push, record the new SHA as the candidate head and apply § Evidence is SHA-scoped to every wait still bound to the previous one.

Then invoke `resolve-pr-feedback` scoped to each reviewer's source to settle its threads, passing its blocking entries annotated `already fixed in <sha>` (`references/scope-contract.md` § Resolver dispositions), and each thread whose review-rule entry this push landed annotated `review rule in <sha>`, plus `escalation: no-change (fired)` on the round that fires that escalation and `escalation: no-change (in force)` on every later round until the user decides — under either, a blocking entry goes un-annotated, unfixed, and its thread stays open (`resolve-pr-feedback` § Arguments). It settles one round and returns — never waiting, nudging or re-requesting (its § One round); the re-covers its report names are yours, in 6.3 per-reviewer step 4. Under a coordinator it never fixes or pushes itself (its Step 3); a second fix path would race this one on the same branch and buy two CI cycles for one round of feedback.

<!--
duvet= docs/specs/fx-dev-authority/index.md#req-005-a-resolver-under-a-coordinator-leaves-the-branch-alone
duvet= type=implication
duvet# When `resolve-pr-feedback` runs under a lifecycle coordinator, it MUST NOT edit files, commit, or push.
-->

#### 6.3 Automated Reviewer Wait (Copilot + CodeRabbit)

**MANDATORY: Wait for and resolve EVERY automated reviewer configured on the repo.** **Copilot and CodeRabbit are the only two this step *requests*** — that roster is closed (`references/scope-contract.md` § Injecting the brief into reviews), so do not add a pass for another reviewer — in particular no in-session pass (`/code-review`, `/simplify`, a reviewing sub-agent), and no second run of the local CLI reviewer, which belongs to Step 4.5 and 6.1's delta re-entry only. But *requesting* and *settling* are different obligations: if the repo has some other automated reviewer configured and it posts threads anyway, those threads are triaged and settled like any others, because no thread from a configured automated reviewer may be left open under a merge (Step 8.1's checklist, and the spec behind it). **A reviewer outside `resolve-pr-feedback`'s § Supported Reviewers table has no waiter and no resolver, so settle it by hand** — triage against the brief, reply with the disposition, land any `fx-review` Step 6 entry through the 6.2 batch, resolve via `resolveReviewThread` (`github`), except a blocking thread whose fix is not on the branch, and under a no-change escalation a blocking thread at all, which gets no reply and stays open, reported with the escalation (`references/scope-contract.md` § Injecting the brief into reviews) — and do not read a clean `resolve-pr-feedback` report as covering it; that skill categorises by author login and covers only the three in its own § Supported Reviewers table — Copilot, CodeRabbit, Codecov (`references/scope-contract.md` § Injecting the brief into reviews). Reviewers are **independent feedback channels** with different latencies (Copilot 85 s to 12 m 42 s observed — do not budget for it being quick; CodeRabbit 2–10+ min and re-runs after every push).

> **CodeRabbit is PR-level only.** There is no local CodeRabbit pass — Step 4.5 runs the local reviewer alone. CodeRabbit applies here when the repo's GitHub App auto-reviews PRs, and its waiter reports `STATUS=NOT_CONFIGURED` when it does not, which is the common case and is terminal. Prefer a passing check and resolve received feedback; if CodeRabbit rate-limits, resolve what it already delivered — blocking findings fixed, every posted thread settled — then record `skipped (rate-limited)` and continue without blocking.

##### Reviewer by reviewer

| Reviewer | Invocation | Notes |
|----------|-------|-------|
| GitHub Copilot | `fx-review with copilot` | Auto-reviews; we explicitly request via API as a defensive belt. Does NOT re-review on push by default. |
| CodeRabbit | `fx-review with coderabbit` | PR-level only — there is no local pass. Applies when the GitHub App auto-reviews PRs: re-reviews after pushes and exposes state via the `CodeRabbit` check. Classify new feedback in the shared ledger and settle its threads within the bounds below. `STATUS=NOT_CONFIGURED` means the App is absent — report once and skip. |

##### Run every waiter concurrently

**⛔ Launch the Copilot and CodeRabbit wait scripts — the only two that exist — concurrently, each redirecting to its own log file** (`references/background-waits.md` holds the wait discipline in full, including why a hand-rolled poll is never the answer). Take the shape of the wait from `references/host-adapters.md` § Long waits. **Where the row makes each waiter a child, those children spend the host's concurrency slots** — Codex has three for teammates, so two reviewer waiters already take two of them. That is the other reason the CI wait is Step 7 rather than a third child launched here: it would leave no slot for the fix work its own result might require. Launch at most three waiters at a time and reconcile between batches; a spawn past the limit queues, and a queued waiter looks exactly like a hung one.

**Reviewer waiters go first; the CI waiter is Step 7 and waits its turn** (`references/head-discipline.md` § Waiter scheduling order).

**Skip a reviewer whose absence this run already established** (`references/head-discipline.md` § Reviewer availability is cached for the run). It matters most under `team`, which runs many PRs against one repository.

```bash
# Claude Code spelling: both in ONE message, both run_in_background: true.
# On another host, same two waiters, that host's shape (§ Long waits).
# Headless session: foreground, per host-adapters.md § Headless sessions.
mkdir -p [AGENT_DIR]/team/waits && \
bash [SKILLS_DIR]/fx-review/scripts/wait-for-copilot-review.sh [PR_NUMBER] \
     > [AGENT_DIR]/team/waits/copilot-[PR_NUMBER].log 2>&1

mkdir -p [AGENT_DIR]/team/waits && \
bash [SKILLS_DIR]/fx-review/scripts/wait-for-coderabbit-review.sh [PR_NUMBER] \
     > [AGENT_DIR]/team/waits/rabbit-[PR_NUMBER].log 2>&1
```

###### Then, per reviewer, on its wake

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
   - `ERROR` — the wait never started. Report it — a hand-back to the user, never step 2.
2. Read its unresolved threads and classify them in the shared ledger **before** invoking `resolve-pr-feedback`. A CodeRabbit `TERMINAL_FAIL` with no unresolved CodeRabbit thread goes through `fx-review` → `references/coderabbit.md` Step 1c instead: its review-body findings enter the ledger like threads, and its hand-back is that reviewer's outcome for this head — reported, and an unmet 8.1 gate for the user, never a re-wait. Neither Copilot nor the CodeRabbit GitHub App accepts a scope prompt, so the brief cannot reach them — you apply it at triage. Record the SHA each result observed; a result with no SHA is not evidence (`references/head-discipline.md` § Evidence is SHA-scoped). **For each finding settled with no change — a false premise, `immaterial` or `deferred` — decide whether `fx-review` Step 6 applies**, and where it does, record a review-rule entry in the ledger: the target that step resolves, read from the docs-layout output Step 2.5 recorded, and the exact rule text. Where it resolves no target, record the `Proposed review rule` block for the Step 8.4 report instead.
3. **Fix before you dispatch.** Take every blocking entry and review-rule entry this wake produced, together with every other channel's outstanding ones, through **one** Step 6.2 pass, and push once. Under `references/scope-contract.md` § Convergence's no-change escalation the paths split: on the round that fires it — `(fired)` — the 6.2 pass carries only that round's review-rule entries, with `none` for the blocking set, and pushes once, or, where that round has none, does not run and nothing pushes (`references/scope-contract.md` § Convergence); on every later round — `(in force)` — skip 6.2, push nothing, and record that round's review-rule entries as held for the Step 8.4 report. Then invoke `resolve-pr-feedback` scoped to that reviewer's source (`sources: copilot` or `sources: coderabbit`), passing a disposition for every thread that carries a finding — `blocking` annotated `already fixed in <sha>`, `immaterial`, or `deferred` (`references/scope-contract.md` § Resolver dispositions) — and `review rule in <sha>` on every thread whose review-rule entry that push landed, plus `escalation: no-change (fired)` on the round where `references/scope-contract.md` § Convergence's no-change signal fires and `escalation: no-change (in force)` on every later round until the user decides (`resolve-pr-feedback` § Arguments). Under either, the Step 6.2 pass fixes no blocking entry: pass it as `blocking` without `already fixed in <sha>`, and its thread stays open, reported with the escalation in Step 8.4; under `(in force)` no thread carries `review rule in <sha>` for a rule that round held. A thread whose premise you verified and rejected is listed as undisposed with the reason, not forced into one of the three. An un-fixed `blocking` disposition only comes back to you unfixed: fixing is always Step 6.2's one batched pass. **Settle the threads of every reviewer in `resolve-pr-feedback`'s § Supported Reviewers through it, never with hand-run GraphQL:** its premise handling and the `fx-review` Step 6 entry live there, and a thread closed by hand skips both.
4. **After the Step 6.2 push** — that push — `resolve-pr-feedback` never pushes under a coordinator — is what moves the head under this ordering — record the new SHA as the candidate head and re-cover it:
   - **Apply 6.1's material-change test to the delta first — including its blocking-finding consequence, which fixes and pushes before any relaunch below.** Where it fires, its delta-scoped local-review re-entry runs *before* the relaunches, so a materially changed diff never reaches Copilot or CodeRabbit with no local pass behind it. Most pushes fall straight through.
   - **Relaunch the waiter of every reviewer whose evidence the delta invalidated**, and only those. Do not restart a reviewer the delta did not touch merely because `HEAD` changed. **Copilot does not re-review a push on its own** — its waiter must be relaunched, or the fix you just pushed ships unreviewed by it; CodeRabbit re-reviews by itself and its waiter is relaunched only to observe that. While a no-change escalation is in force for this PR, relaunch none of them (`references/scope-contract.md` § Convergence).
   - On the next wake, inspect only feedback added or changed since that reviewer's previously reviewed SHA, and classify and deduplicate it in the shared ledger.
   - **Any CI wait outstanding for the prior SHA is superseded** (`references/head-discipline.md` § Evidence is SHA-scoped) — stop it and reclaim its slot for the relaunches above (§ Waiter scheduling order).
5. Stop when the channel has **converged** per `references/scope-contract.md` § Convergence — no blocking finding left unresolved, ledger-wide — confirmed by one latest-delta pass, and every required reviewer thread is settled.

Never let a reviewer's findings reach an implementer before you have classified them.

##### Bounded delta review

<!--
duvet= docs/specs/review-protocol/index.md#req-018-a-blocking-finding-is-discharged-only-by-changing-the-artifact
duvet= type=implication
duvet# A blocking review finding MUST be discharged by a change to the reviewed artifact; a reply explaining it, or resolving its thread, does not discharge it.
-->

Fix every **blocking** finding and only those (`references/scope-contract.md` § Blocking), whatever its ledger class — under a no-change escalation, none until the user decides (step 3 above). Record the non-blocking remainder without implementing it, and settle its thread with the disposition that actually fits (`references/scope-contract.md` § Resolver dispositions): `deferred` — citing the exclusion — for a finding excluded by scope, and `immaterial` — replying with the materiality reasoning — for an in-scope observation that fails the bar. Both are no-edit — the review-rule entry `fx-review` Step 6 requires is not an edit for the finding — and they are not interchangeable: citing a scope exclusion for an in-scope observation invents an exclusion that does not exist. Each reviewer channel caps at the canonical bound in `references/scope-contract.md` § The iteration bound, which counts the initial pass as iteration 1 and which no local instruction restates or overrides. Convergence, not the bound, is what should end it: the early signals (converged, the same disagreement in successive passes, and — for a reviewer whose gate needs a clean review — repeated no-change rounds, all per `references/scope-contract.md` § Convergence) fire in single digits, as does a rising blocking count of one class — which is a cause to fix and continue, not an exit, and an escalation only where that cause is a design choice.
<!--
duvet= docs/specs/merge-gates/index.md#req-014-a-review-loop-that-reaches-its-bound-is-escalated-not-merged
duvet= type=implication
duvet# A review loop that reaches its bound MUST be escalated to the user and MUST NOT be treated as grounds to carry the pull request on toward merge.
-->
Reaching the bound is a failure to converge, not an exit you may take: STOP, report the per-pass trend and what remains, and hand the decision to the user. Do not advance to the next workflow step on the strength of having hit it, even when only follow-up/out-of-scope entries remain. Do not seek zero suggestions or restart unrelated review channels.

##### Skip rules

- If a reviewer is **not configured** for the repo (its waiter reports `STATUS=NOT_CONFIGURED` — e.g. no `CodeRabbit` check ever appears), report this once and proceed without that reviewer. That status is terminal: never retry or wait it out.
- If **CodeRabbit reports a rate/quota limit or cooldown**, report it once, mark CodeRabbit `skipped (rate-limited)`, and proceed immediately. Do not raise timeouts, sleep, poll, or retry for CodeRabbit throttling. **The degradation waives only the review passes that never ran** (`fx-review` → `references/coderabbit.md` § CodeRabbit is optional when rate-limited): anything CodeRabbit already delivered still counts — fix its blocking findings and settle every thread it already posted before recording the skip, or the PR carries an open thread past a gate that requires none.
  <!--
  duvet= docs/specs/merge-gates/index.md#req-013-a-degraded-reviewer-s-delivered-feedback-still-gates
  duvet= type=implication
  duvet# Feedback an automated reviewer already delivered MUST be settled before merge even when that reviewer is later rate-limited or reported as not configured.
  -->
- Do not apply this exception to Copilot or other reviewers. A merely slow CodeRabbit check with no rate-limit signal still follows the normal timeout behavior.

**⛔ DO NOT PROCEED until every required reviewer has settled. CodeRabbit is satisfied by a passing result, or by an explicit `skipped (rate-limited)` degradation once everything it already delivered is resolved.**

---

### STEP 7: CI/CD Monitoring

**MANDATORY: Execute ALL sub-steps. Maximum 3 fix iterations.**

Because Step 5 opens the PR ready for review (NOT draft), CI workflows that
trigger on `pull_request` start immediately. There is no draft → ready
transition to manage in this workflow.

#### 7.0 Enter this step only on a converged head

**Do not start the CI wait until Step 6.3 has converged on the current head** — no unresolved blocking review finding anywhere in the ledger (`references/head-discipline.md` § Waiter scheduling order). CI has been running since the push regardless; what this step schedules is the coordinator's attention.

The one exception: when there is genuinely nothing else to advance — no other PR, no other work in flight — start the CI wait early. An idle coordinator loses nothing by watching.

Record the SHA you are waiting on:

```bash
CANDIDATE_HEAD=$(gh pr view [PR_NUMBER] --json headRefOid --jq '.headRefOid')
```

**If the head changes while this wait is outstanding, the wait is superseded** (`references/head-discipline.md` § Evidence is SHA-scoped): stop it, discard its verdict, and re-enter 7.0 on the new head. Do not count a superseded run's failures against the iteration budget below.

#### 7.1 Wait for CI Checks to Start and Complete

**⛔ Run the bundled CI check script as a long wait** — `references/host-adapters.md` § Long waits for the shape, `references/background-waits.md` for the rule — redirecting to a log file and reading that log on the wake. On Claude Code that is `run_in_background: true` plus the completion notification; in a headless session it is a foreground run instead (`references/host-adapters.md` § Headless sessions):

```bash
mkdir -p [AGENT_DIR]/team/waits && \
bash [SKILLS_DIR]/dev/scripts/wait-for-ci-checks.sh [PR_NUMBER] \
     > [AGENT_DIR]/team/waits/ci-[PR_NUMBER].log 2>&1
```

Script behavior:
- Phase 1 (discovery): waits up to 90 s for any check to appear.
- Phase 2: polls every 30 s until all checks settle, against a shared 900 s wall-clock budget.

**Check the SHA before the STATUS, on every verdict.** `TERMINAL_PASS`, `TERMINAL_FAIL`, and `NOT_CONFIGURED` are each evidence about the commit named on the `PR_HEAD_SHA=` line, and **only** that commit — including the last, since "this PR has no CI" is a terminal claim about a specific head. `PENDING` and `ERROR` are not verdicts and carry no SHA line.

- `PR_HEAD_SHA=` equals `CANDIDATE_HEAD` → read the STATUS below.
- Anything else — a different SHA, or `unknown` — → **the verdict is superseded or unattributable. Discard it, do not act on it, and relaunch the wait against `CANDIDATE_HEAD`.** `unknown` is not "probably fine": the script emits it precisely because it could not tie the result to one commit, and re-reading the head yourself afterwards cannot retroactively attribute a `gh pr checks` response taken earlier. A failure on a superseded SHA is not this head's failure either — never send one to Step 7.2.

Then branch on the trailing `STATUS=` line:

<!--
duvet= docs/specs/merge-gates/index.md#req-010-gates-fail-closed
duvet= type=implication
duvet# A timeout, a pending result, a failed or partial read, or the absence of CI MUST NOT be treated as a passing merge gate.
-->

| STATUS | Exit | What to do |
|---|---|---|
| `TERMINAL_PASS` | 0 | Every check completed, none failed → **proceed to Step 7.2** for the Codecov assessment; Step 8 once it returns nothing to fix |
| `TERMINAL_FAIL` | 1 | Every check completed, at least one failed, was cancelled, or settled in an unrecognised bucket → **proceed to Step 7.2** |
| `PENDING` | 2 | Still running at budget expiry. Not a verdict. Re-run once to keep waiting; `PENDING` again on that re-run → report the wait as unfinished and STOP — a hand-back to the user, never Step 7.2. **Never** record it as "CI passed". |
| `NOT_CONFIGURED` | 3 | No checks appeared within the discovery grace — this PR has no CI configured. **This is NOT a pass**: a merge gate requiring green CI is not satisfied by the absence of CI. **Proceed to Step 7.2** all the same: its CI reference runs § Conflict check — a conflicting PR shows exactly this status — and reports "no CI ran on head" otherwise, and its Codecov reference classifies a configured Codecov that therefore never reported. Then report it and confirm against branch protection. |
| `ERROR` | 4 | Bad arguments, `gh` unauthenticated, or the checks API could not be read → report and STOP — a hand-back to the user, never Step 7.2. A failed read is not "no checks". |

#### 7.2 Handle CI Failures and Coverage (LOOP — max 3 iterations)

**On every terminal verdict Step 7.1 reports for `CANDIDATE_HEAD` — `TERMINAL_PASS`, `TERMINAL_FAIL` and `NOT_CONFIGURED` alike** (`PENDING` twice and `ERROR` are hand-backs to the user and never come here):

```
Skill tool: skill="resolve-pr-feedback", args="[PR_NUMBER] — [STEP 2.5 SCOPE BRIEF VERBATIM] — sources: ci,codecov"
```

**A passing run comes here too, because this is the lifecycle's only Codecov pass.** Step 6.3's calls are scoped to `copilot` and `coderabbit`, and a passing `codecov/patch` can sit beside missing lines in the Codecov comment, which is what decides (`resolve-pr-feedback`'s `references/codecov.md` § Assess). It runs on CI's terminal verdict, never earlier, because Codecov reports only once CI has uploaded coverage.

Both sources are requested, so both references load whatever detection finds (`resolve-pr-feedback` Step 1, which references load), and each reference's § Configured check settles a source with no report on this head: Codecov `not configured` is not a failure and gates nothing; Codecov `configured, no report on head <sha>` is never a pass. `resolve-pr-feedback` runs one round and waits for nothing (its § One round), so the one re-wait is yours: on the first such report after `TERMINAL_PASS` or `TERMINAL_FAIL`, re-run Step 7.1's wait once for `<sha>` and invoke this step again; reported a second time, it is Codecov's "did not report on head" hand-back, and Step 8.1's Codecov gate stays unmet and goes to the user. **After `NOT_CONFIGURED` there is no re-wait** — there is no CI for Codecov to wait on — so a configured Codecov is that hand-back at once. It then reads the failing checks' logs, assesses coverage, and **returns the diagnosed blocking set**: CI failures by category, coverage gaps as uncovered lines. It fixes and pushes nothing (its Step 3). Flaky and infrastructure failures come back reported, not fixed — they are the user's call, never a blind re-run. If the set is empty, there is nothing to fix: on `TERMINAL_PASS` proceed to Step 8 — and on a `TERMINAL_FAIL` whose only failure is the excepted rate-limited `CodeRabbit` check below, likewise. **On `TERMINAL_FAIL`, route every failing check by its owner before concluding anything** — the CI reference excludes the checks other sources own, so an empty set does not mean every failure was transient:

- a failing **`CodeRabbit` check** is CodeRabbit's, never a CI fix and never flaky. **If Step 6.3 already recorded CodeRabbit `skipped (rate-limited)` with everything it delivered settled, AND the check's own result on `CANDIDATE_HEAD` names the rate limit as its only failure — confirmed exactly as Step 8.1's exception requires — that failure is Step 8.1's named exception:** it does not loop, does not count against the 3-iteration budget below, and on its own does not stop you proceeding to Step 8 — otherwise the exception could never be reached. Any other failing `CodeRabbit` check — including one whose failure reason you cannot read on this head — returns to Step 6.3's CodeRabbit path (`fx-review with coderabbit`, its rate-limit degradation included);
- a failing **`codecov/*` status** is Codecov's: act on the `codecov` result this call returned — a coverage gap is in the blocking set; a status failing with no patch gap is reported as Codecov's for the user's decision (`resolve-pr-feedback`'s `references/codecov.md` § Assess);
- **On `NOT_CONFIGURED`**, nothing is fixable and nothing loops: the CI result is a base-branch conflict — the blocking finding § Error Handling → Git conflict stops on — or the "no CI ran on head" hand-back; the Codecov result is `not configured` (gates nothing) or the "did not report on head" hand-back. STOP and report both; Step 8.1's CI gate cannot pass on a head with no CI;
- only a failure **no source owns**, categorised flaky or infrastructure by the CI reference, is the STOP: report it with the evidence. Coverage gets one fix iteration of the three below (`references/codecov.md` § Hand-off); gaps still open after it are reported to the user, not looped on.

**While a no-change escalation is in force for this PR, fix nothing here:** report the returned set to the user with the escalation, and push or relaunch nothing until they decide (`references/scope-contract.md` § Convergence). Otherwise, **fix the returned set through Step 6.2** — one fix agent, one commit series, one push — **batched with anything else outstanding for this head** (`references/head-discipline.md` § Batch findings): a still-open reviewer thread or a still-failing verification item goes into the same commit series.

**After that push, record the new SHA as `CANDIDATE_HEAD`, apply 6.1's material-change test to the delta, and re-enter Step 6.3 before Step 7.0.** Where that test fires, its delta-scoped local-review re-entry runs first, and 6.1's blocking-finding consequence governs whatever that re-entry reports; a CI fix that only corrected a line falls straight through it. A CI fix is a push like any other (`references/head-discipline.md` § The candidate head — every push after step 6 re-enters at step 7): the new head carries commits no reviewer has read, and Copilot does not re-review a push on its own, so its waiter is relaunched for the delta first. Only once 6.3 has converged on the new head does the CI wait restart against it — otherwise Step 8.1 finds a reviewed SHA that is not the head and needs a fix at exactly the point where nothing may push. Under a no-change escalation in force for this PR there is no such push, so nothing here is relaunched or re-covered until the user decides (`references/scope-contract.md` § Convergence). This creates a loop:

```
Step 7.1 (wait) → terminal → Step 7.2 (diagnose: resolve-pr-feedback, sources: ci,codecov) → blocking set
                       → Step 6.2 (batched fix, one push)
                       → 6.1 material-change test → Step 6.3 (re-cover the new head)
                       → Step 7.0 → Step 7.1 (wait) → ...
                       (none of it while a no-change escalation is in force — scope-contract.md § Convergence)
```

**⚠️ Maximum 3 iterations.** Track the current iteration count. If checks still fail after 3 fix attempts, STOP and report the persistent failures to the user with full details.

**⛔ DO NOT PROCEED until all checks pass — the rate-limited `CodeRabbit` check Step 8.1 names is the only exception — and Step 7.2 returns nothing to fix, or max iterations reached**

---

### STEP 8: Finalization

#### 8.1 Final Verification (MANDATORY MERGE GATES)

**⛔ ALL of the following must be verified before ANY PR can be merged. No exceptions.**

<!--
duvet= docs/specs/merge-gates/index.md#req-009-gate-evidence-covers-the-commit-being-merged
duvet= type=implication
duvet# A pull request MUST be merged only on evidence about the exact commit being merged: its check results taken on that commit, and review that covers every change that commit contains.
-->

**Every gate below is evidence about one SHA.** Read the head once, verify all gates against it, and merge that commit:

```bash
MERGE_HEAD=$(gh pr view [NUMBER] --json headRefOid --jq '.headRefOid')   # must equal CANDIDATE_HEAD
```

**Nothing in Step 8 may push.** Tracking docs were committed in Step 4 and confirmed in Step 4.7 precisely so this step does not invalidate the evidence it is collecting. If a gate does force a commit anyway, that SHA is a new candidate head: re-enter at step 7 of `references/head-discipline.md` § The candidate head — apply 6.1's material-change test, re-cover the delta in Step 6.3, then Step 7 — and re-verify these gates against it rather than merging on the old evidence. Going from the commit straight to Step 7 ships a commit no hosted reviewer has read: Copilot does not re-review a push on its own. While a no-change escalation is in force for this PR, a gate that needs a commit waits for the user's decision like everything else (`references/scope-contract.md` § Convergence).

<!--
duvet= docs/specs/merge-gates/index.md#req-009-gate-evidence-covers-the-commit-being-merged
duvet= type=implication
duvet# A pull request MUST be merged only on evidence about the exact commit being merged: its check results taken on that commit, and review that covers every change that commit contains.
-->

```bash
# 1. CI checks — ALL must be green, the CodeRabbit check included, except the one
#    named rate-limit exception in the checklist below
gh pr checks [NUMBER]

# 2. Automated reviewers — MUST be settled and resolved (if not already done in Step 6.3)
# Reuse Step 6.3 evidence when it covers the current head SHA. Invoke fx-review
# with a tool only when its check, threads, or reviewed SHA changed; do not restart
# a settled review loop solely because finalization was reached.
# Use fx-review with copilot / with coderabbit — NEVER raw gh api commands. That ban
# is about reviewers fx-review HAS a reference for (Copilot, CodeRabbit): reaching
# past one loses its head-SHA scoping. A reviewer with no adapter is the documented exception —
# settle it by hand per references/scope-contract.md § Injecting the brief into
# reviews, which is the only route available and is not a bypass.
```
```
Skill tool: skill="fx-review", args="with copilot — [NUMBER] — [STEP 2.5 SCOPE BRIEF VERBATIM]"
Skill tool: skill="fx-review", args="with coderabbit — [NUMBER] — [STEP 2.5 SCOPE BRIEF VERBATIM]"
```
```bash
# 3. Unresolved review threads — MUST be 0 (across ALL reviewers, human included)
# `gh pr view` cannot return review threads (`--json reviewThreads` is rejected as an
# unknown field). First run `github` → references/graphql-patterns.md § Pagination
# Pattern for this PR — its whole sequence, not an excerpt: the
# `gh api graphql --paginate --slurp` read into PAGES, then every fail-closed check
# it makes (gh's exit status; `.errors` in any page; the reviewThreads connection
# present in every page; the accumulated node count equal to totalCount). That
# sequence is what assigns the set this gate counts:
#
#   ALL_THREADS=$(jq '[.[].data.repository.pullRequest.reviewThreads.nodes[]]' <<< "$PAGES")
#
# If ANY step of it fails, the gate is UNMET and goes to the user as a failed read —
# never a count, never 0, never a one-page fallback. An empty or unset ALL_THREADS
# is not "no threads". Only after every check passed:
jq '[.[] | select(.isResolved | not)] | length' <<< "$ALL_THREADS"
# Classify each unresolved thread by its first comment's author. One with no
# readable author cannot be shown to be automated, so treat it as a person's.
# An unresolved thread opened by a person is a STOP, not a thread to settle — see the
# checklist below.

# 4. Codecov — Step 7.2's codecov result for MERGE_HEAD: `not configured`, or clean
#    per resolve-pr-feedback's references/codecov.md — 0 missing lines in the comment
#    AND codecov/* statuses passing. A green codecov/patch alone is not the gate, and
#    `configured, no report on head` is UNMET: report it to the user, never merge.
#    Reuse that result when it names MERGE_HEAD; it is evidence about one SHA.
```

**Merge gate checklist (every item must pass):**
- [ ] PR is open and mergeable
- [ ] Every gate below was verified against `MERGE_HEAD`, and the head has not moved since
- [ ] **PR title is a conventional-commit subject** (`type(scope): description`) — verify `gh pr view [NUMBER] --json title -q .title | grep -Eq '^(feat|fix|docs|refactor|chore|test|perf|build|ci|style|revert)(\(.+\))?!?: .+'`; a plain prose title FAILS — rename with `gh pr edit [NUMBER] --title "type(scope): …"` BEFORE merging (squash bakes the title into `main`). Also no stray `#<number>`/wave/phase wording.
- [ ] ALL CI checks green, with **one named exception**: a `CodeRabbit` check whose failure is **exclusively** the rate limit, **confirmed on `MERGE_HEAD`** — read the check's own result for that SHA (its conclusion, plus the check run's output title/summary/text or the status's description) and it names the rate limit and nothing else — once Step 6.3 has recorded CodeRabbit `skipped (rate-limited)` after settling everything it delivered (`fx-review` → `references/coderabbit.md` § CodeRabbit is optional when rate-limited). The recorded degradation alone never qualifies a red check: confirm its reason on this head. Nothing else is waived — a `CodeRabbit` check failing for any other reason, one whose reason you cannot read, or one slow with no rate-limit signal blocks like any other check. This is the canonical statement of the exception; Step 7.2 and `team` gate 1 apply it by reference
  <!--
  duvet= docs/specs/merge-gates/index.md#required-checks-gate-every-merge
  duvet= type=implication
  duvet# A pull request MUST NOT be merged while any required check on it is failing or has not completed, except a `CodeRabbit` check whose own result on the commit being merged names a rate limit as its only failure, once that degradation is recorded and everything CodeRabbit already delivered is settled.
  -->
- [ ] Copilot review RECEIVED, its newest review of `MERGE_HEAD` clean (opened no threads; Approval recommended or Needs a closer look, or an unrecognised headline judged clean per `fx-review` → `references/copilot.md` Step 2b), and ALL threads resolved (via `fx-review with copilot` — NEVER raw `gh api`)
- [ ] CodeRabbit is passing with all received threads resolved, not configured, or explicitly recorded as `skipped (rate-limited)`. CodeRabbit throttling is optional and never blocks merge — but a red `CodeRabbit` check passes the CI gate above only under that gate's exception, confirmed on `MERGE_HEAD`.
- [ ] Zero unresolved **blocking** ledger entries (`references/scope-contract.md` § Blocking) — `required-by-contract`, `regression-caused-by-change`, and any entry blocking by tier; the latest affected delta is verified within the stopping bounds
- [ ] Every test plan item **settled** (Step 5.5): verified, user-confirmed as a manual pass, or explicitly accepted by the user — as a known failure, or as knowingly unverified. An unanswered `— requires manual testing` is pending, not settled, and blocks
  <!--
  duvet= docs/specs/merge-gates/index.md#req-012-the-test-plan-gates-the-merge
  duvet= type=implication
  duvet# A pull request MUST NOT be merged while any item of its test plan is unsettled — neither verified, confirmed by the user, nor explicitly accepted by the user as failed or unverified.
  -->
- [ ] Codecov `not configured` (its § Configured check), or Step 7.2 assessed it clean on `MERGE_HEAD` — 0 missing lines in the Codecov comment, not only passing `codecov/*` statuses. `configured, no report on head` is unmet and goes to the user
- [ ] No unresolved review threads from any reviewer (Copilot, CodeRabbit, human, or any other configured automated reviewer); follow-up/out-of-scope threads are settled without expanding implementation.
  <!--
  duvet= docs/specs/merge-gates/index.md#unresolved-reviewer-threads-gate-every-merge
  duvet= type=implication
  duvet# A pull request MUST NOT be merged while any review thread on it from a configured automated reviewer remains unresolved.
  -->
  <!--
  duvet= docs/specs/merge-gates/index.md#req-008-an-open-human-review-thread-hands-the-pull-request-back
  duvet= type=implication
  duvet# An agent MUST NOT reply to, resolve, or merge over an unresolved review thread opened by a person, and instead hands that pull request back to the user.
  -->
  **An unresolved thread opened by a person is a STOP that hands the PR back to the user, never a thread you settle:** do not reply to it and do not resolve it — that conversation is between the user and their reviewer, and `fx-review` and `resolve-pr-feedback` never touch human threads either. Leave this gate unmet, finish everything else, and report the PR in Step 8.4 as blocked on human review

<!--
duvet= docs/specs/merge-gates/index.md#merge-gates-apply-regardless-of-change-size
duvet= type=implication
duvet# The size, triviality, or follow-up status of a pull request MUST NOT be treated as grounds for waiving any merge gate.
-->

**PR size is NEVER a reason to skip merge gates.** A 1-line fix gets the same verification as a 1000-line feature.

The PR was opened ready-for-review in Step 5, so there is no draft → ready
transition to perform here. Do NOT run `gh pr ready` — it is unnecessary and
will fail on a non-draft PR.

#### 8.2 Verify Task Tracking Is Already In the Diff

**Task tracking is written in Step 4 and confirmed in Step 4.7. This step verifies it; it does not push.**

```bash
git diff main --name-only -- "[DOC_PATH]"
# only when Step 2.5 recorded FX_DOCS=adopted:
git diff main --name-only -- docs/index.yml docs/index.md
```

Confirm in the diff:
- Items this PR actually completes are checked off (`- [ ]` → `- [x]`) in the document's own format; items it did not address are untouched
- If this PR completes the whole change document, its status field — where it has one — says so
- Adopted only: `docs/index.yml` and `docs/index.md` agree with it

**A missing tracking update here is a Step 4 defect, and fixing it costs a full re-verification cycle.** Have an implementer sub-agent (`dev`, Implementer role) write and push it anyway — the docs must not lie on `main` — unless a no-change escalation is in force for this PR, when it waits for the user's decision with everything else (`references/scope-contract.md` § Convergence); then treat the new SHA as a candidate head and re-enter exactly as Step 8.1 prescribes for a forced commit — 6.1's material-change test, Step 6.3 on the delta, then Step 7 — and re-verify Step 8.1 against it (`references/head-discipline.md` § The candidate head). Do not merge on the gates you collected for the parent commit.

**`(PR #N)` annotations are optional and never worth a commit.** The PR number is unknown when tracking is written in Step 4; add it only if some other batched push happens to be going out anyway. A tracking line without it is not a defect — the merge commit links the two.

If `[DOC_PATH]` is `none`, skip this step.

#### 8.4 Report to User

```
✅ PR #[NUMBER] ready: [URL]

Changes:
- [summary bullets]

Review rules recorded:
- [target path] — [rule text]   (or "none")

Awaiting your approval to merge.
```

**When this PR is one piece of a split**, tell the user its issue closes only once every piece has merged: the PR uses `Refs #N`, not `Closes #N` (Step 2.5).

List every review-rule entry this run landed (`fx-review` Step 6), and after the list append every `Proposed review rule (not written — no review-rules file in this repo)` block that step produced instead of writing.

**If an unresolved human review thread left Step 8.1's thread gate unmet**, replace the last line with `Blocked on human review — not merge-ready:` followed by each open thread's URL. The PR stays unmerged until the user settles those threads; you neither reply to nor resolve them.

<!--
duvet= docs/specs/merge-gates/index.md#req-008-an-open-human-review-thread-hands-the-pull-request-back
duvet= type=implication
duvet# An agent MUST NOT reply to, resolve, or merge over an unresolved review thread opened by a person, and instead hands that pull request back to the user.
-->

**If `references/scope-contract.md` § Convergence's no-change signal escalated a reviewer and the user has not yet decided**, replace the last line with `Blocked on review escalation — not merge-ready:` followed by that reviewer, its rounds, the findings with their dispositions, the rules recorded, every rule held since, and every blocking finding left open and unfixed under the escalation.

If Step 2.5 recorded a layer as not adopted and a step was skipped or redirected because of it, append the matching block from `fx-setup` → `references/adoption.md` § Report — once, here, not at each step.

<!--
duvet= docs/specs/fx-dev-authority/index.md#dev-runs-require-user-approval-before-merge
duvet= type=implication
duvet# A `dev` run MUST obtain explicit approval from the user before merging any pull request it produced.
-->

**⚠️ NEVER MERGE WITHOUT USER APPROVAL**
**⚠️ NEVER MERGE WITHOUT ALL MERGE GATES PASSING (Step 8.1)**
**⚠️ NEVER MERGE WITHOUT COPILOT REVIEW RECEIVED AND ADDRESSED**

**This hand-off is the first PR boundary, and the Lifecycle role ends here.** When `team` is running this lifecycle, it replaces this step with its own merge once the Step 8.1 gates pass (`team` § What team adds to dev); `dev` on its own never does.

<!--
duvet= docs/specs/fx-dev-authority/index.md#req-001-dev-hands-off-at-an-unmerged-pull-request
duvet= type=implication
duvet# A `dev` lifecycle that `team` is not running MUST go no further than handing an unmerged pull request back to the user, and a later request to merge it MUST be handled as a standalone request that rechecks the live merge gates before merging.
-->

After this handoff, a later user message such as "merge it" is a standalone mechanical request, not a new `/dev` phase. Recheck the live gates and merge directly in the coordinator session. Do not re-invoke `/dev`, reload its internal skills, or spawn a merge sub-agent.

---

## Workflow Variations

### GitHub Issue URL

1. STEP 0: Auth check
2. STEP 1: Branch as `fix/issue-123-description`
3. Fetch issue: `gh issue view [NUMBER] --json title,body,labels,comments`
4. STEPS 2-8: Standard. The PR body carries `Closes #N` (Step 5; `Refs #N` when the work is split — Step 2.5); nothing labels or comments on the issue.

### Quick Fix (fix:, error:, bug: prefix)

1. STEP 0: Auth check
2. STEP 1: Branch as `fix/short-error-desc`
3. STEP 2: Focus on error analysis and root cause. The Step 4 implementer reproduces the bug with a failing test first and confirms it fails **for the reported reason**; if the bug cannot be reproduced, STOP and report — never guess at a fix. The minimal fix is the scope: a bug report authorizes fixing that bug, not refactoring the code around it.
4. STEPS 4-8: Standard

### Multi-PR Tasks

1. Complete STEPS 1-8 for first PR
2. **STOP** - Wait for user approval
3. Only after approval: Start next PR
4. Track the remaining PRs in the working brief

**In a standalone `dev` run, never start the next PR until the user has approved the previous one.** `dev` never merges, so the approved PR may well still be open when the next one starts — that is expected, unless the next one depends on it (`references/pr-size.md` § How to split). The one-at-a-time rule belongs to this attended lifecycle only: `team` replaces it and runs changes concurrently under its own rules (`team` § What `team` adds to `dev`).

---

## Error Handling

| Error | Action |
|-------|--------|
| Sub-agent fails | Retry once with adjusted params, then STOP and report |
| Git conflict | STOP, report to user, wait for resolution |
| Tests fail | Implementer sub-agent fixes, rerun until pass |
| Auth fails | STOP, request `gh auth login` |

---

## Sub-Agent Quick Reference

All sub-agents are launched via the Agent tool. Each loads its skill via the Skill tool inside the sub-agent.

| Step | Skill to Load | Skill Name |
|------|---------------|------------|
| 2 | Requirements Analyzer | `requirements-analyzer` |
| 4,4.6.4,6.2 | Implementer | `dev`, in its **Implementer** role (Step 4 also writes the task-tracking update; Step 6.2 is ONE batched fix pass, not one per finding) |
| 4.5 | Pre-PR Self-Review | `fx-review with local` (`codex` or `claude` by host, the ONLY local reviewer) — initial pass complete, then one batched fix; blocking findings resolved, latest affected delta verified |
| 4.6.2 | Browser Verification | `verify-web-change` (pre-PR, against the branch) |
| 6.3 | Copilot Review | `fx-review with copilot` (waiter backgrounded, concurrent with CodeRabbit) |
| 6.3 | CodeRabbit Review | `fx-review with coderabbit` (PR-level only, waiter backgrounded, concurrent with Copilot; classify/deduplicate feedback and verify only affected deltas within bounds) |
| 6.3, 7.2 | PR Feedback Resolver | `resolve-pr-feedback` (coordinator session; scoped by `sources:` — `fx-review`'s Copilot and CodeRabbit references call it for their own source, Step 7.2 for `ci,codecov`; one round — it returns each source's next wait or re-request for you to run) |

**Pattern for every sub-agent call:**
```
Agent tool:
  prompt: "Load the [skill-name] skill (Skill tool: skill='[full-skill-name]'), then: [task]"
  description: "[summary]"
```

An implementation spawn names the role as well: `Load the dev skill (Skill tool: skill='dev') and act in its Implementer role, then: [task]`.

---

## Success Criteria

Workflow complete when ALL true:
- ✅ Feature branch created from main
- ✅ Requirements documented
- ✅ Implementation outline produced (or the approved change document's task list adopted as the plan)
- ✅ Code implemented by an Implementer sub-agent (`dev`, Implementer role) with atomic commits, task tracking included
- ✅ Pre-PR local review completed (or permitted degradation documented), findings classified in the shared ledger, blocking findings resolved, and the latest affected delta verified within the stopping bounds
- ✅ Browser and programmatic test-plan verification done BEFORE the PR was opened
- ✅ Candidate head frozen and recorded before hosted review and CI (Step 4.7)
- ✅ PR created with description (including links to related specs/changes and the verified test plan)
- ✅ ALL test plan items settled: browser-verified, programmatically verified, user-confirmed manual verification, or explicitly accepted by the user as a known failure or as knowingly unverified (NEVER silently skipped, and never shipped past the gates merely annotated)
- ✅ PR test plan items checked off or annotated with verification results in the PR description
- ✅ Head, metadata and integration check done (Step 6.1), findings batched into the same fix push as the hosted reviewers'
- ✅ Automated review feedback classified and settled; blocking findings resolved and the latest affected delta verified without unrelated review restarts
- ✅ CI waited on only after review converged, and green on the exact merge SHA (Step 8.1's rate-limited `CodeRabbit` exception aside)
- ✅ Task tracking docs verified present in the diff — not committed after the merge gates ran
- ✅ User notified, awaiting merge approval
