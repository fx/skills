# Merge Gate Checks

Part of `dev` Step 8.1: the commands that verify its merge gates against `MERGE_HEAD`. Step numbers, and § sections this file does not hold, are `dev` SKILL.md's; `references/<x>.md` paths are relative to the `dev` skill directory.

```bash
# 0. PR state — MUST be OPEN, isDraft false, MERGEABLE (UNKNOWN: read it again)
gh pr view [NUMBER] --json state,isDraft,mergeable

# 1. CI checks — ALL must be green, the CodeRabbit check included, except the one
#    named rate-limit exception in Step 8.1's checklist. The gate also needs Step 7.1's
#    current verdict for MERGE_HEAD, per ci-loop.md § 7.1 (a NOT_CONFIGURED counts
#    only once cleared): on a PR that was a draft, this list shows a job skipped on
#    the draft as skipped, which reads as green, and cannot tell that it never ran.
gh pr checks [NUMBER]

# 2. Automated reviewers — MUST be settled and resolved (if not already done in Step 6.3)
# Reuse Step 6.3 evidence when it covers the current head SHA. Invoke fx-review
# with a tool only when its check, threads, or reviewed SHA changed; do not restart
# a settled review loop solely because finalization was reached. One re-read is due:
# a CodeRabbit `skipped, not reviewed` (fx-review → references/coderabbit.md Step 1).
# Use fx-review with copilot / with coderabbit — NEVER raw gh api commands. That ban
# is about reviewers fx-review HAS a reference for (Copilot, CodeRabbit): reaching
# past one loses its head-SHA scoping. A reviewer with no adapter is the documented exception —
# settle it by hand per references/scope-contract.md § Injecting the brief into
# reviews, which is the only route available and is not a bypass.
```
```
Skill tool: skill="fx-review", args="with copilot — [NUMBER] — [STEP 2.5 SCOPE BRIEF VERBATIM]"
Skill tool: skill="fx-review", args="with coderabbit — [NUMBER] — [STEP 2.5 SCOPE BRIEF VERBATIM]"
```
```bash
# 3. Unresolved review threads — MUST be 0 (across ALL reviewers, human included)
# `gh pr view` cannot return review threads (`--json reviewThreads` is rejected as an
# unknown field). First run `github` → references/graphql-patterns.md § Pagination
# Pattern for this PR — its whole sequence, not an excerpt: the
# `gh api graphql --paginate --slurp` read into PAGES, then every fail-closed check
# it makes (gh's exit status; `.errors` in any page; the reviewThreads connection
# present in every page; the accumulated node count equal to totalCount). That
# sequence is what assigns the set this gate counts:
#
#   ALL_THREADS=$(jq '[.[].data.repository.pullRequest.reviewThreads.nodes[]]' <<< "$PAGES")
#
# If ANY step of it fails, the gate is UNMET and goes to the user as a failed read —
# never a count, never 0, never a one-page fallback. An empty or unset ALL_THREADS
# is not "no threads". Only after every check passed:
jq '[.[] | select(.isResolved | not)] | length' <<< "$ALL_THREADS"
# Classify each unresolved thread by its first comment's author. One with no
# readable author cannot be shown to be automated, so treat it as a person's.
# An unresolved thread opened by a person is a STOP, not a thread to settle — see
# Step 8.1's checklist — except under `team`, which settles it on its own PR
# (`team` → references/review-decisions.md).

# 4. Codecov — Step 7.2's codecov result for MERGE_HEAD: `not configured`, or clean
#    per resolve-pr-feedback's references/codecov.md — 0 missing lines in the comment
#    AND codecov/* statuses passing. A green codecov/patch alone is not the gate, and
#    `configured, no report on head` is UNMET: report it to the user, never merge.
#    Reuse that result when it names MERGE_HEAD; it is evidence about one SHA.

# 5. AI credit that § No AI Credit disallows, in the live title and body, the branch,
#    or the merge message: references/no-ai-credit.md § Merge. A commit check that
#    lists no commit is a failed read, so the gate is unmet.
```

