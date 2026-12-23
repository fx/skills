# The Local Review Comment

Part of `dev` Steps 4.5, 5 and 6.1: the notes kept during local review, and the one PR comment written from them. Step numbers are `dev` SKILL.md's; `references/<x>.md` paths are relative to the `dev` skill directory. `[SKILLS_DIR]` and `[AGENT_DIR]` are the placeholders `dev` SKILL.md defines under its H1; substitute them the same way.

Hosted reviewers leave their findings on the PR. What the local reviewer found, and above all what was dismissed or wrong and why, is otherwise lost when the session ends.

## When, and who

<!--
duvet= docs/specs/outward-actions/index.md#req-019-no-new-pull-request-comments-or-reviews
duvet= type=implication
duvet# An agent following the `github` or `fx-review` skill MUST NOT create a new pull request review or pull request-level comment, and adds a comment only as a reply to an existing review thread that an automated reviewer opened or, in a `team` run, that a person opened on a pull request that run opened; the one exception is a single comment holding the local review's findings, which a `dev` or `team` run keeps on a pull request it opened, never on a contribution to someone else's project.
-->

**One comment per PR, on a PR this run opened, never on a contribution to someone else's project.** Only the coordinator of a `dev` or `team` run posts it, never an implementer or a reviewer; `fx-review` on its own posts nothing.

- **Post** it right after creating the PR (Step 5): local review converges before the PR exists. Post it with zeros when the review found nothing — that is what tells a clean review from a skipped one.
- **Update** the same comment after a later local pass, at the moment Step 6.1's material-change test clears a head for the hosted reviewers: that pass's fixes are then pushed, and any further pass they needed is done. Until then, an escalation included, leave the comment as it is; report the open findings, or the missing pass where the reviewer was unavailable.
- **No comment** where no local review pass completed, on a run `upstream-contrib` started, or on a PR from a fork — even one into the user's own project, because the script cannot tell the two apart. Put the summary in the report instead, or say there that no local review ran.
- **Not a merge gate.** If posting fails, report it and carry on. Never post it any other way.

## Notes after each round

Keep the notes in `[AGENT_DIR]/team/local-review/<key>.md`, in the coordinator's own checkout, not an implementer's worktree. `<key>` is the one `fx-review` → `references/codex.md` § The prompt IS the Scope Brief computes, for the branch under review. Create the file at the change's first pass; after that only add to it or update outcomes, in a resumed session too.

The file is never committed and never written through a symlink. Before the first write, from the checkout's root, let this print the path to use:

```bash
notes=[AGENT_DIR]/team/local-review; safe=yes
for p in [AGENT_DIR] [AGENT_DIR]/team "$notes" "$notes/<key>.md"; do
  if [ -L "$p" ]; then safe=no; fi
done
if [ "$safe" = yes ] && ! git check-ignore -q "$notes/<key>.md"; then
  printf '\n[AGENT_DIR]/team/\n' >> "$(git rev-parse --git-path info/exclude)"
  git check-ignore -q "$notes/<key>.md" || safe=no
fi
[ "$safe" = yes ] || notes=$(git rev-parse --git-path local-review)
mkdir -p "$notes" && printf '%s\n' "$notes/<key>.md"
```

Where the usual path is a symlink, or the project's own `.gitignore` re-includes it, that is a file in the git directory, which nothing can commit.

**After every completed pass, right after triage and before any fix,** add a `## Round N` heading with the revision reviewed, and one line per finding: category, claim, outcome (`open`, `fixed`, `dismissed` or `false`) and reason. Write "No findings" where there were none. Update an outcome when it changes.

Note everything the reviewer raised, including what `references/local-review.md` keeps out of the ledger. A note is not a ledger entry: it triggers nothing and blocks nothing.

**Notes lost:** rebuild them from the scope-prompt file, whose convergence prefix lists prior findings and dispositions, the latest review log, and the existing comment — never from memory. Where something cannot be recovered, the totals are a lower bound; say so in the free part.

## Counting

- **Round** — one completed local review pass, as `references/scope-contract.md` § Convergence defines a pass. Only that definition is borrowed: these counts cover the change's whole life and never restart.
- **Finding** — one distinct observation the reviewer put forward, numbered or in a closing note. Siblings of one class are one finding, and so is one raised again in a later round. A new defect born of a fix is a new finding. A reviewer repeating a claim that was already fixed leaves it `fixed`; where the fix proves incomplete, the finding is `open` again.

Count each finding once, under the last outcome it reached:

- **fixed** — the reviewed artifact was changed to discharge it.
- **false** — its premise was checked and does not hold.
- **dismissed** — the premise holds or was not disputed, and nothing was changed for it: below the bar, a preference against a recorded decision, a missing entry in an open list, an admitted limit, or out of scope. For an out-of-scope finding the reason starts with `deferred:` and names the exclusion.

A review rule added for a finding (`fx-review` Step 6), or text clarified because a reviewer misread it, does not make a dismissed or false finding fixed. No finding is `open` when the comment is posted or updated.

## Format

**The first three lines are a stable format that other tools may parse.** Change their shape only together with the version in the marker.

```markdown
<!-- local-review-findings:v1 -->
**Local review:** rounds 3, fixed 7, dismissed 2, false 1

**Fixed:** error handling 3, docs 2, tests 2

**Dismissed**
- No retry when the config file is missing — the file is required, and failing fast is the documented behavior.
- The export command has no progress output — deferred: the request excludes the export command.

**False**
- `parse()` can return null (×3) — it throws on every invalid input; a test covers it.
```

1. The marker, as the very first bytes of the comment.
2. The totals, in exactly these words and this order, as plain integers, zeros included. It is `rounds 1` too.
3. A blank line. It is always there: with no findings at all, the free part below it is the single line `No findings.`

The rest is free-form; the example is the recommended shape. Keep it compact:

- **Fixed:** categories with counts that add up to the total, never a row per finding. Use short plain categories — correctness, security, privacy, data loss, error handling, tests, docs, consistency, style — and reuse one before inventing one.
- **Dismissed and false:** separate lists, one line each: the claim, then the reason or what does not hold. These matter most. Merge only true repeats: `(×3)` marks one raised in three rounds.
- Leave out an empty section. Never include a hosted reviewer's findings. Write one line per paragraph, never hard-wrapped.

**What stays out:** the comment may be public. No secrets, private names, hosts or internal paths, and no `@` mention or `#N` outside code. Count an unfixed security problem, but give only its category and "reported separately", and report the detail to the user.

## Post or update

Write the body to a `mktemp` file, then run:

```bash
bash [SKILLS_DIR]/dev/scripts/post-local-review-comment.sh <PR_NUMBER> <BODY_FILE>
```

It checks the first three lines, refuses a PR from a fork, and reads every comment on the PR. It edits the comment the authenticated account already wrote with this marker, or creates it where there is none; a run under another account therefore does not find it. It prints the comment's URL, then `STATUS=POSTED` or `STATUS=UPDATED`; `STATUS=FAILED` exits non-zero with the reason. After a failure, running the script again is safe, because it reads before it writes.

## When a change replaces another

A piece of a split, or a redo, starts its own notes and counts from zero, whether or not the stopped change had a PR. The stopped PR's comment stays as it is.

The first replacement PR's comment also carries, in its free part, the stopped change's local rounds, its totals including findings still open, and its dismissed and false findings. Never add them into line 2. Where several changes were stopped in a row, it carries each one that no other PR's comment already covers.
