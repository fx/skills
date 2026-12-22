# Worktree isolation

Part of `team`: the detail of STEP 2.5, Worktree Isolation Setup. Read it before creating any worktree or spawning a concurrent implementer.

## 2.5.1 Create one worktree per concurrent implementer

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

## 2.5.2 Smoke-test isolation BEFORE spawning real implementers

Spawn ONE cheap probe teammate (size **small** — see the size table in STEP 3) pinned to a worktree. Have it write a marker file in the worktree and confirm (a) the marker is **absent** in the main repo, (b) `pwd`/branch/toplevel are the worktree's, then clean up. Only proceed once it reports isolation OK. This catches a broken setup before any real code is written. (If the probe lands in the main repo, the workaround failed — stop and re-check paths.)

A confirmed gotcha: **the teammate's shell cwd RESETS to the main repo root after EVERY bash command** ("Shell cwd was reset to …"). That is exactly why the preamble below forces an absolute `cd` on every command — relative paths silently resolve against the MAIN repo, not the worktree. The host behaviour itself is the `shell` skill's § Host notes.

## 2.5.3 Pin each implementer to its worktree (prompt preamble)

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

## 2.5.4 Track the worktrees for cleanup

Remember each `(worktree path, branch, node_modules symlink)` triple you created — STEP 4 must tear them all down, except a blocked PR's or a blocked change's that has no PR yet, which it leaves in place.
