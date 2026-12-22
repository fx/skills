# PR Size

Canonical guidance for judging whether a change fits one pull request, and how to split it when it does not. `dev` measures the committed diff against it before local review (Step 4) and the candidate head before the push (Step 4.7). The thresholds and the split guidance live here and nowhere else.

## Why size matters

**Review cost grows faster than diff size.** A reviewer must hold every interaction between the pieces of a change in mind, and the number of interactions grows with the square of the pieces, not their sum. Past a point a reviewer stops reading the whole change and starts sampling it, and every pass samples somewhere new.

**Every fix round adds surface no reviewer has read.** On a small change a fix corrects a line. On an oversized one a fix often adds machinery — a guard, a fallback, a new state — and that machinery is itself new code with its own defects. The next pass finds them, genuinely, and the loop keeps producing valid blocking findings without ever converging. That is not a reviewer being pedantic; it is the change being too large to settle.

**Splitting is cheaper than looping.** A single review pass on a substantial branch can take ten minutes or more. Two PRs that each converge in three passes cost less than one that is still raising blockers at pass twelve, and each of them can ship on its own.

## Measuring

Measure the committed head against the merge base, so commits that landed on the base after the branch started are not counted:

```bash
(
  set -euo pipefail
  cd "$(git rev-parse --show-toplevel)"
  base=$(git merge-base "<base-ref>" HEAD)
  stat=$(git diff --numstat "$base" HEAD -- . \
    ':(exclude,glob)**/test/**' ':(exclude,glob)**/tests/**' ':(exclude,glob)**/*_test.*' ':(exclude,glob)**/*.test.*' \
    ':(exclude,glob)**/fixtures/**' ':(exclude,glob)**/testdata/**' ':(exclude,glob)**/__snapshots__/**' \
    ':(exclude,glob)**/*.lock' ':(exclude,glob)**/*-lock.*' ':(exclude,glob)**/generated/**')
  printf '%s\n' "$stat" | awk 'NF { added += $1; removed += $2; files++ } END { print added + removed, "reviewed lines in", files + 0, "files" }'
)
```

`<base-ref>` is the PR's target branch as a ref — `origin/main`, or `upstream/main` for a fork's PR; fetch it first. It measures committed changes only — commit first; uncommitted edits are not counted. The subshell and `set -euo pipefail` make a git failure (no such base, not a repository) abort before `awk` prints a number, and the `cd` keeps the pathspecs relative to the repository root wherever it runs from. Keep the `glob` magic: without it `**/test/**` needs a `/` before `test` and silently counts a top-level `test/` directory. Binary files show `-` in both columns and add nothing to the line count. Adapt the exclusion pattern to the repository's own layout for tests, fixtures, recorded data, lockfiles, snapshots and generated files. Run it inside the checkout or worktree that holds the PR's branch, and confirm `git rev-parse HEAD` there is the head being measured. **Tests still cost review effort** — measure them separately and report both numbers — but they are not what a reviewer has to reason about to decide whether the change is correct, so they do not count toward the thresholds below.

Record five measurements:

| Measurement | What it counts |
|---|---|
| **Reviewed lines** | Lines added plus removed, exclusions applied |
| **Files touched** | Files in the same filtered diff |
| **Subsystems** | Distinct top-level areas the diff reaches — packages, services, modules, or top-level directories, by the repository's own structure |
| **Independent concerns** | Pieces that could ship and be reviewed alone: each one leaves the base working without the others |
| **New cross-cutting mechanisms** | See the list under § Soft thresholds |

Counting concerns is the judgment call. Write them down, one line each; a concern you cannot state in one line is usually two.

## Soft thresholds

| Trigger | Response |
|---|---|
| More than ~400 reviewed lines, or more than ~15 files | **Assess.** Look harder: write down the concerns and the mechanisms, and check each against the split rows below. |
| More than ~1,000 reviewed lines, more than 3 independent concerns, or more than 2 subsystems | **Split by default.** Propose a split per § How to split; keep it as one PR only with a stated reason the pieces cannot ship apart, recorded in the working brief. |
| A new cross-cutting mechanism, whatever its size | **Its own PR**, unless the user or an approved contract explicitly approved keeping it in. A single-PR rationale answers the split-by-default row only, never this one. |

A **new cross-cutting mechanism** is machinery other code comes to depend on and whose defects show up far from where it lives: concurrency or locking; a state machine; retry, recovery or reconciliation of lost or partial operations; caching and invalidation; a data migration; a security or permission boundary. Each of these is where review rounds go to multiply, so it gets a PR and a review of its own.

**These numbers are triggers to assess, not a verdict.** A 1,200-line mechanical rename is one concern and reviews quickly; a 300-line change that adds a lock and a recovery path is two mechanisms and does not. **A repository's own `AGENTS.md` numbers win** over these where it states any.

## Warning signs during the work

Size is measured once; these show up while the work runs, and each is a reason to measure again:

- **The design keeps growing in response to review.** Each round's fix answers a finding by adding a case, a state or a guard rather than by correcting what is there.
- **A fix adds a new mechanism rather than correcting one.** A retry to cover a race, a reconciliation pass to cover a lost write — the review is now reviewing a design nobody planned.
- **The PR description needs a list of caveats** — "states not covered", "known gaps", "follow-up needed for". The caveats are the outline of the PR that should have been split off.
- **Commits from another branch or an earlier feature ride along.** They inflate the diff and give the reviewer ground that belongs to someone else's review.

## How to split

**Prefer independent PRs off the base.** Each one reviews and merges on its own schedule, and none waits on another's review loop.

**Where one piece genuinely needs another, ship them in sequence:** a dependent piece starts only after the piece it needs has merged.

**Dependency order comes first, always: a piece that needs another — a mechanism included — follows it. Among pieces whose prerequisites are met, put the risk last:**

1. Preparatory refactors and renames — no behaviour change.
2. Pure additions — new read paths, types, fixtures, unused helpers.
3. Behaviour changes that build on them.
4. Each risky mechanism alone, last.

**Every PR builds, passes its tests, and is safe to ship on its own.** Where a piece is not useful alone, put it behind a feature flag or leave it unreachable until the PR that wires it in.

**Never split:**

- a change from its tests;
- a rename from its callers;
- a schema change from the code that needs it;
- anything that leaves the base broken between merges.

**Reducing scope is the other lever.** Ship the simple, safe subset first and defer the hard edge cases — a recovery path, a rare concurrency case — to a follow-up with its own design. A deferred edge case that is written down and tracked is a decision; one left half-handled in an oversized PR is a defect waiting for the next review pass.

## The split proposal

Whoever proposes a split reports it in this shape, so the user can approve or amend it in one reply:

1. **The narrowest option** — the smallest set of PRs that ships something useful now, so the user can take only that.
2. **The measurements** — reviewed lines (and test lines separately), files, subsystems, concerns, new mechanisms.
3. **The concerns found**, one line each.
4. **The proposed PRs in merge order**, each with its scope in one line, its rough size, and what it depends on.
5. **What is deferred**, and to what.

A generic example: one PR adds write operations, a per-record lock, recovery of lost writes and job control, at ~2,400 reviewed lines across 4 subsystems with two new mechanisms. Propose:

Narrowest option: ship 1 and 2 now; 3 and 4 follow.

1. Job control — independent of the rest, ~300 lines, off the base.
2. Simple writes under the existing lock — ~600 lines, off the base.
3. The per-record lock — ~500 lines, opened once 2 has merged.
4. Lost-write recovery — deferred to its own design and PR after 3.

## Proposing a split

**Whether a split needs the user's approval is the sprawl stop rule's call** (`scope-contract.md` § The sprawl stop rule). Under `team`, dividing approved work is the coordinator's call and needs no approval, unless the user explicitly asked for a single PR. Otherwise, several PRs where the request or an approved contract implied one is that stop: report the split in the shape of § The split proposal and wait. A split the approved scope already allows needs no approval: record the proposal in the working brief and split it before any push, each piece its own PR that goes back through `dev` Steps 4.5–4.7 on its own once the pieces it depends on have merged (§ How to split).

**Never split, close, or force-push an open PR to reshape its scope on your own; propose it.** Its branch, its threads and its review history belong to a PR the user is watching. The one exception is a `team` run dividing its own PR as `team` → `references/non-convergence.md` says, or redoing it once as `references/review-decisions.md` there says.
