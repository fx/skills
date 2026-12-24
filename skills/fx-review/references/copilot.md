# Copilot

`fx-review` loads this file when it is invoked `with copilot` (its § Invocation).
It holds Copilot's mechanics only — requesting a review, waiting for one that
covers the right commit, and the API behaviour that makes both harder than they
look. The procedure — carrying the Scope Brief, triaging in filter order, sweeping
a class, converging, reporting — is `fx-review` Steps 1–8, and none of it is
restated here.

In this file, **"this skill" means `fx-review` invoked `with copilot`**. A bare
step number names a step of this file; "`fx-review` Step N" names the procedure's.

Request, wait for, and resolve GitHub Copilot's PR review on a pull request.

## ⛔ Copilot Is Mandatory — and MUST Be Requested

**A Copilot review must be REQUESTED. Do not assume one will appear.** Some repos have a ruleset that auto-requests a review when a PR opens, which makes the first review look automatic — but that is a per-repo setting you cannot count on, and it is **not** the same as re-reviewing later pushes.

**CRITICAL: Copilot does NOT reliably re-review a PR when you push new commits.** Some repos' rulesets enable "review new pushes" and it fires on some pushes and not others. After pushing fixes you MUST run this skill again for the new head SHA — the waiter re-issues the request and, crucially, re-scopes the wait to the new commit. Step 5 names the one exception. **A re-request must produce a NEW review.** On an unchanged head the review already there satisfies a plain re-run at once, so pass the waiter `COPILOT_AFTER_REVIEW_ID=<REVIEW_ID>` (Step 5).

- **A review of an earlier commit is NOT coverage for the current one.** Coverage is per-head-SHA. `wait-for-copilot-review.sh` enforces this: it only accepts a review whose `commit_id` equals the PR's current `headRefOid`, and it keeps waiting (then reports `STATUS=PENDING`) when the newest review is for an older commit.
- **"No new feedback appeared" is NOT evidence that code is clean.** Only a *received* review whose `commit_id` equals the head SHA is evidence. Note the converse trap too: because the request API is inert (**D1**), you can never confirm a review "was requested" — so *never* gate your conclusion on that question, and never conclude "not requested, therefore nothing to wait for". Wait for the review itself. This is the single most common way this gate gets falsely reported as passed.
- Copilot review is **completely independent of CI**. They are separate systems. CI passing has NOTHING to do with Copilot.
- You MUST NOT merge ANY PR until Copilot's **newest** review of **the commit you intend to merge** is clean and all feedback is resolved.
- No exceptions — not for "first PRs", not for "small PRs", not because "CI isn't set up yet", not because "nothing is configured yet".
- **NEVER hand-roll `gh api repos/.../reviews` or a GraphQL polling loop to check Copilot status.** Use the script provided by this skill. Hand-rolled loops reliably get two things wrong: they accept a review belonging to a superseded commit, and they re-derive the broken `requested_reviewers` readiness check (**D1/D3**).

## Reading Copilot's Verdict

Every Copilot review opens with a **verdict headline**. It is the first thing to
read, and it decides whether there is any work to do at all:

| Headline | Meaning for this gate |
|---|---|
| **Approval recommended** | **PASS** — provided there are no non-suppressed comments |
| **Needs a closer look** | **PASS** — provided there are no non-suppressed comments. It is a request for human attention on a large or subtle change, not a finding. Do not treat it as one, do not manufacture work to answer it, and do not loop |
| **Changes recommended** | **Never passes** — triage its comments per `fx-review`, fix what blocks, reply-and-resolve the rest, then re-request until a newer review of the head comes back clean (Step 5) |
| None of the above | **Not a pass on its own** — the waiter fails closed (`VERDICT=none`); read the body and judge it as the verdict (Step 2b) |

"Non-suppressed comments" means review threads Copilot actually opened. Those are
the findings. A **pass** verdict on its own is never a finding; **Changes
recommended** is never a pass, because settling its feedback is not the same as
Copilot agreeing it is settled — only a newer review of the head says that.

**Suppressed comments are ignored by default.** A review body may carry a
`<details><summary>Suppressed comments (N)</summary>` block. Copilot suppressed
those itself; they open no review thread, and they are overwhelmingly wording,
casing, and comment-phrasing nits whose cost to chase exceeds their value —
every one you act on spends a full re-review cycle (see **Every push re-opens the
gate** below). Do **not** read the block as a matter of routine, do not triage it
item by item, and never treat its presence as blocking.

The one exception is genuinely narrow: if a suppressed item happens to catch your
eye and it is **absolutely dire** — a real defect that would cause data loss, a
security hole, or a plainly wrong result in shipped code — act on it as you would
any blocking finding, and record the outcome in the commit message or PR body
(there is no thread to reply to). "Dire" means the change is wrong without it, not
that the observation is correct. Correctness is not the bar here; suppressed items
are frequently correct and still not worth a cycle. And do not apply a suppressed
suggestion on sight even then: one observed suppressed comment, applied exactly as
written, would have introduced the very bug it claimed to report. Verify against
the code first.

## Known GitHub API Behaviour — Do Not Rediscover This

These are empirically confirmed against real pull requests. They are the reason
the workflow below looks the way it does. Do not "improve" the workflow back into
depending on any of them.

**D1 — the review request is inert as an evidence source.**
`POST /repos/{owner}/{repo}/pulls/{n}/requested_reviewers` with the Copilot bot
returns **200 with `requested_reviewers: []`** — observed 7 times out of 7, plus
again on every later run. A follow-up `GET` is empty too. Sometimes the timeline
*does* record a `review_requested` event and a review arrives minutes later, so
the POST is worth issuing — but **its response and `requested_reviewers` are never
evidence of anything.** An empty `requested_reviewers` does not mean the request
failed, and a 200 does not mean it succeeded.

**D2 — there is no GraphQL fallback.** `requestReviews` rejects the bot outright:

```
Could not resolve to User node with the global id of 'BOT_kgDOCnlnWA'
```

`userIds` does not accept Bot nodes. Do not add a GraphQL "fallback" for
requesting a Copilot review; none exists.

**D3 — readiness must never be keyed on `requested_reviewers`.** An earlier
version of the waiter gated its poll on that field, so it reported
"No Copilot review requested" against reviews that were genuinely delivered — on
one PR it would have said so at every point in a 12 m 42 s window **including
after the review landed**. And because the request itself is a no-op (D1), the
old recovery advice ("go back to Step 1, request, re-run") looped forever on any
repo without an auto-request ruleset.

**The only sound readiness signal:** poll
`GET /repos/{owner}/{repo}/pulls/{n}/reviews` for a review whose `commit_id`
equals the PR's current `headRefOid`. Nothing needs to be "requested" for that to
become true. Observed arrival times range from **85 seconds to 12 m 42 s**, and
the auto-request ruleset fires on some pushes and not others — so waiting quietly
for several minutes is normal, and silence is never a verdict.

**D4 — a suppressed-comments block is informational, not a gate.** Copilot review
bodies can say *"generated no new comments"* while carrying a
`<details><summary>Suppressed comments (N)</summary>` block. Those items create
**no review thread at all**, and Copilot itself judged them not worth raising as
one. The waiter still reports whether a block is present, because knowing is free
— but the flag is context, not a verdict, and it never holds the gate open. See
**Reading Copilot's Verdict** above for the default (ignore) and the narrow
absolutely-dire exception.

**D5 — a failed body fetch is not a clean body.** The waiter's body fetch used to
end in `|| true`, so a transient `gh api` error produced an empty string, the
`Suppressed comments` grep matched nothing, and the script reported
`SUPPRESSED_COMMENTS=0` with *"(review has an empty body)"* — reporting a result
for a check that never ran. It now distinguishes three states: `1` = block
present, `0` = fetch succeeded and no block, `unknown` = fetch failed. The
distinction comes from `gh`'s **exit status**, never from whether the output is
empty, because a Copilot review with a genuinely empty body is legal and observed
— "empty" and "never fetched" are different facts that look identical on stdout.
None of the three blocks the gate; `unknown` simply means the script could not
tell you, which is worth knowing whenever you read output rather than guessing at
it.

**D6 — nothing revives a Copilot that has stopped reviewing.** On one run Copilot
posted nothing anywhere in the repository for over seven hours; the cause was an
exhausted premium-request quota. On that run it showed only as a notice on the PR
web page — not as a comment, review, timeline event, check run, commit status or
review request, in REST or GraphQL — and the billing usage endpoint needs the
`user` scope and reports consumption, not refusal. Every lever below was tried,
and none produced a review. **Do not try them:** `gh pr edit --add-reviewer
@copilot`, removing and re-adding the reviewer, closing and reopening the PR,
GraphQL `requestReviewsByLogin`, or a push made only to retrigger it. The
requests this skill issues are Steps 1 and 5's and the waiter's nudge (D1);
beyond them, a review that does not arrive is the `PENDING` hand-back in Step 2,
never a lever.

## Triage: the brief cannot reach Copilot

Copilot accepts no prompt, so scope cannot be injected into its review — it will
report work that was deliberately not done. Apply the Scope Brief entirely at
**triage** (`fx-review` Steps 1–2), and reconstruct one if you were not handed
it. Copilot's `[nitpick]` prefix is an input to that judgment, never a verdict.

**Two things bite harder here than with any other reviewer:**

**Every push re-opens the gate.** Copilot must then re-review the new head
(Step 5), so editing for an immaterial finding costs a full wait cycle *and*
produces a fresh commit for it to comment on. Push fixes for blocking findings;
reply-and-resolve the rest without a commit. The one exception is the review-rules
entry `fx-review` Step 6 requires — required work, and its commit is expected; it
rides the next batched push, which moves the head, so Copilot is relaunched on
the new head (Step 5) — unless an escalation's firing round has passed, when it
is held, not pushed (Step 3). Reply-only settling saves the commit, not the re-review:
any review that was not clean (Step 2b) costs one re-request either way
(Step 5), until `[SKILLS_DIR]/dev/references/scope-contract.md` § Convergence's
no-change escalation stops every re-request and relaunch, whatever pushes later.

**A half-closed class costs a wait cycle per sibling.** The class sweep in
`fx-review` Step 4 pays for itself more here than anywhere else: closing a
class halfway spends a full Copilot wait to be told about the other half.

## When to Use

- After creating a PR (SDLC Step 6.3), **while it is still a draft**: requesting and reviewing work the same there, and convergence (Step 4) is what lets the PR be marked ready (`[SKILLS_DIR]/dev/references/head-discipline.md` § Draft until Copilot converges)
- **After every push to the PR branch** — including pushes that only fix review feedback. This is not optional and it is the step most often skipped. The one exception is Step 5's no-change escalation.
- After settling any Copilot review that was not clean — opened threads, recommended changes, or had an unrecognised headline not judged clean (Step 2b) — push or not
- Before merging any PR (team coordinator merge gate), against the head commit being merged

## Parallel With Other Reviewers

On a PR opened ready, this skill can run **in parallel** with `fx-review with coderabbit`, the only other PR-level reviewer this catalog requests. On a draft, Copilot runs first and CodeRabbit once the PR is ready (`[SKILLS_DIR]/dev/references/head-discipline.md` § Draft until Copilot converges).

Launch each reviewer's waiter in the shape your host's row prescribes
(`[SKILLS_DIR]/dev/references/host-adapters.md` § Long waits) and handle whichever
wake arrives first — `[SKILLS_DIR]/dev/references/background-waits.md` covers why
that needs no mode selection.

Do not budget for Copilot being quick. Observed delivery ranges from **85 s to
12 m 42 s** (D3), which is why the wait budget is a single 900 s run; CodeRabbit is
2–10+ min and re-runs on every push. Both are slow enough that concurrency pays.

## Arguments

This skill expects a PR number **and the Scope Brief** — `args='with copilot — <PR_NUMBER> — <Scope Brief verbatim>'`, per `fx-review` § Invocation. Copilot cannot be handed the brief itself, but this skill triages its output and settles it through `resolve-pr-feedback`, and both need it (`fx-review` Step 1). A bare PR number makes the whole chain re-derive the exclusions from the PR description.

## Workflow

### Step 1: Request Copilot Review (fire-and-forget)

The waiter issues this request itself, so you normally do **not** need to run it by
hand. If you do run it standalone:

```bash
# Get repo info
REPO_NWO=$(gh repo view --json nameWithOwner --jq '.nameWithOwner')

# Nudge Copilot. Per D1 the response is NOT evidence — discard it.
gh api --method POST "/repos/${REPO_NWO}/pulls/<PR_NUMBER>/requested_reviewers" \
  --input - <<'EOF'
{"reviewers":["copilot-pull-request-reviewer[bot]"]}
EOF
```

**Do not interpret the response.** Per **D1** it comes back 200 with
`requested_reviewers: []` regardless, a 422 is equally uninformative, and there is
no GraphQL alternative (**D2**). Issue it, ignore it, move to Step 2. Never treat
an empty `requested_reviewers` as "the request did not land", and never treat a
200 as "a review is now guaranteed".

### Step 2: Wait for a Review of the Current Head

**⛔ Run the waiter as a long wait** (`[SKILLS_DIR]/dev/references/host-adapters.md`
§ Long waits), redirecting stdout and stderr to a log file and reading that file on
the wake. On Claude Code that is `run_in_background: true` plus its completion
notification:
```bash
mkdir -p [AGENT_DIR]/team/waits && \
bash [SKILLS_DIR]/fx-review/scripts/wait-for-copilot-review.sh <PR_NUMBER> \
  > [AGENT_DIR]/team/waits/copilot-<PR_NUMBER>.log 2>&1
```

The 900 s budget covers the worst observed delivery time (12 m 42 s) in **one
run** — but only in a call that outlives it. On every host with a row in
`[SKILLS_DIR]/dev/references/host-adapters.md` § Long waits, a wait held in the
calling turn is cut off below that budget; read your row for the ceiling and for
the shape that survives it
(`[SKILLS_DIR]/dev/references/background-waits.md` § Why not the foreground).

### Read the `STATUS=` line

The script's last stdout line is `STATUS=<state>`; the exit code mirrors it. Branch
on STATUS, not on prose.

| STATUS | Exit | What to do |
|---|---|---|
| `TERMINAL_PASS` | 0 | The newest review of the current head is clean — it opened no threads, its verdict is **Approval recommended** or **Needs a closer look**, and no Copilot thread is open → **Step 2b**, then Step 4 to confirm. |
| `TERMINAL_FAIL` | 1 | The newest review of the current head is not clean — threads open or opened, verdict **Changes recommended**, no recognised headline (`VERDICT=none`), or a count, verdict or newest review id that could not be read; or the head moved, or could not be re-read, after the review was judged (re-run for the new head) → **Step 2b**, then Step 3; with `UNRESOLVED_THREADS=0` and `VERDICT=changes` (or `none` judged not clean) there is nothing for Step 3 to settle, so triage the body (Step 2b) and go to **Step 5** to re-request. Settled for that review — do not re-run on it for a better answer. Where the count could not be read, Step 3's paginated read is the check; if it fails too, after one retry, hand back "Copilot threads unreadable on head `<sha>`" — never a zero, never another wait. |
| `PENDING` | 2 | No review of the current head arrived within 900 s. **Not a failure and not a clean result.** Re-running is safe. If it still has not arrived, STOP and report — a hand-back to the user, never Step 3, and never a lever to revive it (**D6**): "Copilot review has not arrived for PR #N head `<sha>`. Cannot merge without it." **Never** record this as "no findings". |
| `NOT_CONFIGURED` | 3 | **Never returned by this script.** Whether Copilot is "configured" has no answerable form — `requested_reviewers` does not work at all (**D1/D3**). Do not branch on it, and do not reinstate any "request again, then re-run" recovery keyed to it. |
| `ERROR` | 4 | Bad arguments, `gh` too old, PR head unresolvable → report to the user — a hand-back, never Step 3. The wait never started. |

**Before any hand-back in this reference** — `PENDING` again, `ERROR`, an unreadable
review or thread list — mark a draft the run may convert ready, the gate still unmet
(`[SKILLS_DIR]/dev/references/head-discipline.md` § Draft until Copilot converges). An escalation is not such a hand-back.

On a settled review the script also prints machine-readable lines; read them rather
than branching on STATUS alone:

- `REVIEWED_COMMIT_ID=<sha>` and `PR_HEAD_SHA=<sha>` — **verify they match yourself**. This is the one line that genuinely gates: a review of a superseded commit is not coverage.
- `REVIEW_ID=<id>` — the newest Copilot review of the head, the one the gate judges. It is the baseline Step 5 passes back as `COPILOT_AFTER_REVIEW_ID` when that review was not clean.
- `VERDICT=approval|closer-look|changes|none|unknown` — that review's headline. Only `approval` and `closer-look` pass. `none` means the body was fetched and carries no recognised headline: it fails closed, so read the printed body and judge it as the verdict (Step 2b). `unknown` means the fetch **failed**, and fails closed.
- `OPENED_THREADS=<n|unknown>` — threads that review opened, resolved or not. Above 0 is not clean even once every thread is resolved; `unknown` fails closed.
- `UNRESOLVED_THREADS=<n|unknown>` — `unknown` means the read **failed**, not that there are none. The script fails closed on it and reports `TERMINAL_FAIL`; verify the threads yourself.
- `SUPPRESSED_COMMENTS=1|0|unknown` — **informational only** (**D4**). `1` means a block is present, `0` means the fetch succeeded and found none, `unknown` means the fetch failed so the script cannot say. None of the three blocks the gate. Do not open the block as a matter of routine, and do not re-run the waiter merely to turn `unknown` into a number.
- The review bodies are printed too. **Read the newest one's verdict headline** and note whether Copilot opened any threads — that pair is what decides the outcome (see **Reading Copilot's Verdict**), and STATUS reflects both.

### Step 2b: Read the Verdict, Not the Suppressed Block

The waiter prints every review body for the reviewed commit. Read the **verdict
headline** of the newest one (`REVIEW_ID`) and check whether it opened any review
threads:

- **Approval recommended** or **Needs a closer look**, with no threads → the gate
  is passed. Go to Step 4 and confirm it. There is nothing to fix and nothing to
  reply to.
- **Changes recommended**, or any headline accompanied by threads → go to Step 3
  and handle the threads normally, then Step 5.
- **No recognised headline** (`VERDICT=none`) → the script fails closed. Read the
  body and judge it as the verdict: clean only if it says so in substance and
  opened no threads; otherwise it is not clean — handle it as **Changes
  recommended**: settle it, then re-request (Step 5).
- **Changes recommended with zero threads** → its body is the finding. Triage
  what it recommends against the Scope Brief like any other finding (`fx-review`
  Steps 1–2), fix what blocks, then go to **Step 5** and re-request. Step 3 has no
  thread to settle for it.

**Do not open the suppressed-comments block as a matter of routine** (**D4**).
`SUPPRESSED_COMMENTS=1` is context, not an instruction; it holds nothing open. Act
only on the absolutely-dire exception described in **Reading Copilot's Verdict**,
and only when such an item has already caught your attention — going looking for
one defeats the purpose of skipping the block.

If you do need the bodies directly — scoped to the reviewed head so you do not
read a stale review's body, and across **every** review of that commit:

```bash
PR_NUMBER=$(gh pr view --json number --jq '.number')          # or set it explicitly: PR_NUMBER=123
REPO_NWO=$(gh repo view --json nameWithOwner --jq '.nameWithOwner')
HEAD_SHA=$(gh pr view "$PR_NUMBER" --json headRefOid --jq '.headRefOid')
set -o pipefail   # a failed gh read must fail the pipeline, never print an empty "none found"

# Every page: --jq would run per page, and the head's review may not be on the first
gh api --paginate --slurp "/repos/${REPO_NWO}/pulls/${PR_NUMBER}/reviews" \
  | jq -r --arg head "$HEAD_SHA" '[.[][] | select(.user.login | IN("copilot-pull-request-reviewer", "copilot-pull-request-reviewer[bot]")) | select(.commit_id == $head) | .body] | join("\n\n----- (next review of this commit) -----\n\n")' \
  || echo "READ FAILED: reviews — not evidence"
```

**Do not narrow that to `| last` here.** Two Copilot reviews of a single commit are
routine — the waiter nudges on every head move, and Step 5 re-requests on an
unchanged head — and an older body of the same commit is still context for what
the newest one says. But only context: the gate reads the **newest** review
(`REVIEW_ID`) alone, and an older review's verdict neither passes nor fails it.

### Step 3: Resolve Feedback

After the review is received, invoke `resolve-pr-feedback` scoped to Copilot:

```
Skill tool: skill="resolve-pr-feedback",
            args="<PR_NUMBER> — <Scope Brief verbatim> — sources: copilot — dispositions: <suppressed item or thread id> blocking (already fixed in <sha>) | immaterial [(review rule in <sha>)] | deferred (<exclusion>[; review rule in <sha>]) — false premise: <item or thread id> (<what does not hold>[; review rule in <sha>]) [— escalation: no-change (fired | in force)]"
```

**Never invoke it with only the PR number.** The Scope Brief must travel into
every downstream review call (`[SKILLS_DIR]/dev/references/scope-contract.md`
§ Injecting the brief into reviews), and `resolve-pr-feedback` handed a bare
number re-derives triage from the PR description — losing the exact exclusions and
known-and-accepted decisions, and editing for threads you classified immaterial
or deferred.

Pass dispositions only for what you have actually triaged — usually nothing at
this point, since this skill never fetches the thread list, and suppressed items
are ignored by default (**D4**). The `dispositions:` clause is
there for the rare case where an absolutely-dire suppressed item was acted on.
`resolve-pr-feedback` fetches the threads and triages the rest (its
Steps 1–2). **Do not invent a disposition for a thread you have not read**; an
absent one is filled in downstream, a wrong one is authoritative and overrides
its own reading.

Scoped to `sources: copilot`, it loads its Copilot reference, fetches every
unresolved Copilot thread on the head, triages each one you did not dispose of,
and replies to and resolves every Copilot thread. Under a coordinator it returns
the blocking set unfixed for the coordinator's one batched fix; run standalone,
it fixes the blocking set once and pushes once. Under `escalation: no-change` it
fixes no blocking finding and leaves its thread open, and pushes only the firing
round's review-rule entries (`(fired)`, nothing if it has none) or nothing
(`(in force)`) — outside `team`, pass
`(fired)` on the round Step 5's no-change signal fires and `(in force)` on every
later one until the user decides (`resolve-pr-feedback` § Arguments). **It settles only Copilot's
threads, runs one round, and never nudges, waits or re-requests** (its § One round) — Steps 4–5 below are the loop, and the re-request its report names — after a push, or after settling a review that was not clean without one — is this skill's Step 5. CodeRabbit's
threads are `references/coderabbit.md`'s.

### Step 4: Confirm Resolution

After resolve-pr-feedback completes, verify zero unresolved **Copilot** threads
remain. The filter on the Copilot login is required, not cosmetic: this gate is
scoped to Copilot, and a person's thread is never settled here — so counting
every unresolved thread makes one open human comment permanently unsatisfiable,
and this step would re-invoke `resolve-pr-feedback` forever:

```bash
OWNER="${REPO_NWO%%/*}"
REPO="${REPO_NWO##*/}"
# $endCursor is declared and left unbound on purpose: --paginate supplies it.
gh api graphql --paginate --slurp -f query="
query(\$endCursor: String) {
  repository(owner: \"$OWNER\", name: \"$REPO\") {
    pullRequest(number: <PR_NUMBER>) {
      reviewThreads(first: 100, after: \$endCursor) {
        totalCount
        pageInfo { hasNextPage endCursor }
        nodes {
          isResolved
          comments(first: 1) {
            nodes { author { login } }
          }
        }
      }
    }
  }
}"
```

**`--paginate --slurp` is what reads that to exhaustion — run it under the
fail-closed checks before reading the gate off it**
(`[SKILLS_DIR]/github/references/graphql-patterns.md` § Pagination Pattern, which
carries the executable version). `gh` walks the cursor and returns an array of
pages; flatten `nodes` across them into one array. Note there is no `--jq` on that
call, deliberately — `gh` refuses `--jq` together with `--slurp`, and without
`--slurp` it runs `--jq` once per page, so a count there is a count of one page.
Count once, over the accumulated set:

```bash
jq '[.[] | select(.isResolved == false
       and (.comments.nodes[0].author.login | IN("copilot-pull-request-reviewer", "copilot-pull-request-reviewer[bot]")))]
    | length' <<< "$ALL_THREADS"
```

**Accumulate, then filter, then count** — a per-page `length` splits the Copilot
total across pages exactly as a per-page `group_by` would. And a `0` from a
truncated read is indistinguishable from a genuine `0`: it passes condition (2)
below with unresolved Copilot threads still open.

The gate is passed when **all three** hold:

1. A Copilot review exists whose `commit_id` equals the PR's current `headRefOid`.
2. Zero unresolved Copilot threads remain.
3. The **newest** Copilot review of the head opened 0 threads and is
   **Approval recommended** or **Needs a closer look** — an unrecognised headline
   (`VERDICT=none`) only once its body is judged clean (Step 2b).

A zero thread count on its own is not enough — condition (1) is what makes it mean
anything, because zero threads on a superseded commit says nothing about the code
being merged. And condition (3) is what makes the review mean anything: resolving
a review's threads by reply drives (2) to zero without Copilot ever coming back
clean, which is exactly how a PR converged on a review that still recommended
changes. If the count is > 0, re-invoke `resolve-pr-feedback` with `sources: copilot`; if (3) fails, go to
Step 5. **Needs a closer look** with zero threads still passes exactly as
**Approval recommended** with zero threads does.

Check (3) — the newest review **of the head** (selected by `commit_id` first, so a
delayed review of an older commit with a higher id cannot mask it), its verdict
and the threads it opened. A failed read is `UNKNOWN`, never a pass:

```bash
set -o pipefail   # a failed gh read must fail the pipeline, never print a clean result
if HEAD_SHA=$(gh pr view <PR_NUMBER> --json headRefOid --jq '.headRefOid') && [[ -n "$HEAD_SHA" ]] \
   && REVIEW_ID=$(gh api --paginate --slurp "/repos/${REPO_NWO}/pulls/<PR_NUMBER>/reviews" \
      | jq -r --arg head "$HEAD_SHA" 'if type == "array" and length > 0 and all(.[]; type == "array") then . else error("not an array of pages") end
               | [.[][] | select(.user.login | IN("copilot-pull-request-reviewer", "copilot-pull-request-reviewer[bot]"))
               | select(.commit_id == $head)] | max_by(.id) // empty | .id') \
   && [[ -z "$REVIEW_ID" || "$REVIEW_ID" =~ ^[0-9]+$ ]]; then
  if [[ -z "$REVIEW_ID" ]]; then
    echo "NOT covered — no Copilot review of head $HEAD_SHA"
  elif BODY=$(gh api "/repos/${REPO_NWO}/pulls/<PR_NUMBER>/reviews/${REVIEW_ID}" --jq '.body // ""') \
     && OPENED=$(gh api --paginate --slurp "/repos/${REPO_NWO}/pulls/<PR_NUMBER>/comments" \
        | jq -e --argjson id "$REVIEW_ID" 'if type == "array" and length > 0 and all(.[]; type == "array" and all(.[]; type == "object" and (.id | type) == "number")) then . else error("not an array of pages") end
          | [.[][] | select(.pull_request_review_id == $id and .in_reply_to_id == null)] | length') \
     && [[ "$OPENED" =~ ^[0-9]+$ ]]; then
    HEADLINE=$(grep -m1 -iE '^#{1,6} .*(approval recommended|needs a closer look|changes recommended)' <<< "$BODY" | tr '[:upper:]' '[:lower:]' || true)
    case "$HEADLINE" in
      *"approval recommended"*) VERDICT=approval ;; *"needs a closer look"*) VERDICT=closer-look ;;
      *"changes recommended"*)  VERDICT=changes ;;  *) VERDICT=none ;;
    esac
    echo "REVIEW_ID=$REVIEW_ID HEAD=$HEAD_SHA VERDICT=$VERDICT OPENED=$OPENED"
  else
    echo "UNKNOWN — a read failed or was malformed; not evidence either way"
  fi
else
  echo "UNKNOWN — a read failed or was malformed; not evidence either way"
fi
```

It passes only with `OPENED=0` and `VERDICT` `approval` or `closer-look`; judge
`none` from the body (Step 2b). `NOT covered` fails condition (1): go to Step 1.

### Step 5: Re-request Until a Review Comes Back Clean

Settling a review — by a pushed fix or by reply alone — is not Copilot agreeing it
is settled. Only a **newer** review of the head says that, so restart from
**Step 1** (nudge, wait in Step 2, read the verdict in Step 2b, resolve) whenever
either holds:

- **The head SHA changed** since the review in Step 2. Those commits are
  **unreviewed**, and Copilot will not look at them by itself. Run the waiter as
  usual; it re-scopes to the new head, so no baseline is needed.
- **The newest review of the head was not clean** — it opened threads, was
  **Changes recommended**, or had an unrecognised headline not judged clean
  (Step 2b) — and you settled it without a push. Run the waiter with
  `COPILOT_AFTER_REVIEW_ID=<REVIEW_ID>` from that review: a plain re-run is
  satisfied at once by the review already on the head and re-reads nothing.
  Settling that recorded a review-rule entry (`fx-review` Step 6) did not end
  without a push: the entry rides the next batched push, and the first bullet
  applies to that head instead — a plain relaunch, no baseline.

**Neither bullet applies while the no-change escalation of
`[SKILLS_DIR]/dev/references/scope-contract.md` § Convergence is in force**,
whatever pushes later; both apply again once whoever decides (that section) goes
on with the change. Until then, request
nothing further: land that round's review-rule entries, if it has any, and escalate as that
section says; a later round's entries are held, and its blocking findings left
open and unfixed (Step 3). The gate stays unmet.

```bash
COPILOT_AFTER_REVIEW_ID=<REVIEW_ID> \
  bash [SKILLS_DIR]/fx-review/scripts/wait-for-copilot-review.sh <PR_NUMBER> \
  > [AGENT_DIR]/team/waits/copilot-<PR_NUMBER>.log 2>&1
```

**Stop only when the newest review of the head is clean** (Step 4, all three
conditions), **or an escalation ends the loop with the gate unmet**. The loop,
its bound and its escalation triggers — including the same disagreement in
successive passes and repeated no-change rounds — are `fx-review` Step 7; every iteration here
costs a full Copilot wait cycle, so fix causes rather than instances. `PENDING`
twice on an unchanged head means the API nudge is not reaching Copilot: hand back
to the user to press the re-request button in the PR's Reviewers panel (`github`
§ Request Copilot to Review a PR), then re-run with the same baseline.

Convergence here adds one Copilot-specific condition to the ledger test: every
thread resolved **on a reviewed head**, and that head's newest review clean. A
verdict of **Needs a closer look** does not extend the loop, and neither does a
suppressed block — treating either as unfinished business is how this gate turns
into an endless cycle over wording nits that Copilot had already declined to raise
as threads.

```bash
# The gate is only passed when a Copilot review covers the current head; its newest one is judged.
PR_NUMBER=$(gh pr view --json number --jq '.number')          # or set it explicitly: PR_NUMBER=123
REPO_NWO=$(gh repo view --json nameWithOwner --jq '.nameWithOwner')
HEAD_SHA=$(gh pr view "$PR_NUMBER" --json headRefOid --jq '.headRefOid')
set -o pipefail   # a failed gh read must fail the pipeline, never print an empty "none found"
# Every page, then the newest review OF THE HEAD by id: --jq would pick per page, and
# a delayed review of an older commit can carry a higher id than the head's.
if NEWEST=$(gh api --paginate --slurp "/repos/${REPO_NWO}/pulls/${PR_NUMBER}/reviews" \
    | jq -r --arg head "$HEAD_SHA" 'if type == "array" and length > 0 and all(.[]; type == "array") then . else error("not an array of pages") end
      | [.[][] | select(.user.login | IN("copilot-pull-request-reviewer", "copilot-pull-request-reviewer[bot]")) | select(.commit_id == $head)] | max_by(.id) // empty
      | ((.body // "") | split("\n") | map(select(test("^#{1,6} .*(approval recommended|needs a closer look|changes recommended)"; "i"))) | (first // "") | ascii_downcase) as $h
      | (if ($h | test("approval recommended")) then "approval" elif ($h | test("needs a closer look")) then "closer-look"
         elif ($h | test("changes recommended")) then "changes" else "none" end) as $v
      | "\(.id) \(.commit_id) \($v)"'); then
  read -r REVIEW_ID REVIEWED VERDICT <<< "$NEWEST"
  [[ -n "$REVIEWED" && "$REVIEWED" == "$HEAD_SHA" ]] \
    && echo "covered: $HEAD_SHA REVIEW_ID=$REVIEW_ID VERDICT=$VERDICT" \
    || echo "NOT covered — head=$HEAD_SHA reviewed=${REVIEWED:-none} REVIEW_ID=${REVIEW_ID:-none} VERDICT=${VERDICT:-none}"
else
  echo "UNKNOWN — the reviews read failed or was malformed; not evidence either way"   # never read as NOT covered
fi
```

## Success Criteria

This skill is complete when ALL of:
- ✅ Copilot review has been received (script exited 0) **for the current head commit** — `REVIEWED_COMMIT_ID` equals `PR_HEAD_SHA`, checked by you, not for an earlier commit
- ✅ The newest Copilot review of the head is clean: it opened no threads and is **Approval recommended** or **Needs a closer look** (an unrecognised headline only once judged clean per Step 2b), never **Changes recommended**
- ✅ All Copilot threads resolved (0 unresolved, **filtered to the Copilot login**)
- ✅ Any **blocking** findings have been fixed and pushed — **and the resulting head was itself reviewed**. Correct-but-immaterial observations are resolved by reply and produce no push of their own — a review-rule entry `fx-review` Step 6 requires rides the next batched push, or is held after an escalation's firing round — but the review that raised them still owes a re-request (Step 5), until `[SKILLS_DIR]/dev/references/scope-contract.md` § Convergence's no-change signal turns it into an escalation, which leaves this gate unmet

A suppressed-comments block does **not** appear in that list, in any state
(**D4**). It is not a criterion, and neither `SUPPRESSED_COMMENTS=1` nor `unknown`
withholds the gate.

**Never report this gate as passed on the grounds that polling found no new feedback.** Absence of a review is not a clean review, and `STATUS=PENDING` is not a verdict. Silence here is an unasked question, not an answer.

**Never report this gate as passed on a zero thread count alone.** Zero threads on
a commit that is not the head says nothing about the code being merged — the
head-SHA match is what makes the count mean anything.
