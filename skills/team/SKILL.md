---
name: team
description: "Explicit-use only — invoke when the user explicitly names this skill, or when an active explicitly invoked workflow calls it. Wraps dev: runs its lifecycle for every change in the approved scope, unattended, and merges each PR itself once the merge gates pass."
---

# Team (Coordinated Sub-Agent Implementation)

> **Path note:** `[SKILLS_DIR]` below is the directory holding this skill's own folder —
> the parent of the directory containing this `SKILL.md`. Substitute its absolute path;
> every skill referenced below is installed as a sibling there.
>
> `[AGENT_DIR]` is your host's in-repo agent directory — `.claude` on Claude Code,
> `.agents` on Codex (`[SKILLS_DIR]/dev/references/host-adapters.md` § `[AGENT_DIR]`).
> Substitute it; never write a literal `.claude/` path on another host.

**`team` is a wrapper around `dev`.** It runs `dev`'s lifecycle — every step, unchanged except where § What `team` adds to `dev` replaces it — for every change in the approved scope, and adds only what running that lifecycle unattended across many changes requires.
<!--
duvet= docs/specs/fx-dev-authority/index.md#req-001-dev-hands-off-at-an-unmerged-pull-request
duvet= type=implication
duvet# A `dev` lifecycle that `team` is not running MUST go no further than handing an unmerged pull request back to the user, and a later request to merge it MUST be handled as a standalone request that rechecks the live merge gates before merging.
-->
`dev` stops at the first PR boundary and never merges; `team` does whatever needs doing, by itself, all the way through merge. The main session (you) acts strictly as coordinator — no code, no commits, only delegation and quality control.

<!--
duvet= docs/specs/fx-dev-authority/index.md#the-team-coordinator-delegates-all-implementation
duvet= type=implication
duvet# The `team` coordinator MUST NOT implement a task's code itself and MUST route all implementation work through agents it spawns.
-->

<!--
duvet= docs/specs/fx-dev-authority/index.md#req-003-the-team-coordinator-never-commits
duvet= type=implication
duvet# The `team` coordinator MUST NOT create a commit itself, including a documentation-only correction.
-->

## ⛔ First action: load `dev` (BLOCKING)

**Before you write the Scope Brief, create a task, or spawn anyone, load `dev` in its Lifecycle role** (`Skill tool: skill='dev'`) and read it through. This skill does not restate `dev`'s lifecycle; it runs `dev`'s steps for each change, and every step number it cites (2.5, 4.5, 6.3, 8.1, …) is `dev`'s.

**Do not spawn any agent until `dev` is loaded in this session.** If you cannot say what `dev`'s Step 4.5 does without looking it up, you have not loaded it — stop and load it.

## What `team` adds to `dev`

- **Automatic, end to end.** Runs every `dev` step for every change in the approved scope without pausing for confirmation — several changes, waves, parallel implementers in worktrees (STEP 2.5). **This replaces `dev` § Multi-PR Tasks**: that one-PR-at-a-time, wait-for-approval rule belongs to the attended `dev` lifecycle, and `team` may have several PRs open at once.
- **Merges each PR itself.** Once a PR passes `dev`'s Step 8.1 merge gates and this skill's MERGE GATE CHECKLIST, `team` merges it. That replaces `dev`'s Step 8.4 hand-off: `team` never stops at a PR boundary while approved work remains.
  <!--
  duvet= docs/specs/fx-dev-authority/index.md#team-runs-may-merge-within-approved-scope
  duvet= type=implication
  duvet# A `team` run MAY merge a pull request it produced without seeking further user approval, provided that pull request's work falls within the scope the user already approved.
  -->
- **Runs to the end.** Keeps going until everything in scope is merged — or blocked and reported under the sprawl STOP rule — then shuts down (STEP 4).

Everything else — the Scope Brief, the local pre-PR review, reviewer and CI waits, the merge gates, the test-plan rules — is `dev`'s and applies unchanged. What this skill adds beyond the three points above is mechanism for doing them in parallel: worktrees, waves, the ledger, the change-doc Status flip across multi-PR changes, and shutdown.

### Restated here because they did not survive by reference

**Observed failure:** a lead skipped loading `dev`, so it never saw `dev`'s implementer spawn template or its pre-PR local review step. It hand-wrote implementer prompts with no skill load and opened PRs no local review had read. These two rules are therefore stated here in full, not only by reference, and gated at PR inspection and again at merge (MERGE GATE CHECKLIST rows 7 and 8):

1. **Every implementer spawn uses this template** — the handle, the tier, and the Scope Brief are mandatory (STEP 3 has the field rules):

   ```
   Agent tool:
     name:  "<handle>"                  # e.g. impl-0105A — REQUIRED
     model: "<large — see the size table>"
     prompt: "<STEP 2.5.3 WORKTREE PREAMBLE, when the implementer runs concurrently>

              Load the dev skill (Skill tool: skill='dev') and act in its Implementer role, then:

              <STEP 0 SCOPE BRIEF FOR THIS PR, VERBATIM>

              <the ONE job: change doc path, spec path, plan or fix list, acceptance criteria>
              - Tracking: <which items this PR completes; Status-flip instruction per STEP 3>
              - LONG COMMANDS: never end your turn while a command you need is still running, unless your host says its completion wakes you (on Claude Code only a call the host moved to the background "after running for 180s"). On Claude Code run it in the foreground (Bash timeout 600000, output to a log you read), split under that cap, never run_in_background.
              - Commit locally. Do NOT open a PR; push only if told to here."
   ```

   The `LONG COMMANDS` line is a MIRROR of `dev`'s Implementer standard of the same rule — the teammate it most protects is the Claude Code one, which is not woken by its own background command — so change both in one commit.

2. **Every PR passes `dev` Step 4.5 before it is pushed or opened.** You run the local review (`fx-review with local`, carrying the Scope Brief — Codex or Claude, whichever is the other model family from your host) over the implementer's branch and converge it — `dev`'s Local-Convergence Stopping Condition — before the Step 4.7 push. A PR with no converged local review pass behind it does not get opened, and does not get merged.

## ⛔ Critical Architecture Rule: Coordinator Owns the SDLC

**YOU (the coordinator) orchestrate each SDLC step per task.** You spawn focused, single-purpose agents for each step and handle cross-cutting concerns (reviewer passes, CI, merge gates) directly.

**Never hand a teammate `dev`'s Lifecycle role — the whole SDLC.** Implementers load `dev` in its **Implementer** role and get ONE focused job; every other teammate gets one focused job with its own skill. An agent handed a whole lifecycle inlines the implementation instead of delegating it, fills its context, and skips the later stages — observed in production, repeatedly.

That failure is about **prompt scope, not host capability**, which is why the rule holds everywhere as a design constraint. Two different host facts sit beside it, and neither replaces it:

- **Nested teams.** Claude Code forbids them — a teammate cannot spawn teammates — and that is the only case a platform enforces. Codex has no teams to nest.
- **Nested delegates.** Every host this catalog maps allows them: a Claude Code subagent can spawn subagents, a Claude Code teammate can spawn subagents (they run in the foreground), and a Codex child can spawn children. See `[SKILLS_DIR]/dev/references/host-adapters.md`.

Do not read a host that permits nesting as permission to hand one agent the lifecycle.

What nesting *does* buy, where the host supports it: a delegate may spawn helpers **inside its own single focused job** — an implementer fanning out reads across a large tree. That is not delegating the lifecycle, and this rule does not forbid it.

See `[SKILLS_DIR]/dev/references/host-adapters.md` for the operations this skill assumes and their mapping on your host.

---

## STEP 0: Understand the Work

1. **If given a spec file path:** Read it to extract all tasks.
2. **If given an issue URL:** Fetch it with `gh issue view`.
3. **If given a description:** Break it into discrete, parallelizable tasks.

Identify:
- Total tasks and their dependencies
- Which tasks can run in parallel vs. which must be sequential
- A sensible task grouping (1 implementer can own 1-3 related tasks). Each implementer's group is one PR: size it per `[SKILLS_DIR]/dev/references/pr-size.md`, apply the response its § Soft thresholds table gives for that group, and its § When a split is in scope for whether a split needs approval

### Do NOT pause to confirm scope on clearly-scoped requests (BLOCKING)

When the user's invocation is unambiguous — e.g. `implement all pending changes fully`, `ship all of these`, `do everything in docs/changes/`, a concrete list of PR numbers, or a single spec file — **treat that as the authoritative scope and proceed immediately to Step 1**. Do NOT pause to ask "should I do all 6 now or just wave 1 first to sanity-check?" Do NOT report `failure` to the Coder dashboard asking for scope confirmation when the user already gave it. Words like "all", "fully", "every", "the whole list" are explicit scope — honor them. A split that `[SKILLS_DIR]/dev/references/pr-size.md` § When a split is in scope, and when it is a stop says needs approval is still a stop, for that change only.

**You can still split execution into waves internally.** Wave-based execution (Wave 1: independent tasks in parallel; Wave 2: their dependents once unblocked; etc.) is the correct way to run a multi-PR team, and you should plan it that way. The rule is about **not stopping to ask the user** whether to do waves or which wave to start with — just plan the waves and execute them.

> **⛔ Waves are an INTERNAL execution concept — they MUST NEVER leak into a PR title (BLOCKING).** A wave/phase/step number is not a PR or issue. A `#<number>` in a PR title (`#4`, `(#4)`, `#123`) looks like plain text in the title bar, but on squash-merge the title becomes the commit subject, where `#N` auto-links to PR/issue #N in the repo. Writing `(#4)` to mean "wave 4" wrongly cross-links the merged commit (and PR) to whatever PR/issue #4 is — this has happened repeatedly and is exactly what we are stamping out. When you spawn implementers and when you author/verify titles before merge:
> - **No `#<number>` in any PR title** unless N is a real, existing PR/issue on the target repo that the PR actually references. Never pre-add a `(#N)` suffix — GitHub appends the real PR number at squash-merge time.
> - **No "Wave N", "Phase N", "Step N", batch/iteration labels, or change-doc numbers in titles.** They belong in the PR body only.
> - **Gate-check this before merge:** if a PR title contains a stray `#N` or wave/phase wording, rename it with `gh pr edit <N> --title "..."` before merging. A squash merge bakes the title into `main`'s history — a wrong cross-link there is permanent. See the `github` skill's "`#<number>` PR-Title Rule".

**Reserve confirmation for genuine ambiguity only:**
- Conflicting instructions ("ship 0051 — actually wait, also 0055?")
- Vague scope ("clean up the changes folder" without saying which)
- Destructive operations not implied by the request (deleting branches, force-pushing, dropping data)

If you find yourself drafting a "before I burn that compute, one quick check…" message in response to a clearly-scoped instruction, stop. Delete the draft. Spawn the team.

### Build the Scope Brief (MANDATORY)
Before spawning anything, write down the **Scope Brief**. It is what every teammate and every reviewer will be judged against, and it must carry the user's own framing — not your summary of it. Full definition: `[SKILLS_DIR]/dev/references/scope-contract.md`.

```markdown
### Scope Brief
- **Verbatim request:** "<the user's exact words, quoted, never paraphrased>"
- **Interpreted scope:** <tasks, change docs, specs in play>
- **Deliverable type:** <docs | code | spec | research | config | mixed>
- **Explicitly out of scope:** <what must NOT be touched or flagged, with reasons>
- **Size signal:** <narrow | normal | open-ended>
- **Known-and-accepted:** <deliberate states a reviewer would otherwise flag>
```

**When the run groups the work into several PRs, derive one brief per PR**: the verbatim request unchanged, its **Interpreted scope** set to that PR's piece and its **Explicitly out of scope** adding the other pieces as later PRs (`dev` Step 2.5). Below, "this brief" means that PR's brief.

**Every implementer prompt, every verify prompt, and every reviewer invocation MUST include this brief verbatim.** A reviewer that does not know what was asked for reports the work the team deliberately did not do, and the coordinator pays for it in filtering time on every PR.

**Run the docs-layout check once for the whole run, now** — `dev` Step 2.5's `bash [SKILLS_DIR]/fx-setup/scripts/check-docs-layout.sh` — and record its output with the brief; every change's Step 2.5 reuses it rather than re-running it (`fx-setup` → `references/adoption.md` § Running the check).

### The sprawl STOP rule for autonomous runs

`/team` exists to run unattended for a long time, so **duration, task count, PR count, and effort are NEVER reasons to stop**. Working through an approved backlog is the job — do not check in between waves, and do not ask permission for the next approved task. The one exception is a split that `[SKILLS_DIR]/dev/references/pr-size.md` § When a split is in scope, and when it is a stop says needs approval: that is a stop for that change only — finish everything else.

<!--
duvet= docs/specs/fx-dev-authority/index.md#req-007-scope-growth-needs-the-user-s-approval
duvet= type=implication
duvet# Work that needs materially more than the request or approved contract implies — such as a subsystem the user never named, a migration, dependency, or breaking change, several pull requests where one was implied, or an architectural decision the user has not made — MUST NOT be implemented without the user's approval.
-->

Stop and inform the user **only** when a task requires something the approved contract does not cover:

- Work outside the spec, change document, or task list the user pointed you at
- An architectural decision no approved document has made
- A migration, dependency, or breaking change the contract never mentioned
- A destructive or irreversible action not implied by the request
- An unresolved review thread opened by a person on one of your PRs.
  <!--
  duvet= docs/specs/merge-gates/index.md#req-008-an-open-human-review-thread-hands-the-pull-request-back
  duvet= type=implication
  duvet# An agent MUST NOT reply to, resolve, or merge over an unresolved review thread opened by a person, and instead hands that pull request back to the user.
  -->
  That conversation is the user's: never reply to it or resolve it, and never merge over it. Record the PR as `blocked on human review — reported, not merged` (MERGE GATE CHECKLIST gate 2c)
- A review loop that `[SKILLS_DIR]/dev/references/scope-contract.md` § Convergence escalates to the user. Its gate stays unmet and the PR stops as that section says until the user decides, so push nothing further to it and never merge over it: record the PR as `blocked on review escalation — reported, not merged`, with every blocking finding left open and unfixed under it, and carry on with every other PR

When that happens, finish every task that IS covered, then report what is blocked and why in two or three sentences. Never halt the whole run for one out-of-contract task.

This rule and the "do NOT pause to confirm scope" rule above are the same rule seen from two sides: **the user's scope is authoritative — execute all of it without asking, and none of what lies outside it without asking.**

## STEP 1: Do NOT Provision a Team

**There is nothing to create.** The set of delegates is whatever you have spawned; it needs no name, no manifest, and no teardown. Skip straight to STEP 2 and start defining tasks — the team exists the moment you spawn the first implementer in STEP 3.

Treat any urge to "set up the team" first as a bug in your plan. If your host has a provisioning call, you still do not need it here; if it does not, nothing is missing.

**Host notes** — check these against `[SKILLS_DIR]/dev/references/host-adapters.md` for your host before assuming a failure is yours:

- **Claude Code:** the team is implicit and session-scoped, forming on the first `Agent` spawn with the main session permanently the lead. `TeamCreate`/`TeamDelete` no longer exist — calling one, or waiting on it, is a bug, and `team_name` is accepted-but-ignored. Teams are gated behind `CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1` (in `settings.json` `env` or the environment); if teammates never appear when you spawn them, that is almost certainly unset — report it rather than retrying. Config and the shared task list live at `~/.claude/teams/session-<first 8 chars of session id>/` and `~/.claude/tasks/<same>/`, written automatically — never edit or pre-author them.
- **Codex:** delegates form a tree rather than a flat roster, and concurrency is bounded per session — four slots *including you* on 0.145.0, so three live teammates. A spawn past the limit queues silently and looks exactly like one that hung. Three further facts decide whether a team forms at all, all detailed in the adapter file: spawn with `fork_turns: "none"` or you cannot set a teammate's tier; **`wait_agent` before your turn ends or the run terminates and takes every live teammate with it**; and delegation only happens because a skill explicitly asked for it — the session-level `<multi_agent_mode>` instruction suppresses sub-agents otherwise, which is why this skill says "spawn sub-agents" in those words and why a teammate that should fan out must be told to in its `message`.

## STEP 2: Create and Organize Tasks

Use `TaskCreate` for every task identified in Step 0. Set up dependencies with `TaskUpdate` (`addBlockedBy`/`addBlocks`) so work proceeds in the correct order.

**Where the host has no shared task list** (Codex has none), keep the same information in the ledger under `[AGENT_DIR]/team/` — one row per task, with its dependencies and state. Do not skip the step and do not invent a tool: the dependency order is what decides which teammates may run in the same wave.

**Task descriptions MUST include:**
- Exactly what to implement (files, components, endpoints)
- Acceptance criteria
- Which spec task(s) it maps to (if from a spec)

## STEP 2.5: Worktree Isolation Setup (MANDATORY for concurrent implementers)

**Why this step exists:** a teammate runs in the lead's working directory. On Claude Code, `isolation` passed on the `Agent` call itself launches a plain subagent rather than a teammate ([agent teams](https://code.claude.com/docs/en/agent-teams)), and an `isolation` value in a subagent definition does not stop it becoming a teammate that runs in the main session's working directory ([subagents](https://code.claude.com/docs/en/sub-agents)). Codex has no isolation flag at all. So do not rely on a host's isolation option: pre-create the worktrees, so the mechanism is the same on every host. Without real isolation, every concurrent implementer shares the coordinator's single working tree and git HEAD and they corrupt each other. The coordinator MUST pre-create one git worktree per implementer that will run concurrently, each on its own branch, and pin each teammate to its worktree via a prompt preamble.

**Skip this step only if you will run implementers strictly one-at-a-time** (fully sequential, never two implementers alive at once). In that single-writer case the shared tree is safe. The moment you want parallelism, this step is required.

### 2.5.1 Create one worktree per concurrent implementer

Worktrees **MUST** live under the repo's own `[AGENT_DIR]/worktrees/` directory — that is Claude Code's native worktree convention and the same shape works on any host, it keeps them inside the (writable) repo, and it survives a read-only parent filesystem. **NEVER** put them in `/tmp`, `$HOME`, or a sibling path outside the repo.

```bash
cd <REPO_ROOT>
git fetch origin --quiet
mkdir -p [AGENT_DIR]/worktrees
# one per implementer — name the worktree after the task/change, branch off origin/main
git worktree add [AGENT_DIR]/worktrees/<slug> -b <branch> origin/main
# e.g. git worktree add [AGENT_DIR]/worktrees/0004 -b refactor/0004-unified-config-service origin/main
```

**Ensure `[AGENT_DIR]/worktrees/` is ignored** before creating any (most projects already ignore their agent directory, but verify — this one may not). A nested worktree dir otherwise shows up as untracked in the main repo and can get swept into an implementer's `git add`. Use the repo-local, **untracked** `.git/info/exclude` so this scaffolding never dirties the coordinator's working tree or risks landing in a feature PR — do NOT append to the tracked `.gitignore`:

```bash
git check-ignore [AGENT_DIR]/worktrees/x >/dev/null 2>&1 || \
  printf '\n# team scaffolding (local only)\n[AGENT_DIR]/worktrees/\n[AGENT_DIR]/team/\n' >> .git/info/exclude
mkdir -p [AGENT_DIR]/team/waits
```

`.git/info/exclude` is never committed, so there is nothing to clean up later and `git status` stays clean.

**Symlink `node_modules`** (and any other gitignored, install-only dir the toolchain needs) into each worktree so `vitest`/`biome`/`tsc` resolve — a fresh worktree has no `node_modules`:

```bash
ln -s <REPO_ROOT>/node_modules <REPO_ROOT>/[AGENT_DIR]/worktrees/<slug>/node_modules
```

### 2.5.2 Smoke-test isolation BEFORE spawning real implementers

Spawn ONE cheap probe teammate (size **small** — see the size table in STEP 3) pinned to a worktree. Have it write a marker file in the worktree and confirm (a) the marker is **absent** in the main repo, (b) `pwd`/branch/toplevel are the worktree's, then clean up. Only proceed once it reports isolation OK. This catches a broken setup before any real code is written. (If the probe lands in the main repo, the workaround failed — stop and re-check paths.)

A confirmed gotcha: **the teammate's shell cwd RESETS to the main repo root after EVERY bash command** ("Shell cwd was reset to …"). That is exactly why the preamble below forces an absolute `cd` on every command — relative paths silently resolve against the MAIN repo, not the worktree. The host behaviour itself is the `shell` skill's § Host notes.

### 2.5.3 Pin each implementer to its worktree (prompt preamble)

Every implementer/verify/fix teammate that must operate in a worktree **MUST** have its spawn `prompt` START with this preamble (substitute the absolute path):

```
CRITICAL — WORKTREE ISOLATION. Your working directory is <ABS_WORKTREE_PATH>.
The shell cwd resets to the main repo after every command, so:
- Prefix EVERY bash command with `cd <ABS_WORKTREE_PATH> && `.
- Use ABSOLUTE paths (under <ABS_WORKTREE_PATH>/) for ALL file reads, writes, and edits.
- Pass `path: <ABS_WORKTREE_PATH>` to EVERY Glob and Grep call.
- Relative paths resolve to the MAIN repo, NOT your worktree — never rely on them.
Your branch <branch> is already created and checked out in this worktree; do NOT
create a new branch or run `git checkout`. Commit from inside the worktree, and push
from it only when your prompt says to.
```

### 2.5.4 Track the worktrees for cleanup

Remember each `(worktree path, branch, node_modules symlink)` triple you created — STEP 4 must tear them all down, except a blocked PR's or blocked change's, which it leaves in place.

## STEP 3: Execute Tasks (Coordinator-Driven SDLC)

**You loaded `dev` before doing anything else** (First action, above). It is the single source of truth for the development workflow — do not duplicate its instructions here. If you have not loaded it, stop and load it now; nothing below works without it.

For each task (or group of parallel tasks), walk through `dev`'s SDLC steps yourself, Steps 0–8.2, then merge in place of Step 8.4. For each step, decide:

1. **Can I handle this step directly?** (e.g., invoking a skill, running a `gh` command, pushing the candidate head from a worktree) → Do it yourself.
2. **Does this step require writing/modifying code?** → Spawn a focused agent with a single-purpose prompt for just that step. Implementation and fixes go to an implementer, spawned with the template in **Restated here because they did not survive by reference**.

### ⛔ ALL spawns MUST carry a handle (BLOCKING)

**Every spawn you make as the team coordinator — implementer, verify, fix, anything — MUST carry a handle** (`name` on Claude Code, `task_name` on Codex). The handle is what makes a teammate addressable for a mid-flight correction and identifiable in its own report — on Claude Code it is also what puts it in the team config's `members[]`, and on Codex it becomes the canonical `/root/<task_name>` that `list_agents` and `wait_agent` speak. Omitting it produces an effectively anonymous worker you can't message or steer by name, defeating the point of `/team`.

**Do not try to name or route the team.** Every delegate joins the coordinator's set automatically; there is no roster to address. On Claude Code specifically, the `team_name` input is accepted but ignored (and deprecated in hook payloads) — passing it does nothing, so drop it.

```
Agent tool:
  name:      "<short-descriptive-handle>"    # ← REQUIRED, NO EXCEPTIONS
  subagent_type: "general-purpose"            # Claude Code; a skill is never an agent type
  model:     "<per the size table below>"     # ← pick deliberately, do not default
  prompt: "..."
  run_in_background: true                    # usually — never in a headless session (host-adapters.md § Headless sessions)
```

It carries no `mode` and no `isolation`: a teammate inherits the lead's permission mode (`mode` is deprecated and ignored), and `isolation` on the call would launch a plain subagent instead of a teammate (STEP 2.5).

That block is Claude Code syntax, shown as an example of the delegate operation (host-adapters.md, op 1). The same spawn on Codex:

```
spawn_agent:
  task_name:        "<short-descriptive-handle>"   # ← the handle; becomes /root/<task_name>
  fork_turns:       "none"                         # ← REQUIRED to set model/effort at all — see below
  model:            "<per the size table below>"
  reasoning_effort: "<raise it for judgment-heavy roles>"
  message:          "..."                          # the ONLY context the child gets under "none"
```

**On Codex, `fork_turns` is not optional bookkeeping.** Omitting it (or passing `"all"`) makes the child a full-history fork that inherits the coordinator's entire context *and* its model and effort, and the host then **rejects** a `model`/`reasoning_effort` override outright — so the size table below becomes unreachable and every teammate silently runs at the coordinator's tier. Pass `"none"` and put the whole job, including the Scope Brief verbatim, in `message`.

The handle should be specific and human-readable so it's useful in logs and when messaging a teammate (e.g., `impl-0105A`, `verify-pr-371`, `fix-0106-types`). One-shot generic names like `agent1` are bad. **Codex accepts only lowercase letters, digits, and underscores in `task_name`** and rejects the spawn outright otherwise, so spell those handles `impl_0105a`, `verify_pr_371`, `fix_0106_types` there.

Paths under `[AGENT_DIR]/team/` in this document are **scratch space** (host-adapters.md, op 7) — coordination artifacts, never part of a change. `[AGENT_DIR]` is your host's in-repo agent directory, per the Path note above.

**Self-check before EVERY spawn:** "Did I pass the handle under my host's field name — `name` on Claude Code, `task_name` on Codex? Did I pick a tier?" If either is missing, fix the call before sending it. This rule is non-negotiable.

### Pick an agent SIZE for every spawn

Choose by the **shape of the task**, not by how important it feels.

| Size | Use for |
|---|---|
| **large** | Implementers. Fix agents on an **undiagnosed** bug. Anything requiring design judgment. |
| **medium** | Browser verification. Fix agents handed an **exact, specified** patch. Mechanical work with a clear spec. |
| **small** | The worktree isolation probe (STEP 2.5.2). Pure inspection or summarisation with no judgment call. |

**Request the tier, not a model name.** "Spawn a large-model sub-agent" resolves to whatever the host currently offers at that tier, so this table does not go stale every time a model ships — and a hardcoded name silently becomes wrong rather than failing loudly. Where the host requires an explicit model, map the tier to its general-purpose **coding** models and nothing else; a model specialised for another domain is the wrong choice at every tier regardless of its size. In Claude Code that means the three coding tiers only — **never select `fable`.**

**Implementers stay `large`. Do not "optimise" them downward.** Implementation is judgment-heavy, and a weaker implementer that needs more iterations costs *more* than a stronger one that needs fewer — turn count, not per-turn price, is what dominates. A downgrade that adds two review rounds is a large net loss that looks like a saving.

Two constraints worth knowing rather than rediscovering:

- **Tier and reasoning effort are different dials, and not every host lets a skill set both.** Where effort is settable per spawn (Codex), raise it too for the judgment-heavy roles, not just the tier. On Claude Code, whose `Agent` tool reserves its `effort` parameter for an explicit request that this table does not make, the delegate inherits the session's effort and the tier is the only lever you have — do not expect a `large` delegate to think harder merely because the task is hard.
- **The smallest tier may carry a reduced context ceiling.** For read-heavy roles that is a feature: it bounds context growth for free. Check your host's limit in `[SKILLS_DIR]/dev/references/host-adapters.md` rather than assuming.

### Key orchestration principles

**Implementation steps** (planning, coding, testing) → Spawn focused agents. For any implementer that will run **concurrently** with another, give it an isolated worktree via STEP 2.5 and start its prompt with the worktree preamble — do NOT rely on `isolation: "worktree"` (on the call it makes the spawn a plain subagent rather than a teammate; see STEP 2.5). Give each agent ONLY its specific job — the change doc path, spec path, plan, and acceptance criteria. Do NOT tell it to follow the full SDLC. Always pass the handle (see above).

**Tracking updates ride in the implementation commit** (`[SKILLS_DIR]/dev/references/head-discipline.md` § The candidate head). Every implementer prompt MUST tell it to check off, in the same commit series as the code, the tracking items its own PR completes (the tracking doc the approved scope names — in an fx-adopted repo, `docs/tasks.md` or the change doc's task list). The Status-flip split below is the same rule applied to the one field that must not flip early.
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
**Every implementer and fix prompt — the Status-flip ones below included — also carries this line verbatim**, a MIRROR of `fx-setup` → `references/adoption.md` § Who gates on what's write rule kept in step with `dev` Step 4's copy, because the delegate cannot follow a link: "WRITE TARGETS: before writing or creating any tracking, docs or review-rules file, check its path from the repository root down — relative, no `..` component, no component a symlink (ancestors included) — and if any check fails, write nothing to it and report the path. Then act on exactly the path you checked, from that same root: resolve it with `git rev-parse --show-toplevel`, write nothing if that prints nothing, and either run the check and the write in one subshell that has entered the root or write `<root>/<path>` with a file tool — never a path relative to the working directory. Any test that decides a write runs from that root too."

**A tracking-only commit later in the lifecycle is a defect, not an alternative.** It is not impossible — the recovery path below exists for exactly that — but it costs what this ordering was written to avoid: the push moves the head, so it re-enters at step 7 of § The candidate head and re-spends the hosted-review and CI cycles it invalidated. Treat one as an implementer prompt that was missing this instruction, and fix the prompt for the next PR.

**In an fx-adopted repo** (`dev` Step 2.5 recorded `FX_DOCS=adopted`), when you spawn the implementer for the FINAL piece of a change, your prompt MUST include: "This is the final implementing PR for <change>. In the same commit, flip `**Status:** draft` → `**Status:** complete` in `docs/changes/<NNNN>-*.md` AND flip `status: draft` → `status: complete` for that change's entry in `docs/index.yml`. Sync `docs/index.md` if present." For every NON-final implementer on the same change, your prompt MUST include: "Leave the change-doc `**Status:**` field and `docs/index.yml` entry untouched — the final PR flips them." This split prevents rebase-conflict storms across multi-PR changes and ensures the final PR carries the Status flip atomically. For a native contract document, flip its own status field only if it has one and its convention sets it on implementation, under the same final-PR-only rule; otherwise there is nothing to flip.

<!--
duvet= docs/specs/fx-dev-authority/index.md#req-004-implementer-delegates-do-not-drive-the-pull-request
duvet= type=implication
duvet# An agent acting in the `dev` Implementer role MUST NOT create or edit a pull request, or launch or wait on reviewers or CI.
-->

**⛔ No spawned agent opens or edits a PR (BLOCKING).** PR creation and every PR metadata edit are yours, run in this session with `gh pr create` / `gh pr edit` and the `github` skill's **"PR conventions block"** in hand — `dev` Step 5 forbids spawning a sub-agent for them, and the Implementer role opens and edits no PR. Load `github` before your first PR.

This is not hypothetical. In an observed run, three implementation agents that opened their own PRs all received the TITLE rule — because this skill restates it inline below and gates it at merge — and none received the BODY rule, which lives only in `github`. All three PRs shipped hard-wrapped bodies that render ragged on GitHub. A spawned agent inherits your prompt, not your skills, so a convention that lives only in a skill it never loaded does not reach it; keeping PR metadata in the session that loaded `github` removes that gap rather than patching it per prompt.

**PR creation** → `dev` Step 5, done by you via `gh pr create`, never delegated. Only after `dev` Step 4.5 has converged on the branch and Step 4.7 has pushed its candidate head. Load `github` skill first. **⛔ The `--title` MUST be a conventional-commit subject — `type(scope): description` — matching the canonical regex `^(feat|fix|docs|refactor|chore|test|perf|build|ci|style|revert)(\(.+\))?!?: .+` (see the github skill's "Use Conventional Formats"). Do NOT write a prose title; running `gh pr create` directly does NOT exempt you from the conventional-commit rule. Verify the title against the regex before AND after creation.** (Prose titles written without the PR conventions block in hand are exactly how non-conventional titles have slipped onto `main`.)

**Review and CI steps** (Copilot review, CodeRabbit review, CI monitoring, feedback resolution) → **Own these as the coordinator: you read the output, you classify, you decide.** They are lightweight skill/command invocations, and the judgment in them is never delegated. On a host whose long waits require a waiter child (`[SKILLS_DIR]/dev/references/host-adapters.md` § Long waits — Codex), that child does one mechanical thing, running the script and reporting its `STATUS=` line, and it does not classify anything; ownership stays here. **Pass the PR's STEP 0 Scope Brief into every reviewer invocation that accepts one, and apply it when triaging every reviewer that does not** (Copilot and the CodeRabbit GitHub App accept nothing). A finding covered by the brief's out-of-scope list is recorded as deferred with the covering exclusion — never silently fixed, never silently dropped, and never a reason to widen a teammate's PR. Use each reviewer's waiter or read-only inspection first, classify and deduplicate findings under `dev` Step 2.5, then invoke feedback resolvers only for the classified disposition. Never let a resolver implement unclassified feedback or modify task trackers for deferred feedback.

**⛔ NEVER `sleep` or poll waiting for anything.** Every wait — Copilot, CodeRabbit, CI — runs as a long-running wait script (host-adapters.md, op 6), never in a foreground call — a headless session is the one exception, below — and never as a chain of sleeps, and never as `gh pr checks --watch`. How its completion reaches you, and whether waiting on a teammate is forbidden or mandatory, is host-specific — see **Waiting and reconciliation** below before you decide to idle. This is the single largest source of wasted coordinator turns and it is non-negotiable.

**Merge gates** → Always handle directly. See MANDATORY MERGE GATE CHECKLIST below.

**Per-PR ordering** → Run every PR through the ten steps in `[SKILLS_DIR]/dev/references/head-discipline.md` § The candidate head, and read § Evidence is SHA-scoped, § Batch findings, and § Waiter scheduling order before the first spawn. On a multi-PR run this is where the wall clock actually goes.

**Browser verification** → Spawn a dedicated verify agent if the task has UI changes.

### Parallelization

- **Size every wave to your host's concurrency limit, and read the limit rather than assuming it.** Codex 0.145.0 gives four slots *including the coordinator* — three live teammates, and a fourth spawn queues silently, which is indistinguishable from a hung one. Claude Code does not publish a fixed number; treat a wave beyond a handful as its own risk.
- Spawn multiple implementers simultaneously for independent tasks — but ONLY after giving each its own **pre-created worktree** per STEP 2.5 (`isolation: "worktree"` does not give a teammate its own worktree — STEP 2.5). Each implementer works in its own worktree on its own branch.
- For dependent tasks, wait until the blocking task's PR is merged before spawning the next implementer. If that change is blocked instead — its PR (e.g. on human review), or the change before its push — its dependents are blocked with it — report them alongside it, never start them on an unmerged base
- After merging, repeat for newly-unblocked tasks
- If you skip STEP 2.5, you MUST run implementers strictly one-at-a-time (never two alive at once) — concurrent implementers without real worktrees share one working tree and clobber each other

### Waiting and reconciliation (NON-NEGOTIABLE)

**⛔ The rule: never burn coordinator turns on a timer.** No `sleep` loops, no `gh pr checks --watch`, no re-reading state every 30 seconds to see whether anything moved. The full discipline — what counts as an external completion, why a poll loop costs you more than anyone else on the team, and the ways a hand-rolled wait fails without erroring — is in `[SKILLS_DIR]/dev/references/background-waits.md`; read it once and apply it to every wait below.

**The mechanism that replaces polling is host-specific, and getting it backwards ends the run.** Check `[SKILLS_DIR]/dev/references/host-adapters.md` (op 3) for your host:

- **Claude Code — completion notifies you.** Reviewer waiters, CI waiters, and teammate agents all wake you on exit; that is your only scheduling mechanism, and blocking on one is the bug. Teammates keep running while you are idle. That wake is yours alone: a teammate is not woken by its own background command (`[SKILLS_DIR]/dev/references/host-adapters.md` § A delegate's own long commands).
- **⛔ Codex — nothing notifies you, and ending your turn kills every live teammate.** A child's `FINAL_ANSWER` is delivered with `trigger_turn: false`: it sits in your context until your *next* turn rather than waking you, and if you stop before it lands, the run terminates and the teammate is interrupted mid-task. So you **must** `wait_agent` on your outstanding teammates before your turn ends — that is not polling, it is the host's blocking primitive, and it costs one turn rather than one per check. Give it a `timeout_ms` measured in minutes; Codex asks for long waits precisely so the primitive does not degrade into busy polling. Use `list_agents` for a status snapshot inside the same turn.

- **⛔ Headless session, any host — nothing will wake you, so never end your turn while a wait is outstanding.** Check `[SKILLS_DIR]/dev/references/host-adapters.md` § Headless sessions first: if the run is non-interactive, has no user to reply mid-run, or ends when your turn does, the Claude Code line above does not apply. Run every waiter in the foreground on the shorter budget that section prescribes, relaunching on `STATUS=PENDING`; wait for every teammate to return; and carry the whole run — every change, through its merge and STEP 4's shutdown — before you reply. Observed: a headless agent followed "end your turn and be woken", ended its turn, and skipped every review and CI gate.

A coordinator that reads the Claude Code line on Codex spawns one teammate, declines to "block", ends its turn, and takes the teammate down with it — which looks exactly like a team that never formed. A headless coordinator that reads it anywhere does the same.

#### ⛔ `idle` is not `completed` — silence is never progress

**A teammate whose status reads `idle` has STOPPED, and it will not resume on its own.** It has ended its turn — parked awaiting input, or reporting progress mid-task — and it sits there indefinitely until a message nudges it (op 4). A *completed* teammate is a different state, and only that one settles the wait you are holding.

Reading an idle teammate as "still working, it will tell me when it lands" produces a **mutual stall**: you go quiet waiting for a completion that will never fire, while the teammate waits for a message you will never send. Neither side is blocked, nothing errors, nothing is logged, and the run simply stops. Observed: a 49-minute stall in which the delegated work had finished within the first minute.

- **Suspect a stall whenever a teammate reports progress rather than a result** — check the artifact it says it is waiting on (log mtime, process, PR) yourself. This holds on every host, because it relies on nothing the host does for you. An idle notice saying it is waiting on its own background task or a completion notification is the commonest case — on Claude Code a teammate's own background command does not wake it (`[SKILLS_DIR]/dev/references/host-adapters.md` § A delegate's own long commands): if the process has exited and its log is complete, message it to read the log and finish (commit, report); if it is still running, message it to stop that command through the host and rerun it in the foreground, split under the cap, or to report it to you if it cannot be split.
- **On unexplained silence, call your host's agent-status listing before waiting any longer** — `TaskList` on Claude Code, `list_agents` on Codex (`[SKILLS_DIR]/dev/references/host-adapters.md` op 3). A teammate showing `idle` that you believe is still working needs a message, not more patience.
- **On Claude Code specifically, never file an `idle_notification` and go idle yourself.** That host notifies you for both idle and completion and the two read alike at a glance, but only completion ends your wait — so read it, then nudge or accept completion. On Codex nothing notifies you at all (see the Codex line above), so the same stall arrives as pure silence, which is why the check above is a standing habit rather than a reaction to a notification.

**The no-polling rule binds every teammate you spawn, not just you** (`[SKILLS_DIR]/dev/references/background-waits.md` § The rule binds delegates too). Carry it into every implementer prompt that could wait on a long-running tool.

#### The ledger

Keep `[AGENT_DIR]/team/waits/ledger.json` — one row per tracked teammate and per tracked PR, recording its last known state and what you are waiting on for it. It exists so a wake is a cheap diff instead of a re-derivation of the whole run.

Each PR row also carries **the candidate head SHA** and, per channel, **the SHA that channel's last result observed** — the pair § Evidence is SHA-scoped is applied against. Keep one run-level row too, recording each reviewer's availability for § Reviewer availability is cached for the run.

#### Reconcile on wake, never on a timer

When **any** wake arrives — a notification where the host sends one, or a `wait_agent` returning where it does not — do **one batched pass**:

1. Read the ledger.
2. Read every log whose waiter has completed since the last pass.
3. Update every row that changed, in one go.
4. Dispatch whatever is now unblocked.
5. Go idle again — or, in a headless session, block on the next outstanding wait.

**Batch the inspection.** One pass over all open PRs, not one `gh` call per PR per wake. While anything is in flight you get free wakes, so stall detection costs you no dedicated turns at all.

#### The silence backstop

The only case reconcile-on-wake misses is *everything* going quiet at once. Guard it with a single long-interval `ScheduleWakeup` (~30 minutes) — **not** a `sleep`, which holds a turn open. This applies only where the host both schedules wakeups and keeps teammates alive across an idle coordinator; on a host where ending the turn ends the run (Codex), there is no idle to guard — the `wait_agent` you are already inside *is* the backstop, so give it a generous `timeout_ms` instead. Nor does it apply in a headless session on any host: nothing outlives your turn to be woken, so you are always blocked on some wait instead.

Every waiter has its own 900 s budget and always exits, so its wake — a notification, or the `wait_agent` on its waiter child — arrives well inside that window. The backstop should essentially never fire. **Do not shorten it**: a short interval is polling at full coordinator context wearing a different hat.

#### Re-launching a `PENDING` waiter

<!--
duvet= docs/specs/merge-gates/index.md#req-010-gates-fail-closed
duvet= type=implication
duvet# A timeout, a pending result, a failed or partial read, or the absence of CI MUST NOT be treated as a passing merge gate.
-->

`STATUS=PENDING` means the reviewer or check is still running — not a verdict, not a failure. Relaunch it if you still need that gate — never on a PR under a no-change escalation (`[SKILLS_DIR]/dev/references/scope-contract.md` § Convergence) — in the same shape as the first launch (`[SKILLS_DIR]/dev/references/host-adapters.md` § Long waits): backgrounded on Claude Code, a fresh waiter child on Codex, in the foreground in a headless session (§ Headless sessions).

**Prefer to have other work in flight while it runs.** If you have other PRs to advance, do that and pick the relaunched waiter up on its wake; that is strictly cheapest. Only when you have nothing else to do is it worth relaunching immediately and waiting on it alone. On a host where waiter children occupy concurrency slots, count the relaunch against the limit below before starting it.

---

## MANDATORY MERGE GATE CHECKLIST (BLOCKING)

**BEFORE running `gh pr merge` on ANY PR — no matter how small — you MUST verify ALL of the following. This is non-negotiable. A single unmet condition means DO NOT MERGE.**

<!--
duvet= docs/specs/merge-gates/index.md#required-checks-gate-every-merge
duvet= type=implication
duvet# A pull request MUST NOT be merged while any required check on it is failing or has not completed, except a `CodeRabbit` check whose own result on the commit being merged names a rate limit as its only failure, once that degradation is recorded and everything CodeRabbit already delivered is settled.
-->

<!--
duvet= docs/specs/merge-gates/index.md#req-010-gates-fail-closed
duvet= type=implication
duvet# A timeout, a pending result, a failed or partial read, or the absence of CI MUST NOT be treated as a passing merge gate.
-->

| # | Gate | How to verify | Blocking? |
|---|------|--------------|-----------|
| 1 | **CI checks green** | `gh pr checks <NUMBER>` — every check must pass, the `CodeRabbit` check included, with the one exception `dev` Step 8.1 names: a `CodeRabbit` check whose own result on the merge head names the rate limit as its only failure — confirmed on that SHA as Step 8.1 prescribes, never inferred from gate 2b's record alone — once gate 2b recorded `skipped (rate-limited)`. One failing for any other reason, or whose reason cannot be read, blocks | YES |
| 1b | **Codecov clean (if configured)** | `dev` Step 7.2's `codecov` result for the head: `not configured`, or 0 missing lines in the Codecov comment with `codecov/*` statuses passing — a green `codecov/patch` alone does not pass, and `configured, no report on head` is unmet and goes to the user | YES |
| 2 | **Copilot review RECEIVED and feedback RESOLVED** | Invoke `fx-review with copilot` — confirm 0 unresolved Copilot threads and a clean newest head review (opened no threads; Approval recommended or Needs a closer look, or an unrecognised headline judged clean per `fx-review` → `references/copilot.md` Step 2b) | YES |
| 2b | **CodeRabbit reviewed or correctly degraded** | Invoke `fx-review with coderabbit`: prefer a passing check with received feedback resolved; if CodeRabbit rate-limits, report once, resolve what it already delivered (blocking findings fixed, every posted thread settled), and record `skipped (rate-limited)` without blocking. That record does not by itself excuse a red `CodeRabbit` check: gate 1's exception still requires the check's own result on the merge head to name the rate limit and nothing else | NO when rate-limited |
| 2c | **No unresolved human review thread** | Read every thread per `github` → `references/graphql-patterns.md` § Pagination Pattern, as `dev` Step 8.1's thread gate runs it (`gh pr view` cannot return threads). A failed or short read leaves this gate unmet — never "no threads". A thread whose opening comment has no readable author counts as a person's. An unresolved thread opened by a person is a STOP for this PR, not a thread to settle: do not reply, do not resolve, do not merge — record it `blocked on human review — reported, not merged` and carry on with every other PR (sprawl STOP rule) | YES |
| 3 | **Implementation matches spec/task** | Read the diff and verify against requirements | YES |
| 4 | **Spec task marked complete** | Per `dev` Step 8.2 — the `[DOC_PATH]` diff check; N/A when `[DOC_PATH]` is `none` | YES |
| 5 | **PR description is clear** | Read PR body | YES |
| 5b | **PR title is clean AND conventional** | Title (a) is a conventional-commit subject — run the canonical check from the `github` skill's "Use Conventional Formats" (a plain prose title with no `type:` prefix FAILS) — AND (b) has NO stray `#<number>` (only a real PR/issue ref) and NO wave/phase/step/change-doc number. Fix with `gh pr edit <N> --title "type(scope): …"` before merge — squash bakes the title into `main` | YES |
| 5c | **PR body is NOT hard-wrapped** | Run the canonical **"Mechanical body check"** from the `github` skill — it exempts lists, tables and code blocks, judges only prose, and exits 1 printing `HARD-WRAPPED` when prose clusters in the 60-100 column band. Do NOT substitute a `sort -rn \| head` on line lengths: the longest lines are usually exempt ones, so it passes a body whose prose is entirely wrapped. Fix with `gh pr edit <N> --body-file <file>` and re-run before merging | YES |
| 6 | **Browser verification completed** | Spawn a verify agent if needed (see below) | YES |
| 7 | **Local pre-PR review converged on this change** | The ledger shows `dev` Step 4.5 ran on this branch with the Scope Brief and converged — or its unavailability is recorded as the permitted degradation — before the candidate head was pushed, and any material delta since was re-covered (`dev` Step 6.1) | YES |
| 8 | **Every implementer spawn loaded `dev` in the Implementer role** | Every implementation and fix spawn for this PR used the template in **Restated here because they did not survive by reference**. If one did not, fix the template for every later spawn, and have a correctly loaded implementer check that spawn's commits against `dev`'s Implementer standards (Test Policy, commit-subject rule) before merging | YES |

### ⛔ Reviewer Gates (Gates 2 + 2b) — CRITICAL

> **The local reviewer runs first — and it is the ONLY local reviewer.** You run it as `dev` Step 4.5, via `fx-review with local` over the implementer's branch (`codex` when you run on Claude Code or another non-Codex host, `claude` when you run on Codex — `fx-review` § Picking the local reviewer), passing the Scope Brief, and converge it before the Step 4.7 push (gate 7).

<!--
duvet= docs/specs/fx-dev-authority/index.md#req-004-implementer-delegates-do-not-drive-the-pull-request
duvet= type=implication
duvet# An agent acting in the `dev` Implementer role MUST NOT create or edit a pull request, or launch or wait on reviewers or CI.
-->

> Implementers do not run it: their role launches no reviewer. **Not `codex review --base main`** — that CLI rejects `--base` together with a prompt, so the promptless form cannot carry the brief and reports the work the change deliberately did not do. **Nor a hand-rolled `claude -p`** — the bundled script is what makes that run read-only and MCP-free. Prefer it **converged** (`[SKILLS_DIR]/dev/references/scope-contract.md` § Convergence — no blocking finding left unresolved, not zero output). **There is no local CodeRabbit pass; the `cr` CLI is not used.** Gate 2b is the PR-level CodeRabbit review, which applies only when the GitHub App is configured — its waiter reports `STATUS=NOT_CONFIGURED` otherwise, which is terminal and expected for most repos. If CodeRabbit rate-limits, resolve findings already received, record `skipped (rate-limited)`, and continue; never wait for its cooldown.

**As coordinator, YOU own reviewer waits, and you never spend turns polling them.** Launch the Copilot and CodeRabbit waiters — the only two that exist — concurrently, in the shape your host's row prescribes (`[SKILLS_DIR]/dev/references/host-adapters.md` § Long waits): on Claude Code, one message with every call backgrounded to its own log, woken by a completion notification per reviewer, and no sub-agent involved; on Codex, one small-tier waiter child per reviewer that you `wait_agent` on; in a headless session, in the foreground per § Headless sessions. There is no execution mode to pick — read your host's row and follow it.

**Where waiters are children, they spend the same concurrency slots your implementers do.** Codex allows three live teammates, so launching Copilot, CodeRabbit, and CI together consumes every slot and leaves the coordinator unable to advance any coding or fix work. A fourth child does not fail — it queues, and a queued waiter is indistinguishable from a hung one. That slot arithmetic is the local reason to follow **§ Waiter scheduling order** here: reviewer waiters first, one slot kept free, the CI waiter launched last and only on a head with no unresolved blocking review finding. Skip any reviewer this run has already recorded `NOT_CONFIGURED` (§ Reviewer availability is cached for the run).

```
# Claude Code spelling: reviewers in one message, every one run_in_background: true.
# On another host, same waiters, that host's shape (host-adapters.md § Long waits) —
# on Codex, one small-tier waiter child per script that you wait_agent on.
# Each command creates the log dir itself: if it does not exist the REDIRECT fails
# before the waiter ever starts, so you get no STATUS line at all — the one failure
# the whole protocol exists to prevent. `mkdir -p` is idempotent; never rely on an
# earlier step having created it.
Bash: mkdir -p [AGENT_DIR]/team/waits && bash [SKILLS_DIR]/fx-review/scripts/wait-for-copilot-review.sh <PR_NUMBER> \
        > [AGENT_DIR]/team/waits/copilot-<PR_NUMBER>.log 2>&1
Bash: mkdir -p [AGENT_DIR]/team/waits && bash [SKILLS_DIR]/fx-review/scripts/wait-for-coderabbit-review.sh <PR_NUMBER> \
        > [AGENT_DIR]/team/waits/rabbit-<PR_NUMBER>.log 2>&1

# LATER — once the reviewers above have converged on this head:
Bash: mkdir -p [AGENT_DIR]/team/waits && bash [SKILLS_DIR]/dev/scripts/wait-for-ci-checks.sh <PR_NUMBER> \
        > [AGENT_DIR]/team/waits/ci-<PR_NUMBER>.log 2>&1
# On its terminal verdict — TERMINAL_PASS and NOT_CONFIGURED too; PENDING twice and
# ERROR are hand-backs to the user — `dev` Step 7.2: `resolve-pr-feedback`
# with `sources: ci,codecov`. It is the only Codecov pass in the lifecycle.

# On each wake — a notification, or the wait_agent that returns: read the log,
# branch on its STATUS= line, classify its findings in the ledger, then combine
# every channel's outstanding blocking findings and review-rule entries
# (fx-review Step 6, which `dev` 6.3 per-reviewer step 2 records) into ONE set,
# hand that whole set to a SINGLE fix teammate, and push once (§ Batch findings)
# — one teammate for all channels, never one per channel. You never commit: the
# fix teammate lands the rules. Only AFTER that push do you invoke
# `resolve-pr-feedback` for each reviewer's source, with its blocking threads
# annotated `already fixed in <sha>` (scope-contract.md § Resolver dispositions)
# and threads whose rule that push landed annotated `review rule in <sha>`,
# plus `escalation: no-change (fired)` on the round where scope-contract.md
# § Convergence's no-change signal fires and `escalation: no-change (in force)`
# on every later round until the user decides — handed an UN-fixed blocking
# disposition, it returns it to you unfixed and leaves its thread open. Under
# either value the ONE set holds no blocking finding: (fired) pushes only that
# round's rules, and nothing when it has none; (in force) spawns no fix teammate, pushes nothing, and holds
# them for the report.
```

<!--
duvet= docs/specs/merge-gates/index.md#req-009-gate-evidence-covers-the-commit-being-merged
duvet= type=implication
duvet# A pull request MUST be merged only on evidence about the exact commit being merged: its check results taken on that commit, and review that covers every change that commit contains.
-->

**On every wake**, record the result against the SHA it observed and apply § Evidence is SHA-scoped — including stopping any CI waiter whose SHA the head has moved past, which also returns its slot to the wave.

**Before spawning a fix teammate**, apply § Batch findings across every channel that has reported for this head: local review, Copilot, CodeRabbit, browser verification, test-plan verification, and known CI failures go into one fix teammate and one push.

**Run every waiter in the shape your host's row prescribes** (`[SKILLS_DIR]/dev/references/host-adapters.md` § Long waits) and under the discipline in `[SKILLS_DIR]/dev/references/background-waits.md`.

Waiters exist for Copilot and CodeRabbit only, and those are the only two this workflow requests. Should an automated reviewer outside `resolve-pr-feedback`'s § Supported Reviewers table post threads anyway, they still gate the merge and you settle them by hand (`[SKILLS_DIR]/dev/references/scope-contract.md` § Injecting the brief into reviews) — a clean `resolve-pr-feedback` report does not cover them.

<!--
duvet= docs/specs/merge-gates/index.md#unresolved-reviewer-threads-gate-every-merge
duvet= type=implication
duvet# A pull request MUST NOT be merged while any review thread on it from a configured automated reviewer remains unresolved.
-->

<!--
duvet= docs/specs/review-protocol/index.md#req-018-a-blocking-finding-is-discharged-only-by-changing-the-artifact
duvet= type=implication
duvet# A blocking review finding MUST be discharged by a change to the reviewed artifact; a reply explaining it, or resolving its thread, does not discharge it.
-->

Apply `dev` Steps 2.5 and 6.3 as the canonical reviewer policy: maintain the coordinator-owned finding ledger, fix every **blocking** finding and only those (`[SKILLS_DIR]/dev/references/scope-contract.md` § Blocking — the class name does not decide it; a reviewer-originated Material or Substantive entry blocks whatever its class), and rerun only reviewer state invalidated by the latest delta. Do not restart every reviewer after each push or seek zero suggestions. Settle all required threads within the bounded remediation rounds.
<!--
duvet= docs/specs/merge-gates/index.md#req-013-a-degraded-reviewer-s-delivered-feedback-still-gates
duvet= type=implication
duvet# Feedback an automated reviewer already delivered MUST be settled before merge even when that reviewer is later rate-limited or reported as not configured.
-->
**If CodeRabbit reports a rate/quota limit or cooldown at any point, stop its loop immediately, report once, record `skipped (rate-limited)`, and continue without waiting or escalating — after fixing the blocking findings it already delivered and settling every thread it already posted.** The degradation waives only the passes that never ran (`fx-review` → `references/coderabbit.md` § CodeRabbit is optional when rate-limited), never work already on the PR. Copilot must still satisfy its mandatory review gate.

<!--
duvet= docs/specs/merge-gates/index.md#req-013-a-degraded-reviewer-s-delivered-feedback-still-gates
duvet= type=implication
duvet# Feedback an automated reviewer already delivered MUST be settled before merge even when that reviewer is later rate-limited or reported as not configured.
-->

If CodeRabbit is not configured (its waiter reports `STATUS=NOT_CONFIGURED`, exit 3), report once and proceed — that status is terminal, so never retry or wait it out — after settling any CodeRabbit thread already on the PR (`fx-review` → `references/coderabbit.md`'s `NOT_CONFIGURED` row). Do not silently skip ordinary failures; the optional exception is specifically for CodeRabbit throttling.

### Browser Verification Gate (Gate 6)

**Run it before the candidate head is pushed, not at the gate** — step 4 of § The candidate head. `verify-web-change` works from the branch diff against `main`, so it never needed a PR. At merge time this gate then checks a recorded result rather than starting the work.

For tasks with UI changes, spawn a dedicated verify agent as soon as the implementer reports implementation complete:

```
Agent tool:
  name: "verify-<slug>"                 # REQUIRED — addressable handle
  model:     "<medium — see the size table>"  # verification is mechanical
  prompt: "Load the verify-web-change skill (Skill tool: skill='verify-web-change').

           <STEP 0 SCOPE BRIEF FOR THIS PR, VERBATIM — mandatory for verify prompts too, per
            'Build the Scope Brief' above; without it the verifier reports
            deliberately-deferred behaviour as a failure>

           Verify branch <branch-name> in <ABS_WORKTREE_PATH> (no PR exists yet —
           work from the branch diff against main).
           Start the dev server and confirm the app loads without errors.
           Report back whether verification passed or failed, with details of any errors."
  description: "Verify <branch-name> in browser"
```

Fold any failure into the same batch as the local review findings, fix once, then push. If a UI change lands after the PR is open, re-verify only the delta and let that result ride with the next batched push.

**Why this gate exists:** CI does NOT catch runtime-only errors like circular dependencies, SSR failures, or broken module initialization.

<!--
duvet= docs/specs/merge-gates/index.md#merge-gates-apply-regardless-of-change-size
duvet= type=implication
duvet# The size, triviality, or follow-up status of a pull request MUST NOT be treated as grounds for waiving any merge gate.
-->

**If a "small" or "follow-up" PR:** Same rules. No exceptions. PR size is NEVER a reason to skip merge gates.

## PRE-MERGE: Change-Doc Status Flip (BLOCKING)

**Scope:** this section applies when the change document is an fx change doc (`dev` Step 2.5 recorded `FX_DOCS=adopted`). A native contract document follows STEP 3's native-document rule; with no contract document, this section does not apply.

**The FINAL PR for a change document MUST mark the change `complete` IN that PR — NOT in a follow-up.** A change doc still showing `**Status:** draft` after its last implementing PR merges is a bug; the docs lie about state and the index is out of sync with reality on `main`.

There are two places to flip, each a write target under `fx-setup` → `references/adoption.md` § Who gates on what's write rule (the implementer's `WRITE TARGETS` line):

1. **Change doc body** — `docs/changes/<NNNN>-<slug>.md` — flip the front-matter line `**Status:** draft` → `**Status:** complete`.
2. **Index** — `docs/index.yml` — flip `status: draft` → `status: complete` on that change's entry. Sync `docs/index.md` if the project keeps both.

### Whose job is it?

**The implementer is responsible for the flip** when they are shipping the final piece of a change: they MUST include the Status flip in the same commit series as the code. The PR body — which you write — notes "this completes 0094".

**Verify the flip is in the PR's diff as early as you can** — at PR inspection, not at the merge gate. A flip added after the gates have run is a new head, and it invalidates the CI and review evidence those gates just collected (`[SKILLS_DIR]/dev/references/head-discipline.md` § The candidate head). Fold it into the same batch as the reviewer findings if any are still open.

If the flip is missing when you reach the gates anyway:

1. **Do NOT merge.**
2. **Spawn a focused fix agent** to flip both files, its prompt carrying the `WRITE TARGETS` line verbatim. Never commit it yourself — Coordinator Rules below: the coordinator writes no code and creates no commits. Commit message: `docs(changes): mark <NNNN> complete`.
3. Record the resulting SHA as the new candidate head and **re-enter at step 7 of `[SKILLS_DIR]/dev/references/head-discipline.md` § The candidate head**, exactly as any other post-candidate push does: re-cover the delta with the hosted reviewers first — Copilot does not re-review a push on its own — then the CI wait, then the gates. Going straight to CI merges a commit no required reviewer has read. While a no-change escalation is in force for the PR (`[SKILLS_DIR]/dev/references/scope-contract.md` § Convergence), do neither step 2 nor this one: the PR is blocked on that escalation until the user decides.
   <!--
   duvet= docs/specs/merge-gates/index.md#req-009-gate-evidence-covers-the-commit-being-merged
   duvet= type=implication
   duvet# A pull request MUST be merged only on evidence about the exact commit being merged: its check results taken on that commit, and review that covers every change that commit contains.
   -->
4. Then merge.

This MUST NOT become a follow-up PR. Doing it post-merge means main spent some window in a wrong state, and the user sees a stale `draft` for every change you ship.

### Multi-PR changes

When a change decomposes into multiple PRs (e.g., 0090 split into 0090A and 0090B): only the LAST implementing PR flips Status. Earlier sub-PRs MUST leave Status as `draft`. The coordinator decides which PR is "last" — typically the final task in the change doc's task list. Tell THAT implementer explicitly in their spawn prompt to include the Status flip; tell every other implementer to leave Status alone (multi-PR rebases against a flipped Status field create spurious conflicts).

If you mis-identified which PR was last and you've already merged a sub-PR with `Status: complete` flipped early, the doc is wrong on main until the remaining PRs land — open a tiny corrective PR flipping it back to `draft` until the real final PR lands.

### Partial implementations

If a single PR is only a partial implementation of its change doc (more PRs to come), the PR MUST leave Status as `draft`. The Status flip rides only with the final piece.

## STEP 4: Shutdown

When all tasks are complete and every PR is merged — or blocked and reported under the sprawl STOP rule, such as a PR blocked on human review, a change stopped before its push, or a task blocked with either, which the final summary lists:

**Checks 1 and 2 apply to merged work only.** A blocked PR's or blocked change's tracking stays exactly as it is on `main` by design — its task unchecked, its change `draft` — because that work has not landed. "Correcting" it would mark unmerged work complete, which is the lie these checks exist to prevent.

1. Verify every spec task a **merged** PR completed is marked done — `dev` Step 8.2's check against each merged PR's `[DOC_PATH]`; skip where it was `none`
2. **In an fx-adopted repo,** **verify every change whose final PR merged is `status: complete`** on `main` — check both `docs/changes/<NNNN>-*.md` front-matter AND `docs/index.yml`. If any are still `draft`, you missed the pre-merge gate; open a corrective PR right now (the goal is the gate catches it pre-merge, but if it slipped, fix it before declaring done). A change whose final PR is blocked stays `draft`: never open a corrective PR for it.
3. Send shutdown requests to all active teammates (refer to each by `name`); each teammate approves and exits gracefully
4. **Tear down every worktree created in STEP 2.5, except a blocked PR's or blocked change's.** Those worktrees and branches survive untouched — the user picks the work up from them, an open PR still points at its branch, and a change blocked before its push has no other copy. For each other one, in order: remove the `node_modules` symlink first (so `git worktree remove` doesn't traverse into the shared deps), then `git worktree remove --force <path>`, then `git worktree prune`. Delete the branch with `git branch -D <branch>` only if it's unmerged/abandoned (a merged PR's branch is already gone from origin). Confirm `git worktree list` shows only the main repo plus the blocked PRs' and changes' worktrees, and `git status` is clean, before continuing.

   ```bash
   rm -f <REPO_ROOT>/[AGENT_DIR]/worktrees/<slug>/node_modules
   git worktree remove --force <REPO_ROOT>/[AGENT_DIR]/worktrees/<slug>
   git worktree prune
   git branch -D <branch>   # only if unmerged/abandoned — never a blocked PR's or change's branch
   ```
5. **There is no teardown step.** Do not look for one, and on Claude Code do not call `TeamDelete` — it no longer exists. Session-scoped team state is cleaned up automatically on exit; a shared task list that persists locally does so by design, so resumed sessions keep their tasks. That is expected, not a leak. Your only manual cleanup is the worktrees in step 4.
6. Report final summary to user — merged PRs, then every blocked PR or blocked change with its reason (e.g. the open human review threads), the tasks that depended on it, its tracking left untouched on `main`, and the worktree and branch left in place for it

---

## Coordinator Rules (NON-NEGOTIABLE)

- **ALWAYS load `dev` before anything else** — before the Scope Brief and before any spawn. This skill runs `dev`'s steps; it does not restate them.
- **ALWAYS spawn implementers with the template** in **Restated here because they did not survive by reference** — `Load the dev skill (Skill tool: skill='dev') and act in its Implementer role`, plus handle, tier, and the Scope Brief verbatim. A hand-written implementer prompt with no skill load is a merge-gate failure (gate 8).
- **NEVER push a candidate head or open a PR before `dev` Step 4.5's local review has converged on it** (gate 7).
- **ALWAYS pass a handle to EVERY spawn** — implementer, verify, fix, anything; `name` on Claude Code, `task_name` on Codex. The handle is what makes the teammate addressable for a correction and identifiable in its report; omitting it produces an anonymous worker you can't steer by name. No exceptions.
- **NEVER provision or tear down a team.** On Claude Code that means never passing `team_name` (accepted-but-ignored) and never calling `TeamCreate`/`TeamDelete` (removed) — the team is implicit, session-scoped, and cleaned up on exit. On any host: there is nothing to create, so an attempt to create it is a bug.
- **NEVER rely on `isolation: "worktree"` for a teammate** — a teammate runs in the lead's working directory, and the flag on the call launches a plain subagent instead of a teammate (STEP 2.5). For any implementers that run concurrently, pre-create real worktrees under `[AGENT_DIR]/worktrees/` and pin each via the prompt preamble (STEP 2.5). If you don't, run implementers strictly one-at-a-time. Always tear the worktrees down in STEP 4 — every one but a blocked PR's or blocked change's.
- **NEVER write code yourself** — all implementation goes through implementers
- **NEVER create branches or commits** — implementers handle this
  <!--
  duvet= docs/specs/fx-dev-authority/index.md#req-003-the-team-coordinator-never-commits
  duvet= type=implication
  duvet# The `team` coordinator MUST NOT create a commit itself, including a documentation-only correction.
  -->
- **NEVER delegate the full SDLC to a single agent** (`dev`'s Lifecycle role) — it inlines everything and skips the later steps. True on every host: the failure is prompt scope, not whether delegates can nest
- **NEVER delegate PR creation or a PR metadata edit** — load `github` and run `gh pr create` / `gh pr edit` yourself (`dev` Step 5). A spawned agent inherits your prompt, not your skills, so the PR conventions would not reach it.
- **NEVER read a teammate idling "waiting on a background task" as progress** — on Claude Code its own completion never wakes it; check the process and log, then recover it as § `idle` is not `completed` says.
- **NEVER skip PR inspection** — read every teammate's branch diff against its task before you open its PR (PRs open ready for review, `dev` Step 5, so there is no later "mark ready" step to inspect at)
- **NEVER merge without completing the MERGE GATE CHECKLIST** — every gate must pass, every time, for every PR
- **NEVER merge without Copilot review** — always invoke `fx-review with copilot` yourself. No exceptions.
- **ALWAYS attempt CodeRabbit when configured, but never block on its rate limits** — invoke `fx-review with coderabbit`; resolve feedback already received, then record `skipped (rate-limited)` and continue immediately if throttled. A red `CodeRabbit` check still clears gate 1 only when its own result on the merge head names the rate limit and nothing else.
- **NEVER `sleep` or poll on a wait.** Every reviewer and CI wait is a long-running script whose result you reconcile once, on the wake your host provides (notification on Claude Code, a returning `wait_agent` on Codex — **Waiting and reconciliation**), or — in a headless session — by blocking on it in the foreground and never ending your turn while one is outstanding. The only timer permitted in a run is one long `ScheduleWakeup` silence backstop. The full wait discipline — what counts as an external completion, and how a hand-rolled wait fails silently and totally — is in `[SKILLS_DIR]/dev/references/background-waits.md`.
- **ALWAYS run each PR through `[SKILLS_DIR]/dev/references/head-discipline.md`** — § The candidate head for the order, § Evidence is SHA-scoped for what a result proves, § Batch findings before any fix spawn, § Waiter scheduling order for launches, § Reviewer availability is cached for the run for `NOT_CONFIGURED`. Those rules live there and are not restated here; a coordinator that has not read them will reproduce the CI churn this workflow was rewritten to remove.
- **ALWAYS own Copilot review and CI monitoring** — reading the result and classifying it are coordinator responsibilities, never a sub-agent's. Launch their waiters concurrently in your host's shape (§ Long waits); where that shape is a waiter child, it reports `STATUS=` and nothing more.
- **ALWAYS pass a deliberate tier to every spawn** — see the size table in STEP 3. Implementers are `large`; never downgrade them. On Codex that also requires `fork_turns: "none"`, or the override is rejected and the teammate silently inherits your model.
- **ALWAYS verify task tracking per `dev` Step 8.2**, never by loading `project-management` — an implementation run checks the tracking its own PRs wrote; it does not manage the backlog
- **ALWAYS run the full merge gate checklist** even for "trivial" or "follow-up" PRs
- **NEVER merge without browser verification** — spawn a verify agent if needed. CI alone does NOT catch runtime errors.
- **In an fx-adopted repo,** **NEVER merge the FINAL PR of a change doc with `Status: draft` still in the diff.** The flip to `complete` rides in that PR, in both `docs/changes/<NNNN>-*.md` and `docs/index.yml`. If the implementer forgot, send a fix agent to their branch, then re-enter hosted review and CI on the new head before merging (§ The candidate head) — never while a no-change escalation is in force for the PR (`[SKILLS_DIR]/dev/references/scope-contract.md` § Convergence). Do NOT defer to a follow-up PR. See PRE-MERGE: Change-Doc Status Flip above.

## Handling Agent Issues

If an implementer reports problems:

1. Read the error details from their message
2. Spawn a new focused agent to fix the specific issue
3. If stuck after 2 retries, report to user and ask for guidance
