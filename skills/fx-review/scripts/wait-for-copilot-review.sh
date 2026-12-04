#!/usr/bin/env bash
# wait-for-copilot-review.sh
# Waits until GitHub Copilot has submitted a review of the PR's CURRENT head commit.
#
# Usage: ./wait-for-copilot-review.sh <PR_NUMBER> [TIMEOUT_SECONDS]
# Default timeout: 900 seconds (15 minutes), uniform across the wait scripts in this catalog.
#     Sized to cover the worst observed Copilot delivery time (12 m 42 s) in ONE run,
#     which is what retires the old "re-run up to 3 times" protocol.
# Env: COPILOT_WAIT_DEBUG=1  echo the raw review-request POST response
#      COPILOT_AFTER_REVIEW_ID=<id>  count only a Copilot review of the head whose
#          id is greater than <id>. Set it to the REVIEW_ID of a review that was not
#          clean when re-requesting on an UNCHANGED head: without it, the review
#          already on the head satisfies the wait at once and nothing new is read.
#
# ⛔ RUN THIS IN THE BACKGROUND (`run_in_background: true`), redirecting stdout and
#    stderr to a log file. The Bash tool caps a FOREGROUND `timeout` at 600 000 ms
#    by default, which is BELOW this script's budget. A foreground call that hits
#    that cap is moved to the background, or stopped where backgrounding is
#    disabled (older Claude Code versions killed it); either way the call returns
#    without its STATUS line, which lands, if at all, in output the caller is not
#    reading. A missing STATUS line is exactly what made the old re-run protocol
#    unreachable. Backgrounded processes are not subject to that cap, which is
#    why the budget can now exceed it.
#    Headless sessions are the one exception — nothing can wake the caller there,
#    so it runs this in the FOREGROUND with TIMEOUT_SECONDS below that cap and
#    relaunches on PENDING (dev/references/host-adapters.md § Headless sessions).
#
# The timeout is measured against the WALL CLOCK (bash `SECONDS`), not against
# accumulated `sleep` time. Each poll also spends 2+ network round-trips, so
# counting only sleeps understated real elapsed time by 40-110 s over a full run.
#
# ─────────────────────────────────────────────────────────────────────────────
# STATUS PROTOCOL (shared by every wait script in this catalog)
#
# The LAST line of stdout is always `STATUS=<state>`, and the exit code mirrors it.
# Read the STATUS line; it is the primary signal.
#
#   STATUS=TERMINAL_PASS   exit 0  The newest Copilot review of the current head is
#                                  clean: it opened no threads, its verdict is
#                                  "Approval recommended" or "Needs a closer
#                                  look", and no Copilot thread is unresolved.
#   STATUS=TERMINAL_FAIL   exit 1  The newest review of the current head is not
#                                  clean — threads open or opened, verdict
#                                  "Changes recommended", no recognised headline
#                                  (VERDICT=none: read the body and judge it), or
#                                  a count or verdict that could not be read
#                                  (never a pass). Settle
#                                  its findings, then re-request: a push re-scopes
#                                  the wait by itself; on an unchanged head re-run
#                                  with COPILOT_AFTER_REVIEW_ID=<REVIEW_ID>. Do not
#                                  re-run on the same review for a better answer.
#   STATUS=PENDING         exit 2  No review of the current head arrived within the
#                                  budget. NOT a failure and NOT evidence anything
#                                  is wrong: observed delivery ranges from 85 s to
#                                  12 m 42 s, and the ruleset that auto-requests a
#                                  review fires on some pushes and not others.
#                                  Re-running is safe and is the correct response.
#                                  NEVER grounds to conclude the code is clean.
#   STATUS=NOT_CONFIGURED  exit 3  NEVER RETURNED by this script. Whether Copilot is
#                                  "configured" has no answerable form — the only
#                                  signal that would express it, `requested_reviewers`,
#                                  does not work at all (D1/D3). Callers MUST NOT
#                                  branch on it here, and MUST NOT reinstate any
#                                  "request again, then re-run" recovery keyed to it.
#   STATUS=ERROR           exit 4  Bad arguments, `gh` too old, repo or PR head
#                                  unresolvable. The wait never started.
#
# On a settled review, stdout also carries machine-readable
#     REVIEWED_COMMIT_ID=<sha>
#     PR_HEAD_SHA=<sha|unknown>     the last head read, taken after the gate reads
#     REVIEW_ID=<id>                the newest Copilot review of the head — the one judged
#     VERDICT=approval|closer-look|changes|none|unknown
#     SUPPRESSED_COMMENTS=1|0|unknown
#     OPENED_THREADS=<n|unknown>    threads that review opened, resolved or not
#     UNRESOLVED_THREADS=<n|unknown>
# so the caller can re-verify the match itself rather than trusting this script's
# word for it. The SHA pair is the line that gates: a review of a superseded commit
# is not coverage. `SUPPRESSED_COMMENTS` is INFORMATIONAL ONLY (D4): `1` means a
# `Suppressed comments` block is present, `0` means the fetch succeeded and found
# none, `unknown` means the fetch FAILED so this script cannot say (D5). None of the
# three withholds the gate, and a caller should not re-run merely to turn `unknown`
# into a number.
#
#
# BUDGET GUARANTEE: every API call is wrapped by `timeout`. Reads taken while
# WAITING are capped by the budget REMAINING, so none can outlive the deadline.
# Reads taken AFTER a verdict is decided (reporting, not waiting) are capped by
# DIAGNOSTIC_BUDGET, so STATUS can land up to that many seconds past TIMEOUT —
# a bounded, deliberate tail rather than an open-ended one.
#
# STATUS reflects the NEWEST review of the head: its verdict headline, the threads it
# opened, and every unresolved Copilot thread. It once reflected the thread count
# alone, so a "Changes recommended" review whose threads were all reply-resolved
# reported TERMINAL_PASS — and a PR converged on a review that was never clean.
# Only `approval` and `closer-look` can pass. VERDICT=none (fetched, no recognised
# headline) and `unknown` (fetch failed) both fail closed: an unrecognised headline
# is not a clean one. Every read the gate uses follows every page, and the newest
# review id is re-read just before the verdict, so a review that lands while an
# older one is being judged is judged instead.
#
# ─────────────────────────────────────────────────────────────────────────────
# KNOWN GITHUB API BEHAVIOUR (empirically confirmed — do not "fix" these back)
#
# D1. The review request is inert as an evidence source.
#     POST /repos/{owner}/{repo}/pulls/{n}/requested_reviewers with the Copilot
#     bot returns 200 with `requested_reviewers: []` — observed 7 times out of 7.
#     A follow-up GET is empty too. The POST is still worth issuing, because the
#     timeline sometimes does record a `review_requested` event and a review
#     arrives minutes later — but its response and `requested_reviewers` are
#     NEVER evidence of anything. Nothing below branches on them.
#
# D2. The GraphQL fallback cannot work. `requestReviews` rejects the bot outright:
#       Could not resolve to User node with the global id of 'BOT_kgDOCnlnWA'
#     `userIds` does not accept Bot nodes. There is no GraphQL path for requesting
#     a Copilot review; do not add one back as a "fallback".
#
# D3. Readiness must NOT be keyed on `requested_reviewers`. A previous version of
#     this script gated the poll on it and therefore reported "no Copilot review
#     requested" against reviews that were genuinely delivered — on one
#     PR it would have done so at every point in a 12 m 42 s window INCLUDING
#     after the review landed. On a repo with no auto-request ruleset the
#     documented recovery ("go request one, then re-run") looped forever, because
#     the request itself is a no-op (D1).
#
#     THE ONLY SOUND READINESS SIGNAL, and the one used below: poll
#     GET /repos/{owner}/{repo}/pulls/{n}/reviews for a review whose `commit_id`
#     equals the PR's current `headRefOid`. Nothing has to be "requested" for that
#     to be true, and nothing being there yet does not mean nothing was requested.
#
# D4. A suppressed-comments block is INFORMATIONAL, not a gate. Copilot review
#     bodies can say "generated no new comments" while carrying a
#       <details><summary>Suppressed comments (N)</summary>
#     block. Those items open NO review thread — Copilot itself judged them not
#     worth raising as one — and they are overwhelmingly wording, casing, and
#     comment-phrasing nits. Acting on them is expensive, because every push
#     re-opens the review gate and costs another full wait cycle. The default is
#     to IGNORE them; a caller acts only on something absolutely dire. This script
#     still flags the block and emits `SUPPRESSED_COMMENTS=1|0|unknown`, because
#     knowing is free — but the flag never withholds the gate.
#
#     The check spans EVERY review of the target commit, not just the newest one.
#     Two reviews of one commit are routine (this script nudges on every head
#     move, and the skill re-runs it up to 3 times), and an older body of the
#     same commit is still context for the caller. The VERDICT, by contrast, is
#     read from the newest review alone (REVIEW_ID) — the one the gate judges.
#
#     What DOES decide the outcome is the NEWEST review's VERDICT HEADLINE:
#       "Approval recommended" / "Needs a closer look" -> pass, if it opened no
#                                                        threads and none is open
#       "Changes recommended"                          -> never passes: settle it,
#                                                        then re-request until a
#                                                        newer review is clean
#       no recognised headline (VERDICT=none)          -> never passes: read the
#                                                        body and judge it
#
# D5. The suppressed-comments check has THREE outcomes, and a failed fetch is not 0.
#     `review_bodies` used to end in `|| true`, so a transient `gh api` error
#     produced an empty string, the `Suppressed comments` grep matched nothing, and
#     the script printed SUPPRESSED_COMMENTS=0 plus "(review has an empty body)" —
#     reporting a result for a check that never ran. Keep the three states honest:
#     1 = block present, 0 = fetch succeeded and no block, `unknown` = fetch
#     FAILED. Distinguish the last two by `gh`'s EXIT STATUS, never by empty
#     output — a Copilot review with a genuinely empty body is legal and observed,
#     so "empty" and "unfetched" are different facts that look identical on stdout.
#     None of the three blocks the gate (D4); the distinction exists so the output
#     says what it knows rather than guessing.
#
# HEAD-SHA AWARENESS (do not remove):
#     Copilot does NOT re-review automatically when new commits are pushed unless
#     the repo ruleset enables "review new pushes". A version of this script that
#     matched *any* Copilot review on the PR exited 0 immediately after a fix was
#     pushed, reporting a review of the PREVIOUS commit as coverage for the new
#     one. Every check below is scoped to the current head SHA, the head is
#     re-read on every poll, a match is re-confirmed against a fresh head read
#     before it is judged, and the head is read once more after every verdict and
#     thread read: PR_HEAD_SHA is that last read, and a head that moved (or could
#     not be read) by then fails closed rather than passing on the old commit.
#
#     That re-confirmation FAILS CLOSED. `current_head_sha` swallows errors and
#     returns empty on a failed API read, so empty means "unknown", never
#     "unchanged". An earlier version treated empty as confirmation and could
#     print a superseded SHA as both REVIEWED_COMMIT_ID and PR_HEAD_SHA — making
#     the caller's mandated equality check pass on a stale review. A SHA pair is
#     now emitted ONLY from a head read that actually succeeded.
# ─────────────────────────────────────────────────────────────────────────────

set -euo pipefail

MIN_GH_VERSION="2.50.0"

# Uniform across the wait scripts in this catalog, and sized to cover the worst observed
# delivery time (12 m 42 s) in a single run. This EXCEEDS the Bash tool's 600 s
# foreground cap on purpose — the script must be backgrounded (see header).
DEFAULT_TIMEOUT=900

# Hard cap on the ONE diagnostic read taken after the deadline (see
# latest_review_commit). STATUS may therefore be emitted up to this many seconds
# after TIMEOUT — bounded and documented, rather than open-ended.
DIAGNOSTIC_BUDGET=10

PR_NUMBER="${1:-}"
TIMEOUT="${2:-$DEFAULT_TIMEOUT}"
POLL_INTERVAL=15

# Emit the trailing STATUS line and exit with the matching code. Every exit path in
# this script goes through here so the contract can never be partially honoured.
# NOT_CONFIGURED is intentionally unreachable here — see the header (D1/D3).
STATUS_EMITTED=0

# Write the STATUS line, and report whether it actually got out.
#
# stdout can fail — the redirected log's filesystem fills, or its FD errors. Falling
# back to stderr is worth trying because every documented launch redirects `2>&1`
# into the same log, so the line still reaches the caller. Exactly one of the two
# writes can succeed, so the log never carries a duplicate STATUS line.
emit_status() {
    echo "STATUS=$1" && return 0
    echo "STATUS=$1" >&2 && return 0
    return 1
}

# STRUCTURAL GUARANTEE: never exit without a STATUS line. `set -e` can abort at any
# unchecked command, and an abort that printed no STATUS would leave the caller with
# nothing to branch on — the exact failure mode the protocol exists to remove. This
# trap turns any such abort into a well-formed ERROR.
trap 'if (( STATUS_EMITTED == 0 )); then emit_status ERROR; exit 4; fi' EXIT

finish() {
    local status="$1"
    # Mark it emitted ONLY after the write succeeded. Setting the flag first would
    # make a failed write look like a delivered STATUS and suppress the trap's
    # fallback — leaving the caller with no status line at all, which is precisely
    # what this protocol exists to prevent.
    if emit_status "$status"; then STATUS_EMITTED=1; fi
    case "$status" in
        TERMINAL_PASS)   exit 0 ;;
        TERMINAL_FAIL)   exit 1 ;;
        PENDING)         exit 2 ;;
        NOT_CONFIGURED)  exit 3 ;;
        *)               exit 4 ;;
    esac
}

if [[ -z "$PR_NUMBER" ]]; then
    echo "Usage: $0 <PR_NUMBER> [TIMEOUT_SECONDS]" >&2
    finish ERROR
fi

if [[ ! "$PR_NUMBER" =~ ^[1-9][0-9]*$ ]]; then
    echo "Error: PR_NUMBER must be a positive integer (got: '$PR_NUMBER')" >&2
    finish ERROR
fi

if [[ ! "$TIMEOUT" =~ ^[0-9]+$ ]]; then
    echo "Error: TIMEOUT_SECONDS must be a non-negative integer (got: '$TIMEOUT')" >&2
    finish ERROR
fi

# The baseline is interpolated into a jq filter, so anything but a positive integer
# is refused rather than passed through. Unset means 0: every review of the head counts.
AFTER_REVIEW_ID="${COPILOT_AFTER_REVIEW_ID:-}"
if [[ -n "$AFTER_REVIEW_ID" && ! "$AFTER_REVIEW_ID" =~ ^[1-9][0-9]*$ ]]; then
    echo "Error: COPILOT_AFTER_REVIEW_ID must be a positive integer (got: '$AFTER_REVIEW_ID')" >&2
    finish ERROR
fi
AFTER_REVIEW_ID="${AFTER_REVIEW_ID:-0}"

# A zero (or already-exhausted) budget is NOT a failure — the caller asked for no
# wait, so nothing could be observed. Report that honestly as PENDING rather than
# ERROR, which claims something went wrong. Doing this before any API call is also
# what keeps the "no read outlives the budget" guarantee true at TIMEOUT=0.
if (( TIMEOUT == 0 )); then
    echo "Budget is 0s — no wait performed and nothing observed."
    echo "This is NOT a verdict. Re-run with a budget to actually wait."
    finish PENDING
fi

# ─── START THE WALL CLOCK ────────────────────────────────────────────────────
# Started HERE, before ANY API call — preflight included. `SECONDS` counts from
# shell start, so a reset placed later left the preflight calls outside the budget
# entirely: with a short caller timeout the script could spend longer on preflight
# than the whole budget allowed before it even began waiting. One clock, started
# before the first network byte, bounds the entire run.
SECONDS=0

# ─── Budget enforcement for API calls ────────────────────────────────────────
# Deadline CHECKS only stop the next poll from STARTING; they do nothing about a
# request already in flight. A hung `gh` call started one second before the
# deadline delays STATUS indefinitely, defeating the advertised wall-clock bound.
# Every API call is therefore wrapped by one of two caps:
#
#   wait_cap  — reads taken while WAITING. Capped by the budget REMAINING, so no
#               read can outlive the deadline.
#   DIAGNOSTIC_BUDGET — reads taken AFTER a verdict is decided (reporting, not
#               waiting). STATUS can land up to this many seconds past TIMEOUT;
#               that tail is bounded and deliberate.
#
# ⚠️ `timeout 0 CMD` DISABLES the timeout in coreutils — it does not expire
# immediately. A zero cap must SKIP the call, never be passed to `timeout`.
wait_cap() {
    local r=$(( TIMEOUT - SECONDS ))
    if (( r < 0 )); then r=0; fi
    printf '%s' "$r"
}

budget_exhausted() {
    (( $(wait_cap) <= 0 ))
}

# The post-deadline diagnostic tail is ONE allowance shared by every reporting read,
# not a fresh allowance per call. `report_terminal` makes several API calls; giving each
# its own DIAGNOSTIC_BUDGET would multiply the documented tail, which
# is a wall-clock guarantee the header states and would not keep. Arm the deadline
# once via `arm_diagnostic_budget`, then cap each read by what is left of it.
DIAGNOSTIC_DEADLINE=0

arm_diagnostic_budget() {
    DIAGNOSTIC_DEADLINE=$(( SECONDS + DIAGNOSTIC_BUDGET ))
}

diag_cap() {
    local r=$(( DIAGNOSTIC_DEADLINE - SECONDS ))
    if (( r < 0 )); then r=0; fi
    printf '%s' "$r"
}


# Verify gh version meets minimum requirement (--json flag on pr view requires 2.50+)
gh_version=$(gh --version | head -1 | grep -oP '\d+\.\d+\.\d+' || echo "0.0.0")
if ! printf '%s\n' "$MIN_GH_VERSION" "$gh_version" | sort -V | head -1 | grep -q "^${MIN_GH_VERSION}$"; then
    echo "Error: gh CLI version $gh_version is too old. Minimum required: $MIN_GH_VERSION" >&2
    echo "Ask the user to upgrade gh with their own package manager, pinned to a specific version." >&2
    finish ERROR
fi

# Copilot bot identifiers vary by API:
#   REST /reviews:            user.login = "copilot-pull-request-reviewer[bot]"
#   gh pr view --json:        author.login = "copilot-pull-request-reviewer"
#   REST /pulls/N/comments:   user.login = "Copilot" — never matched here; the
#                             opened-thread count selects by review id instead.
#   REST requested_reviewers: login = "Copilot" — but it is always empty (D1),
#                             so this script never reads it.
# Matched exactly, both forms — a prefix test also claims any login that merely
# begins with it.
COPILOT_LOGIN="copilot-pull-request-reviewer"


# Get repo owner/name for REST API calls
# `timeout` exits 124 when it KILLS the command. That is a budget expiry, not a
# substantive failure — reporting it as ERROR would state "gh is not authenticated"
# or "could not determine repository" about a working setup, which is a false claim
# a reader would act on. Budget expiry is PENDING: we observed nothing either way.
preflight_cap=$(wait_cap)
if (( preflight_cap <= 0 )); then
    echo "Budget expired during preflight — nothing was observed."
    finish PENDING
fi
preflight_rc=0
REPO_NWO=$(timeout "$preflight_cap" gh repo view --json nameWithOwner --jq '.nameWithOwner' 2>/dev/null) || preflight_rc=$?
if (( preflight_rc == 124 )); then
    echo "Budget expired while resolving the repository — nothing was observed."
    finish PENDING
fi
if [[ -z "$REPO_NWO" ]]; then
    echo "Error: Could not determine repository" >&2
    finish ERROR
fi

echo "Checking PR #${PR_NUMBER} for a Copilot review of its current head..."
if (( AFTER_REVIEW_ID > 0 )); then
    echo "Counting only reviews newer than ${AFTER_REVIEW_ID} (COPILOT_AFTER_REVIEW_ID)."
fi

# The commit a review must cover to count. Re-read on every poll, so a push that
# lands mid-wait moves the target instead of being satisfied by a stale review.
#
# RETURN CODES follow the shared helper contract: 0 = read succeeded (stdout is the
# SHA), 2 = BUDGET EXPIRED, 1 = the read genuinely FAILED. An EMPTY stdout on a 0
# return still means unknown — never "the head is unchanged" — so callers must keep
# failing closed on it. Collapsing all three into "empty" is what let a budget
# expiry be reported as a broken setup.
#
# The optional argument names the cap: `wait_cap` while waiting (default), `diag_cap`
# for the final head re-read report_terminal takes after the wait is over.
current_head_sha() {
    # Cap computed ONCE and zero rejected before use — see the budget block above.
    local capfn="${1:-wait_cap}" cap rc=0 out; cap=$("$capfn")
    if (( cap <= 0 )); then return 2; fi
    out=$(timeout "$cap" gh pr view "$PR_NUMBER" --json headRefOid --jq '.headRefOid' 2>/dev/null) || rc=$?
    if (( rc == 124 )); then return 2; fi
    if (( rc != 0 )); then return 1; fi
    printf '%s' "$out"
}

# THE readiness signal (D3). REST /reviews rather than `gh pr view --json reviews`
# because only REST exposes `commit_id` — without it there is no way to tell a
# review of this push from a review of the last one.
#
# Prints "<id> <state>" for the NEWEST Copilot review of the commit whose id is above
# the AFTER_REVIEW_ID baseline: that review is the one the gate judges, because a
# re-request on an unchanged head adds a second review of the same commit and only
# the newer one says whether the settled feedback came back clean. Every page is
# read and shape-checked by read_reviews, and the maximum is taken over all of them.
#
# RETURNS NON-ZERO WHEN THE READ FAILED, and empty-with-zero when the read
# succeeded and found nothing. Those are different facts that look identical on
# stdout: without the distinction, an API error is indistinguishable from "no
# review yet", so a run whose every poll failed would report PENDING as though it
# had genuinely watched for a review. Callers MUST branch on the status.
#
# The optional second argument names the cap: `wait_cap` while waiting (default),
# `diag_cap` for the re-read report_terminal takes after the wait is over.
check_review_submitted() {
    local sha="$1" capfn="${2:-wait_cap}" rc=0 pages out
    pages=$(read_reviews "$capfn") || rc=$?
    if (( rc != 0 )); then return "$rc"; fi
    out=$(jq -r --arg sha "$sha" --arg login "$COPILOT_LOGIN" --argjson after "$AFTER_REVIEW_ID" \
        '.[][] | select(.user != null and (.user.login | IN($login, $login + "[bot]")))
         | select(.commit_id == $sha and .id > $after) | "\(.id) \(.state // "UNKNOWN")"' \
        <<< "$pages" 2>/dev/null) || return 1
    if [[ -n "$out" ]]; then
        printf '%s\n' "$out" | sort -n -k1,1 | tail -n 1
    fi
}

# Every page of the PR's reviews, slurped, printed only when EVERY element has the
# shape the reads above and below rely on: an object with a numeric `id`, a string
# `commit_id`, and a `user` that is null (a deleted account, never Copilot) or an
# object with a string `login`. A malformed element is a FAILED read, never "no
# match": `[{}]` would otherwise filter to nothing and read as "no review yet".
# Returns 2 when the budget is spent or the call timed out, 1 on any other failure.
read_reviews() {
    local capfn="${1:-wait_cap}" cap rc=0 pages
    cap=$("$capfn")
    if (( cap <= 0 )); then return 2; fi
    pages=$(timeout "$cap" gh api --paginate --slurp "/repos/${REPO_NWO}/pulls/${PR_NUMBER}/reviews?per_page=100" \
        2>/dev/null) || rc=$?
    if (( rc == 124 )); then return 2; fi
    if (( rc != 0 )); then return 1; fi
    if ! jq -e 'type == "array" and all(.[]; type == "array" and all(.[];
            type == "object" and (.id | type) == "number" and (.commit_id | type) == "string"
            and (.user == null or ((.user | type) == "object" and (.user.login | type) == "string"))))' \
            <<< "$pages" > /dev/null 2>&1; then
        echo "  Reviews read returned an unexpected shape." >&2
        return 1
    fi
    printf '%s\n' "$pages"
}

# The bodies of ALL Copilot reviews of a specific commit, concatenated — printed as
# context and scanned for a suppressed block (D4). The gate's verdict does NOT come
# from here: review_verdict reads the newest review alone.
#
# REPORTS HONESTLY (D5). Deliberately carries NO `|| true` and NO `2>/dev/null`:
#   * the EXIT STATUS is the only sound signal of whether the fetch happened, and
#     `|| true` destroyed it — a transient API error became an empty string and
#     the script printed SUPPRESSED_COMMENTS=0 for a check that never ran;
#   * stderr is left attached so the failure is visible in the caller's output.
# Callers MUST branch on the exit status (`if bodies=$(review_bodies ...)`), never
# on whether the output is empty: an empty body is a LEGAL, observed Copilot
# result, so emptiness cannot distinguish "no findings" from "never fetched".
review_bodies() {
    local sha="$1" pages
    # Every page, joined once: `--jq` would run per page, so the judged review's body
    # could sit on a page it never joins. A failed or malformed read fails here.
    pages=$(read_reviews diag_cap) || return 1
    jq -r --arg sha "$sha" --arg login "$COPILOT_LOGIN" \
        '[.[][] | select(.user != null and (.user.login | IN($login, $login + "[bot]"))) | select(.commit_id == $sha) | .body // ""] | join("\n\n----- (next Copilot review of this same commit) -----\n\n")' \
        <<< "$pages"
}

# The verdict of ONE review — the newest of the head, the one the gate judges — read
# from the first markdown heading that carries a known headline. Prints
# approval | closer-look | changes, or `none` when the body was fetched and has no
# recognised headline. A FAILED fetch prints `unknown`, decided by exit status as in
# D5: an empty body is legal and must not be mistaken for an unread one.
review_verdict() {
    local id="$1" cap body line
    cap=$(diag_cap)
    if (( cap <= 0 )); then echo "unknown"; return; fi
    if ! body=$(timeout "$cap" gh api "/repos/${REPO_NWO}/pulls/${PR_NUMBER}/reviews/${id}" --jq '.body // ""'); then
        echo "unknown"
        return
    fi
    # A here-string, not a pipe: under pipefail a long body cut off by `grep -m1`
    # would fail the producer and read as "no headline".
    line=$(grep -m1 -iE '^#{1,6} .*(approval recommended|needs a closer look|changes recommended)' <<< "$body") || line=""
    case "${line,,}" in
        *"approval recommended"*) echo "approval" ;;
        *"needs a closer look"*)  echo "closer-look" ;;
        *"changes recommended"*)  echo "changes" ;;
        *)                        echo "none" ;;
    esac
}

# Threads ONE review opened — resolved or not. Resolving a thread by reply leaves the
# unresolved count at 0 while the review that opened it was never clean, so this count,
# not the unresolved one, is what says the newest review found nothing. Every page,
# slurped and counted once. FAILS CLOSED like count_copilot_threads: a failed page
# (gh exits non-zero) or a body that is not an array of comment arrays is `unknown`,
# and so is any comment that is not an object with a numeric `id`, a numeric-or-null
# `pull_request_review_id` and a numeric-or-absent `in_reply_to_id`.
opened_thread_count() {
    local id="$1" cap pages out
    cap=$(diag_cap)
    if (( cap <= 0 )); then echo "unknown"; return; fi
    if ! pages=$(timeout "$cap" gh api --paginate --slurp "/repos/${REPO_NWO}/pulls/${PR_NUMBER}/comments?per_page=100" 2>/dev/null); then
        echo "unknown"
        return
    fi
    if ! out=$(jq -er --argjson id "$id" \
        'if type == "array" and length > 0 and all(.[]; type == "array" and all(.[];
                type == "object" and (.id | type) == "number"
                and ((.pull_request_review_id | type) | IN("number", "null"))
                and ((.in_reply_to_id | type) | IN("number", "null"))))
         then [.[][] | select(.pull_request_review_id == $id and .in_reply_to_id == null)] | length
         else error("not an array of comment pages") end' <<< "$pages" 2>/dev/null) \
        || ! [[ "$out" =~ ^[0-9]+$ ]]; then
        echo "  Opened-thread read for review ${id} returned an unexpected shape." >&2
        echo "unknown"
        return
    fi
    echo "$out"
}

# The commit of the newest Copilot review of ANY commit. Diagnostic only — used to
# explain a timeout ("Copilot reviewed this PR, but not this code" reads very
# differently from "Copilot has never looked at this PR"). Never a success signal.
#
# Also carries no `|| true` (D5): with one, a failed read returned empty and the
# timeout path below stated "Copilot has never submitted a review on this PR" as
# fact — an assertion about the PR derived from an API error. Empty output now means
# "the read succeeded and there are no Copilot reviews"; a non-zero status means
# "unknown", and the caller says so instead of guessing.
#
# HARD-BOUNDED by DIAGNOSTIC_BUDGET, because its only caller runs after the wait
# deadline has already passed. An unbounded read there would let a stuck request
# push the run arbitrarily past its advertised budget and delay the STATUS line.
# `timeout` exiting non-zero lands in the caller's "read failed" branch, which
# already says the answer is UNKNOWN — the correct thing to say.
latest_review_commit() {
    local pages
    # Every page, newest by id — `--jq` with `last` would pick per page.
    pages=$(read_reviews diag_cap) || return 1
    jq -r --arg login "$COPILOT_LOGIN" \
        '[.[][] | select(.user != null and (.user.login | IN($login, $login + "[bot]")))] | max_by(.id) // empty | .commit_id' \
        <<< "$pages"
}

# Best-effort nudge. See D1: the response is discarded on purpose. Issued because
# it sometimes unsticks delivery, never consulted to decide anything.
request_review_nudge() {
    local out=""
    local cap; cap=$(wait_cap)
    if (( cap <= 0 )); then return 0; fi   # nudging is pointless past the deadline
    out=$(printf '%s' '{"reviewers":["copilot-pull-request-reviewer[bot]"]}' \
        | timeout "$cap" gh api --method POST "/repos/${REPO_NWO}/pulls/${PR_NUMBER}/requested_reviewers" \
            --input - 2>&1) || true
    if [[ -n "${COPILOT_WAIT_DEBUG:-}" ]]; then
        echo "  [debug] requested_reviewers POST response: ${out}"
    fi
    echo "  Issued a Copilot review request (its response proves nothing — see D1)."
}

# Count unresolved Copilot review threads via GraphQL, across EVERY page: a thread
# past the first 100 is still open, and missing it would pass the gate. `--paginate`
# follows pageInfo.endCursor until hasNextPage is false, all inside one capped call;
# the pages are accumulated and counted once. A count of 0 alone does NOT mean the
# review was clean (D4) — the verdict and opened threads gate too.
#
# FAILS CLOSED per github → references/graphql-patterns.md § Pagination Pattern: a
# failed call, an `errors` array in any page, a body without the connection on every
# page, a node that is not an object with a boolean `isResolved` and a first comment
# whose author is null (a deleted account, not Copilot) or has a string `login`, a
# page without an object pageInfo and boolean hasNextPage, a hasNextPage true on
# the last page or false before it, pages that disagree on totalCount, or a
# flattened node count that differs from totalCount prints `unknown`.
# Any JSON is not a complete read — a partial one would count as a clean zero.
count_copilot_threads() {
    local owner repo pages result
    owner="${REPO_NWO%%/*}"
    repo="${REPO_NWO##*/}"
    local dcap; dcap=$(diag_cap)
    if (( dcap <= 0 )); then echo "unknown"; return; fi
    # $endCursor is declared and left unbound on purpose: --paginate supplies it.
    if ! pages=$(timeout "$dcap" gh api graphql --paginate --slurp -f query="
    query(\$endCursor: String) {
      repository(owner: \"$owner\", name: \"$repo\") {
        pullRequest(number: $PR_NUMBER) {
          reviewThreads(first: 100, after: \$endCursor) {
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
    }" 2>/dev/null); then
        echo "unknown"
        return
    fi
    if jq -e 'any(.[]?; type == "object" and has("errors"))' <<< "$pages" > /dev/null 2>&1; then
        echo "  Thread read returned GraphQL errors." >&2
        echo "unknown"
        return
    fi
    # Every page must carry the connection, an object pageInfo with a boolean
    # hasNextPage, and the same totalCount; only the LAST page may say there is no
    # next page. A page without pageInfo, a traversal that stopped while the server
    # still reported more, or a totalCount that changed mid-traversal (threads added
    # between pages) is not a complete read, whatever the node count says.
    if ! jq -e 'type == "array" and length > 0
            and all(.[]; (.data.repository.pullRequest.reviewThreads | type) == "object"
                     and (.data.repository.pullRequest.reviewThreads.pageInfo | type) == "object"
                     and (.data.repository.pullRequest.reviewThreads.pageInfo.hasNextPage | type) == "boolean"
                     and (.data.repository.pullRequest.reviewThreads.nodes | type) == "array"
                     and (.data.repository.pullRequest.reviewThreads.totalCount | type) == "number"
                     and all(.data.repository.pullRequest.reviewThreads.nodes[];
                         type == "object" and (.isResolved | type) == "boolean"
                         and (.comments.nodes | type) == "array" and (.comments.nodes | length) > 0
                         and (.comments.nodes[0] | type) == "object"
                         and (.comments.nodes[0].author == null
                              or (.comments.nodes[0].author.login | type) == "string")))
            and ([.[].data.repository.pullRequest.reviewThreads.totalCount] | unique | length) == 1
            and ([.[].data.repository.pullRequest.reviewThreads.pageInfo.hasNextPage]
                 | (.[:-1] | all) and last == false)' \
            <<< "$pages" > /dev/null 2>&1; then
        echo "  Thread read returned no reviewThreads pages, a malformed thread node, or pages" >&2
        echo "  that disagree (missing pageInfo, a next page after the last, a changed totalCount)." >&2
        echo "unknown"
        return
    fi
    # Count over the whole flattened set, or `short` when it is not everything the
    # server says exists (a short read or a concurrent change — re-read, never proceed).
    if ! result=$(jq -r --arg login "$COPILOT_LOGIN" \
        '[.[].data.repository.pullRequest.reviewThreads.nodes[]] as $all
         | if ($all | length) != .[0].data.repository.pullRequest.reviewThreads.totalCount then "short"
           else [$all[] | select(.isResolved == false
                  and (.comments.nodes[0].author.login | IN($login, $login + "[bot]")))] | length
           end' <<< "$pages" 2>/dev/null); then
        echo "unknown"
        return
    fi
    if [[ "$result" == "short" ]]; then
        echo "  Thread read is short of totalCount (short read or concurrent change)." >&2
    fi
    if [[ "$result" =~ ^[0-9]+$ ]]; then
        echo "$result"
    else
        echo "unknown"
    fi
}

# Report a settled review and exit via finish(). Emits the reviewed commit_id, the
# head SHA, the judged review's id, verdict and opened threads, and the
# suppressed-comments flag so the caller can verify the gate
# without trusting this script — and cannot record "gate passed" off the exit code
# alone (D4).
#
# `head_now` MUST come from a head read that succeeded. Never pass a fallback value
# here: emitting a SHA pair this script is not certain of is exactly the failure
# the caller's equality check exists to catch.
report_terminal() {
    local reviewed_sha="$1" review_id="$2" state="$3" head_now="$4"
    # The wait is over; everything below is REPORTING. Arm the one shared tail.
    arm_diagnostic_budget
    local bodies thread_count suppressed fetch_ok=1 verdict opened
    local newest newest_rc newest_ok=0 rejudge

    if [[ -z "$head_now" ]]; then
        echo "Internal error: refusing to emit a SHA pair from an unconfirmed head read" >&2
        finish ERROR
    fi

    # Gate reads first, so a slow body fetch cannot spend the shared tail they need.
    # Then, after EVERY per-review read, re-read the newest review id of the head:
    # these reads take seconds, and a review Copilot submits meanwhile supersedes the
    # one being judged. If it moved, reload everything for the newer one. Only the
    # final head re-read below follows it before the gate.
    # Bounded by the shared tail (and a hard cap of 3); a failed, budget-expired or
    # still-moving re-read leaves newest_ok=0, which fails closed below.
    for rejudge in 1 2 3; do
        verdict=$(review_verdict "$review_id")
        opened=$(opened_thread_count "$review_id")
        thread_count=$(count_copilot_threads)

        # THREE states, not two (D5). `gh`'s exit status — never the emptiness of its
        # output — decides whether the suppressed-comments check actually ran:
        #   fetch OK + block present -> 1
        #   fetch OK + no block      -> 0
        #   fetch FAILED             -> unknown   (never 0: that reads as "clean")
        # A genuinely empty review body is legal and observed, so inferring failure
        # from empty output would false-alarm on clean reviews and inferring success
        # from it would certify a review nobody fetched. Only the status separates them.
        fetch_ok=1
        if bodies=$(review_bodies "$reviewed_sha"); then
            if printf '%s' "$bodies" | grep -qi 'Suppressed comments'; then
                suppressed=1
            else
                suppressed=0
            fi
        else
            fetch_ok=0
            bodies=""
            suppressed="unknown"
        fi

        newest_rc=0
        newest=$(check_review_submitted "$reviewed_sha" diag_cap) || newest_rc=$?
        if (( newest_rc != 0 )) || [[ -z "$newest" ]]; then break; fi
        if [[ "${newest%% *}" == "$review_id" ]]; then newest_ok=1; break; fi
        echo "Copilot review ${newest%% *} of ${reviewed_sha:0:7} arrived while review ${review_id} was being judged; judging it instead."
        review_id="${newest%% *}"
        state="${newest#* }"
    done

    # The reads above take seconds, and a push meanwhile moves the PR to a head no
    # review covers — while every check above stays scoped to the old one. Re-read
    # the head as the very last network read and require it still equals the
    # reviewed commit; a moved, failed or budget-expired read fails closed below.
    # PR_HEAD_SHA is this read, the freshest one, or `unknown` when it failed.
    local final_head final_head_rc=0 head_ok=0
    final_head=$(current_head_sha diag_cap) || final_head_rc=$?
    if (( final_head_rc != 0 )) || [[ -z "$final_head" ]]; then
        final_head="unknown"
    elif [[ "$final_head" == "$reviewed_sha" ]]; then
        head_ok=1
    fi
    head_now="$final_head"

    echo ""
    echo "Copilot review ${review_id} received for ${reviewed_sha:0:7} (state: ${state})"
    echo "REVIEWED_COMMIT_ID=${reviewed_sha}"
    echo "PR_HEAD_SHA=${head_now}"
    echo "REVIEW_ID=${review_id}"
    echo "VERDICT=${verdict}"
    echo "SUPPRESSED_COMMENTS=${suppressed}"
    echo "OPENED_THREADS=${opened}"

    echo ""
    echo "=== Copilot Review Body (every review of ${reviewed_sha:0:7}) ==="
    if (( fetch_ok == 0 )); then
        echo "(COULD NOT BE FETCHED — the API read FAILED; see the gh error above)"
    elif [[ -n "$bodies" ]]; then
        printf '%s\n' "$bodies"
    else
        echo "(the fetch SUCCEEDED and every review of this commit has an empty body)"
    fi

    echo ""
    if (( fetch_ok == 0 )); then
        echo "SUPPRESSED_COMMENTS=unknown — fetching the review bodies FAILED, so this"
        echo "script cannot say whether a 'Suppressed comments' block exists. Informational"
        echo "only: suppressed comments do not gate this review (D4/D5). Read the verdict"
        echo "headline and the thread count instead."
    elif [[ "$suppressed" == "1" ]]; then
        echo "SUPPRESSED_COMMENTS=1 — a 'Suppressed comments' block is present above."
        echo "Ignore it by default: those items open no review thread and Copilot itself"
        echo "declined to raise them as one (D4). Act only on something absolutely dire."
    else
        echo "SUPPRESSED_COMMENTS=0 — no 'Suppressed comments' block in any review of this commit."
    fi

    echo ""
    echo "The gate judges the NEWEST review of this commit (REVIEW_ID=${review_id}):"
    echo "  'Approval recommended' / 'Needs a closer look' -> PASS if it opened no threads and none is open"
    echo "  'Changes recommended'                          -> never PASS: settle it, then re-request"
    echo "  no recognised headline (VERDICT=none)          -> never PASS: read the body above and judge it"

    echo ""
    echo "UNRESOLVED_THREADS=${thread_count}"

    # STATUS reflects the newest review of the head, not the thread count alone: a
    # review whose threads were reply-resolved, or whose verdict is "Changes
    # recommended", was not clean, and only a NEWER review of the head can be. Every
    # `unknown` is NOT a zero or a pass — an unread fact cannot certify a clean PR, so
    # each fails closed exactly as the head re-confirmation does. Only `approval` and
    # `closer-look` reach TERMINAL_PASS; any other verdict falls to the last branch.
    local rerun="then re-request: after a push, re-run as usual; on an unchanged head, re-run with COPILOT_AFTER_REVIEW_ID=${review_id}."
    if (( head_ok == 0 )); then
        echo ""
        if [[ "$head_now" == "unknown" ]]; then
            echo "Could not re-confirm the PR head after judging review ${review_id} (the read"
            echo "failed or ran out of budget), so ${reviewed_sha:0:7} may no longer be current."
        else
            echo "The PR head moved to ${head_now:0:7} while review ${review_id} of ${reviewed_sha:0:7}"
            echo "was being judged; the new head is unreviewed."
        fi
        echo "Failing closed: re-run the waiter for the new head."
        finish TERMINAL_FAIL
    elif (( newest_ok == 0 )); then
        echo ""
        echo "Could not re-confirm that review ${review_id} is still the newest Copilot review of"
        echo "${reviewed_sha:0:7} (the re-read failed, ran out of budget, or kept moving)."
        echo "Failing closed: re-run the waiter to judge the newest review."
        finish TERMINAL_FAIL
    elif [[ "$thread_count" == "unknown" ]]; then
        echo ""
        echo "The unresolved-thread read FAILED, so this script cannot confirm the PR is clean."
        echo "Failing closed: verify the threads yourself before any merge gate."
        finish TERMINAL_FAIL
    elif (( thread_count > 0 )); then
        echo ""
        echo "Copilot threads are open. Settle them, ${rerun}"
        finish TERMINAL_FAIL
    elif [[ "$opened" == "unknown" || "$verdict" == "unknown" ]]; then
        echo ""
        echo "The review's opened threads or verdict could not be read, so this script cannot"
        echo "confirm it was clean. Failing closed: verify review ${review_id} yourself."
        finish TERMINAL_FAIL
    elif (( opened > 0 )) || [[ "$verdict" == "changes" ]]; then
        echo ""
        echo "Review ${review_id} was not clean (opened ${opened} thread(s), verdict: ${verdict})."
        echo "Settle its findings, ${rerun}"
        finish TERMINAL_FAIL
    elif [[ "$verdict" == "approval" || "$verdict" == "closer-look" ]]; then
        finish TERMINAL_PASS
    else
        echo ""
        echo "Review ${review_id} has no recognised verdict headline (VERDICT=${verdict}), so this"
        echo "script cannot call it clean. Read the body printed above and judge it as the"
        echo "verdict (copilot.md Step 2b); if it is not clean, settle it, ${rerun}"
        finish TERMINAL_FAIL
    fi
}


head_rc=0
head_sha=$(current_head_sha) || head_rc=$?
if (( head_rc == 2 )); then
    echo "Budget expired before the head commit could be read — nothing was observed."
    finish PENDING
fi
if (( head_rc != 0 )) || [[ -z "$head_sha" ]]; then
    echo "Error: Could not determine the head commit of PR #${PR_NUMBER}" >&2
    finish ERROR
fi
echo "Head commit: ${head_sha:0:7}"

# Immediate check: this commit may already have been reviewed. A push can land
# between the head read above and the reviews read below, so a review found here
# is re-confirmed against a FRESH head read before it is reported, exactly as the
# poll loop does: otherwise a clean review of the old head would be emitted as
# REVIEWED_COMMIT_ID == PR_HEAD_SHA while the new head is unreviewed.
read_rc=0
submitted=$(check_review_submitted "$head_sha") || read_rc=$?
if (( read_rc == 2 )); then
    echo "Budget expired before the reviews could be read — nothing was observed."
    finish PENDING
fi
if (( read_rc != 0 )); then
    echo "Error: could not read the reviews of PR #${PR_NUMBER} — the API read FAILED." >&2
    echo "Whether a review of ${head_sha:0:7} exists is UNKNOWN; refusing to guess." >&2
    finish ERROR
fi
if [[ -n "$submitted" ]]; then
    confirm_rc=0
    confirm_head=$(current_head_sha) || confirm_rc=$?
    if (( confirm_rc == 2 )); then
        echo "Budget expired before the head could be re-confirmed — nothing was observed."
        finish PENDING
    fi
    if (( confirm_rc != 0 )) || [[ -z "$confirm_head" ]]; then
        # Fails closed: an unconfirmed match is not reported; the poll loop retries.
        echo "Found a review of ${head_sha:0:7} but the head re-read FAILED, so the match is"
        echo "unconfirmed. Not declaring success on an unverifiable head; waiting."
    elif [[ "$confirm_head" == "$head_sha" ]]; then
        report_terminal "$head_sha" "${submitted%% *}" "${submitted#* }" "$confirm_head"
    else
        echo "Found a review of ${head_sha:0:7} but head is now ${confirm_head:0:7}; waiting for the new head"
        head_sha="$confirm_head"
    fi
fi

# Not reviewed yet. Nudge, then wait. Note there is deliberately NO "is it
# requested?" gate here: that question has no answerable form (D1/D3), and
# treating it as answerable is what made this script report false negatives.
request_review_nudge
echo "Polling every ${POLL_INTERVAL}s for a review of ${head_sha:0:7} (budget: ${TIMEOUT}s wall clock)..."
echo "Observed Copilot delivery times range from 85s to 12m42s — a quiet first few minutes is normal."

# The budget is measured against the WALL CLOCK and was started ABOVE, before the
# initial reads — deliberately NOT reset here. Resetting would hand the poll loop a
# fresh full budget on top of whatever the setup reads already spent. Counting only
# accumulated `sleep` time is also wrong: each poll spends 2+ network round-trips.
while (( SECONDS < TIMEOUT )); do
    # Never sleep past the deadline — that is what turns a 900 s budget into 915 s.
    remaining=$(( TIMEOUT - SECONDS ))
    nap=$POLL_INTERVAL
    if (( nap > remaining )); then
        # NB: `(( ... )) && nap=...` would exit under `set -e` whenever the test is
        # false, i.e. on every normal poll. Keep this as an `if`.
        nap=$remaining
    fi
    sleep "$nap"

    # RECHECK THE DEADLINE BEFORE SPENDING ANOTHER API ROUND-TRIP. Without this, a
    # sleep that consumes the last of the budget is still followed by two or more
    # `gh` calls, so a slow request runs past the deadline and can even declare
    # success after it — reporting a verdict the budget said we would not wait for.
    if (( SECONDS >= TIMEOUT )); then
        break
    fi

    # Re-read the head: if someone pushed while we waited, the review we are
    # waiting for is the one covering the NEW commit.
    head_rc=0
    new_head_sha=$(current_head_sha) || head_rc=$?
    if (( head_rc == 2 )); then break; fi   # budget expired -> loop ends as PENDING
    if (( head_rc != 0 )) || [[ -z "$new_head_sha" ]]; then
        # Empty means the API read FAILED (see current_head_sha). Say so: silently
        # retaining the old value is how a superseded SHA gets treated as current.
        echo "  Warning: could not re-read the head of PR #${PR_NUMBER} this poll (API read failed)."
        echo "           Still targeting ${head_sha:0:7}, which may already be superseded; retrying."
    elif [[ "$new_head_sha" != "$head_sha" ]]; then
        echo "  Head moved ${head_sha:0:7} -> ${new_head_sha:0:7}; a review must now cover the new commit"
        head_sha="$new_head_sha"
        request_review_nudge
    fi

    # A FAILED read is not "no review yet". Warn and keep polling rather than
    # silently counting it as evidence of absence — a run whose every poll failed
    # would otherwise report PENDING as though it had genuinely watched.
    read_rc=0
    submitted=$(check_review_submitted "$head_sha") || read_rc=$?
    if (( read_rc == 2 )); then break; fi   # budget expired -> the loop ends as PENDING
    if (( read_rc != 0 )); then
        echo "  Warning: could not read the reviews of PR #${PR_NUMBER} this poll (API read failed)."
        echo "           This poll observed NOTHING; it is not evidence that no review exists."
        continue
    fi
    if [[ -n "$submitted" ]]; then
        # Re-confirm against a fresh head read. This FAILS CLOSED: an empty read is
        # a failed read, not a confirmation, so it keeps waiting instead of emitting
        # a SHA pair we are not certain of.
        confirm_rc=0
        confirm_head=$(current_head_sha) || confirm_rc=$?
        if (( confirm_rc == 2 )); then break; fi   # budget expired -> PENDING
        if (( confirm_rc != 0 )) || [[ -z "$confirm_head" ]]; then
            echo "  Found a review of ${head_sha:0:7} but the head re-read FAILED, so the match is"
            echo "  unconfirmed. Not declaring success on an unverifiable head; still waiting."
            continue
        fi
        if [[ "$confirm_head" == "$head_sha" ]]; then
            report_terminal "$head_sha" "${submitted%% *}" "${submitted#* }" "$confirm_head"
        fi
        echo "  Found a review of ${head_sha:0:7} but head is now ${confirm_head:0:7}; still waiting"
        head_sha="$confirm_head"
        request_review_nudge
        continue
    fi

    echo "  Waiting... (${SECONDS}s / ${TIMEOUT}s wall clock)"
done

echo ""
echo "No Copilot review of ${head_sha:0:7} arrived within ${TIMEOUT}s (${SECONDS}s wall clock elapsed)."
arm_diagnostic_budget
# This diagnostic distinguishes "Copilot reviewed this PR, but not this code" from
# "Copilot has never looked at this PR" — a distinction worth a read, because the two
# call for different responses. It runs AFTER the deadline, so it is HARD-BOUNDED
# inside latest_review_commit(): an unbounded read here would let a stuck request
# push the run arbitrarily past its advertised budget and delay the STATUS line.
if stale=$(latest_review_commit); then
    if [[ -n "$stale" && "$stale" != "$head_sha" ]]; then
        echo "Newest Copilot review on this PR covers ${stale:0:7}, which is NOT the current head."
        echo "That review is not coverage for ${head_sha:0:7}."
    elif [[ -n "$stale" ]] && (( AFTER_REVIEW_ID > 0 )); then
        echo "${head_sha:0:7} has a Copilot review, but none newer than review ${AFTER_REVIEW_ID}:"
        echo "the re-request has not been answered, and a review at or below that id does not count."
    elif [[ -z "$stale" ]]; then
        echo "Copilot has never submitted a review on this PR."
    fi
else
    echo "Could not read this PR's reviews, so whether Copilot has ever reviewed it is"
    echo "UNKNOWN — that API read failed. Do not read this as 'never reviewed'."
fi
echo "This is PENDING, not a verdict: re-run to keep waiting. Do NOT read it as"
echo "'no findings' — nothing has reviewed ${head_sha:0:7} yet."
finish PENDING
