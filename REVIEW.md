# PR Review

Canonical review conventions for this repository. Every automated reviewer reads
this file: GitHub Copilot natively, Codex via the `## Code Review Rules` pointer
in `AGENTS.md`, and Claude because its review script names this file in the
prompt. That is the whole roster — one local reviewer before the PR (Codex, or
Claude when the session runs on Codex), and Copilot on the PR. CodeRabbit does
not review this repository; the catalog's CodeRabbit support is for the
repositories that use it.

Rules here improve review quality and suppress known false positives. This file
is pasted verbatim into reviewer prompts — write every rule out in full here,
never as a pointer to a rule kept in another file. A rule may name a file it is
about, or one that owns a list to check against; do not copy that list here.

## PR Review Checklist (CRITICAL)

### Security and Privacy

- **No private information leaks**: flag private repository names, internal URLs, API keys, credentials, or company-specific identifiers anywhere — docs, examples, skill references, fixtures, commit messages.
- **Require generic placeholders**: `owner/repo`, `example.com`, `your-org`.

### Skill Naming

- A skill's directory name and frontmatter `name` must match exactly: the spec requires it, and hosts differ on which of the two they invoke by. Flag any mismatch.
- Flag a name colliding with a Claude Code built-in command or bundled skill — the collision silently shadows it. Avoid-list in `AGENTS.md`.
- Names are bare by default; `fx-` only on a name a host agent reserves. Flag a prefix on a name no host reserves, and a reserved name left unprefixed. `fx-review` and `fx-upgrade` are the current cases; `fx-setup` keeps its prefix because it predates this rule — do not suggest renaming or shortening any of the three.
- A renamed skill must have every cross-reference updated. Flag a rename whose old name still appears anywhere under `skills/` or `docs/`.

### Host Portability

- Flag a host limitation stated as a universal. "Teammates cannot spawn teammates" is Claude Code's constraint, not Codex's — it belongs in a host-notes block, not an architectural rule. A rule holding on every host must say so, and why.
- Concrete `Agent tool:` / `Skill tool:` syntax is fine as illustration. Flag it only where presented as the sole spelling, or where a host-coupled operation has no entry in `skills/dev/references/host-adapters.md`.
- **`host-adapters.md` is where concrete, host-specific syntax belongs — do not flag it there.** The illustrative-syntax rule governs the *skills*, and it works by pointing at the adapter file; that file's job is to carry each host's exact spelling, including a namespaced tool call such as Codex's `to=functions.collaboration.spawn_agent`. Verbatim host wording in an adapter row is a citation, not a hardcoded contract.
- Flag hardcoded model names; tiers (`large`/`medium`/`small`) are resolved by the host.

### Cross-Skill Paths

- `[SKILLS_DIR]/<skill>/scripts/<script>.sh` is the correct form for referencing a sibling skill's bundled script, and it is intentionally a placeholder. Do not flag it as an unresolved path or suggest a literal path in its place.
- Any `SKILL.md` using `[SKILLS_DIR]` must define it in a note under its H1. Flag a file that uses the placeholder without the note.
- Comments inside bundled shell scripts name other skill files by catalog-relative path (`dev/references/head-discipline.md`). That is the scripts' convention: `[SKILLS_DIR]` is for `SKILL.md` prose an agent substitutes, while script comments are read by humans. Do not suggest `[SKILLS_DIR]` in a script comment.
- Flag hardcoded `.claude/skills/` paths — these skills install into many different agent directories.
- Scratch space and worktrees use `[AGENT_DIR]/team/...` and `[AGENT_DIR]/worktrees/...`, also placeholders, also requiring the note under the H1. Flag any bare `.claude/` path outside prose that is explicitly about Claude Code — on another host it writes the run's artifacts into a foreign agent's state directory.

### Explicit-Use Descriptions

- Every skill description opens with the explicit-use boundary sentence. Flag a new or edited description that drops it.
- Flag descriptions that add semantic auto-trigger phrasing — trigger-word lists, `MUST BE USED`, `MUST BE LOADED`, "automatically invoked", or generic task semantics like "coding", "review", "fix".

### GitHub CLI (gh) Capabilities

- The `gh` CLI does NOT have built-in commands like `gh pr review-thread resolve` or `gh pr review-thread list`.
- Do not suggest these non-existent commands as alternatives to the GraphQL API approach.
- The correct method for programmatically resolving PR review threads is using the GitHub GraphQL API via `gh api graphql` with the `resolveReviewThread` mutation.
- Verify command existence before suggesting `gh` CLI alternatives.

### jq Semantics

- `jq`'s `group_by(f)` sorts its input by `f` internally before grouping — that is documented behaviour, not incidental. A missing `sort` before `group_by` is NOT a defect and MUST NOT be flagged; `group_by` does not require pre-sorted input and does not only group adjacent elements.

### Gap Between a Check and Its Action

- Some read is always the last one, and an action always runs after its check. Do not flag that state could change after the check's last read when the action follows directly and changing these steps would only move or shorten the gap, not prevent the failure. Recording ownership, logging and building the action's input may come between. Do not ask for a new lock or other new coordination between separate runs either.
- An action may need several re-checks, and one of them is still last. Re-checks made in a row right before the action count as part of the check, even slow ones: do not flag a change between them, unless these steps could prevent the failure and not only move it, for example in another order, or the last rule below applies. A re-check only confirms that something read earlier has not changed. A read that collects new evidence is not one, and must come before them.
- Still flag another request or a slow step in the gap, and any failure these steps could prevent, for example with an existing lock, an operation that checks and acts in one step (such as a no-clobber create), or by acting on the exact value checked instead of a name that can move.
- Also flag a race between processes the change itself runs in parallel, a destructive step with no check of what it acts on, a gap that someone without the user's access could exploit, and text that promises more than the check can give.

### Instruction File Layout

- `AGENTS.md` holds project conventions; `REVIEW.md` holds review conventions. Do not suggest moving rules between them or reviving `CLAUDE.md` as a conventions file.
- `CLAUDE.md` is intentionally a one-line `@AGENTS.md` import. Do not flag it as empty or incomplete.
- There is intentionally **no** `.github/copilot-instructions.md`. Copilot code review reads `REVIEW.md` directly, so a second copy would only drift. Do not suggest adding one.

## Repository Context

This repository is an agent-skill catalog installed via the [`skills`](https://github.com/vercel-labs/skills) CLI. Each `skills/<name>/SKILL.md` is a prompt document read by a coding agent — not executable code. Review it as instructions: check that a rule is unambiguous, that it cannot be satisfied in a way its author did not intend, and that it does not contradict another skill. Do not apply code-style expectations to prose.

`docs/specs/` states the authority boundaries the skills must honor, linked to skill text by duvet annotations in HTML comments. Those annotations are load-bearing — do not suggest removing them as noise.
