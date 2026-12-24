# CI Loop

Part of `dev` Step 7. Step numbers, and § sections this file does not hold, are `dev` SKILL.md's; `references/<x>.md` paths are relative to the `dev` skill directory. `[SKILLS_DIR]` and `[AGENT_DIR]` are the placeholders `dev` SKILL.md defines under its H1; substitute them the same way.

## 7.0 Enter this step only on a converged head

**Do not start the CI wait until Step 6.3 has converged on the current head** — no unresolved blocking review finding anywhere in the ledger (`references/head-discipline.md` § Waiter scheduling order). CI starts without you; what this step schedules is the coordinator's attention.

The one exception: when there is genuinely nothing else to advance — no other PR, no other work in flight — start the CI wait early. An idle coordinator loses nothing by watching. There is no early start on a draft, which the script refuses.

Record the SHA you are waiting on:

```bash
CANDIDATE_HEAD=$(gh pr view [PR_NUMBER] --json headRefOid --jq '.headRefOid')
```

**If the head changes while this wait is outstanding, the wait is superseded** (`references/head-discipline.md` § Evidence is SHA-scoped): stop it, discard its verdict, and re-enter 7.0 on the new head. Do not count a superseded run's failures against the iteration budget below.

## 7.1 Wait for CI Checks to Start and Complete

**⛔ Run the bundled CI check script as a long wait** — `references/host-adapters.md` § Long waits for the shape, `references/background-waits.md` for the rule — redirecting to a log file and reading that log on the wake. On Claude Code that is `run_in_background: true` plus the completion notification; in a headless session it is a foreground run instead (`references/host-adapters.md` § Headless sessions):

```bash
mkdir -p [AGENT_DIR]/team/waits && \
bash [SKILLS_DIR]/dev/scripts/wait-for-ci-checks.sh [PR_NUMBER] \
     > [AGENT_DIR]/team/waits/ci-[PR_NUMBER].log 2>&1
```

Script behavior:
- Phase 1 (discovery): waits up to 90 s for any check to appear.
- Phase 2: polls every 30 s until all checks settle, against a shared 900 s wall-clock budget.
- On a PR that was once a draft, it gives no verdict in its first 90 s (so give it a budget above that) or while the newest run of a workflow on the head is queued, running or awaiting approval: until then the checks still show the draft's results. A workflow that ignores draft state starts nothing new, and its results from the draft count.

**Check the SHA before the STATUS, on every verdict.** `TERMINAL_PASS`, `TERMINAL_FAIL`, and `NOT_CONFIGURED` are each evidence about the commit named on the `PR_HEAD_SHA=` line, and **only** that commit — including the last, since "this PR has no CI" is a terminal claim about a specific head. `PENDING` and `ERROR` are not verdicts and carry no SHA line.

- `PR_HEAD_SHA=` equals `CANDIDATE_HEAD` → read the STATUS below.
- Anything else — a different SHA, or `unknown` — → **the verdict is superseded or unattributable. Discard it, do not act on it, and relaunch the wait against `CANDIDATE_HEAD`.** `unknown` is not "probably fine": the script emits it precisely because it could not tie the result to one commit, and re-reading the head yourself afterwards cannot retroactively attribute a `gh pr checks` response taken earlier. A failure on a superseded SHA is not this head's failure either — never send one to Step 7.2.
- **On the same SHA, a verdict taken before the PR was last marked ready is superseded too, and so is a clearance of one (`NOT_CONFIGURED` below).** The script prints `PR_READY_AT=` when the PR was once a draft. Before acting on a verdict, and again at every gate that relies on it, compare that line with the last time the command in `[SKILLS_DIR]/resolve-pr-feedback/references/ci.md` § Configured prints: current means the same time, or no line and no time, and that `gh pr view <N> --json isDraft` says `false` now. Otherwise, a failed read included, relaunch the wait.

Then branch on the trailing `STATUS=` line:

<!--
duvet= docs/specs/merge-gates/index.md#req-010-gates-fail-closed
duvet= type=implication
duvet# A timeout, a pending result, a failed or partial read, or the absence of CI MUST NOT be treated as a passing merge gate.
-->

| STATUS | Exit | What to do |
|---|---|---|
| `TERMINAL_PASS` | 0 | Every check completed, none failed → **proceed to Step 7.2** for the Codecov assessment; Step 8 once it returns nothing to fix |
| `TERMINAL_FAIL` | 1 | Every check completed, at least one failed, was cancelled, or settled in an unrecognised bucket → **proceed to Step 7.2**. With `DRAFT_GATED_WORKFLOWS=` above 0, fix the real failure as usual, and carry the listed workflows as an open blocker: they did not run to a result, so clear them or hand them back as the `NOT_CONFIGURED` row says. A head where only they are left is that row's case. |
| `PENDING` | 2 | Still running at budget expiry. Not a verdict. Re-run once to keep waiting; `PENDING` again on that re-run → report the wait as unfinished and STOP — a hand-back to the user, never Step 7.2. **Never** record it as "CI passed". |
| `NOT_CONFIGURED` | 3 | No checks appeared within the discovery grace — this PR has no CI configured — or `DRAFT_GATED_WORKFLOWS=` is above 0: the workflows listed mention drafts and did not run to a result after the PR became ready, most likely because they skip drafts and their `pull_request` types lack `ready_for_review`, because the PR conflicts with its base, or because the new run was cancelled. **This is NOT a pass**: a merge gate requiring green CI is not satisfied by the absence of CI. Where files are listed, read each one first, at the PR's head, at `refs/pull/<N>/merge` and on the default branch, where it exists, since a `draft` in any lists it: it is cleared only if none skips draft PRs, and you record why. With every listed file cleared, the checks' own results are the verdict, `TERMINAL_PASS` or `TERMINAL_FAIL`, here and in every gate. Otherwise **proceed to Step 7.2** all the same: its CI reference runs § Conflict check — a conflicting PR shows exactly this status — and reports "no CI ran on head" otherwise, naming those workflows, and its Codecov reference classifies a configured Codecov that therefore never reported. Then report it and confirm against branch protection. |
| `ERROR` | 4 | Bad arguments, `gh` unauthenticated, or the checks, runs or workflow files could not be read → report and STOP — a hand-back to the user, never Step 7.2. A failed read is not "no checks". The one exception is "PR is a draft": where the PR is this run's to change, go back to `references/head-discipline.md` § Draft until Copilot converges, mark it ready once that section allows it, and re-enter 7.0; otherwise hand it back like the rest. |

## 7.2 Handle CI Failures and Coverage (LOOP — max 3 iterations)

**On every terminal verdict Step 7.1 reports for `CANDIDATE_HEAD` — `TERMINAL_PASS`, `TERMINAL_FAIL` and `NOT_CONFIGURED` alike** (`PENDING` twice and `ERROR` are hand-backs to the user and never come here). A `NOT_CONFIGURED` that 7.1's row cleared is the `TERMINAL_PASS` or `TERMINAL_FAIL` its checks show; below, `NOT_CONFIGURED` means one it did not clear. Workflows listed beside a `TERMINAL_FAIL` stay the open blocker 7.1's row makes them, whatever this step returns. Run:

```
Skill tool: skill="resolve-pr-feedback", args="[PR_NUMBER] — [STEP 2.5 SCOPE BRIEF VERBATIM] — sources: ci,codecov"
```

**A passing run comes here too, because this is the lifecycle's only Codecov pass.** Step 6.3's calls are scoped to `copilot` and `coderabbit`, and a passing `codecov/patch` can sit beside missing lines in the Codecov comment, which is what decides (`resolve-pr-feedback`'s `references/codecov.md` § Assess). It runs on CI's terminal verdict, never earlier, because Codecov reports only once CI has uploaded coverage.

Both sources are requested, so both references load whatever detection finds (`resolve-pr-feedback` Step 1, which references load), and each reference's § Configured check settles a source with no report on this head: Codecov `not configured` is not a failure and gates nothing; Codecov `configured, no report on head <sha>` is never a pass. `resolve-pr-feedback` runs one round and waits for nothing (its § One round), so the one re-wait is yours: on the first such report after `TERMINAL_PASS` or `TERMINAL_FAIL`, re-run Step 7.1's wait once for `<sha>` and invoke this step again; reported a second time, it is Codecov's "did not report on head" hand-back, and Step 8.1's Codecov gate stays unmet and goes to the user. **After `NOT_CONFIGURED` there is no re-wait** — there is no CI for Codecov to wait on — so a configured Codecov is that hand-back at once. It then reads the failing checks' logs, assesses coverage, and **returns the diagnosed blocking set**: CI failures by category, coverage gaps as uncovered lines. It fixes and pushes nothing (its Step 3). Flaky and infrastructure failures come back reported, not fixed — they are the user's call, never a blind re-run. If the set is empty, there is nothing to fix: on `TERMINAL_PASS` proceed to Step 8 — and on a `TERMINAL_FAIL` whose only failure is the excepted rate-limited `CodeRabbit` check below, likewise. **On `TERMINAL_FAIL`, route every failing check by its owner before concluding anything** — the CI reference excludes the checks other sources own, so an empty set does not mean every failure was transient:

- a failing **`CodeRabbit` check** is CodeRabbit's, never a CI fix and never flaky. **If Step 6.3 already recorded CodeRabbit `skipped (rate-limited)` with everything it delivered settled, AND the check's own result on `CANDIDATE_HEAD` names the rate limit as its only failure — confirmed exactly as Step 8.1's exception requires — that failure is Step 8.1's named exception:** it does not loop, does not count against the 3-iteration budget below, and on its own does not stop you proceeding to Step 8 — otherwise the exception could never be reached. Any other failing `CodeRabbit` check — including one whose failure reason you cannot read on this head — returns to Step 6.3's CodeRabbit path (`fx-review with coderabbit`, its rate-limit degradation included);
- a failing **`codecov/*` status** is Codecov's: act on the `codecov` result this call returned — a coverage gap is in the blocking set; a status failing with no patch gap is reported as Codecov's for the user's decision (`resolve-pr-feedback`'s `references/codecov.md` § Assess);
- **On `NOT_CONFIGURED`**, nothing is fixable and nothing loops: the CI result is a base-branch conflict — the blocking finding § Error Handling → Git conflict stops on — or the "no CI ran on head" hand-back; the Codecov result is `not configured` (gates nothing) or the "did not report on head" hand-back. STOP and report both; Step 8.1's CI gate cannot pass on a head with no CI;
- only a failure **no source owns**, categorised flaky or infrastructure by the CI reference, is the STOP: report it with the evidence. Coverage gets one fix iteration of the three below (`resolve-pr-feedback`'s `references/codecov.md` § Hand-off); gaps still open after it are reported to the user, not looped on.

**While a no-change escalation is in force for this PR, fix nothing here:** report the returned set to the user with the escalation, and push or relaunch nothing until they decide (`references/scope-contract.md` § Convergence). Otherwise, **fix the returned set through Step 6.2** — a PR you marked ready goes back to draft first — one fix agent, one commit series, one push — **batched with anything else outstanding for this head** (`references/head-discipline.md` § Batch findings): a still-open reviewer thread or a still-failing verification item goes into the same commit series.

**After that push, record the new SHA as `CANDIDATE_HEAD`, apply 6.1's material-change test to the delta, and re-enter Step 6.3 before Step 7.0.** Where that test fires, its delta-scoped local-review re-entry runs first, and 6.1's blocking-finding consequence governs whatever that re-entry reports; a CI fix that only corrected a line falls straight through it. A CI fix is a push like any other (`references/head-discipline.md` § The candidate head — every push after step 6 re-enters at step 7): the new head carries commits no reviewer has read, and Copilot does not re-review a push on its own, so its waiter is relaunched for the delta first. Only once 6.3 has converged on the new head does the CI wait restart against it — otherwise Step 8.1 finds a reviewed SHA that is not the head and needs a fix at exactly the point where nothing may push. Under a no-change escalation in force for this PR there is no such push, so nothing here is relaunched or re-covered until the user decides (`references/scope-contract.md` § Convergence). This creates a loop:

```
Step 7.1 (wait) → terminal → Step 7.2 (diagnose: resolve-pr-feedback, sources: ci,codecov) → blocking set
                       → Step 6.2 (back to draft, if you marked it ready; batched fix, one push)
                       → 6.1 material-change test → Step 6.3 (re-cover the new head; mark a draft ready)
                       → Step 7.0 → Step 7.1 (wait) → ...
                       (none of it while a no-change escalation is in force — scope-contract.md § Convergence)
```

**⚠️ Maximum 3 iterations.** Track the current iteration count. If checks still fail after 3 fix attempts, STOP and report the persistent failures to the user with full details.
