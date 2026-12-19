# Host Adapters

**The workflow skills describe operations. This file maps each operation to the host you are running on.**

Every orchestration skill in this catalog — `dev`, `team`, and the reviewer adapters — is written against the seven operations below. None of them is Claude-Code-specific as an *operation*; only the syntax is. Where a skill shows a concrete call, read it as an example of the operation, not as the only spelling of it.

**If your host is not listed here, map the operations yourself before running the skill, and add the mapping to this file.** An operation you cannot map is a real blocker — say so rather than improvising a substitute, because every one of these carries a guarantee the workflow depends on.

---

## The operations

| # | Operation | Guarantee the workflow relies on |
|---|---|---|
| 1 | **Delegate** | Work runs in a *separate context* with its own instructions, at a chosen capability tier, and reports back |
| 2 | **Load a skill** | The delegate begins with a named skill's full instructions in context |
| 3 | **Wait** | The coordinator can block on one or more delegates and read each result. **Whether a finished delegate wakes the coordinator, or the coordinator must ask, is host-specific — check your row before writing a wait loop or omitting one.** A headless session changes the answer on every host (§ Headless sessions) |
| 4 | **Message** | A correction reaches a *running* delegate without restarting it |
| 5 | **Ask the user** | Execution stops until a human answers; the answer is not inferred |
| 6 | **Run long, concurrently** | A multi-minute command runs without blocking the coordinator, and its output is retrievable |
| 7 | **Scratch space** | A working directory for coordination artifacts that is not part of any change |

---

## Host mappings

### Claude Code

| Op | Mapping |
|---|---|
| Delegate | `Agent` tool. `name` (addressable handle), `subagent_type`, `prompt`, `description`, `model` (tier), `effort`, `isolation`, `run_in_background`. `mode` and `team_name` are deprecated and ignored: a delegate inherits the parent session's permission mode |
| Load a skill | `Skill` tool inside the delegate's prompt: `Skill tool: skill='<name>'` |
| Wait | Completion notification for a backgrounded `Agent` wakes the coordinator and carries its result; a finished teammate's final answer arrives in its idle notification. `TaskStop` stops one. Nothing to poll, and a live teammate survives the coordinator's turn ending. (`TaskOutput` was removed in v2.1.277.) |
| Message | `SendMessage` to the agent's `name` or id |
| Ask the user | `AskUserQuestion` |
| Run long, concurrently | `Bash` with `run_in_background: true`, redirect to a log, read the log on notification. That is the lead session's shape; a delegate follows § A delegate's own long commands |
| Scratch space | `.claude/team/` (`[AGENT_DIR]` = `.claude`) |

Capabilities that shape orchestration here:

- **Teammates cannot spawn teammates.** One implicit, session-scoped team, and the main session is its lead for life. A subagent *can* spawn subagents of its own, up to three layers below the main conversation by default (`CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH`), and an in-process teammate's own subagents run in the foreground. The coordinator still owns every SDLC step — see § The coordinator-owns-the-SDLC rule is not a platform limit.
- **A named spawn becomes a teammate, unless it passes `isolation`.** With agent teams enabled (`CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1`), an `Agent` call with a `name` launches a teammate unless it is a fork or passes `isolation` on the call, which launches a plain subagent instead. `isolation` in a subagent definition does not stop it becoming a teammate, and the teammate then runs in the lead's working directory — which is why `team` pre-creates worktrees (`team` STEP 2.5).
- **Per-spawn reasoning effort exists but is opt-in.** A subagent definition's `effort` frontmatter and the `Agent` tool's `effort` parameter (v2.1.292+) override the session level; without them a delegate inherits it (`effortLevel` setting, `--effort`, or `CLAUDE_CODE_EFFORT_LEVEL`, which overrides both). The tool reserves the parameter for an explicit request from the user or from instructions, and the size tables in `dev` and `team` request a tier only, so on Claude Code the tier selects a model and does not select how hard the delegate thinks.
- **The `small` tier carries no smaller context ceiling** — the current models at every tier list the same 1M-token window (models overview, checked 2026-12-04), so do not count on the tier to bound a read-heavy role's context.
- A foreground `Bash` timeout is capped below the 900 s waiter budget, which is why waiters *must* be backgrounded — except in a headless session, which runs them in the foreground on a shorter budget (§ Headless sessions).
- **A delegate's own background command does not always wake it.** The lead session and a background subagent are woken when a `run_in_background` command of theirs finishes (documented). A teammate is not: observed on 2.1.345, a teammate backgrounded a long validation run, ended its turn waiting for the completion notification, and sat idle on finished results and uncommitted work without reporting. A foreground subagent's background commands stop when its run ends (documented). A teammate's foreground command is not moved to the background before its timeout (a 200 s command held, 2.1.345); a background subagent's can be moved after 180 s in an interactive session (documented).

### Codex

| Op | Mapping |
|---|---|
| Delegate | `spawn_agent` — `task_name`, `message`, `fork_turns`, and (only with `fork_turns` set) `model` / `reasoning_effort`. Returns the canonical name `/root/<task_name>`. **`task_name` accepts only lowercase letters, digits, and underscores** — a hyphenated handle is rejected outright, so `impl-0105a` must be spelled `impl_0105a` |
| Load a skill | Name the skill in the child's `message` **and give the absolute path to its `SKILL.md`** — there is no `Skill` tool, the child just reads the file |
| Wait | `wait_agent` (explicit, takes `timeout_ms`); `list_agents` for a status snapshot |
| Message | `send_message` (delivers without triggering a turn), `followup_task` (delivers and triggers one), `interrupt_agent` to stop one |
| Ask the user | A normal user turn — or structured user input where the host exposes it |
| Run long, concurrently | `exec_command`, which returns a `session_id` when its `yield_time_ms` elapses (**max 30 000 ms**, verified) and leaves the command running; re-read that session to collect the rest. See § Long waits below — a 900 s waiter needs a different shape here |
| Scratch space | `.agents/team/` (`[AGENT_DIR]` = `.agents`), or the host's own agent working directory |

Capabilities that shape orchestration here — all of the following verified against codex-cli 0.145.0 **and re-verified unchanged on 0.151.0**, on 2026-08-30, by reading the session's own developer instructions and by running spawn tests:

- **⛔ Waiting is explicit, and ending a turn kills live children.** A child's `FINAL_ANSWER` is delivered to the parent with `trigger_turn: false` — it lands in the parent's context but does **not** wake it. There is no completion notification. If the coordinator ends its turn while a teammate is running, the run terminates and the teammate is interrupted mid-task (observed: child aborted 0.2 s after the root's turn ended, `reason: interrupted`). **The coordinator must `wait_agent` before it stops.** This is the single largest behavioural difference from Claude Code, where the notification does wake you and blocking is the bug. Codex itself asks for long waits — *"prefer longer waits (minutes) to avoid busy polling"* — so give `timeout_ms` minutes, not seconds; a short timeout turns the blocking primitive back into a poll loop.

- **Teammates are first-class threads, so they are inspectable from outside the session.** Every spawn writes its own row to the shared thread store (`~/.codex/state_5.sqlite`) with `source = {"subagent":{"thread_spawn":{parent_thread_id, depth, agent_path, agent_nickname}}}`, plus an edge in `thread_spawn_edges(parent_thread_id, child_thread_id, status)` and its own rollout under `~/.codex/sessions/`. That holds for `codex exec` runs too, not just daemon-hosted ones. The in-session view is `list_agents` (`/root` plus each child and its state); out of session, the store and the rollouts are the ground truth. Note that `thread_spawn_edges.status` has been observed still reading `open` for children that finished long ago — do not treat it as liveness.
- **Delegation must be explicitly asked for.** Every session carries `<multi_agent_mode>`: *"Do not spawn sub-agents unless the user or applicable AGENTS.md/skill instructions explicitly ask for sub-agents, delegation, or parallel agent work."* A skill that means to fan out must say so in those words. Prose about "the Agent tool" does not read as an ask, and a child inherits the same restriction — so a child that should fan out has to be told to, in its `message`.
- **Four concurrency slots, including the coordinator** — at most three teammates active at once. Spawns beyond that queue, and a queued spawn looks exactly like a hung one. Size waves to the slot count.
- **`fork_turns` decides what the child sees, and gates the tier.** Omitted or `"all"` means a full-history fork: the child inherits the parent's whole context *and* its model and effort, and **override attempts are rejected**. Pass `fork_turns: "none"` to set `model`/`reasoning_effort` per spawn, which the size table in `dev`/`team` requires. The only other documented value is `"all"`; the openai/codex source (rust-v0.174.0, checked 2026-12-04) treats a legacy positive-integer count as a full-history fork, so it no longer sets the tier. With `"none"` the child sees only the `message`, so the Scope Brief must be in it verbatim.
- **Delegates CAN delegate.** Codex children spawn their own children, so the agent tree is not flat. The coordinator-owns-the-SDLC rule still applies (see below), but as a design choice rather than a platform limit.
- **No isolation flag exists, and all agents share one filesystem and one working directory.** Edits by one are immediately visible to the others. Worktree pinning by prompt preamble (`team` STEP 2.5) is the only isolation there is.
- **There is no three-model ladder to map the tiers onto.** Codex currently exposes two general-purpose coding models, so resolve the tier with the effort dial as well: `large` = the stronger model at `high`, `medium` = the same model at `medium`, `small` = the faster model at `low`. Do not report the tier as unmappable and silently default the spawn — that puts every teammate at the coordinator's model.
- **Collaboration tools are not callable from inside `functions.exec`.** They are deliberately absent from the `tools.*` namespace, so a spawn attempted inside a code-mode batch does not happen. Call them as direct tool calls (`to=functions.collaboration.spawn_agent`).

### Long waits: the 900 s waiter scripts, per host

Every reviewer and CI waiter in this catalog runs to a 900 s budget and prints a `STATUS=` line on exit. The workflow skills forbid polling because on Claude Code polling is pure waste — but *how you learn the script finished* is an operation (op 6 plus op 3), and it does not have the same answer everywhere. Take the shape from this table, not from the example syntax in a skill:

| Host | Shape |
|---|---|
| Claude Code | `Bash` with `run_in_background: true` and a redirect to a log; the completion notification wakes you; read the log then. A foreground call is capped at 600 000 ms by default (`BASH_MAX_TIMEOUT_MS`) — below the 900 s budget — and one that reaches its timeout is moved to the background, or stopped where auto-backgrounding is disabled (older versions killed it), so the call cannot carry the wait. **Do not delegate the wait to a sub-agent: it buys nothing over the notification.** |
| Codex | There is no completion notification and `exec_command` yields after at most 30 s, so a single call cannot span the budget. **Delegate the waiter to a teammate** — `spawn_agent` a small-tier child whose only job is to run the script and report its `STATUS=` line, then `wait_agent` on that child with a `timeout_ms` of minutes. That converts ~30 collection reads at full coordinator context into one blocking wait, and the child pays the context cost. Re-reading the `exec_command` session yourself is the fallback when delegation is unavailable, and it is the only external wait in this catalog where a bounded re-read is the correct behaviour rather than the forbidden one; a command whose own exit you need is not an external wait (§ A delegate's own long commands). |

The rule the skills state — *never spend coordinator turns on a timer* — is unchanged by either row. What changes is which mechanism satisfies it.

**Both rows assume an interactive session.** In a headless one, § Headless sessions below overrides the Claude Code row.

### Headless sessions

**Headless is a session shape, not a host**, and it overrides the wake-based rows above. Treat the session as headless when any of these holds:

- your instructions say the run is non-interactive, unattended, or one-shot;
- there is no user who can reply mid-run — nothing you ask will be answered before you finish;
- ending your turn ends the process, so nothing can wake you later.

If you cannot tell, treat it as headless: waiting in the foreground on an interactive host costs some idle time, while ending the turn on a headless one silently skips every gate still ahead. Observed: an agent running non-interactively followed "end your turn and let the notification wake you", ended its turn, and so skipped every review and CI gate it had been told to wait for.

**The rule: never end the turn while a teammate, reviewer, or CI wait is outstanding.**

- **Run each waiter script in the foreground**, blocking, with a budget below the host's foreground ceiling — every waiter takes `[TIMEOUT_SECONDS]` as its second argument. Keep the redirect to a log and read the `STATUS=` line when the call returns, exactly as for a backgrounded run. **Relaunch on `STATUS=PENDING`.** Foreground chunks are one wait: keep relaunching until together they cover the budget a single background run would have had (900 s), and only a `PENDING` at the end of that is the `PENDING` a skill's status table describes.
- **Wait for every teammate to return** before you reply — spawn it in the foreground, or block on it with the host's wait primitive.
- **Finish the whole workflow before replying**: `dev` to its Step 8.4 hand-off, `team` through its last merge and shutdown.
- **Ask the user (op 5) is unavailable mid-run.** Where a skill would stop to ask, finish everything the question does not block, then put the question in your final report.
- **Polling is still forbidden.** No `sleep` loops and no hand-rolled waits (`background-waits.md`); the bundled waiter scripts, run as above, are the only waits.

The "never block in the foreground — end your turn and let the notification wake you" rule applies only to sessions that can be woken.

| Host | Headless spelling |
|---|---|
| Claude Code | Foreground `Bash` (no `run_in_background`) with `timeout: 600000`, and the waiter's `[TIMEOUT_SECONDS]` at `540` so its bounded diagnostic tail still lands inside the call. Spawn teammates without `run_in_background` so the `Agent` call returns their result; spawn independent ones in one message so they run together. No `ScheduleWakeup` — nothing is left alive to wake. |
| Codex | Unchanged: the Codex row above already blocks, through a waiter child and `wait_agent`, and ending the turn already ends the run. Its consequence is the rule above — every `wait_agent` runs before you reply. |

### A delegate's own long commands

**A delegate never ends its turn on a command whose result it needs — a test suite, a build, a validation run — unless its host's row below says that completion wakes it.** A delegate that ends its turn is reporting or idle; where nothing wakes it, the result goes unread, the work stays uncommitted, and its coordinator waits on a report that never comes. If you cannot tell which kind of delegate you are, hold the command in your turn.

This binds delegates only: the lead keeps the shapes § Long waits and § Headless sessions give it, which already say whether its own completions wake it. A delegate runs no reviewer or CI waiter (`dev` Implementer role) except the Codex waiter child in § Long waits, which already holds its script in its turn. A process you start to use and then stop — a dev server — is not a command you wait on; the `shell` skill's § Start only what you can stop governs it.

| Host | Shape |
|---|---|
| Claude Code | Every delegate — teammate, foreground or background subagent — runs the command in the foreground: `Bash` with `timeout: 600000`, output redirected to a log it reads when the call returns, never `run_in_background`. Split a command that could outrun the cap — per package, crate or test target. The one call that may outlive your turn is one the host moved to the background early ("after running for 180s"): that marks a background subagent, whose completion wakes it, so end your turn and read the log then. A call moved at its timeout will not wake you: stop it through the host and rerun it split, or report it to your coordinator if it cannot be split. Never fill the gap with a chunked foreground poll. |
| Codex | Nothing wakes a child when a command exits. Run it with `exec_command` and keep reading its session until it exits, in the same turn — that is how any Codex command longer than its 30 s yield completes, not a wait on an external completion. |

**Coordinator side: a teammate that idles or reports "waiting on a background task" or "a completion notification" has stalled, and, on Claude Code, a foreground subagent that returns saying so has lost the command.** Check the process and its log. If it has exited and the log is complete, message the teammate to read the log and finish (commit, report). If it is still running, message the teammate to stop that command through the host and rerun it in the foreground, split under the cap — the recovery the Claude Code row gives a call moved at its timeout — or to report it to you if it cannot be split; for a foreground subagent, rerun its job. Never read it as progress (`team` → `references/waiting.md` § `idle` is not `completed` applies this to idle notices). On Claude Code the one delegate genuinely waiting is a background subagent whose call the host moved "after running for 180s": its completion wakes it, and its result reaches you when it finishes.

### `[AGENT_DIR]` — the in-repo agent directory

Scratch space (op 7) and team worktrees live under the host's own agent directory inside the repo. The skills write it as `[AGENT_DIR]`; substitute your host's value, with no trailing slash:

| Host | `[AGENT_DIR]` |
|---|---|
| Claude Code | `.claude` |
| Codex | `.agents` |
| Anything else | Whatever directory that host already keeps its per-repo state in — add the row here |

**A literal `.claude/` path on a non-Claude host is a bug, not a harmless default.** It puts coordination artifacts, waiter logs, and review findings into another agent's state directory, where the running host neither ignores nor cleans them and the user does not look for them. If a skill in this catalog still shows a bare `.claude/` path outside a Claude-Code-specific note, fix the skill.

> **Verify these names against your host before relying on them.** Tool surfaces move, and a mapping table is exactly the kind of document that rots into confident wrongness. If a name here is wrong, the fix is to correct this file, not to work around it in a skill.

---

## Reading the skills' example syntax

The workflow skills show Claude Code syntax inline, because writing every call twice would double their length and guarantee the two copies drift. Translate as you read:

| Written in a skill | Means |
|---|---|
| `Skill tool: skill="<name>"` | Load skill `<name>` (op 2) |
| `Agent tool:` + a field block | Delegate (op 1) with those fields |
| `run_in_background: true` | Run long, concurrently (op 6) |
| `AskUserQuestion` | Ask the user (op 5) |
| `SendMessage` | Message a running delegate (op 4) |
| `[AGENT_DIR]/team/...` | A path under scratch space (op 7) — `.claude/team/...` on Claude Code, `.agents/team/...` on Codex |

The **fields** of a delegate call, which every host needs in some spelling:

| Field | Purpose | Required? |
|---|---|---|
| handle | Addressable name, so the delegate can be messaged and its report attributed | Yes |
| tier | `large` / `medium` / `small` — see the size table in `dev` or `team` | Yes |
| skill | Which skill the delegate loads first | Usually |
| prompt | The task, plus the Scope Brief verbatim | Yes |
| isolation | Whether it works in a separate checkout | Where the skill says so |
| background | Whether the coordinator continues while it runs | Where the skill says so |

---

## The coordinator-owns-the-SDLC rule is not a platform limit

`team` requires the coordinator to orchestrate each SDLC step and give every delegate one focused job, rather than handing a single agent "the whole lifecycle."

On Claude Code the platform enforces part of it — teammates cannot spawn teammates — but a subagent or a teammate can spawn subagents. **Wherever a delegate can delegate — a Claude Code subagent, any Codex child — it remains the rule anyway**, for the reason that motivated it in the first place: an agent told to run a whole lifecycle inlines the implementation instead of delegating it, fills its context, and skips the later stages. That failure is about prompt scope, not about capability, so a host that permits the nesting does not remove it.

What *does* change on such a host: a delegate may legitimately spawn helpers **within its one focused job** — an implementer fanning out reads across a large tree, say. That is not the same as handing it the lifecycle, and the rule does not forbid it.
