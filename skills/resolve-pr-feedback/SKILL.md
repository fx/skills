---
name: resolve-pr-feedback
description: "Explicit-use only — invoke when the user explicitly names this skill, or when an active explicitly invoked workflow calls it. Settles one round of automated PR feedback — Copilot, CodeRabbit and Codecov findings and failing CI checks — loading per-source instructions for the sources requested or present, then reports and returns; it never waits or re-requests a review, and any other configured reviewer is settled by hand by the caller."
---

# Resolve PR Feedback

> **Path note:** `[SKILLS_DIR]` below is the directory holding this skill's own folder —
> the parent of the directory containing this `SKILL.md`. Substitute its absolute path;
> every skill referenced below is installed as a sibling there.

**⛔ Load `fx-review` first** (Skill tool: `skill="fx-review"`). It is the
canonical review procedure. This skill is the **PR-feedback adapter, for one
round**: it detects which feedback sources are on the PR, loads
`references/<source>.md` for each one requested or present, triages every
finding, fixes once or returns the blocking set, settles every thread, reports
each source's state on the head, and returns. `fx-review` owns the procedure;
each reference holds only its source's mechanics (`fx-review` § What a tool
reference adds). Where they disagree, `fx-review` wins.

**"Every" is a claim the queries below have to earn, and one page does not earn
it.** `reviewThreads(first: 100)` returns *at most* the first 100 threads, not the
thread list — a PR that has accumulated more (a long review cycle, several
reviewers, a large diff) silently drops the remainder, and every count and verdict
downstream is then computed over a subset while still reading as complete. **Every
thread enumeration in this skill MUST be paginated to exhaustion** — run it under
`gh api graphql --paginate --slurp` and triage the union of the pages
(`[SKILLS_DIR]/github/references/graphql-patterns.md` § Pagination Pattern, which
carries the mechanism and the checks that make it fail closed). A truncated read is
not a smaller finding list; it is an unknown one.

<!--
duvet= docs/specs/merge-gates/index.md#req-010-gates-fail-closed
duvet= type=implication
duvet# A timeout, a pending result, a failed or partial read, or the absence of CI MUST NOT be treated as a passing merge gate.
-->

**§ Supported Reviewers is the whole of this skill's reviewer coverage.** An
automated reviewer with no row in it is never categorised, never settled, and
never counted in any verdict below. Its threads still gate the merge, and the
caller settles them by hand (`[SKILLS_DIR]/dev/references/scope-contract.md`
§ Injecting the brief into reviews).

<!--
duvet= docs/specs/merge-gates/index.md#unresolved-reviewer-threads-gate-every-merge
duvet= type=implication
duvet# A pull request MUST NOT be merged while any review thread on it from a configured automated reviewer remains unresolved.
-->

## One round

**Detect, triage, fix once, settle, report — then return. Never a wait, a nudge
or a re-request.** This skill runs no waiter (Copilot's, CodeRabbit's or CI's),
never nudges Copilot, never re-requests a review, and never loops back to detect
again. Every wait,
re-request and convergence loop is the caller's — `dev` Steps 6.3 and 7,
`fx-review` → `references/copilot.md` Steps 1–2 and 5, `fx-review` → `references/coderabbit.md` Steps 1 and 3 — which
already runs them under its own head discipline. A loop in here duplicated the
caller's: it re-requested reviews the caller was about to request and re-invoked
the adapter that had called it. The report (§ Step 5) is the hand-off — per
source, its state on the head and the next wait or re-request the caller owns.

## Invocation Boundary

Use this skill only when the user names it, or an active explicitly invoked
workflow calls it by name: `fx-review with copilot` (Step 3 of its Copilot
reference, `sources: copilot`), `fx-review with coderabbit` (Step 2 of its
CodeRabbit reference, `sources: coderabbit`), `dev` Step 6.3 (each
reviewer's own source) and Step 7.2 (`sources: ci,codecov`, the lifecycle's only
Codecov pass). A mention of PR comments,
review threads, coverage or failing checks does not load it.

## Arguments

```
Skill tool: skill="resolve-pr-feedback",
            args="<PR_NUMBER> — <Scope Brief verbatim> — sources: <copilot|coderabbit|codecov|ci, comma-separated; omitted = all> — dispositions: <id> blocking (already fixed in <sha>) | immaterial [(review rule in <sha>)] | deferred (<exclusion>[; review rule in <sha>]) — false premise: <id> (<what does not hold>[; review rule in <sha>]) [— escalation: no-change (fired | in force)]"
```

- **The Scope Brief is mandatory.** Run standalone without one, reconstruct it
  from the conversation and the PR description, and say that you did
  (`fx-review` Step 1).
- **`sources:` given → those sources; omitted → every source is detected.** Either
  way the skill runs Steps 1–5 once and returns. `fx-review`'s Copilot and
  CodeRabbit references name their own source; `dev` Step 7.2 names `ci,codecov`.
- **Dispositions are authoritative** (`[SKILLS_DIR]/dev/references/scope-contract.md`
  § Resolver dispositions). The caller set them with the Scope Brief and the
  ledger in hand; a classification from comment text alone does not override
  them.
- **False-premise threads are listed separately, not as a disposition.** A thread
  the caller verified and rejected goes in `— false premise: <id> (<what does not
  hold>)`. None of the three dispositions is true of it, and an authoritative one
  would override the outdated/incorrect handling that fits it — reply with the
  evidence and resolve (`fx-review` Step 5).
- **`review rule in <sha>` marks a thread whose `fx-review` Step 6 entry the
  caller's batched push already landed**, on an `immaterial` or `deferred`
  disposition or a false-premise item. Confirm the rule is on the branch, as for
  `already fixed in <sha>`, cite it in the reply, and make no edit. If it is not
  on the branch, the annotation is wrong — report that rather than citing it.
- **`escalation: no-change` says `[SKILLS_DIR]/dev/references/scope-contract.md` § Convergence's no-change escalation
  governs this PR**, with one of two values. **`(fired)`** — this round fired
  the signal, and its review-rule entries are the one push the escalation
  allows; with none, nothing pushes. **`(in force)`** — an earlier round fired it and the user has not
  decided: nothing pushes. Only the caller can tell which: it counts the rounds
  and holds the user's answer, and this skill sees one round. Under either
  value, § Step 3 fixes no blocking finding, § Step 4 leaves every blocking
  thread open, and § Step 5 reports the escalation in place of every reviewer
  request or wait; `escalation: no-change` without a value in this skill means
  either one. Absent, read it as not in force.
- **No bare invocation.** A call with only a PR number is incomplete, not a
  shorthand: the skill then re-derives triage it cannot see and treats findings
  the caller classified immaterial or deferred as work.

## Supported Reviewers

| Reviewer | Author logins — exact, GraphQL / REST | Reference |
|---|---|---|
| GitHub Copilot | `copilot-pull-request-reviewer` / `copilot-pull-request-reviewer[bot]` — **never** the bare `Copilot`, which no thread or review carries (`references/copilot.md` § Identify) | `references/copilot.md` |
| CodeRabbit | `coderabbitai` / `coderabbitai[bot]` | `references/coderabbit.md` |
| Codecov | `codecov` / `codecov[bot]`, and `codecov-commenter` | `references/codecov.md` |

**Match these logins exactly, never by prefix or substring.** GraphQL drops the
`[bot]` suffix that REST keeps, so each list carries both forms, and every filter
in this skill and its references is a set-membership test over it — jq
`IN("<login>", "<login>[bot]")` — never `startswith`, `contains` or `test`. A
looser match categorises a human, or another bot, whose login merely begins with
or contains one of these as owned, and the skill then replies to and resolves a
thread `github` § PR Comments Prohibition forbids it to touch.

These three are the roster — there is no fallback row. A reviewer absent from the
table has no login list here and no reference to load, so this skill cannot
settle it; do not treat the list as illustrative and do not infer a generic path
for a fourth bot.

### CI source

CI is not a reviewer and posts no threads. `references/ci.md` covers failing
checks on the head. It does not widen the roster: a bot that posts threads is
either in the table above or uncategorised.

## Step 1: Detect, then load

Read `HEAD_SHA` once, at the start; every read below is keyed to it, so a push
mid-run cannot mix two heads' evidence.

**(a) Threads.** Fetch every review thread, paginated:

```bash
# Replace OWNER, REPO, PR_NUMBER with actual values (GraphQL body — no shell expansion here)
# $endCursor is declared and left unbound on purpose: --paginate supplies it.
gh api graphql --paginate --slurp -f query='
query($endCursor: String) {
  repository(owner: "OWNER", name: "REPO") {
    pullRequest(number: PR_NUMBER) {
      reviewThreads(first: 100, after: $endCursor) {
        totalCount
        pageInfo { hasNextPage endCursor }
        nodes {
          id
          isResolved
          path
          line
          comments(first: 10) {
            nodes {
              author { login }
              body
            }
          }
        }
      }
    }
  }
}'
```

**`$` inside a GraphQL body turns on one thing: does the query signature declare
it.** An undeclared `$name` is an undefined GraphQL variable — the single-quoted
body is never shell-expanded, so the server rejects it; substitute such values
inline (that is what `OWNER` / `REPO` / `PR_NUMBER` are for). A declared one is
correct: `--paginate` binds `$endCursor` itself, so it deliberately has no `-f`
flag. Plain `gh api` / `gh pr view` snippets are the opposite — `$` is the
shell's again, so they assign real shell variables (`PR_NUMBER`, `REPO_NWO`,
`HEAD_SHA`) at the top. Never mix the two styles in one snippet.

**`--paginate --slurp` is what makes that the thread list rather than one page.**
Flatten `nodes` across the slurped pages and categorise the accumulated set under
the fail-closed checks in `[SKILLS_DIR]/github/references/graphql-patterns.md`
§ Pagination Pattern. Reading only the first page drops the rest without any
error — the response is well-formed and simply shorter. **Fetch `path`, `line` and
`body`, not just the author:** a disposition cannot be derived from an ID and a
login.

Categorise each unresolved thread by its first comment's author, matched exactly
against § Supported Reviewers: `IN("copilot-pull-request-reviewer", "copilot-pull-request-reviewer[bot]")` → copilot,
`IN("coderabbitai", "coderabbitai[bot]")` → coderabbit,
`IN("codecov", "codecov[bot]", "codecov-commenter")` → codecov.
Anything else is one of two kinds, and neither is yours to settle: a human thread,
which `github` § PR Comments Prohibition forbids you to touch, or a thread from an
automated reviewer with no § Supported Reviewers row. **Report the second kind
rather than dropping it** — list the reviewer and its open threads as
uncategorised, so the caller knows a merge gate is left for it to settle by hand.
Silently omitting them is what makes a clean report here read as a clean PR.

**(b) Reviews, checks, statuses and comments:**

```bash
PR_NUMBER=$(gh pr view --json number --jq '.number')          # or set it explicitly: PR_NUMBER=123
REPO_NWO=$(gh repo view --json nameWithOwner --jq '.nameWithOwner')
HEAD_SHA=$(gh pr view "$PR_NUMBER" --json headRefOid --jq '.headRefOid')

# Unfiltered reads — the table below selects each source by author login or check
# name, and keeps only what is about HEAD_SHA (a review's commit_id, a comment's SHA).
gh api --paginate --slurp "/repos/${REPO_NWO}/pulls/${PR_NUMBER}/reviews"           # copilot, coderabbit reviews
gh api --paginate --slurp "/repos/${REPO_NWO}/commits/${HEAD_SHA}/check-runs"       # CodeRabbit check, ci
gh api "/repos/${REPO_NWO}/commits/${HEAD_SHA}/status"                              # codecov/*, CodeRabbit, ci (combined status)
gh api --paginate --slurp "/repos/${REPO_NWO}/issues/${PR_NUMBER}/comments"         # codecov, coderabbit comments
gh pr view "$PR_NUMBER" --json mergeable,mergeStateStatus                           # ci: base-branch conflict
```

**Presence is defined here, once, and every other section uses this definition.**
A source is present on exactly two kinds of signal:

- **Threads — PR-wide.** An unresolved thread (a) categorised to the source. A
  thread is settled whatever head it was raised on, so it makes the source
  present for Steps 2–4 regardless of `HEAD_SHA`.
- **Head evidence — head-scoped.** A signal *about `HEAD_SHA`*, per the table
  below. It decides the source's **state on head** in the report (each reference's
  § State on head), which is a claim about this head and nothing else.

| Source | Head evidence — on `HEAD_SHA` only |
|---|---|
| copilot | A review by a Copilot login (§ Supported Reviewers) whose `commit_id` equals `HEAD_SHA` |
| coderabbit | A check run or status named `CodeRabbit` on `HEAD_SHA`, in any state; a review by a CodeRabbit login whose `commit_id` equals `HEAD_SHA`; a comment by a CodeRabbit login that names `HEAD_SHA` |
| codecov | A status context starting `codecov/` on `HEAD_SHA`; a comment by a Codecov login that names `HEAD_SHA` — `references/codecov.md` § Collect's stale-comment rule decides that, not the comment's presence |
| ci | A check run on `HEAD_SHA` completed with a conclusion other than `success`, `neutral` or `skipped`, or a status is `failure` / `error` — **excluding `codecov/*` and the `CodeRabbit` check**, which their own references own; or the head has no checks at all and `mergeable` is `CONFLICTING` |

**A review or comment about an older commit is not presence.** A source whose
only signals are head evidence for another commit — a review with another
`commit_id`, a comment naming another SHA — and which has no unresolved thread is
**stale**: report it as `stale: last seen on <sha>`, load nothing for it, and do
not read it as absent (it reported on this PR) or as settled (it has not reported
on this head). Counting historical evidence as presence reports a source as having
spoken about this head when it has not, and the caller then skips the wait or
re-request that head still needs.

**Every review, comment and thread signal counts only under its source's own
login** — § Supported Reviewers for a REST `user.login`, (a)'s categorisation for a
thread. The fetches in (b) are unfiltered; an unfiltered count marks Copilot
present on a human's review and loads a reference for a source that never
reported.

**Head evidence counts without threads.** A pending or failed `CodeRabbit` check on
`HEAD_SHA` with no thread is CodeRabbit present and unsettled; detecting by
threads alone reports it absent, and the caller reads a review that never
finished as settled.

<!--
duvet= docs/specs/merge-gates/index.md#req-010-gates-fail-closed
duvet= type=implication
duvet# A timeout, a pending result, a failed or partial read, or the absence of CI MUST NOT be treated as a passing merge gate.
-->

**A failing check excluded from `ci` is its owner's, and is reported against that
owner even when the owner is not in `sources:`** — a failing `CodeRabbit` check
under `sources: ci,codecov` is reported as CodeRabbit's, not dropped. Excluding it
from CI without naming it leaves a failed run with no failure anyone owns, which
the caller then reads as flaky or infrastructure.

**Which references load — the one rule:**

1. **A source the caller named in `sources:` always loads its reference**, whatever
   detection found. Detection alone never reports a requested source absent: with
   no head evidence, the reference's own **§ Configured** check decides between
   `not configured` — report it; the source is absent and gates nothing — and
   `configured, no report on head <sha>`, which is never clean: the report hands
   it back as a wait the caller owns (§ Step 5). A requested source dropped on
   detection is a configured gate skipped in silence — a Codecov that has not
   reported yet the moment `dev` Step 7.2 looks.
2. **A source the caller did not name** — every source, on an unscoped run —
   loads its reference only when present; a stale one loads nothing.

Report every source as one of: `present` (naming which kind — `threads`, `head`,
or both); `clean on head <sha>` (requested, configured, reported, nothing to do);
`configured, no report on head <sha>` (with `last seen on <sha>` where it reported
earlier); `not configured`; `stale: last seen on <sha>` (unrequested only);
`absent` (unrequested only); `skipped, not reviewed` (CodeRabbit only); or `not
requested`. **Only `present` with nothing left, `clean`, `not configured`, and
`skipped, not reviewed` on a ready PR with zero unresolved CodeRabbit threads are
settled states**: absent, stale and
"no report on head" each mean the source has not spoken about this head.

## Step 2: Triage

**Triage before acting.** Every finding-bearing item in scope needs the Scope
Brief and a disposition — `blocking`, `immaterial` or `deferred`
(`[SKILLS_DIR]/dev/references/scope-contract.md` § Resolver dispositions). The
caller's is authoritative; assign your own, per `fx-review` Steps 2–3, only to
what the caller left undisposed. **Verify the premise before disposing of
anything**: a finding describing code that no longer exists, or misreading a
deliberate convention, is a false positive, not a finding — it takes the
false-premise path (Step 4), never a disposition. For every thread settled with
no change, decide whether `fx-review` Step 6 applies; where it does, the entry is
required (Step 3 says who writes it).

**A thread with no disposition and no stated reason is untriaged, not rejected:
run the filters over it, premise check included.** Reading a bare omission as a
rejection closes a real blocker with a reply and no fix.

CI failures and coverage gaps are findings too. Each becomes a ledger entry,
classified and judged blocking by the same rules
(`[SKILLS_DIR]/dev/references/scope-contract.md` § Blocking). The per-source
indicators — Copilot's `[nitpick]`, CodeRabbit's severity labels, the CI
categories, the Codecov threshold — live in the loaded references.

## Step 3: Fix once

**Coordinator-owned** — a lifecycle coordinator (`dev`, `team`) is running this
PR, directly or through the adapter that called you. **Make no edit, no commit
and no push.**

<!--
duvet= docs/specs/fx-dev-authority/index.md#req-005-a-resolver-under-a-coordinator-leaves-the-branch-alone
duvet= type=implication
duvet# When `resolve-pr-feedback` runs under a lifecycle coordinator, it MUST NOT edit files, commit, or push.
-->

- Blocking thread dispositions arrive `already fixed in <sha>`: verify the fix is
  on the branch and cite it (`[SKILLS_DIR]/dev/references/scope-contract.md`
  § Resolver dispositions).
  <!--
  duvet= docs/specs/review-protocol/index.md#req-018-a-blocking-finding-is-discharged-only-by-changing-the-artifact
  duvet= type=implication
  duvet# A blocking review finding MUST be discharged by a change to the reviewed artifact; a reply explaining it, or resolving its thread, does not discharge it.
  -->
- For ci and codecov, **return** the diagnosed blocking set in the loaded
  reference's hand-off format; the caller folds it into its one batched fix
  (`dev` Step 6.2) and one push — or, under `escalation: no-change` (§ Arguments),
  reports it with the escalation, unfixed.
- A `blocking` disposition that arrives un-fixed goes back to the caller unfixed,
  with that note, and its thread stays open (§ Step 4).
- A review-rule entry `fx-review` Step 6 requires goes back as exact rule text for
  that batched fix, unless the caller annotated the thread `review rule in <sha>`
  (§ Arguments). Under `escalation: no-change (in force)` there is no such fix:
  it goes back as held rule text, reported with the escalation.

**Standalone** — no lifecycle coordinator: the user invoked this skill, or
`fx-review with copilot` / `with coderabbit`, directly. Unless `escalation: no-change`
applies (below), spawn **one** implementer — a
sub-agent that loads `dev` in its Implementer role — with the Scope Brief, the
whole blocking set across every source, review-rule entries included, and the
`WRITE TARGETS` line of `dev` Step 4's implementer prompt verbatim (a MIRROR of
`fx-setup` → `references/adoption.md` § Who gates on what's write rule, which a
spawned agent cannot follow by link), plus that prompt's `NO AI CREDIT` line. It pushes
once, at the end (`[SKILLS_DIR]/dev/references/head-discipline.md` § Batch
findings). Then run Step 4 with those threads annotated `already fixed in <sha>`.
That push leaves a head no reviewer has seen, and this skill does not wait for
one: § Step 5 names each re-request it needs. For the same reason it leaves the PR's
draft state alone (`[SKILLS_DIR]/dev/references/head-discipline.md` § Draft until Copilot converges).

Under `escalation: no-change` (§ Arguments) the blocking set is not fixed, and
no thread is annotated `already fixed in <sha>`. With `(fired)`, the implementer
gets only this round's review-rule entries and pushes them once; with none,
spawn no implementer and push nothing. With
`(in force)`, spawn no implementer and push nothing: report this round's
review-rule entries as held rule text, not written.

**When unsure which applies, coordinator-owned wins.** Returning costs a round
trip; a second fix path races the coordinator's on the same branch and buys a
review and CI cycle per push.

## Step 4: Settle the threads

For every unresolved thread in scope, reply with its disposition and resolve it
with `github`'s reply and resolve mutations (`github` § Resolve Copilot Review
Threads; `[SKILLS_DIR]/github/references/graphql-patterns.md` § Review Thread
Management), following `fx-review` Step 5. Codecov threads take the same path.
A reply carries no AI credit and links a repository file only by commit
(`fx-review` § Shared rules that bite in every platform).

- **Blocking** — resolve it only once its fix is on the branch, citing the
  commit (§ Step 3). A blocking thread with no fix on the branch — returned to
  the caller unfixed, or held by `escalation: no-change` (§ Arguments) — gets no
  reply and stays open: a reply does not discharge a blocker. Report it under
  "Left open, unfixed".
- **False premise** — reply with the evidence and resolve.
- **Deferred** — return the follow-up to the caller, never a tracker commit on
  this PR (`fx-review` Step 5).
- **Any settled thread where `fx-review` Step 6 applies** — a false premise,
  `immaterial` or `deferred` — has its review-rule entry cited in the reply where
  the caller annotated it `review rule in <sha>`. Otherwise the entry is landed by
  the caller's batched fix when coordinator-owned (Step 3), or by the standalone
  implementer — except under `escalation: no-change (in force)` (§ Arguments),
  where nothing lands it and no implementer is spawned: reply without citing a
  rule and report the entry as held.

Re-query and confirm `isResolved` for every thread you settled. Code changed but a
thread left open is unfinished work; a blocking thread left open without its fix
is the reported state above, not that.

**A finding with no thread** — a CodeRabbit review-body item (`references/coderabbit.md`)
— has nothing to reply to or resolve: record its disposition, and for a fixed one
the commit, under "Findings with no thread" in the report.

**Re-count after settling, and say what the count covers.** The roster is
whatever the query below selects by author login — the § Supported Reviewers
table's three —
so a clean result means *those* reviewers are settled. It is not evidence about a
further automated reviewer a repo has configured, whose threads this skill never
categorised. Those still gate the merge, and the caller settles them by hand
(`[SKILLS_DIR]/dev/references/scope-contract.md` § Injecting the brief into
reviews). Reporting a bare "0 unresolved" hands the caller a merge gate it has not
actually verified.

```bash
# Replace OWNER, REPO, PR_NUMBER with actual values (GraphQL body — no shell expansion here)
# $endCursor is declared and left unbound on purpose: --paginate supplies it.
gh api graphql --paginate --slurp -f query='
query($endCursor: String) {
  repository(owner: "OWNER", name: "REPO") {
    pullRequest(number: PR_NUMBER) {
      reviewThreads(first: 100, after: $endCursor) {
        totalCount
        pageInfo { hasNextPage endCursor }
        nodes {
          isResolved
          comments(first: 1) {
            nodes {
              author { login }
            }
          }
        }
      }
    }
  }
}'
```

**Run it under the fail-closed checks before reading the gate off it**
(`[SKILLS_DIR]/github/references/graphql-patterns.md` § Pagination Pattern, which
carries the executable version). `gh` walks the cursor; flatten `nodes` across the
slurped pages into one array. Nothing reduces that call, deliberately: `gh` rejects
`--jq` under `--slurp`, and the `jq` below would consume the `pageInfo` the cursor
lives in — and this query is the merge gate, the one place a false zero converts
straight into "settled". **Accumulate, then filter, then count**, over the whole
set:

```bash
jq '[.[] | select(.isResolved == false) | .comments.nodes[0].author.login]
    | group_by(.) | map({reviewer: .[0], unresolved: length})
    | map(select(.reviewer
          | IN("copilot-pull-request-reviewer", "copilot-pull-request-reviewer[bot]",
               "coderabbitai", "coderabbitai[bot]",
               "codecov", "codecov[bot]", "codecov-commenter")))' <<< "$ALL_THREADS"
```

Run that once, never per page: a per-page `group_by` splits one reviewer's threads
across pages and reports each slice as that reviewer's total, and an empty array
from a single page is exactly what a truncated read looks like.

The filter is the § Supported Reviewers table — human threads, which `github`
forbids you to touch, are excluded so one open human comment cannot make the gate
permanently unsatisfiable. An empty array over the **fully paginated** set means
the reviewers this skill categorised have no open feedback — not that the PR has
none. If threads remain, report which reviewers still have open feedback.

## Step 5: Report and return

Classify each source by its reference's **§ State on head** and report it — its
dispositions, what this round pushed, and the **next action the caller owns** —
then return. Do not wait, nudge or re-request anything to improve a state: the
state as it stands is the answer, and the caller's loop acts on it.

| Condition on the head | Next action in the report | The caller step that acts |
|---|---|---|
| This round pushed `<sha>` | "re-request / re-wait on `<sha>`" for every source with head evidence: Copilot nudge and wait, CodeRabbit wait, CI wait — on a draft, the last two once the PR is ready for review | `dev` 6.3 per-reviewer step 4 and Step 7; `fx-review` → `references/copilot.md` Step 5; `fx-review` → `references/coderabbit.md` Step 3 |
| Copilot absent, stale or `configured, no report on head` | "request and wait for Copilot on `<sha>`" — Copilot review is mandatory | `fx-review` → `references/copilot.md` Steps 1–2; `dev` 6.3 |
| Copilot's newest head review was not clean — opened threads, Changes recommended, or an unrecognised headline not judged clean per `references/copilot.md` Step 2b (no push) | "re-request Copilot on `<sha>` after review `<id>`" — or, under `escalation: no-change` (§ Arguments), "report the escalation, gate unmet, no re-request" | `fx-review` → `references/copilot.md` Step 5 |
| CodeRabbit check pending, or `configured, no report on head` | "wait on CodeRabbit for `<sha>`" | `fx-review` → `references/coderabbit.md` Step 1; `dev` 6.3 |
| CodeRabbit `skipped, not reviewed`, zero unresolved CodeRabbit threads | none on a ready PR; on a draft: "wait on CodeRabbit for `<sha>` once the PR is ready for review" | `fx-review` → `references/coderabbit.md` Step 1 |
| CI `configured, no report on head` (checks pending, or draft results) | "wait on CI for `<sha>`" | `dev` 7.1 |
| CI `configured, no report on head` (PR is a draft) | "wait on CI for `<sha>` once the PR is ready for review" | `dev` 7.1, its `ERROR` row |
| Codecov `configured, no report on head` | after a `TERMINAL_*` CI verdict: "re-run the CI wait once for `<sha>`, then re-invoke with `codecov`"; on a head with no CI (a `NOT_CONFIGURED` the caller did not clear): the "did not report on head" hand-back at once | `dev` 7.2 |
| A reference's hand-back | "hand-back: `<reason>`" — the user's decision | the caller, then the user |

**Under `escalation: no-change` (§ Arguments), no row requests, re-requests or
waits on a reviewer.** Each Copilot and CodeRabbit next action above becomes
"report the escalation, gate unmet, no re-request" (`[SKILLS_DIR]/dev/references/scope-contract.md` § Convergence); the CI and
Codecov rows, which wait on no reviewer, are unchanged.

**Standalone** — the user invoked this skill — end with that list addressed to
the user: what to re-request or re-wait, and on which SHA. No loop follows.

**Zero open threads is not a clean Copilot state unless a Copilot review covers
the head** (`references/copilot.md` § State on head) — report it as not reviewed
on this head, with its next action. Nor is it clean while the newest head review
opened threads, was Changes recommended, or had an unrecognised headline not
judged clean (`fx-review` → `references/copilot.md` Step 2b): report that as a
re-review due after that review.

## Output Format

```
## PR #123 Feedback Summary — head <sha>

### Detection
- copilot: present (head review; 2 unresolved threads) | clean on head <sha> | configured, no report on head <sha> | stale: last seen on <sha> | absent | not requested
- coderabbit: present (head check <state>; 3 unresolved threads) | clean on head <sha> | skipped, not reviewed | configured, no report on head <sha> | not configured | stale | absent | not requested
- codecov: present (head: patch 65%, threshold 80% from codecov.yml) | configured, no report on head <sha> (last seen on <sha>) | not configured | stale | absent | not requested
- ci: present (2 failed checks) | clean on head <sha> | configured, no report on head <sha> (checks pending) | not configured | absent | not requested
- Failing checks owned by another source: <check> → <source> (<present | not requested>) | none
- Uncategorised automated reviewers: <name>: <n> unresolved — no reference here (or "none seen")

### Loaded references
- references/copilot.md, references/ci.md

### Resolution
- Threads settled: <n> (<count per disposition>)
- Findings with no thread: <source>: <item> — <disposition> | none
- Returned to the caller for its batched fix: <blocking set | none>
- Left open, unfixed: <thread id — returned unfixed | held by the escalation> | none
- Reported, not fixed: <flaky / infrastructure / untestable | none>
- Pushed: <sha> | nothing pushed (coordinator-owned, no blocking finding, or `escalation: no-change (in force)`)
- Handed back: <source>: <the reference's hand-back reason> | none
- Proposed review rules: <rule text | none>
- Held under the escalation, not written: <rule text | none>

### Next — owned by the caller (§ Step 5); this skill did none of it
- <source>: re-request / re-wait on <sha> — <caller step> | report the escalation, gate unmet, no re-request | none

### Final Status
- Settled sources: <list> (no other reviewer categorised)
- Not reviewed on this head: <source>: stale, last seen on <sha> | handed back — <reason> | none
- Left for the caller: <uncategorised reviewer>: <n> threads still gating the merge (settle by hand)
```

Keep the last two lines even when there is nothing to report — write "none seen"
and "nothing left for the caller". Dropping the line makes its absence
indistinguishable from a run that never looked, which is the state the caller
would read as full coverage.

## Success Criteria

1. Every source detected under Step 1's two-kind presence definition and reported
   in one of its states; every requested source's reference loaded and its
   § Configured check run, and an unrequested source's only when present (plus
   Copilot's on an unscoped run). No requested source reported absent.
2. Every in-scope thread from a categorised reviewer triaged, replied to and
   resolved — every author matched exactly against § Supported Reviewers' logins,
   Copilot never on the bare `Copilot`. Suppressed comments open no thread and are not part of this
   (`fx-review` → `references/copilot.md` **D4**). A blocking thread with no fix
   on the branch is the exception: left open, unreplied, and reported (§ Step 4).
3. Coordinator-owned: nothing edited, committed or pushed here; the blocking set
   returned. Standalone: one implementer, one push. Under
   `escalation: no-change`, no blocking fix: `(fired)` pushes only that round's
   review-rule entries, or nothing when it has none, `(in force)` pushes nothing (§ Step 3).
4. One round: no waiter run, no nudge, no re-request, no second detection pass;
   the report names every next action with its SHA and the caller step that owns
   it.
5. The report names which reviewers the verdict covers.

## Error Handling

- If no PR found: ask the user for the PR number.
- If a fix or settle step fails: report which source's feedback remains open.
- If API errors: retry once with proper auth context. A read that still fails is a
  hand-back naming the read — never a zero, an empty list or another cycle.
- If a thread comes from an automated reviewer with no § Supported Reviewers row:
  this is not an error to work around and not a reason to improvise a reference.
  Report the reviewer and its open threads as uncategorised and hand them back to
  the caller, which settles them by hand
  (`[SKILLS_DIR]/dev/references/scope-contract.md` § Injecting the brief into
  reviews). Never report the PR as settled on their behalf.
