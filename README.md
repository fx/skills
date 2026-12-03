# skills

An agent-skill catalog for the software development lifecycle: requirements → plan → implement → review → CI → merge, plus the review adapters, the PR-feedback resolver, and documentation skills that lifecycle depends on.

Installable into Claude Code, Codex, Cursor, OpenCode, and 70+ other agents via the [`skills`](https://github.com/vercel-labs/skills) CLI.

## Install

```bash
# Everything, globally
npx skills add fx/skills --skill '*' -g

# Just the lifecycle
npx skills add fx/skills --skill dev --skill requirements-analyzer --skill fx-review

# List first
npx skills add fx/skills --list
```

Symlink installs (the default) read straight through to the checkout, so `git pull` in the clone updates every agent at once. `npx skills update` refreshes `--copy` installs.

## Skills

| Skill | Purpose |
|---|---|
| `dev` | Runs the complete attended SDLC lifecycle through requirements, implementation, review, CI, and finalization, stopping at an unmerged PR; also defines the Implementer role its coordinators delegate implementation to. |
| `team` | Wraps `dev`: runs its lifecycle for every change in the approved scope, unattended, and merges each PR itself once the merge gates pass. |
| `requirements-analyzer` | Analyzes supplied implementation requirements, repository context, and acceptance criteria, and produces the implementation outline the lifecycle implements from. |
| `fx-review` | The canonical Scope Brief, triage, materiality, convergence, and reporting procedure every reviewer in this catalog follows; `with local` runs a scoped one-shot branch review by the other model family's CLI (`codex` on Claude Code and other hosts, `claude` on Codex; `with codex` / `with claude` pick one directly), `with copilot` requests, waits for and settles a head-scoped GitHub Copilot review, and `with coderabbit` handles CodeRabbit's optional PR-level review with rate-limit degradation. |
| `resolve-pr-feedback` | Settles one round of automated PR feedback — Copilot, CodeRabbit and Codecov findings and failing CI checks — loading per-source instructions for the sources requested or present, then reports and returns; it never waits or re-requests a review, and any other configured reviewer is settled by hand by the caller. |
| `github` | Reference guidance for GitHub CLI, pull-request, review-thread, and GitHub API operations. |
| `shell` | Rules for agent-run shell commands — stop and wait on processes by PID or owner rather than name pattern, bound every poll, handle the shell dialect actually running, keep exit statuses visible, never block on a prompt. |
| `project-management` | Manages project tracking through `docs/tasks.md` and `docs/changes/` where the fx docs layout is adopted, the repo's own tracker where it is not, or an explicitly selected external tracker. |
| `spec-writer` | Writes and maintains living specs and proposed change documents within an explicitly requested documentation lifecycle. |
| `fx-setup` | Creates the fx docs and instruction-file layout when you invoke it explicitly; any other load only reports whether the repository has adopted it. |
| `fx-upgrade` | Migrates repository instruction files to the current conventions after explicit request and confirmation. |
| `verify-web-change` | Verifies specified web changes using the real application and Playwright. |
| `upstream-contrib` | Contributes a local change in a consumer repository upstream to the dependency it belongs in, then rewires the consumer onto it. |
| `tech-scout` | Researches and recommends technologies or libraries when explicitly requested by name. |
| `learn` | Updates this catalog from an explicit `/learn` request and leaves changes uncommitted for review. |

## Explicit invocation

**Every skill here is explicit-use only.** None auto-triggers on generic task semantics — "write some code", "review this", "fix the bug", "make a PR" do not load anything. A skill runs when you name it (`/dev`, "use the spec-writer skill") or when a workflow you already invoked calls it by name.

That is deliberate. These are opinionated multi-step lifecycles that create branches, open pull requests, and drive external reviewers. Loading one because a request merely resembled a stage of it is a worse failure than not loading it at all.

A workflow's authority ends at its documented handoff. A later status question or PR metadata edit is a standalone request, not a resumption.

## `[SKILLS_DIR]`

Several skills invoke scripts bundled with a *sibling* skill — `dev` runs `fx-review`'s CodeRabbit waiter, for example. Those paths are written as `[SKILLS_DIR]/<skill>/scripts/<script>.sh`, where `[SKILLS_DIR]` is the directory the skills are installed into (`.claude/skills/`, `~/.agents/skills/`, …). Each affected `SKILL.md` restates this at the top.

For sibling scripts to resolve, install the skills that reference each other into the same directory. Installing `dev` alone will leave its waiter invocations unresolvable.

## `[AGENT_DIR]`

The same treatment for the host's *own* per-repo directory, where the workflow skills put scratch artifacts — waiter logs, the `team` ledger, worktrees. Written as `[AGENT_DIR]/team/...`, it resolves to `.claude` on Claude Code and `.agents` on Codex; the table is in `skills/dev/references/host-adapters.md`. A skill that hardcoded `.claude/` would drop a Codex run's artifacts into Claude Code's state directory.

## Naming

Skills install flat: `skills/<name>/` becomes `<agent>/skills/<name>/`, and the directory name is what you invoke. There is no namespace, so a name matching a host agent's built-in silently shadows it.

Names here are therefore **bare by default, `fx-`-prefixed only where a host agent reserves the bare name.** Three currently carry the prefix:

| Skill | Why |
|---|---|
| `fx-review` | Claude Code reserves `review` |
| `fx-upgrade` | Claude Code reserves `upgrade` |
| `fx-setup` | Not reserved — prefixed under an earlier rule; kept to avoid breaking references |

Everything else keeps its plain name. `AGENTS.md` has the avoid-list and the check.

## Requirements

Most skills assume `git` and the GitHub CLI (`gh`), authenticated. Beyond that: `fx-review with local` needs the Codex CLI, or the Claude Code CLI when running on Codex; `verify-web-change` needs the Playwright MCP server; `fx-review with copilot` and `with coderabbit` need those GitHub Apps installed on the repository, and degrade to a `NOT_CONFIGURED` status when they are not. Review is exactly one local reviewer before the PR, then Copilot on the PR, plus CodeRabbit where its GitHub App is installed (this catalog's own repository has none).

## Contributing

Read `AGENTS.md`. Use `/learn` to make changes — it locates the checkout, edits the right `SKILL.md`, and leaves the diff uncommitted for you.

## License

MIT
