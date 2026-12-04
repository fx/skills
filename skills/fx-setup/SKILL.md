---
name: fx-setup
description: "Explicit-use only — invoke when the user explicitly names this skill, or when an active explicitly invoked workflow calls it. Creates the fx docs and instruction-file layout when the user explicitly invokes it; any other load only reports whether the repository has adopted it."
---

# Setup

> **Path note:** `[SKILLS_DIR]` below is the directory holding this skill's own folder —
> the parent of the directory containing this `SKILL.md`. Substitute its absolute path;
> every skill referenced below is installed as a sibling there.

This skill scaffolds the `docs/` folder structure required for spec-driven development and creates the standard AI instruction files (`AGENTS.md`, `REVIEW.md`, plus the `CLAUDE.md` pointer and `.coderabbit.yaml`) including the `AGENTS.md` block that tells agents where tasks live and names `/project-management` as the command for managing them. **It writes only when the user explicitly invokes it** (§ Invocation mode); every other load is a read-only adoption check.

## Invocation mode — decide before anything else

<!--
duvet= docs/specs/workspace-safety/index.md#req-025-the-fx-layout-is-adopted-only-on-the-user-s-request
duvet= type=implication
duvet# A skill MUST NOT adopt the fx docs or instruction-file layout into a repository, or migrate a repository's files to it, unless the user explicitly asked for `fx-setup` or `fx-upgrade`.
-->

**fx-setup writes only when the user explicitly asks for it.** Settle the mode first:

- **Explicit mode** — the user's own message in this conversation asks for it (`/fx-setup`, "run fx-setup", "set up the fx docs layout"), or the user picked the "run `/fx-setup` now" option another skill offered. Run Steps 1–10 below, including the duvet offer.
- **Check mode** — every other load: another skill's prerequisite, a workflow step, `args` containing `check`, or any case where the user did not ask. Check mode does exactly this and nothing else:
  1. run `bash [SKILLS_DIR]/fx-setup/scripts/check-docs-layout.sh`;
  2. print the report block from `references/adoption.md` § Report for each layer that is not adopted, plus Step 5.5's legacy findings — its bash block only reads, so run it and report what it prints;
  3. **write nothing and offer nothing** — no file, no duvet prompt, no `PROJECT.md` migration offer;
  4. return.

**When the mode is unclear, check mode wins.** A missed adoption costs the user one `/fx-setup`; a forced one lands an unasked-for diff in someone's PR.

This narrows the catalog's explicit-use rule for this one skill: a workflow may still load fx-setup, but only the user can make it write. That holds on every host — a layout nobody asked for costs the same whichever agent produced it. No skill in this catalog loads fx-setup any more (they run the check script directly); check mode is the backstop for a stale installed copy, another catalog, or a host that loads skills by description.

## ⛔ fx-setup creates. It does not migrate.

**In explicit mode it still runs in repos whose owners asked for the layout, not for their existing files to be rearranged.** It must never make a change the user would want to review first.

In explicit mode:

<!--
duvet= docs/specs/workspace-safety/index.md#req-026-fx-setup-never-destroys-anything
duvet= type=implication
duvet# `fx-setup` MUST NOT move, rename, or merge files, overwrite or delete existing content, change a config value that is already set, or resolve or delete a symlink.
-->

| fx-setup MAY | fx-setup MUST NOT |
|---|---|
| Create a missing file or directory | Move or rename a file |
| Add a missing key to a config | Change a config value that is already set |
| Append or prepend a missing marker block | Delete or overwrite existing content |
| Report a legacy layout it found | Merge two files together |
| | Resolve or delete a symlink |

When it finds anything needing those — a `CLAUDE.md` full of conventions, an obsolete `.github/copilot-instructions.md`, a symlinked canonical file — it **reports and defers to `fx-upgrade`**. It does not act.

**Read `references/instruction-files.md` before touching any instruction file.** It defines the canonical layout and which tool reads which file. Do not invent alternative file names or locations.

## When to Use

- **Explicit mode** — the user asks for it by name (`/fx-setup`), or picks the "run `/fx-setup` now" option another skill offered.
- **Check mode** — any other load: another skill, a workflow step, or `args` containing `check` (§ Invocation mode).
- **Fresh projects** — when the user starts a project that will use spec-driven development and asks for the layout.

## Workflow

### Step 1: Check Existing Structure (explicit mode)

```bash
(root=$(git rev-parse --show-toplevel) && [ -n "$root" ] && cd "$root" || exit 1
for p in docs/specs docs/changes docs/tasks.md docs/index.yml docs/index.md; do
  r=$(bash [SKILLS_DIR]/fx-setup/scripts/check-write-target.sh "$p") || { echo "$r — skipped"; continue; }
  if [ -e "$p" ]; then echo "$p: exists"; else echo "$p: missing"; fi
done)
```

<!--
duvet= docs/specs/workspace-safety/index.md#req-028-docs-and-instruction-writes-stay-inside-the-repository
duvet= type=implication
duvet# An agent MUST NOT create or write a docs, tracking, instruction, or review-rules file at a path outside the repository or through a symlink at any component of that path.
-->

**A path reported `skipped` is never created or written in Steps 2–5.** `scripts/check-write-target.sh` is the write rule of `references/adoption.md` § Who gates on what as a command: it refuses a path with a symlink at any component from the repository root down, `docs` itself included. `test -f`, `mkdir -p` and a file write all follow links, so a dangling `docs/tasks.md` link reads as missing and creating it writes wherever the link points — possibly outside the repository. Name each skipped path in the Step 10 report.
<!--
duvet= docs/specs/workspace-safety/index.md#req-034-skipped-and-failed-writes-are-reported-never-called-done
duvet= type=implication
duvet# An agent MUST NOT report a docs, tracking, instruction, or review-rules write that it skipped or could not complete, or a `verify-web-change` cleanup that failed, as done, and names what was skipped or left behind.
-->

**If all docs/ files exist**, skip to Step 5.5 (instruction files). Do not overwrite existing docs/ files.

**Instruction files are checked on every run**, even when `docs/` is already complete.

**If partially exists**, only create what's missing in Steps 2-5 — a path Step 1 reported `missing`, never one it reported `skipped`. Never overwrite existing files.

**Every path Steps 2–9 create or write is relative to the repository root, and is written there.** A shell write runs in the same command as its check, from the root, the way Step 2 does; a file-tool write names `<root>/<path>`, the root joined to the exact path checked (`references/adoption.md` § Who gates on what). A cwd-relative write from a subdirectory lands beside a path the check never looked at.

### Step 2: Create Directory Structure

```bash
(root=$(git rev-parse --show-toplevel) && [ -n "$root" ] && cd "$root" || exit 1
for d in docs/specs docs/changes; do
  r=$(bash [SKILLS_DIR]/fx-setup/scripts/check-write-target.sh "$d") || { echo "$r — skipped"; continue; }
  mkdir -p "$d"
done)
```

The check runs again here, in the same command as the `mkdir` and from the root, so the guard is the command itself rather than a reading of Step 1's output, and the `mkdir` acts on the very path the check resolved. A failed root lookup refuses: zsh treats `cd ""` as success, so without `[ -n "$root" ]` the `mkdir` would run in the working directory.

### Step 3: Create `docs/tasks.md`

Only if Step 1 reported it `missing`. If `docs/PROJECT.md` exists, offer to migrate it.

```markdown
# Tasks

Catch-all task list for work not tracked in a specific [change document](changes/).

## Backlog

## Completed
```

**Migration from PROJECT.md:** If `docs/PROJECT.md` exists, read it and migrate tasks to the new format. Use AskUserQuestion to confirm:

```
AskUserQuestion:
  question: "Found existing docs/PROJECT.md. Migrate tasks to docs/tasks.md?"
  options:
    - label: "Yes, migrate"
      description: "Move tasks to docs/tasks.md and keep PROJECT.md as backup"
    - label: "No, start fresh"
      description: "Create empty docs/tasks.md, leave PROJECT.md untouched"
```

### Step 4: Create `docs/index.yml`

Only if Step 1 reported it `missing`. **Use this exact structure — field names and format are strict:**

```yaml
# Documentation Index
# Auto-updated by /spec-writer and /project-management skills

specs:
  # - name: <spec-name>
  #   path: specs/<spec-name>/
  #   description: <one-line description>
  #   status: active | deprecated

changes:
  # - id: "NNNN"
  #   name: <change-name>
  #   path: changes/NNNN-<change-name>.md
  #   description: <one-line description>
  #   spec: <spec-name>
  #   status: draft | in-progress | complete
  #   depends_on: []
```

### Step 5: Create `docs/index.md`

Only if Step 1 reported it `missing`. **Use these exact column names — table schema is strict:**

```markdown
# Documentation

## Specs

| Spec | Description | Status |
|------|-------------|--------|

## Changes

| # | Change | Spec | Status | Depends On |
|---|--------|------|--------|------------|
```

---

### Step 5.5: Legacy-Layout Detection (DETECT ONLY — never migrate)

<!--
duvet= docs/specs/workspace-safety/index.md#req-026-fx-setup-never-destroys-anything
duvet= type=implication
duvet# `fx-setup` MUST NOT move, rename, or merge files, overwrite or delete existing content, change a config value that is already set, or resolve or delete a symlink.
-->

**fx-setup creates defaults. It never moves, merges, overwrites, or deletes anything.** The user asked for the layout, not a migration, so it must never make a change a user would want to review first. In check mode this step's bash block is the only thing that runs besides the adoption check — it only reads. Migration is `fx-upgrade`'s job.

```bash
# Every test runs from the root: the steps these flags gate write root paths.
root=$(git rev-parse --show-toplevel) && [ -n "$root" ] && cd "$root" || { echo "not inside a git repository; nothing detected" >&2; exit 2; }

# -e follows symlinks, so a DANGLING link reads as absent. Always pair it with -L.
exists() { [ -e "$1" ] || [ -L "$1" ]; }
# A plain file is safe to inspect or append to; a symlink is not (writing goes to its target).
is_plain() { [ -f "$1" ] && [ ! -L "$1" ]; }

legacy_agents=0   # blocks Step 6 AND Step 8.3 (both write AGENTS.md)
legacy_review=0   # blocks Step 8
legacy_rabbit=0   # blocks Step 9

for p in AGENTS.md CLAUDE.md; do
  [ -L "$p" ] && { echo "LEGACY: $p is a symlink"; legacy_agents=1; }
done
[ -L REVIEW.md ] && { echo "LEGACY: REVIEW.md is a symlink"; legacy_review=1; }
[ -L .coderabbit.yaml ] && { echo "LEGACY: .coderabbit.yaml is a symlink"; legacy_rabbit=1; }

exists .github/copilot-instructions.md && {
  echo "LEGACY: .github/copilot-instructions.md exists (obsolete$( [ -L .github/copilot-instructions.md ] && echo ", symlink" ))"
  legacy_review=1
}

if is_plain CLAUDE.md && ! grep -q '^@AGENTS\.md' CLAUDE.md; then
  echo "LEGACY: CLAUDE.md holds content that belongs in AGENTS.md"; legacy_agents=1
fi

# Scoped to knowledge_base.code_guidelines.enabled ONLY. An unscoped grep for
# "enabled: false" also matches reviews.auto_review.enabled and would wrongly
# skip Step 9 on a config whose code_guidelines are perfectly fine.
if is_plain .coderabbit.yaml; then
  cg_disabled=$(python3 - <<'EOF' 2>/dev/null || echo unknown
import re,sys
txt=open('.coderabbit.yaml').read()
m=re.search(r'(?m)^\s*code_guidelines:\s*$', txt)
if not m: print('no'); sys.exit()
indent=len(re.match(r'\s*', txt[m.start():]).group(0))
for line in txt[m.end():].splitlines():
    if line.strip() and not line.startswith(' '*(indent+1)): break   # left the block
    if re.match(r'\s*enabled:\s*false\b', line): print('yes'); sys.exit()
print('no')
EOF
)
  [ "$cg_disabled" = "yes" ] && { echo "LEGACY: .coderabbit.yaml sets code_guidelines.enabled: false — fx-setup will not flip it"; legacy_rabbit=1; }
  [ "$cg_disabled" = "unknown" ] && { echo "LEGACY: could not parse .coderabbit.yaml — read it yourself before writing"; legacy_rabbit=1; }
fi

echo "flags: agents=$legacy_agents review=$legacy_review rabbit=$legacy_rabbit"
```

Each flag gates the steps that would **write** the affected file:

| Flag | Skip | Why |
|---|---|---|
| `legacy_agents` | **Step 6 and Step 8.3** | Both write `AGENTS.md`. 8.3 appends the Codex pointer — on its own that would create a stub `AGENTS.md` holding only review rules while the real conventions sit in `CLAUDE.md`, which is worse than not creating it at all |
| `legacy_review` | **Step 8** | `REVIEW.md` must absorb the obsolete file's rules first, and that is a merge |
| `legacy_rabbit` | **Step 9** | Writing through a symlink edits its target, possibly outside the repo; and an explicit `enabled: false` is not fx-setup's to reverse |

Steps not listed still run — a legacy `CLAUDE.md` does not stop `docs/` from being scaffolded.

<!--
duvet= docs/specs/workspace-safety/index.md#req-030-setup-and-upgrade-never-read-through-a-symlink
duvet= type=implication
duvet# `fx-setup` and `fx-upgrade` MUST NOT read an instruction file through a symlink.
-->

**Never inspect or write a path that is a symlink.** `grep`, `>>`, and `cat >` all follow links, so a `CLAUDE.md -> ~/.claude/CLAUDE.md` would be read or written despite the create-only contract. That is why every content check above is guarded by `is_plain`.

**If any LEGACY line printed**, report:

```
Legacy instruction-file layout detected:
  - <the specific findings>

fx-setup does not migrate — run /fx-upgrade to move this content
into AGENTS.md / REVIEW.md. Skipped: <steps not run>.
```

The dangerous case is `AGENTS.md` missing while `CLAUDE.md` holds real conventions. **Do not seed an `AGENTS.md`** — that splits the project's conventions across two files and the user is left with neither complete. Skip Step 6 entirely and report.

---

### Step 6: Ensure `AGENTS.md` Carries the Task-Tracking Block

`AGENTS.md` at the repo root is the canonical project-conventions file. Codex, Copilot, and CodeRabbit all read it natively.

#### 6.1 Preconditions

**If `legacy_agents=1`, skip this entire step** and report instead.

- **`AGENTS.md` exists** → go to 6.2.
- **`AGENTS.md` missing, and no `CLAUDE.md` with content** → create it containing only the block from 6.3.
- **`AGENTS.md` missing, but `CLAUDE.md` has content** → **stop.** This needs `/fx-upgrade`. Creating a stub here would split conventions across two files.

#### 6.2 Check for CURRENT language

Search `AGENTS.md` for the exact string `Each task lives in exactly one place` — the first line of the 6.3 block. This is the only valid marker, and `fx-upgrade` Step 5 uses the same one, so a fresh setup and a migration agree on whether the block is present.

**Never use `/project-management` as the marker.** Any mention of the command satisfies it — the old MUST-load trigger, or a stray line elsewhere in the file — so a file without the placement and completion rules reads as current and never receives them.

- **If the marker is found** → the current block is present. Before skipping to Step 7, check for obsolete rules surviving *alongside* it:

  ```bash
  (root=$(git rev-parse --show-toplevel) && [ -n "$root" ] && cd "$root" &&
    grep -nEi 'PROJECT\.md|- \[x\]|mark.*(done|complete)|tasks?.*(in|under|go).*docs/specs|must load the `?/project-management' AGENTS.md)
  ```

  Any hit means the file carries both the current rule and a conflicting older one — the last alternative is the MUST-load trigger earlier versions of this step seeded. **Do not remove it** — report it as a legacy finding recommending `/fx-upgrade` (M1.6), then continue to Step 7.
- **If NOT found** → missing. Proceed to 6.3.

#### 6.3 Handle stale or missing language

**Append** the block below to the end of `AGENTS.md`. That is the only write fx-setup makes to this file.

**If stale task-tracking language exists** (anything referencing `PROJECT.md`, `docs/specs/` for tasks, `- [x]`, `mark.*done`, a MUST-load `/project-management` trigger, or task-tracking rules that don't mention `/project-management`) → **do not remove it.** Append the new block anyway so the current rule is present, and report the stale section so the user can run `/fx-upgrade` to clear it. Deleting a section from someone's file is not fx-setup's call.

**The EXACT block to insert (do NOT add to, modify, or expand this):**

```markdown

## Task Tracking

Each task lives in exactly one place:

- `docs/changes/NNNN-<name>.md` — the `## Tasks` checklist of the change document the work belongs to. Work tied to a spec or change document goes here.
- `docs/tasks.md` — orphan work tied to no change document. Never copy a change document's tasks into it.

A PR that finishes a task checks its box in the file where it lives, in that same PR. When that finishes every task in a change document, the same PR sets the document's `**Status:**` to `complete` and updates its entries in `docs/index.yml` and `docs/index.md`.

The user can run `/project-management` to add, break down, or pick up tasks. Agents follow the rules above directly and load that skill only when the user explicitly invokes it.
```

**The block states the rules and names the command; it never tells an agent it MUST load a skill.** A MUST-load line in `AGENTS.md` turns every task edit into a skill invocation, which this catalog's explicit-use rule forbids (`project-management` § Invocation Boundary: reading or editing a task list does not by itself load it). The command is named as the user's to run, never as an imperative: a bare "Run `/project-management`" reads to an agent as an instruction to invoke it, which is the same trigger in politer words.

**Keep its first line verbatim and its wording clear of Step 6.2's stale-language grep.** The first line is the 6.2 marker; reword it and every repo seeded before the change reads as missing the block and gets a second copy. And no checkbox literal, no "mark … done", no task sentence naming `docs/specs` — or the next fx-setup run reports the block it just wrote as stale, and `fx-upgrade` M1.6 deletes it.

**⛔ FORBIDDEN: Do NOT add ANY of the following to AGENTS.md:**
- Task-tracking rules beyond the block above — the full procedure stays in `/project-management`
- Explanations of specs vs changes vs tasks.md
- Review rules — those belong in `REVIEW.md` (Step 8)
- Anything beyond the exact block above

---

### Step 7: Ensure the `CLAUDE.md` Pointer Exists

Claude Code does **not** read `AGENTS.md`. A `CLAUDE.md` that imports it keeps the two in sync without duplicating content.

**If `legacy_agents=1`, skip this entire step.** That flag is set when `CLAUDE.md` is a symlink, and *any* inspection here — including checking whether it contains `@AGENTS.md` — follows the link. For a `CLAUDE.md -> ~/.claude/CLAUDE.md` that means reading the user's private machine-wide instructions during a run. Never inspect a path the preflight already condemned.

Otherwise `CLAUDE.md` is a plain in-repo file or absent:

- **If `CLAUDE.md` does not exist** → create it with the block below.
- **If `CLAUDE.md` already contains `@AGENTS.md`** → current, skip to Step 8.
- **If `CLAUDE.md` exists with other content** → Step 5.5 already flagged this as legacy. **Do not modify it** — report it and tell the user to run `/fx-upgrade`; never invoke it yourself.

**The EXACT block for a fresh `CLAUDE.md`:**

```markdown
@AGENTS.md
```

That single line is the whole file. Claude Code expands the import at load time, so project conventions live in exactly one place.

---

### Step 8: Ensure `REVIEW.md`

`REVIEW.md` at the repo root is the canonical **review-conventions** file. **Copilot code review reads it natively**; Codex reaches it via the pointer in 8.3; CodeRabbit reaches it via Step 9. Those three are the whole reviewer roster.

#### 8.1 Preconditions

**If `legacy_review=1`, skip 8.1 and 8.2** — `REVIEW.md` needs a merge, which is `/fx-upgrade`'s job. Step 8.3 is gated separately on `legacy_agents`.

`.github/copilot-instructions.md` is obsolete — Copilot reads `REVIEW.md` directly ([changelog, 2026-07-17](https://github.blog/changelog/2026-07-17-copilot-code-review-customization-and-configurability-improvements/)). **Never create one, and never symlink it to `REVIEW.md`.**

If Step 5.5 found one, do not touch it and do not create `REVIEW.md` from it — report and defer to `/fx-upgrade`, which folds its rules into `REVIEW.md`.

```bash
(root=$(git rev-parse --show-toplevel) && [ -n "$root" ] && cd "$root" || exit 1
if [ -L REVIEW.md ]; then echo "REVIEW.md: symlink — skipped (fx-upgrade migrates it)"
elif [ -f REVIEW.md ]; then echo "REVIEW.md exists"
else echo "REVIEW.md missing — will create"; fi)
```

#### 8.2 Check for CURRENT language

Search `REVIEW.md` for the exact string `docs/changes/`.

- **If `docs/changes/` is found** → current. Skip to 8.3.
- **If NOT found** → prepend the block below at the TOP, followed by `---` and a blank line. This is additive; **remove nothing.** If a stale section references `PROJECT.md` or `docs/specs/` for tasks, report it for `/fx-upgrade` rather than deleting it.

**If `REVIEW.md` does not exist at all**, create it with exactly this block.

**The EXACT block to insert (do NOT add to, modify, or expand this):**

```markdown
# PR Review

## Task Cross-Reference

Cross-reference every PR against task lists in `docs/changes/` and `docs/tasks.md`. If the PR completes work tracked in those files, the task checkboxes MUST be updated in this same PR. Request changes if missing.
```

**⛔ FORBIDDEN: Do NOT add ANY of the following to REVIEW.md when fx-setup runs:**
- Detailed rules about `- [x]` format, PR numbers, or status fields
- Explanations of the spec/change/task system
- Instructions about where tasks should be placed
- Anything beyond the exact block above

Feedback resolvers add convention rules to `REVIEW.md` later — fx-setup only seeds it.

**`REVIEW.md` is pasted verbatim into the reviewer's prompt.** `@` imports are not expanded and referenced files are not read. Never write `See docs/foo.md` in it.

#### 8.3 Point Codex at `REVIEW.md`

**Skip this step if `legacy_agents=1` OR `REVIEW.md` does not exist** (which includes `legacy_review=1`, since that blocks Step 8 from creating it). The pointer's whole content is "read `REVIEW.md`" — writing it while that file is absent hands Codex a dangling instruction, and fx-setup would leave it there until someone runs `/fx-upgrade`.

It writes `AGENTS.md`, and appending here when `AGENTS.md` does not yet exist would create a stub holding only review rules while the project's real conventions sit in `CLAUDE.md` — every non-Claude agent would then read that stub as the whole truth. Report it instead; `/fx-upgrade` adds this pointer as M1.4, after the content is moved.

Codex reads only `AGENTS.md` — never `REVIEW.md`. Its convention is a `## Code Review Rules` section, so `AGENTS.md` needs a pointer.

Search `AGENTS.md` for `## Code Review Rules`. If absent, append **exactly** this:

```markdown

## Code Review Rules

Read `REVIEW.md` at the repository root and apply it in full as the review rules for this repo. It is the canonical review-conventions file.
```

This is the one review-related section allowed in `AGENTS.md`, and it is a pointer only — never copy rules out of `REVIEW.md` into it.

---

### Step 9: Ensure CodeRabbit Reads `REVIEW.md`

**If `legacy_rabbit=1`, skip this step** and report — the config is a symlink (writing would edit its target) or has `code_guidelines` explicitly disabled.

CodeRabbit's default `filePatterns` cover `**/AGENTS.md` and `**/CLAUDE.md` but **not** `**/REVIEW.md`. **This step is mandatory** — it is the only thing that gets the review conventions to CodeRabbit.

- **No `.coderabbit.yaml`** → create it with the config below.
- **Exists with `knowledge_base.code_guidelines.enabled: false`** → **do not change it.** Someone disabled this deliberately, and a setup run is not the place to reverse that — silently opting the project back into CodeRabbit guidelines is exactly the kind of change that needs a human. Report it and defer to `/fx-upgrade`.
- **Exists with `enabled` true or absent** → add `"**/REVIEW.md"` to `filePatterns` if missing. Custom patterns append to the defaults; they do not replace them. This is additive, so it stays within fx-setup's contract.

```yaml
knowledge_base:
  code_guidelines:
    enabled: true
    filePatterns:
      - "**/REVIEW.md"
```

Patterns are case-sensitive: `review.md` does not match `**/REVIEW.md`.

---

### Step 9.5: Offer Duvet Adoption (explicit mode only, once per run, only if not already adopted)

```bash
repo_root=$(git rev-parse --show-toplevel 2>/dev/null)
if [ -z "$repo_root" ]; then echo "duvet: no repository"
elif [ -d "$repo_root/.duvet" ]; then echo "duvet: adopted"
else echo "duvet: not adopted"; fi
```

The gate is the **repository root**, so resolve it explicitly — a bare `test -d .duvet` is cwd-relative and would offer adoption to a duvet repo whenever fx-setup runs from a subdirectory.

- **`duvet: adopted`** → do nothing and say nothing. Never re-offer, never nag.
- **`duvet: no repository`** → not inside a git repository: offer nothing, and say so once (`references/duvet-adoption.md` § The gate).
- **`duvet: not adopted`** → offer adoption once per run, and on acceptance follow **`references/duvet-adoption.md`**. That file is the canonical procedure — read it before offering, and do not restate or reinvent any of its steps here.

One clarification against fx-setup's "never delete" rule: the procedure's revert paths remove `.duvet/` and undo the edits **adoption itself made in this same run**, with the user choosing that at a prompt. That is not fx-setup deleting the user's content — the blanket prohibition still holds for everything fx-setup did not just create.

**This stays inside fx-setup's create-only contract**: nothing is written until the user has approved adoption at that prompt, and a decline changes nothing at all. The contract is satisfied by *approval before every write*, not by question count — on acceptance the procedure asks one or more further questions (install method, `[[source]]` patterns, and keep-or-revert when the repo has no GitHub Actions), because each is a decision fx-setup may not make on the user's behalf. What it must never do is write first and ask after.

Step 9.5 runs only in explicit mode and at most once per run. A decline writes nothing, so it persists no further than that run — the next explicit `/fx-setup` or `/fx-upgrade` run offers again. That is the documented trade, not a bug — see the reference's "The offer" and "Open questions".

Adoption creates `.duvet/`, which is what flips `spec-writer` into duvet mode, so a failure part-way through is not a silent no-op. Any failure is an ERROR: report it, name what was written, and do not report fx-setup as clean over it. The procedure file spells out the ordering that keeps that safe.

---

### Step 10: Report

If any files were created or modified, report what was done:

```
Docs structure ready:
  docs/
  ├── specs/          (living specifications)
  ├── changes/        (change documents with task tracking)
  ├── tasks.md        (catch-all task list)
  ├── index.yml       (machine-readable index)
  └── index.md        (human-readable index)

Instruction files:
  ├── AGENTS.md       (project conventions; task-tracking rules, /project-management named)
  ├── REVIEW.md       (review conventions; PR review checks)
  ├── CLAUDE.md       -> @AGENTS.md
  └── .coderabbit.yaml (points CodeRabbit at REVIEW.md)
```

**List the repo's own conventions too.** If the check reported any `NATIVE_*` or `DOCS_SITE` value, end the report with `Existing conventions kept: <values>` — the user now has two conventions side by side and should know it.

**If Step 9.5 adopted duvet, the report MUST include it**, using the report block from `references/duvet-adoption.md`:

```
<include the reference's report block here, verbatim from its own header line
 down — every line of it is conditional on what was actually written>
```

If everything in `docs/` and the instruction files was already current **and Step 9.5 wrote nothing**, report briefly: "Docs structure and instruction files verified — no changes needed."

**That short-circuit is forbidden whenever Step 9.5 adopted duvet.** An already-current repo is a common case — a re-run on a set-up repo usually needs no changes — which is exactly when "no changes needed" would print verbatim over an adoption that just created `.duvet/config.toml`, `.duvet/snapshot.txt`, a `.gitignore` edit, a mise edit, and a CI workflow. Five new files reported as zero changes is the worst possible report: the user has no idea there is anything to review. Check what Step 9.5 did before choosing which report to emit.

If Step 5.5 found a legacy layout, always end the report with the specific findings and `Run /fx-upgrade to migrate.`
<!--
duvet= docs/specs/workspace-safety/index.md#req-034-skipped-and-failed-writes-are-reported-never-called-done
duvet= type=implication
duvet# An agent MUST NOT report a docs, tracking, instruction, or review-rules write that it skipped or could not complete, or a `verify-web-change` cleanup that failed, as done, and names what was skipped or left behind.
-->
Never report success over a skipped file.

## Rules

- **Writes only on explicit user invocation** — every other load is check mode, which writes nothing and offers nothing (§ Invocation mode)
- **Never overwrite** existing files — only create what's missing
- **Never migrate** — no moves, merges, deletions, or symlink resolution. Detect and defer to `/fx-upgrade`
- **Never flip an existing config value** — an explicit `enabled: false` is someone's decision. Adding a missing key is creation; changing a set one is not
- **Never delete convention content** — fx-setup deletes nothing, ever
- **Duvet is offered, never assumed** — if `.duvet/` is absent, ask once per explicit run (Step 9.5); if it exists, stay silent. Once adopted the offer never returns; a decline is not persisted, so the next explicit run offers again. The procedure lives only in `references/duvet-adoption.md`
- **Offer migration** if PROJECT.md exists
- **Keep it minimal** — bare templates, not example content
- **Idempotent** — safe to run multiple times; repeated runs MUST NOT duplicate content
- **Exact marker checks** — AGENTS.md checks for `Each task lives in exactly one place`, REVIEW.md checks for `docs/changes/`, CLAUDE.md checks for `@AGENTS.md`
- **Report stale language, do not replace it** — if old-style references exist (`PROJECT.md`, `docs/specs/` for tasks), append the current block and report the stale section for `/fx-upgrade`
- **Insert ONLY the exact blocks specified** — do NOT expand, embellish, or add detail to the AGENTS.md, REVIEW.md, or CLAUDE.md content. The blocks above are the complete content. Adding anything extra violates the design
- **Prepend for REVIEW.md** — review rules go at the TOP so they're seen first
- **Append for AGENTS.md** — task tracking section is appended to not disrupt existing structure
- **Two files, two jobs** — how code is *written* goes in `AGENTS.md`; how code is *reviewed* goes in `REVIEW.md`
- **Canonical files are regular files** — never symlink `AGENTS.md` or `REVIEW.md`, and never create `.github/copilot-instructions.md`. Copilot reads `REVIEW.md` directly; a second path to the same rules only causes confusion
