# CI

`resolve-pr-feedback` loads this file whenever `ci` is in its `sources:`, and on
an unscoped run when its Step 1 detection finds failing CI on the PR's head
(`resolve-pr-feedback` Step 1, which references load). It holds CI's mechanics
only. The procedure — Scope Brief, triage, dispositions — is
`fx-review` Steps 1–8, and none of it is restated here; Step 7's convergence
loop is the caller's, never `resolve-pr-feedback`'s (its § One round).

CI is not a reviewer: it posts no threads, so nothing here settles one.

## Configured

Loaded on request with no failing check on the head, read the head's checks
(§ Select the failing checks, without the failure filter) and report exactly one:

- **Every check completed, none failed** → `clean on head <sha>`, where § State on
  head's three conditions hold; the two draft cases below, and a `NOT_CONFIGURED`
  verdict (§ Input), are where they do not. Nothing to diagnose.
- **Checks still running** → `configured, no report on head <sha> (checks
  pending)`. The CI wait is the caller's (`dev` Step 7.1); this skill runs none.
- **The PR is a draft** (`gh pr view <N> --json isDraft`; treat a failed read as if it
  were) → never `clean`: its skipped checks are jobs that did not run. Report
  `configured, no report on head <sha> (PR is a draft)`.
- **The PR was ever a draft, and no current waiter verdict (`dev` 7.1) covers this
  head** → never `clean`: the checks may still show the draft's results. Report
  `configured, no report on head <sha> (draft results)`. It was one if this prints a
  line, and treat a failed read as if it did:
  `gh api --paginate "repos/{owner}/{repo}/issues/<N>/events" --jq '.[] | select(.event == "ready_for_review") | .created_at'`.
- **No check at all** → § Conflict check first; with no conflict, `not
  configured` — and "no CI ran on head `<sha>`" is never a pass (§ State on head).

## Input

The caller's CI waiter log (`dev` Step 7.1) where it has one; otherwise the
head's checks read directly (§ Select the failing checks) — this skill runs no
wait of its own. Act on a waiter verdict, whichever it is, only when its
`PR_HEAD_SHA=` equals the caller's candidate head (`dev`'s
`references/head-discipline.md` § Evidence is SHA-scoped) and it is current per
`dev` 7.1 — one that fails either test is superseded and says nothing about this
head. Diagnose failures only on `STATUS=TERMINAL_FAIL`. A
`NOT_CONFIGURED` verdict goes to § Conflict check first, and is never `clean on
head`, whatever checks are listed: with no conflict it is "no CI ran on head `<sha>`", naming the workflows the
waiter listed under `DRAFT_GATED_WORKFLOWS=`. The exception is a caller that cleared
every listed file (`dev` 7.1): the checks' own results are then the verdict. A
`TERMINAL_FAIL` that lists such workflows too is diagnosed as usual, and they are
returned beside the failures as not run (`dev` 7.1, its `TERMINAL_FAIL` row).

## Conflict check first

**GitHub Actions does not run CI on a PR that conflicts with its base branch.**
When checks are absent, stuck in `Expected`, never fired after a push, or the
waiter reported `NOT_CONFIGURED`, rule this out before looking at workflow files,
runners or branch protection:

```bash
gh pr view "$PR_NUMBER" --json mergeable,mergeStateStatus -q '{mergeable, mergeStateStatus}'
```

`mergeable: CONFLICTING` or `mergeStateStatus: DIRTY` means CI is blocked by the
conflict, not by the code. Return it to the caller as a blocking finding ("branch
conflicts with its base"); resolving it is the caller's — `dev` § Error Handling
→ Git conflict stops and reports to the user. Never rebase or force-push from
here.

## Select the failing checks — head-scoped

```bash
PR_NUMBER=$(gh pr view --json number --jq '.number')          # or set it explicitly: PR_NUMBER=123
REPO_NWO=$(gh repo view --json nameWithOwner --jq '.nameWithOwner')
HEAD_SHA=$(gh pr view "$PR_NUMBER" --json headRefOid --jq '.headRefOid')
set -o pipefail   # a failed gh read must fail the pipeline, never print an empty "none found"

# Check runs on the head commit: CI's failures, and the failures other sources own
gh api --paginate --slurp "/repos/${REPO_NWO}/commits/${HEAD_SHA}/check-runs" \
  | jq '[.[].check_runs[] | select(.status == "completed" and (.conclusion as $c | ["success","neutral","skipped"] | index($c) | not))]
        | {ci:    [.[] | select(.name != "CodeRabbit" and (.name | startswith("codecov/") | not)) | {name, id, conclusion, html_url}],
           owned: [.[] | select(.name == "CodeRabbit") | "\(.name) → coderabbit"]
                + [.[] | select(.name | startswith("codecov/")) | "\(.name) → codecov"]}' \
  || echo "READ FAILED: check runs — not evidence"

# Legacy commit statuses on the head (combined status, not a list endpoint)
gh api "/repos/${REPO_NWO}/commits/${HEAD_SHA}/status" \
  --jq '[.statuses[] | select(.state == "failure" or .state == "error")]
        | {ci:    [.[] | select(.context != "CodeRabbit" and (.context | startswith("codecov/") | not)) | {context, description, target_url}],
           owned: [.[] | select(.context == "CodeRabbit") | "\(.context) → coderabbit"]
                + [.[] | select(.context | startswith("codecov/")) | "\(.context) → codecov"]}' \
  || echo "READ FAILED: commit status — not evidence"
```

`ci` is CI's set — empty means no failing CI check; a `READ FAILED` line is not
that, so retry once, then hand back the failed read (§ State on head).

`owned` holds the failures the filters keep out of `ci`: the `CodeRabbit` check
and every `codecov/*` context, which their references own. **Excluded is not
dropped, and never flaky or infrastructure:** list each under "Owned by another
source" in the hand-off, so the caller routes it to that source instead of reading
a failed run with no CI finding as a transient one.

**A completed run is failing unless its conclusion is `success`, `neutral` or
`skipped`.** Listing the failing conclusions instead lets `stale`, or one GitHub
adds later, read as green.

If you read checks through `gh pr checks` instead, select every bucket other
than `pass`, `skipping` and `pending` — `fail` and `cancel` today, and any bucket
a later `gh` adds. It has no field for a run's final
result — its `--json` fields are bucket, completedAt, description, event, link,
name, startedAt, state and workflow — and it always reports the PR's *current*
head, so confirm the head did not move across the read.

## Fetch the logs — most structured first

1. **Annotations:**
   `gh api --paginate "/repos/${REPO_NWO}/check-runs/${CHECK_RUN_ID}/annotations"`
2. **Actions runs for the head commit**, then the failed steps' log:

   ```bash
   gh run list --commit "$HEAD_SHA" --json databaseId,name,conclusion --jq '.[] | select(.conclusion == "failure")'
   gh run view "$RUN_ID" --log-failed
   ```

   List by commit, never by `--branch`: a branch listing mixes in runs from older
   commits.
3. **Output too large:** list the failed jobs and fetch one job's log:

   ```bash
   gh run view "$RUN_ID" --json jobs --jq '.jobs[] | select(.conclusion == "failure") | {name, id: .databaseId}'
   gh api "/repos/${REPO_NWO}/actions/jobs/${JOB_ID}/logs"
   ```
4. **No logs at all:** infer from the check's name and conclusion, and say so.

## Categorise

| Category | Indicator | Result |
|---|---|---|
| Test failure | Runner output, assertion errors | Blocking. Fix the test or the code; never skip it (`dev` § Test Policy) |
| Build error | Compile errors, missing dependencies, module not found | Blocking |
| Lint / format | Linter or formatter output | Blocking. Never suppress with an ignore comment unless it is justified, and the justification is in the commit |
| Security scan | Vulnerability alerts, dependency audit | Blocking. Update the dependency or fix the code |
| **Flaky** | Passed earlier on the same code; intermittent; no change caused it | Never re-run blindly. Record the evidence — the failing run, a passing run of the same SHA or test, the assertion — and report it; a re-run is the user's call |
| **Infrastructure** | Runner errors, network, image pulls, timeouts the code did not cause | Report it. Never try to fix it with a code change |

Fix the root cause, not the symptom. A check is never retried without a fix
pushed first.

## Hand-off to Step 3

```
CI failures — head <sha>
- <check> (<workflow>): <category> — <root cause, file:line> — evidence: <annotation or log excerpt>
Reported, not fixed: <check>: infrastructure | flaky — <evidence>
Owned by another source: <check> → coderabbit | codecov | none
Base-branch conflict: yes | no
```

## State on head

Report CI as exactly one, for `resolve-pr-feedback` Step 5:

- **`clean on head <sha>`** — only when all three hold:
  1. the PR is not a draft;
  2. every check completed, none failed;
  3. the caller's current waiter verdict for this head (`dev` 7.1) was not
     `NOT_CONFIGURED`, or was one the caller cleared (§ Input); where no waiter ran,
     the PR was never a draft (§ Configured). Clearing a verdict satisfies this
     condition alone, never 1 or 2.
- **Failures returned** — the § Hand-off set, with any workflows listed as not run
  (§ Input), went to the caller's batched fix, or the standalone implementer pushed
  `<sha>`. Either way the next CI verdict is a wait on the new head: next action "wait
  on CI for `<sha>`" (`dev` 7.1).
- **`configured, no report on head <sha> (checks pending)`** or **`(draft results)`** —
  next action "wait on CI for `<sha>`" (`dev` 7.1).
- **`configured, no report on head <sha> (PR is a draft)`** — next action "wait on CI
  for `<sha>` once the PR is ready for review" (`dev` 7.1, its `ERROR` row).
- **Hand-back** — report the reason; nothing here or in a further wait changes it:
  - every failure flaky or infrastructure (§ Categorise), or owned by another
    source (§ Select the failing checks), with the evidence;
  - after § Conflict check, a base-branch conflict (returned as the blocking
    finding it is), or "no CI ran on head `<sha>`", which is not a pass;
  - the caller's wait ended `PENDING` again or `ERROR` — unfinished or failed,
    never a verdict.
