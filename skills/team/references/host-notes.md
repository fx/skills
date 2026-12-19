# Host notes

Part of `team`: the host notes for STEP 1, Do NOT Provision a Team, and the Codex spelling of the STEP 3 spawn. Check them against `[SKILLS_DIR]/dev/references/host-adapters.md` for your host before assuming a failure is yours.

## STEP 1: Do NOT Provision a Team

- **Claude Code:** the team is implicit and session-scoped, forming on the first `Agent` spawn with the main session permanently the lead. `TeamCreate`/`TeamDelete` no longer exist — calling one, or waiting on it, is a bug, and `team_name` is accepted-but-ignored. Teams are gated behind `CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1` (in `settings.json` `env` or the environment); if teammates never appear when you spawn them, that is almost certainly unset — report it rather than retrying. Config and the shared task list live at `~/.claude/teams/session-<first 8 chars of session id>/` and `~/.claude/tasks/<same>/`, written automatically — never edit or pre-author them.
- **Codex:** delegates form a tree rather than a flat roster, and concurrency is bounded per session — four slots *including you* on 0.145.0, so three live teammates. A spawn past the limit queues silently and looks exactly like one that hung. Three further facts decide whether a team forms at all, all detailed in the adapter file: spawn with `fork_turns: "none"` or you cannot set a teammate's tier; **`wait_agent` before your turn ends or the run terminates and takes every live teammate with it**; and delegation only happens because a skill explicitly asked for it — the session-level `<multi_agent_mode>` instruction suppresses sub-agents otherwise, which is why this skill says "spawn sub-agents" in those words and why a teammate that should fan out must be told to in its `message`.

## The spawn on Codex

The Claude Code `Agent tool:` block in STEP 3 § ALL spawns MUST carry a handle, as Codex spells it:

```
spawn_agent:
  task_name:        "<short-descriptive-handle>"   # ← the handle; becomes /root/<task_name>
  fork_turns:       "none"                         # ← REQUIRED to set model/effort at all — see below
  model:            "<per the size table in STEP 3>"
  reasoning_effort: "<raise it for judgment-heavy roles>"
  message:          "..."                          # the ONLY context the child gets under "none"
```

**On Codex, `fork_turns` is not optional bookkeeping.** Omitting it (or passing `"all"`) makes the child a full-history fork that inherits the coordinator's entire context *and* its model and effort, and the host then **rejects** a `model`/`reasoning_effort` override outright — so the size table in STEP 3 becomes unreachable and every teammate silently runs at the coordinator's tier. Pass `"none"` and put the whole job, including the Scope Brief verbatim, in `message`.
