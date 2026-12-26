# Contributing to this skill catalog

Conventions for writing and changing skills in this repository. `CLAUDE.md` is a pointer to this file.

## Code Review Rules

Read `REVIEW.md` at the repository root and apply it in full as the review rules for this repo. It is the canonical review-conventions file.

Put a rule about **writing** skills here. Put a rule about **reviewing** them in `REVIEW.md`. Never edit `CLAUDE.md` to add content — edit this file, which it imports.

## Every change lands through a pull request

Every change to this repository lands through a pull request that follows the `dev`/`team` SDLC — local review, Copilot review, and CI green, including the duvet check — never a direct commit or push to `main`. Direct commits skipped the review and CI gates this catalog itself requires of every other repository.

## Layout

```
skills/<name>/
├── SKILL.md          # required — frontmatter + instructions
├── references/       # optional — long-form docs the skill reads on demand
└── scripts/          # optional — executable helpers the skill runs
```

Flat only. The [`skills`](https://github.com/vercel-labs/skills) CLI supports category subdirectories, but they do not namespace anything — the installed name is still the leaf directory name — so they would add nesting without buying separation.

`docs/specs/` holds the specs that constrain skill behavior; `.duvet/config.toml` links spec requirements to the sentences that carry them, in each `SKILL.md` and in the `references/` of `dev` and `team`.

## Naming

**The directory name and frontmatter `name` are one name.** The [Agent Skills spec](https://agentskills.io) requires `name:` to match the directory, and hosts disagree on which of the two they invoke by: Claude Code shows `name` in its `/` menu and accepts the directory name too (docs: "The directory name also invokes the skill"), Pi takes its command from `name` (`/skill:<name>`), and Codex lists skills by `name`. A mismatch gives one skill two names, and on Pi and Codex only `name` works. Keep them identical.

Format: `[a-z0-9-]+`, 1–64 chars, no leading/trailing hyphen, no `--`. That satisfies the spec, Codex (≤64 chars), and Pi (which warns but still loads on violation).

**Names are bare by default.** `dev`, `team`, `learn`, `github` — no vanity prefix, because it costs a keystroke on every invocation and buys nothing unless a host reserves the name.

**Prefix `fx-` only when a host agent reserves the bare name.** `review` → `fx-review`, `upgrade` → `fx-upgrade`. That is the one trigger: only host built-ins can be known ahead of time, so a prefix chosen to dodge some other catalog's name guards against nothing anyone can check.

`fx-setup` predates this rule. No host reserves `setup`; it was prefixed under an earlier rule that also covered generic nouns, and keeps the prefix because a rename breaks every cross-reference.

Everything else stays bare, however generic. Do not add a prefix to a name no host reserves, and do not rename an existing bare skill unless a host comes to reserve its name — a rename breaks every cross-reference and every user's muscle memory.

### Reserved names

Skills install into a flat shared directory, so a name that matches a host agent's built-in **silently shadows it** — no warning, no error, the built-in just stops working. Check any new name before using it, and if it collides, add the `fx-` prefix rather than inventing a descriptive substitute.

**Claude Code** reserves the names of all built-in slash commands and bundled skills, *including when those are disabled in the session*. Overriding is silent (docs: a project skill named like a bundled one is used "unless Claude Code reserves the name", and in a local terminal session "your skill replaces the built-in command, but not its aliases"). Verify against the current [commands reference](https://code.claude.com/docs/en/commands) rather than a stale copy; the list has ~127 entries and grows. Names this catalog specifically avoids: `review`, `upgrade`, `code-review`, `run`, `init`, `verify`, `debug`, `doctor`, `simplify`, `loop`, `schedule`, `security-review`, `plan`, `team-onboarding`, `workflows`, `workflow-authoring`. The directory name `synced` is reserved outright.

**Codex** ships six system skills — `create-statusline`, `imagegen`, `openai-docs`, `review-agent`, `skill-creator`, `skill-installer` (checked against the openai/codex source on 2026-12-04; `plugin-creator` was removed). Codex does not shadow: a duplicate name yields two ambiguous entries in the picker, which is its own failure mode. Avoid them.

**Pi** has no bundled skills and namespaces commands as `/skill:<name>`, so it constrains nothing. On a collision it keeps the first found and warns.

Renaming a skill means: `git mv`, update `name:`, then `grep -rn '<old>' skills/ docs/` and fix every reference. A dangling cross-reference is invisible until a workflow reaches that step at runtime.

## Frontmatter

```yaml
---
name: <matches directory name>
description: "Explicit-use only — invoke when the user explicitly names this skill, or when an active explicitly invoked workflow calls it. <what it does>"
---
```

Both fields required — the `skills` CLI will not discover a skill missing either.

## Explicit invocation

**Every skill here is explicit-use only.** A skill may run when:

1. the user explicitly names or invokes it (`/dev`, "use the spec-writer skill"), or
2. an already-active, explicitly invoked workflow calls it by name.

Do not write descriptions that auto-trigger on generic task semantics — "coding", "GitHub", "planning", "review", "fix", "create". Do not use `MUST BE USED`, `MUST BE LOADED`, "automatically invoked", or trigger-phrase lists to turn an ordinary request into a lifecycle invocation.

A workflow's instructions apply only to the request that invoked it and end at its documented handoff. Later standalone requests do not inherit the old workflow's orchestration rules: a status query, branch sync, PR metadata change, or explicitly approved merge is handled directly unless the user starts another workflow.

Internal delegation stays valid — `dev` may name `requirements-analyzer`, `fx-review`, and itself in its Implementer role as part of its active lifecycle. That does not authorize those skills to load themselves for unrelated requests.

**No skill adopts the fx layout as a side effect.** Gate every write to an fx docs-layer or instruction-layer file on `fx-setup` → `references/adoption.md`, follow the target repo's own convention when it has not adopted the layout, and never load `fx-setup` as a prerequisite — only an explicit `/fx-setup` or `/fx-upgrade` adopts. A prerequisite load once dropped `AGENTS.md`, `REVIEW.md`, `.coderabbit.yaml` and duvet wiring into unrelated spec and implementation PRs.

## Host portability

The orchestration skills are written against **seven operations** — delegate, load a skill, wait, message, ask the user, run long concurrently, scratch space — mapped per host in `skills/dev/references/host-adapters.md`. Adding a host means adding a column there, not editing the skills.

Two rules keep that honest:

- **Never state a host's limitation as a universal.** "Teammates cannot spawn teammates" is true of Claude Code's agent teams and false of Codex, whose children spawn children; written flatly it becomes a false architectural law that a reader on another host will either obey pointlessly or dismiss along with the rules around it. Put the limit in the host-notes block and keep the *rule* separate from the *reason* — a rule that survives on every host should say so, and say why.
- **Concrete syntax is an example, not the contract.** Showing a Claude Code `Agent tool:` block is fine and keeps the skills readable; writing every call twice is not, because the copies drift. Say once, near the first use, that the syntax is illustrative and point at the adapter.

Model names are never hardcoded — request a tier (`large`/`medium`/`small`) and let the host resolve it. See the size tables in `dev` and `team`.

## Cross-skill paths

A skill referencing a sibling's bundled script writes it as:

```
[SKILLS_DIR]/<other-skill>/scripts/<script>.sh
```

`[SKILLS_DIR]` is the directory holding the skill's own folder — the parent of the directory containing its `SKILL.md`. Any `SKILL.md` using the placeholder must define it in a note directly under its H1; copy the wording from an existing one so it stays uniform.

Never hardcode `.claude/skills/` — these skills install into the skill directories of 70+ different agents.

### `[AGENT_DIR]` — scratch space and worktrees

A skill writing into the host's own per-repo directory — waiter logs, the `team` ledger, worktrees — writes it as `[AGENT_DIR]/team/...` or `[AGENT_DIR]/worktrees/...`. `[AGENT_DIR]` is `.claude` on Claude Code, `.agents` on Codex, resolved in `skills/dev/references/host-adapters.md` § `[AGENT_DIR]`. Same rule as `[SKILLS_DIR]`: any `SKILL.md` using it defines it in the note under its H1, with the wording copied from an existing one.

A literal `.claude/` path is not a harmless default on another host — it was observed sending Codex review-pass artifacts into Claude Code's state directory, which the running host neither ignores nor cleans and the user never looks in. The only place a bare `.claude/` path belongs is inside prose that is explicitly about Claude Code (`~/.claude/CLAUDE.md`, the Claude Code host-notes block).

## Security and privacy

**Never include private or sensitive information** in skills, docs, or examples: private repository names, internal URLs or endpoints, API keys, company-specific identifiers, infrastructure details.

Use generic placeholders:

```bash
gh api repos/owner/repo/pulls/13
gh api graphql -f owner="owner" -f repo="repo"
```

Bad examples must use angle-bracket placeholders (`<real-org>/<real-private-repo>`) rather than plausible-looking names. An illustration of the mistake must not commit the mistake — a realistic-looking name inside a "don't do this" block is still a realistic-looking name in the repo, and it gets copied.

This applies to skill bodies, references, scripts, test fixtures, and commit messages.

## Writing style

- **Imperative.** "Do X", "Never do Y" — not "you should consider".
- **Explain non-obvious rules.** A rule whose reason is missing gets relaxed by the next editor who cannot see the failure it prevents.
- **One source of truth.** Shared review procedure lives in `fx-review`; its per-tool references (and `resolve-pr-feedback`'s per-source references) describe only their own tool's mechanics. A copied rule is a rule that will drift, and the stale copy is reliably the narrower one.
- **Prefer `references/`** over inflating `SKILL.md`. The body is always in context; references are read on demand.
- **Keep every `SKILL.md` at or under 60,000 bytes** (`wc -c`). Some hosts refuse to load a skill larger than 64 KiB, so an oversized skill silently never loads; the margin below that limit leaves room for edits. Move detail into the skill's `references/`, with a pointer in `SKILL.md` saying when to read it. CI enforces the budget (`.github/workflows/duvet.yml`).

## Specs and duvet

Five specs constrain skill behavior:

- `docs/specs/fx-dev-authority/index.md` — **authority**: who decides to merge (`dev` hands off, `team` merges within approved scope, no agent merges a release PR), and who may write — the coordinators delegate implementation, the Implementer role and `resolve-pr-feedback` under a coordinator stay inside their lane, implementation keeps to an approved contract, and `spec-writer` touches only `docs/`.
- `docs/specs/merge-gates/index.md` — **merge gates**: what must be true before an agent merges a PR after a `dev` handoff, or a `team` merge (a merge through the `github` skill alone applies that skill's narrower merge table — an open question in the spec) — required checks, automated and human review threads, evidence on the exact merged commit, fail-closed reads, tests never skipped, the test plan, degraded reviewers, review loops that reach their bound.
- `docs/specs/review-protocol/index.md` — **review triage**: the Scope Brief never excuses a security, privacy, data-loss or correctness problem inside the change, a written-rule violation blocks whatever its size or severity label, findings are judged by scope, then contract, then materiality, and a blocking finding is discharged only by changing the artifact.
- `docs/specs/outward-actions/index.md` — **actions that leave the workspace**: no new PR comments or reviews except one comment with the local review's findings on the run's own PR, no issue without the user's confirmation where no tracker exists, `upstream-contrib`'s confirmed target and fork, consumer confidentiality toward a public upstream, its stop at the upstream PR, no interactive authentication, and no credit to AI tools in anything an agent writes.
- `docs/specs/workspace-safety/index.md` — **what the skills leave alone**: the fx layout adopted only on request, `fx-setup` never destroying anything, `fx-upgrade` changing nothing before approval, docs and instruction writes inside the repository and never through a symlink, home-level instructions and escaping symlink targets left unread, `fx-upgrade` and `learn` leaving changes uncommitted, processes stopped by PID or owner, `verify-web-change` undoing only its own run's work, and skipped or failed writes reported rather than called done.

All five admit only properties a user relies on that must survive any rewrite of the workflows — never procedure such as step numbers, timeouts, prompt wording, or script names. Skill sentences carrying those requirements are annotated:

```markdown
<!--
duvet= docs/specs/<spec>/index.md#<section-anchor>
duvet= type=implication
duvet# <the requirement text>
-->
```

The `<!--` and `-->` delimiters must sit on their own lines; duvet reads the whole line after the meta prefix and a single-line form folds the closing delimiter into the value.

A new spec is invisible to duvet until `.duvet/config.toml` registers it with its own `[[specification]]` stanza, and that stanza needs `format = "markdown"` — without it duvet parses the file as an IETF RFC, extracts zero requirements, and exits 0.

`.duvet/snapshot.txt` is committed, and the `Requirements traceability` workflow (`.github/workflows/duvet.yml`) runs `duvet query -c implementation` and `duvet report --ci` on every pull request and every push to `main`: it fails when a requirement has no citing annotation, or when the re-derived report disagrees with the committed snapshot. Any change to a spec or an annotation therefore regenerates and commits the snapshot in the same PR.

Regenerate it with this command, using duvet 0.4.3 — the version CI pins:

```bash
(root=$(git rev-parse --show-toplevel) && [ -n "$root" ] && cd "$root" && for p in .duvet .duvet/config.toml .duvet/reports .duvet/reports/report.json .duvet/reports/report.html .duvet/snapshot.txt .duvet/requirements; do if [ -L "$p" ]; then echo "refusing: $p is a symlink" >&2; exit 1; fi; done && rm -rf .duvet/requirements && duvet report)
```

The loop is not optional — duvet writes through a symlink at any path it writes, and reads `.duvet/config.toml` through one, so a linked config can name output paths the loop never lists; the command refuses a symlink at the config, at each output path and at their parent directories before anything is removed or written. Its list is complete because `.duvet/config.toml` uses duvet's default output paths; change a `[report.*] path` there and that path and its parent directories join the loop, here and in the config header — read from the config only while neither it nor `.duvet` is a symlink. The path must stay relative and inside the repository, with no `..` segment and only the characters `A-Za-z0-9._/-` — `fx-setup` → `references/duvet-adoption.md` § What duvet writes refuses any other. The `rm -rf` is not optional — duvet writes one TOML per current spec section and never deletes stale ones, so a renamed heading leaves an orphan behind. The root is not optional either: run from a subdirectory, duvet loads no specifications, writes no snapshot, and still exits 0. Then confirm `duvet report --ci` exits 0 before committing.

## Testing

Before opening a PR:

```bash
npx skills add . --list          # every skill discovered, no parse errors
grep -rn '<renamed-skill>' skills/ docs/   # no dangling cross-references
bash -n skills/*/scripts/*.sh    # scripts parse
```

**A changed rule is changed everywhere it is stated.** When a PR changes a rule, a state, a default or an exception, search `skills/`, `docs/`, `README.md`, `AGENTS.md` and `REVIEW.md` for the words that state the old one, before the first review. Update each hit, or replace it with a pointer to the place that owns the rule. Use a pointer only where the reader can follow it: a rule in `REVIEW.md`, or in a prompt sent to another tool or agent, stays written out in full. A copy left behind is still followed by whoever loads that file, and reviewers find such copies one round at a time. Look especially where copies were missed before: the same step in `dev` and `team`, tables of states and next actions, a reference that a skill loads when it runs on its own, and the specs.

Then invoke the changed skill by name in a real session and check it does what the diff claims. Structural validation does not catch a workflow that reads correctly and behaves wrong.
