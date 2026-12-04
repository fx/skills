---
name: fx-upgrade
description: "Explicit-use only — invoke when the user explicitly names this skill, or when an active explicitly invoked workflow calls it. Migrates repository instruction files to the current conventions after explicit request and confirmation."
---

# Upgrade Instruction Files

> **Path note:** `[SKILLS_DIR]` below is the directory holding this skill's own folder —
> the parent of the directory containing this `SKILL.md`. Substitute its absolute path;
> every skill referenced below is installed as a sibling there.

Migrates a repository to the **current** conventions. Unlike `fx-setup`,
this skill is **intentionally intrusive**: it moves content between files,
rewrites files in place, resolves symlinks, and deletes obsolete paths.

## Relationship to `fx-setup`

The two skills split along one line: **who is allowed to destroy something.**

<!--
duvet= docs/specs/workspace-safety/index.md#req-026-fx-setup-never-destroys-anything
duvet= type=implication
duvet# `fx-setup` MUST NOT move, rename, or merge files, overwrite or delete existing content, change a config value that is already set, or resolve or delete a symlink.
-->

| | `fx-setup` | `fx-upgrade` |
|---|---|---|
| Invocation | **Explicit only** for writes — the user asks for it by name; any other load is a read-only check | **Explicit only** — the user asks for it by name |
| May create missing files | yes | yes, directly (Step 5 seeds from fx-setup's seed blocks; never by invoking fx-setup) |
| May append a missing marker block | yes | yes |
| May move, merge, overwrite, or delete | **never** | yes, that is the point |
| On finding a legacy layout | reports it and stops | migrates it |

<!--
duvet= docs/specs/workspace-safety/index.md#req-025-the-fx-layout-is-adopted-only-on-the-user-s-request
duvet= type=implication
duvet# A skill MUST NOT adopt the fx docs or instruction-file layout into a repository, or migrate a repository's files to it, unless the user explicitly asked for `fx-setup` or `fx-upgrade`.
-->

`fx-setup` writes only when a user explicitly asks for the layout, and even then
never makes a change a user would want to review. `fx-upgrade` runs when asked,
once, and every change it makes is reviewable in `git diff`.

<!--
duvet= docs/specs/workspace-safety/index.md#req-025-the-fx-layout-is-adopted-only-on-the-user-s-request
duvet= type=implication
duvet# A skill MUST NOT adopt the fx docs or instruction-file layout into a repository, or migrate a repository's files to it, unless the user explicitly asked for `fx-setup` or `fx-upgrade`.
-->

**Never invoke `fx-upgrade` automatically from another skill.** If a skill detects
a legacy layout, it reports and recommends — it does not migrate.

## When to Use

**This skill migrates instruction files only.** A bare "upgrade" is ambiguous — "upgrade React", "upgrade the database", "upgrade to Node 24" are ordinary code work and belong to `dev`. If the request does not clearly concern AI instruction files or these conventions, **ask before assuming**; this skill rewrites files.

Invoked explicitly (`/fx-upgrade`). In scope:

- Migrating a repository's AI instruction files to the current conventions
- A legacy layout `fx-setup` reported, which it told the user to migrate with this skill
- A convention that changed in a catalog update the user pulled
- Duvet adoption on its own — Step 6 offers it even when there is nothing to migrate

## Migration Registry

Each migration is independent, self-detecting, and idempotent — running
`fx-upgrade` on an already-current repo finds no migration to apply and changes
nothing here. Add new migrations here as conventions change.

The duvet offer (Step 6) is **not** a migration and is not in this registry: it
runs on every invocation regardless of what this table detects, and on acceptance
it writes files even on an otherwise no-op run.

| ID | Migration | Detect (any one is enough) |
|----|-----------|--------|
| **M1** | Instruction files → `AGENTS.md` / `REVIEW.md` | `AGENTS.md` or `REVIEW.md` missing; `CLAUDE.md` has non-pointer content; `.github/copilot-instructions.md` exists; any canonical path is a symlink; `AGENTS.md` lacks the Codex pointer; `AGENTS.md` lacks the task-tracking block; `AGENTS.md` still holds stale task-tracking language (M1.6); `.coderabbit.yaml` lacks `**/REVIEW.md` or has `code_guidelines.enabled: false` |

## Workflow

### Step 1: Detect

Run every migration's detector. Collect the ones that apply.

<!--
duvet= docs/specs/workspace-safety/index.md#req-030-setup-and-upgrade-never-read-through-a-symlink
duvet= type=implication
duvet# `fx-setup` and `fx-upgrade` MUST NOT read an instruction file through a symlink.
-->

**Never read through a symlink during detection.** A `CLAUDE.md -> ~/.claude/CLAUDE.md` link means a bare `grep CLAUDE.md` reads the user's private, machine-wide instructions — before the user has approved anything. Classify a path first; only content-inspect it once it is known to be a regular in-repo file.

```bash
canonicalize() {
  # Portable: GNU realpath -> GNU readlink -f -> Python (macOS has no readlink -f)
  realpath "$1" 2>/dev/null \
    || readlink -f "$1" 2>/dev/null \
    || python3 -c 'import os,sys; print(os.path.realpath(sys.argv[1]))' "$1" 2>/dev/null
}
# No fallback root, and every test below runs from it: "in-repo" is a claim about
# the root git reports, and the writes these results decide act on root paths.
repo_root=$(git rev-parse --show-toplevel 2>/dev/null)
[ -n "$repo_root" ] && cd "$repo_root" || { echo "not inside a git repository; nothing classified" >&2; exit 2; }

# is_plain <path> -> true only for a regular file that is NOT a symlink
is_plain() { [ -f "$1" ] && [ ! -L "$1" ]; }

echo "--- canonical paths ---"
for p in AGENTS.md CLAUDE.md REVIEW.md; do
  if [ -L "$p" ]; then
    t=$(canonicalize "$p")
    case "${t:-UNRESOLVED}" in
      "$repo_root"/*) echo "$p: SYMLINK -> in-repo: $t  [MIGRATE]" ;;
      *)              echo "$p: SYMLINK -> ESCAPES REPO: ${t:-unresolvable}  [MIGRATE, do not read]" ;;
    esac
  elif [ -f "$p" ]; then
    echo "$p: regular file ($(wc -l < "$p") lines)"
  else
    echo "$p: MISSING  [MIGRATE]"
  fi
done

echo "--- legacy paths ---"
if ! bash [SKILLS_DIR]/fx-setup/scripts/check-write-target.sh .github >/dev/null; then
  echo ".github: SYMLINK — copilot-instructions not inspected  [report only: do not read, move or delete through it]"
else
  ls -l .github/copilot-instructions.md 2>/dev/null && echo "  [MIGRATE]" || echo "copilot-instructions: absent"
fi

echo "--- pointers (only inspected when the path is a plain in-repo file) ---"
if is_plain CLAUDE.md; then
  grep -q '^@AGENTS\.md' CLAUDE.md && echo "CLAUDE.md: pointer present" || echo "CLAUDE.md: NOT a pointer  [MIGRATE]"
else
  echo "CLAUDE.md: skipped (symlink or missing — already classified above)"
fi
if is_plain AGENTS.md; then
  grep -q '## Code Review Rules' AGENTS.md && echo "AGENTS.md: Codex pointer present" || echo "AGENTS.md: Codex pointer MISSING  [MIGRATE]"
  # fx-setup 6.2's marker: the block's own first line, never a bare /project-management mention
  grep -qF 'Each task lives in exactly one place' AGENTS.md && echo "AGENTS.md: task-tracking block present" || echo "AGENTS.md: task-tracking block MISSING  [MIGRATE]"
else
  echo "AGENTS.md: skipped (symlink or missing — already classified above)"
fi

echo "--- stale task language (M1.6) ---"
if is_plain AGENTS.md; then
  grep -nEi 'PROJECT\.md|- \[x\]|mark.*(done|complete)|tasks?.*(in|under|go).*docs/specs|must load the `?/project-management' AGENTS.md \
    && echo "  ^ review these: obsolete task rules may survive alongside the current block  [MIGRATE]" \
    || echo "AGENTS.md: no stale task language"
else
  echo "AGENTS.md: skipped (symlink or missing)"
fi

echo "--- coderabbit config ---"
if is_plain .coderabbit.yaml; then
  cat .coderabbit.yaml
elif [ -L .coderabbit.yaml ]; then
  t=$(canonicalize .coderabbit.yaml)
  case "${t:-UNRESOLVED}" in
    "$repo_root"/*) echo ".coderabbit.yaml: SYMLINK -> in-repo: $t  [MIGRATE]" ;;
    *)              echo ".coderabbit.yaml: SYMLINK -> ESCAPES REPO: ${t:-unresolvable}  [MIGRATE, do not read]" ;;
  esac
else
  echo ".coderabbit.yaml: absent  [MIGRATE]"
fi
```

`.coderabbit.yaml` is printed rather than grepped because both halves matter and a filename match proves neither. **M1.5 applies unless both are true:** `knowledge_base.code_guidelines.enabled` is `true` (or absent, which defaults to enabled) **and** `**/REVIEW.md` appears in `filePatterns`. A config that lists the pattern under `enabled: false` still needs migrating.

**If no migration applies**, note "Already current — nothing to migrate" and skip straight to **Step 6** — the duvet offer runs whether or not a migration applied — then still run **Step 7**, so the report and its `git status` cover anything adoption wrote. Do not proceed to Step 2.

### Step 2: Build the plan

For each applicable migration, work out the exact per-file actions. Be concrete —
name real files and real line counts, not categories.

Classify every symlink **before** planning to copy anything:

<!--
duvet= docs/specs/workspace-safety/index.md#req-029-instructions-from-outside-the-repository-stay-out-of-it
duvet= type=implication
duvet# `requirements-analyzer` MUST NOT read or quote the user's home-level instructions, and `fx-upgrade` MUST NOT read or copy the target of a symlink that escapes the repository.
-->

| Classification | Plan |
|---|---|
| `SYMLINK -> in-repo` | Replace the link with a regular file holding the target's content. A `CLAUDE.md -> AGENTS.md` link has no content of its own — plan a delete, not a merge |
| `SYMLINK -> ESCAPES REPO` or unresolvable | **Plan to delete the link and seed the path fresh. Do NOT plan to copy the contents, and do not read them.** `~/.claude/CLAUDE.md` holds private, machine-wide instructions; inlining them into a tracked, possibly public, `AGENTS.md` leaks them. Report the path so the user can port what they want, themselves |

Step 4 applies every link row as shape (b): the link is removed as a link, and
anything that replaces it is written fresh as a regular file. Never plan a move,
a copy or a write through a link — the move check refuses its source, and a copy
or write lands in the target.

This is a privacy boundary, not a style preference. **When in doubt, do not copy.**

### Step 3: Confirm before touching anything

<!--
duvet= docs/specs/workspace-safety/index.md#req-027-fx-upgrade-changes-nothing-before-the-user-approves
duvet= type=implication
duvet# `fx-upgrade` MUST NOT write, move, or delete any file before the user has explicitly approved the change that does so.
-->

**Present the plan and get explicit approval.** Nothing is written before this.

Use AskUserQuestion with the concrete plan as the question body:

```
AskUserQuestion:
  question: "Upgrade will rewrite these files. Proceed?"
  header: "Upgrade"
  options:
    - label: "Proceed"
      description: "Apply all planned migrations"
      preview: |
        M1: Instruction files

        CLAUDE.md    -> move 412 lines into AGENTS.md,
                        replace with `@AGENTS.md`
        .github/copilot-instructions.md
                     -> merge 38 lines into REVIEW.md, delete
        AGENTS.md    -> append `## Code Review Rules` pointer
        .coderabbit.yaml -> create with **/REVIEW.md
    - label: "Cancel"
      description: "Change nothing"
```

List **every** file that will be modified, moved, or deleted, with the size of
what moves. A user who cannot tell from the plan what their repo will look like
afterwards has not been given a real choice.

If the user cancels, stop immediately and change nothing.

### Step 4: Apply

Work migration by migration. **Check every path before creating, writing, moving,
or deleting it** — in this step and in Step 5 — with the write rule of `fx-setup`
→ `references/adoption.md` § Who gates on what, and act on it in the same
command, from the repository root:

```bash
(root=$(git rev-parse --show-toplevel) && [ -n "$root" ] && cd "$root" &&
  bash [SKILLS_DIR]/fx-setup/scripts/check-write-target.sh <path> &&
  <act on <path>>)
```

**Every `<path>` below is relative to the repository root, and every check runs
in one subshell with its act.** The script resolves paths from the root, but a
bare `mv`, `rm` or redirect resolves them from the working directory: run from a
subdirectory, `sub/.github` can be a link while the root's `.github` passes, and
the act then deletes or writes outside the repository. Entering the root first
makes the checked path and the path acted on the same string relative to the
same directory. A failed root lookup refuses — zsh treats `cd ""` as success, so
`[ -n "$root" ]` is what keeps the act out of the working directory. A write made
with a file tool rather than the shell names `<root>/<path>`, the root joined to
the exact path checked.

A refused path is not touched; name it in the Step 7 report. Every change is one
of two shapes, and each is checked its own way. The script refuses any path that
is itself a symlink — that is its job — so a link is never handled as shape (a).

**(a) Moving a regular file.** Prefer `git mv` so history follows the content,
and fall back to plain `mv` — the file may be untracked, and `git mv` aborts on
untracked paths. The move runs only when both paths pass:

```bash
(root=$(git rev-parse --show-toplevel) && [ -n "$root" ] && cd "$root" &&
  bash [SKILLS_DIR]/fx-setup/scripts/check-write-target.sh <src> <dst> &&
  { git mv <src> <dst> 2>/dev/null || mv <src> <dst>; })
```

**(b) Deleting or replacing a link Step 2 classified.** Check the link's parent
directory — `.` for a root file — confirm the path is still a link, and remove
the link itself, without following it:

```bash
(root=$(git rev-parse --show-toplevel) && [ -n "$root" ] && cd "$root" &&
  bash [SKILLS_DIR]/fx-setup/scripts/check-write-target.sh <parent-dir> &&
  [ -L <link> ] && rm -- <link>)
```

The parent must pass because a link reached through a linked directory is
outside the repository: a symlinked `.github` makes `rm
.github/copilot-instructions.md` delete a file wherever `.github` points. `rm`
on the link itself removes the link, never its target. The `[ -L ]` keeps the
command from deleting a regular file that has replaced the link since Step 1.

A replacement is then created as a new regular file, only after the path passes
the check on its own — the link is gone, so the path now passes only if nothing
on it is a link:

```bash
(root=$(git rev-parse --show-toplevel) && [ -n "$root" ] && cd "$root" &&
  bash [SKILLS_DIR]/fx-setup/scripts/check-write-target.sh <link> &&
  <write the new regular file at <link>>)
```

<!--
duvet= docs/specs/workspace-safety/index.md#req-030-setup-and-upgrade-never-read-through-a-symlink
duvet= type=implication
duvet# `fx-setup` and `fx-upgrade` MUST NOT read an instruction file through a symlink.
-->

Where Step 2 planned the target's content for it, read that content from the
target's own in-repo path, which Step 1 printed — never through the link.
<!--
duvet= docs/specs/workspace-safety/index.md#req-028-docs-and-instruction-writes-stay-inside-the-repository
duvet= type=implication
duvet# An agent MUST NOT create or write a docs, tracking, instruction, or review-rules file at a path outside the repository or through a symlink at any component of that path.
-->
**Never `cp`, `>`, or an editor's write through the old link:** each follows it
and edits the target — `AGENTS.md` itself for a `CLAUDE.md -> AGENTS.md` link, a
file outside the repository for an escaping one.

**Never delete convention content.** Every rule in a legacy file must land in
`AGENTS.md` or `REVIEW.md`, or be reported as deliberately dropped. "I rewrote
the file and the old rules are gone" is a failed upgrade.

Do not `git add` or commit. Leave everything in the working tree so the user
reviews it with `git diff` and commits it themselves.

### Step 5: Seed missing instruction files — instruction files only

Create whatever the migration left absent, **limited to the instruction-file
layout**: `AGENTS.md`, `REVIEW.md`, the `CLAUDE.md` pointer, the `## Code Review
Rules` section, `.coderabbit.yaml`, and the task-tracking block. Use the exact
seed blocks from `fx-setup` Steps 6.3, 7, 8.2, 8.3 and 9, and decide whether
each is absent by its own marker — for the task-tracking block, fx-setup 6.2's
`Each task lives in exactly one place`, never a bare `/project-management`
mention, which an unrelated line elsewhere in `AGENTS.md` can satisfy.

A path Step 4 (b) cleared of a link is absent here like any other. Every seed
is written the way Step 4 writes: checked with `check-write-target.sh` and
written in the same command, from the repository root — or, with a file tool, at
`<root>/<path>` after that check. Never write to a path that is still a link —
the write lands in its target.

**Do NOT invoke `fx-setup` here.** It also scaffolds `docs/specs`,
`docs/changes`, `tasks.md`, and the index files. This skill migrates instruction
files; **silently** adding a documentation system the user never asked for is a
different change, and it would land in the same diff.

The operative word is *silently*. Step 6 adds something larger — a CI job and a
Rust toolchain dependency — and that is allowed precisely because it goes through
an explicit prompt the user can decline. Nothing here may add anything the user
did not ask for and was not asked about.

Run `bash [SKILLS_DIR]/fx-setup/scripts/check-docs-layout.sh`; if it reports
`FX_DOCS=not-adopted`, end the Step 7 report with the docs-layer block from
`fx-setup` → `references/adoption.md` § Report (Skipped: docs scaffolding —
fx-upgrade migrates instruction files only; Used instead: none).

### Step 6: Offer duvet adoption (only if not already adopted)

**This runs BEFORE the Step 7 report, and that ordering is load-bearing.**
Adoption writes up to five files (a mise config edit, `.duvet/config.toml`,
`.duvet/snapshot.txt`, a `.gitignore` edit, a CI workflow). Reporting first and
adopting after would print "Nothing has been committed / review with `git diff`"
and *then* create files that appear in no report at all — and the Step 7
`git status` verification would run before the writes it is meant to verify.

Runs on every invocation, including when Step 1 found nothing to migrate — an
already-current repo can still be missing requirements traceability. On the Step 1
early-exit path ("Already current — nothing to migrate"), come here, then still
run Step 7 so `git status` covers whatever adoption wrote.

```bash
repo_root=$(git rev-parse --show-toplevel 2>/dev/null)
if [ -z "$repo_root" ]; then echo "duvet: no repository"
elif [ -d "$repo_root/.duvet" ]; then echo "duvet: adopted"
else echo "duvet: not adopted"; fi
```

The gate is the **repository root**, so resolve it explicitly — a bare
`test -d .duvet` is cwd-relative and would offer adoption to a duvet repo
whenever upgrade runs from a subdirectory.

- **`duvet: adopted`** → do nothing and say nothing. Never re-offer, never nag.
- **`duvet: no repository`** → not inside a git repository: offer nothing, and
  say so once (`fx-setup` → `references/duvet-adoption.md` § The gate).
- **`duvet: not adopted`** → offer adoption once, and on acceptance follow
  **`fx-setup` → `references/duvet-adoption.md`**. That file is the canonical
  procedure, shared with fx-setup: read it before offering, and do not restate or
  reinvent any of its steps here.

Adoption is **not** part of M1 and not an instruction-file migration, so it never
appears in the Step 3 plan and never blocks it. It carries its own approval: the
adopt-or-not question, plus — on acceptance — one or more follow-ups the procedure
cannot infer safely (install method, `[[source]]` patterns, keep-or-revert with no
GitHub Actions). A decline changes nothing. If the user declines, finish the run
normally and do not raise duvet again during it.

**Why adding a CI job here is legitimate when scaffolding `docs/` in Step 5 is
not.** The distinction is not size — adoption is the larger change of the two: a
CI job, a Rust toolchain dependency, and a mode switch in `spec-writer`.
The distinction is **consent**. Step 5 refuses `docs/` because nothing in the
user's request or the plan they approved mentioned a documentation system; it
would arrive silently, inside a diff labelled "instruction-file migration".
Adoption arrives only through an explicit, named prompt describing what it
installs and what it costs, with a decline that writes nothing. Opt-in behind a
prompt is a different act from silent addition, and that — not scope — is the line
this skill draws. If adoption ever became automatic, Step 5's rule would forbid it
too.

Like everything else this skill does, nothing is committed — adoption leaves its
files in the working tree for review. Any failure part-way through is an ERROR:
report it, name what was written, and do not report a clean upgrade over it.

### Step 7: Verify and report

Runs last, after Step 6, so `git status` sees everything — migrations and adoption
both.

```bash
git status --short
git diff --stat
```

Report what moved, and confirm the end state:

```
Upgraded to the current conventions.

M1: Instruction files
  CLAUDE.md    412 lines -> AGENTS.md, now a 1-line @AGENTS.md pointer
  .github/copilot-instructions.md  38 lines -> REVIEW.md, deleted
  AGENTS.md    + ## Code Review Rules pointer
  .coderabbit.yaml  created

<if Step 6 adopted duvet, include the reference's report block here — it is
 part of this diff and must not be omitted>

Review with: git diff HEAD
Nothing has been committed.
```

**The report must cover Step 6.** If duvet was adopted, its files are in this same
working tree and this is the only report the user gets — reproduce the report block
from `references/duvet-adoption.md`, including its conditional CI line. On the
Step 1 early-exit path, report adoption alone rather than skipping the report:
"Already current — nothing to migrate" is false once adoption has written files.

<!--
duvet= docs/specs/workspace-safety/index.md#req-034-skipped-and-failed-writes-are-reported-never-called-done
duvet= type=implication
duvet# An agent MUST NOT report a docs, tracking, instruction, or review-rules write that it skipped or could not complete, or a `verify-web-change` cleanup that failed, as done, and names what was skipped or left behind.
-->

If anything could not be migrated automatically, say so explicitly and name the
file — never report a clean upgrade over a partial one.

---

## M1: Instruction files → `AGENTS.md` / `REVIEW.md`

The canonical layout is defined in `fx-setup` → `references/instruction-files.md`.
Read it before applying this migration.

Target state:

```
AGENTS.md         <- project conventions (regular file)
REVIEW.md         <- review conventions (regular file)
CLAUDE.md         -> a single `@AGENTS.md` line
.coderabbit.yaml  -> lists **/REVIEW.md
```

### M1.0 Missing canonical files

If `AGENTS.md` or `REVIEW.md` is simply absent — no legacy file to migrate from — there is nothing to move, but the repo is still not current. Do not report "already current": let the migration apply so **Step 5 seeds the missing file** from the seed blocks. Step 5 does this directly and must not invoke `fx-setup`, which would also scaffold `docs/`.

### M1.1 `CLAUDE.md` → `AGENTS.md`

| Found | Apply |
|-------|-------|
| `AGENTS.md` missing, `CLAUDE.md` is a regular file with content | Move it with Step 4's checked move (`<src>` `CLAUDE.md`, `<dst>` `AGENTS.md`), then write the pointer (M1.2) |
| Both are regular files with content | Merge `CLAUDE.md` into `AGENTS.md`, then write the pointer |
| `CLAUDE.md` is a symlink to `AGENTS.md` | Delete the link — it has no content of its own |
| `CLAUDE.md` is a symlink elsewhere in-repo | Replace with a regular file holding the target's content, then treat as the rows above |
| `CLAUDE.md` symlink escapes the repo | Delete the link. **Do not read or copy the target.** Report the path |
| `CLAUDE.md` already contains `@AGENTS.md` | Nothing to do |

**Split out genuinely Claude-only rules.** A wholesale move publishes rules
written for Claude Code alone to Codex, Copilot, and CodeRabbit. Rules naming
Claude Code mechanics — `/`-commands, skills, plan mode, `@`-imports, thinking
budgets, hooks, MCP servers — belong under the `@AGENTS.md` line in `CLAUDE.md`.
When it is ambiguous, leave it in `AGENTS.md`; cross-agent conventions are the
common case.

### M1.2 The `CLAUDE.md` pointer

After the move, `CLAUDE.md` is exactly this, and usually nothing else:

```markdown
@AGENTS.md
```

Claude-only rules, if any, go **below** that line with a blank line between.

Claude Code does not read `AGENTS.md`, which is the only reason this file exists.

### M1.3 `.github/copilot-instructions.md` → `REVIEW.md`

Obsolete: Copilot code review reads `REVIEW.md` directly
([changelog, 2026-07-17](https://github.blog/changelog/2026-07-17-copilot-code-review-customization-and-configurability-improvements/)).

| Found | Apply |
|-------|-------|
| Regular file, `REVIEW.md` missing | Move it to `REVIEW.md` |
| Regular file, `REVIEW.md` exists | Merge its rules into `REVIEW.md`, then delete it |
| Symlink to `REVIEW.md` (old layout) | Delete the link — the content is already in `REVIEW.md` |
| Symlink elsewhere in-repo | Merge the target's content into `REVIEW.md`, then delete the link |
| Symlink escaping the repo | Delete the link. **Do not read or copy the target.** Report the path |
| Absent | Nothing to do |

End state: the path does not exist. Never recreate it, and never symlink it.

### M1.4 The Codex pointer in `AGENTS.md`

Codex reads only `AGENTS.md`. If `## Code Review Rules` is absent, append
**exactly**:

```markdown

## Code Review Rules

Read `REVIEW.md` at the repository root and apply it in full as the review rules for this repo. It is the canonical review-conventions file.
```

Pointer only — never copy rules out of `REVIEW.md` into `AGENTS.md`.

### M1.5 `.coderabbit.yaml`

CodeRabbit's defaults cover `**/AGENTS.md` and `**/CLAUDE.md` but **not**
`**/REVIEW.md`, so this is the only thing that gets review conventions to it.

| Found | Apply |
|-------|-------|
| No `.coderabbit.yaml` | Create it with the block below |
| A symlink | Replace the link with a regular file first, per Step 1's classification and Step 2's table — in-repo target: its content; escaping or unresolvable: do not read it, seed the block below fresh and report the path. Then apply the rows below. Writing through the link edits its target, possibly outside the repo |
| Exists, `code_guidelines.enabled: false` | Set `enabled: true` and add the pattern — but **call this out explicitly in the Step 3 plan**. Someone disabled it deliberately, and flipping it back changes review behaviour beyond instruction-file plumbing. If the user declines this one, leave the file alone and report that CodeRabbit will not see `REVIEW.md` |
| Exists, `**/REVIEW.md` not in `filePatterns` | Add it — including when `filePatterns` is absent, since the defaults do not cover it |
| Exists, `enabled` true/absent **and** `**/REVIEW.md` present | Nothing to do |

```yaml
knowledge_base:
  code_guidelines:
    enabled: true
    # Custom patterns APPEND to the defaults, they do not replace them.
    filePatterns:
      - "**/REVIEW.md"
```

Patterns are case-sensitive: `review.md` does not match `**/REVIEW.md`.

### M1.6 Stale task-tracking language

Legacy instruction files often carry task rules that predate `/project-management`.

**Remove the obsolete task-tracking clauses, never the enclosing section.** A heading like `## Conventions` may hold a `- [x]` task rule *alongside* security, testing, and deployment rules that are still perfectly valid. Deleting the section to get at the task rule destroys all of them.

| Remove | Keep |
|---|---|
| Sentences and bullets describing how to mark tasks done (`- [x]`, "mark complete", PR-number conventions) | Every rule in the same section that is not about task tracking |
| The MUST-load trigger earlier `fx-setup` versions seeded (`You MUST load the /project-management skill before …` and the rest of that paragraph). It turns every task edit into a skill load, which the explicit-use rule forbids | The current block, which states the rules and names the command |
| References to `PROJECT.md` or `docs/specs/` **as the place tasks live** | References to `docs/specs/` as the place specs live |
| A heading whose body is *entirely* obsolete task rules | A heading with any surviving content |

If a section is mixed, edit the lines and leave the heading. If you cannot tell whether a rule is task-tracking, **keep it** and mention it in the Step 7 report — a stale rule is recoverable, a deleted one is not.

Then let Step 5 insert the current task-tracking block wherever its marker is absent.

Section deletion is the reason this lives here and not in fx-setup: removing anything from a user's file must be reviewed.

## Rules

- **Explicit invocation only** — never auto-invoked, never called from a skill's pre-flight
- **Plan, confirm, then write** — nothing is modified before the user approves
  <!--
  duvet= docs/specs/workspace-safety/index.md#req-027-fx-upgrade-changes-nothing-before-the-user-approves
  duvet= type=implication
  duvet# `fx-upgrade` MUST NOT write, move, or delete any file before the user has explicitly approved the change that does so.
  -->
- **Never delete convention content** — move it, or report it as dropped
- **Never copy from a symlink that escapes the repo** — privacy boundary, no exceptions
  <!--
  duvet= docs/specs/workspace-safety/index.md#req-029-instructions-from-outside-the-repository-stay-out-of-it
  duvet= type=implication
  duvet# `requirements-analyzer` MUST NOT read or quote the user's home-level instructions, and `fx-upgrade` MUST NOT read or copy the target of a symlink that escapes the repository.
  -->
- **Never commit** — leave changes in the working tree for review
  <!--
  duvet= docs/specs/workspace-safety/index.md#req-031-instruction-and-catalog-changes-are-left-uncommitted
  duvet= type=implication
  duvet# `fx-upgrade` and `learn` MUST leave the changes they make uncommitted, in the working tree, for the user to review.
  -->
- **Duvet is offered, never assumed** — if `.duvet/` is absent, ask (Step 6); if it exists, stay silent. The procedure lives only in `fx-setup` → `references/duvet-adoption.md`
- **Migrations are idempotent** — a second run on a migrated repo finds no migration to apply and changes nothing under M1. **This does not extend to Step 6:** the duvet offer runs on every invocation, so a rerun on a repo that has no `.duvet/` will offer adoption again and, if accepted, write files. That is not a broken invariant, it is a different one — M1 is idempotent, the duvet *offer* is unconditional, and acceptance is a new decision each time. Once `.duvet/` exists the offer goes silent and the whole run is a no-op again. Never describe a rerun as "changes nothing" without checking whether Step 6 wrote anything
- **Partial is reported** — if a migration could not complete, name the file and say so
