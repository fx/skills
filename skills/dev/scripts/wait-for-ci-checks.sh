#!/usr/bin/env bash
# wait-for-ci-checks.sh
# Polls a PR for CI check completion.
#
# Usage: ./wait-for-ci-checks.sh <PR_NUMBER> [TIMEOUT_SECONDS]
# Default timeout: 900 seconds (15 minutes).
#
# ⛔ RUN THIS IN THE BACKGROUND (`run_in_background: true`), redirecting stdout and
#    stderr to a log file. The Bash tool caps a FOREGROUND `timeout` at 600 000 ms
#    by default, which is BELOW this script's budget. A foreground call that hits
#    that cap is moved to the background, or stopped where backgrounding is
#    disabled (older Claude Code versions killed it); either way the call returns
#    without its STATUS line, which lands, if at all, in output the caller is not
#    reading. Backgrounded processes are not subject to that cap.
#    Headless sessions are the one exception — nothing can wake the caller there,
#    so it runs this in the FOREGROUND with TIMEOUT_SECONDS below that cap and
#    relaunches on PENDING (dev/references/host-adapters.md § Headless sessions).
#
# ─────────────────────────────────────────────────────────────────────────────
# STATUS PROTOCOL (shared by every wait script in this catalog)
#
# The LAST line of stdout is always `STATUS=<state>`, and the exit code mirrors it.
# Read the STATUS line; it is the primary signal.
#
#   STATUS=TERMINAL_PASS   exit 0  Every check completed, and each one passed or
#                                  was skipped.
#   STATUS=TERMINAL_FAIL   exit 1  Every check completed, and at least one failed,
#                                  was cancelled, or settled in a bucket this script
#                                  does not recognise.
#                                  Settled — fix the failures, do not re-run to get
#                                  a different answer.
#   STATUS=PENDING         exit 2  Checks still running when the budget expired. NOT
#                                  a verdict and NOT a failure. Re-running is safe.
#   STATUS=NOT_CONFIGURED  exit 3  No checks appeared within the discovery grace
#                                  period — this PR has no CI configured to run on
#                                  it. TERMINAL; do not wait out the full budget.
#                                  ⚠️ This is NOT a pass. A merge gate requiring
#                                  green CI is NOT satisfied by the absence of CI.
#   STATUS=ERROR           exit 4  Bad arguments, `gh` too old or unauthenticated,
#                                  or the checks API could not be read. The wait
#                                  never started, or its reads cannot be trusted.
#
# The distinction between PENDING and TERMINAL_FAIL is the point of this protocol.
# Conflating them is what previously forced callers into blind re-run loops.
# ─────────────────────────────────────────────────────────────────────────────
#
#
# BUDGET GUARANTEE: every API call is wrapped by `timeout`. Reads taken while
# WAITING are capped by the budget REMAINING, so none can outlive the deadline.
# Reads taken AFTER a verdict is decided (reporting, not waiting) are capped by
# DIAGNOSTIC_BUDGET, so STATUS can land up to that many seconds past TIMEOUT —
# a bounded, deliberate tail rather than an open-ended one.
#
# Additional machine-readable lines emitted before STATUS:
#   CHECKS_TOTAL=<n>  CHECKS_PASSED=<n>  CHECKS_FAILED=<n>  CHECKS_CANCELLED=<n>
#   CHECKS_UNRECOGNISED=<n>  CHECKS_SKIPPED=<n>
#   PR_HEAD_SHA=<sha|unknown>   on every TERMINAL verdict — TERMINAL_PASS,
#                               TERMINAL_FAIL, and NOT_CONFIGURED alike. PENDING
#                               and ERROR are not verdicts, so they carry none.
#
# PR_HEAD_SHA IS PART OF THE VERDICT, NOT DECORATION. A CI result is evidence about
# exactly one commit. `gh pr checks` always reports the PR's CURRENT head, so a push
# landing mid-wait silently moves what is being observed — the caller launched this
# on SHA A and can be handed a verdict about SHA B. The head is therefore read on
# BOTH sides of the checks read the verdict came from, and a SHA is printed only
# when the two agree; the caller compares it against the SHA it recorded and
# discards a superseded result.
#
# `unknown` means the pair could not be confirmed — either read failed, or the head
# moved while the verdict was being read. ⛔ THE CALLER MUST DISCARD THAT VERDICT AND
# RELAUNCH THE WAIT. Reading the head afterwards does not rescue it: a `gh pr checks`
# response taken earlier cannot be retroactively attributed to a SHA observed later,
# which is the exact mis-association this line exists to catch. An unconfirmed SHA is
# not evidence — dev/references/head-discipline.md § Evidence is SHA-scoped.
#
# gh pr checks --json fields: bucket, completedAt, description, event,
#   link, name, startedAt, state, workflow
# state values: SUCCESS, FAILURE, PENDING, SKIPPED, STARTUP_FAILURE,
#   STALE, ERROR, EXPECTED, REQUESTED, WAITING, QUEUED, IN_PROGRESS
# bucket values: pass, fail, pending, skipping, cancel
#
# ⛔ ONLY `pass` AND `skipping` COUNT AS GREEN. A cancelled required check is not a
# passing one, and a bucket a later gh adds is not known to be one either: anything
# outside pass/skipping/pending fails the verdict rather than slipping through it.

set -euo pipefail

MIN_GH_VERSION="2.50.0"

DEFAULT_TIMEOUT=900
POLL_INTERVAL=30

# How long to wait for ANY check to appear before concluding none are configured.
# Checks normally register within seconds; this is deliberately generous so a slow
# webhook is never mistaken for an absent CI setup.
NOT_CONFIGURED_GRACE=90

PR_NUMBER="${1:-}"
TIMEOUT="${2:-$DEFAULT_TIMEOUT}"

# Emit the trailing STATUS line and exit with the matching code. Every exit path
# goes through here so the contract can never be partially honoured.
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
# deadline delays STATUS indefinitely, which defeats the whole point of an
# advertised wall-clock bound. So every API call is wrapped by one of two caps:
#
#   wait_cap  — for reads taken while WAITING. Capped by the budget REMAINING, so
#               no read can outlive the deadline.
#   DIAGNOSTIC_BUDGET — for reads taken AFTER a verdict is already decided (that
#               is, reporting, not waiting). STATUS can therefore land up to this
#               many seconds past TIMEOUT; that tail is bounded and deliberate.
#
# ⚠️ `timeout 0 CMD` DISABLES the timeout in coreutils — it does not expire
# immediately. A zero cap must therefore SKIP the call, never pass 0 to `timeout`.
# Callers check `budget_exhausted` before any waiting read.
DIAGNOSTIC_BUDGET=10

wait_cap() {
    local r=$(( TIMEOUT - SECONDS ))
    if (( r < 0 )); then r=0; fi
    printf '%s' "$r"
}

budget_exhausted() {
    (( $(wait_cap) <= 0 ))
}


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
timeout "$preflight_cap" gh auth status &>/dev/null || preflight_rc=$?
if (( preflight_rc == 124 )); then
    echo "Budget expired during the auth check — nothing was observed."
    finish PENDING
fi
if (( preflight_rc != 0 )); then
    echo "Error: gh is not authenticated" >&2
    finish ERROR
fi

# Verify gh version meets minimum requirement (--json flag on pr checks requires 2.50+)
gh_version=$(gh --version | head -1 | grep -oP '\d+\.\d+\.\d+' || echo "0.0.0")
if ! printf '%s\n' "$MIN_GH_VERSION" "$gh_version" | sort -V | head -1 | grep -q "^${MIN_GH_VERSION}$"; then
    echo "Error: gh CLI version $gh_version is too old. Minimum required: $MIN_GH_VERSION" >&2
    echo "Ask the user to upgrade gh with their own package manager, pinned to a specific version." >&2
    finish ERROR
fi


# Emit the checks array, or return non-zero if it could not be read.
# RETURN CODES: 0 = read succeeded. 2 = BUDGET EXPIRED (no cap left, or `timeout`
# killed the call — exit 124). 1 = the read genuinely FAILED. Callers must map 2 to
# PENDING and 1 to ERROR: "we ran out of time" and "it broke" are different facts,
# and reporting the first as the second states something false about the setup.

#
# `gh pr checks` exits NON-ZERO as a matter of course — 8 while checks are pending,
# 1 when any check failed — so its exit status says nothing about whether the read
# succeeded. Nor can a probe of a DIFFERENT endpoint stand in: `gh pr view` can
# succeed while the checks endpoint specifically fails, and inferring "no checks"
# from that would be the same failed-read-as-empty defect one level removed.
#
# The only sound signals come from this call itself:
#   valid JSON on stdout                      -> the read succeeded
#   empty stdout + quiet/known-benign stderr  -> the read succeeded, no checks exist
#   empty stdout + any other stderr           -> the read FAILED
# The last case fails closed on purpose: an unrecognised message is treated as an
# error rather than as an empty result.
get_checks() {
    local out err cap rc=0
    # Compute the cap ONCE and reject zero before using it. Checking
    # `budget_exhausted` and then calling `wait_cap` separately is a TOCTOU: the
    # clock can tick between the two, so the guard sees 1s left and `timeout` is
    # then handed 0 — which in coreutils DISABLES the cap entirely and lets a hung
    # call run forever. One read of the clock, one decision, one value used.
    cap=$(wait_cap)
    if (( cap <= 0 )); then return 2; fi
    # A failed `mktemp` (unwritable or invalid TMPDIR) leaves $err empty, which makes
    # the redirect fail and every downstream read look like an empty result — i.e. it
    # would report "no checks" for a read that never happened. Treat it as a failed
    # read, which is what it is.
    if ! err=$(mktemp 2>/dev/null) || [[ -z "$err" ]]; then
        echo "Error: could not create a temporary file (check TMPDIR)." >&2
        return 1
    fi
    out=$(timeout "$cap" gh pr checks "$PR_NUMBER" --json name,state,bucket 2>"$err") || rc=$?
    if (( rc == 124 )); then rm -f "$err"; return 2; fi

    if printf '%s' "$out" | jq -e 'type == "array"' >/dev/null 2>&1; then
        rm -f "$err"
        printf '%s' "$out"
        return 0
    fi

    if [[ -n "$out" ]]; then
        # Non-empty but not a JSON array — malformed. Never guess.
        rm -f "$err"
        return 1
    fi

    local err_text
    err_text=$(cat "$err"); rm -f "$err"
    if [[ -z "${err_text//[[:space:]]/}" ]] || grep -qiE 'no checks reported' <<< "$err_text"; then
        printf '[]'
        return 0
    fi
    printf '%s\n' "$err_text" >&2
    return 1
}

# Read the PR's head SHA, or print nothing.
#
# `cap_kind` selects the budget: `wait` for a read taken while WAITING (bounded by
# the budget remaining, like every other polling read), `diag` for one taken after
# a verdict is decided, which is reporting rather than waiting.
#
# It can never fail the run. Turning an already-decided TERMINAL_PASS into an ERROR
# because a metadata read timed out would discard a verdict the caller waited 900 s
# for. On any failure it prints the empty string, which the one caller below maps
# to `unknown` — an honest gap rather than a fabricated SHA the caller would
# compare against and trust.
read_head_sha() {
    local cap_kind="$1" cap out rc=0
    if [[ "$cap_kind" == "wait" ]]; then
        cap=$(wait_cap)
    else
        cap=$DIAGNOSTIC_BUDGET
    fi
    # `timeout 0 CMD` DISABLES the cap in coreutils rather than expiring at once,
    # so an exhausted budget must SKIP the call, exactly as get_checks does.
    if (( cap <= 0 )); then return 0; fi
    out=$(timeout "$cap" gh pr view "$PR_NUMBER" --json headRefOid --jq '.headRefOid' 2>/dev/null) || rc=$?
    if (( rc != 0 )); then return 0; fi
    printf '%s' "${out//[[:space:]]/}"
}

# Emit the PR_HEAD_SHA line for a decided verdict.
#
# ⛔ THE VERDICT AND THE SHA MUST DESCRIBE THE SAME COMMIT, so the head is read on
# BOTH sides of the checks read this verdict came from. `gh pr checks` reports
# whatever the head was when IT ran; a push landing between that call and this one
# would otherwise print head B's SHA above head A's result, and a caller whose
# ledger already says B would accept A's CI as evidence for B — the precise
# mis-association the SHA line exists to prevent, delivered with a SHA that makes
# it look verified.
#
# `$1` is the head observed immediately BEFORE the checks read; empty if that read
# failed or was skipped. Only a confirmed, unchanged pair is printed as a SHA.
# Anything else is `unknown`, which the protocol defines as "discard this verdict
# and relaunch the wait" — never as something a later head read can repair.
emit_head_sha() {
    local before="$1" after
    after=$(read_head_sha diag)
    if [[ -n "$before" && "$before" == "$after" ]]; then
        echo "PR_HEAD_SHA=${after}"
        return 0
    fi
    if [[ -n "$before" && -n "$after" ]]; then
        echo "The head moved from ${before:0:7} to ${after:0:7} while this verdict was"
        echo "being read, so the result above cannot be attributed to either commit."
    fi
    echo "PR_HEAD_SHA=unknown"
}

# Count checks in a bucket (pass, fail, pending, skipping, cancel).
count_by_bucket() {
    local json="$1" bucket="$2"
    printf '%s' "$json" | jq -r "[.[] | select(.bucket == \"$bucket\")] | length"
}

echo "Monitoring CI checks for PR #${PR_NUMBER} (budget: ${TIMEOUT}s wall clock)..."


# Sleep for POLL_INTERVAL, or the remaining budget, whichever is smaller. Never sleep
# past the deadline. NB: `(( ... )) && nap=...` would exit under `set -e` whenever the
# test is false, i.e. on every normal poll — keep the `if`.
nap_until_deadline() {
    local deadline="$1" remaining nap
    remaining=$(( deadline - SECONDS ))
    if (( remaining <= 0 )); then return 0; fi
    nap=$POLL_INTERVAL
    if (( nap > remaining )); then
        nap=$remaining
    fi
    sleep "$nap"
}

# --- Phase 1: discovery — do any checks exist at all? ---
#
# Discovery is bounded by the CALLER'S budget as well as the grace: whichever is
# smaller wins. Bounding it by the grace alone would let a caller who passed
# TIMEOUT=5 still spend 90 s here, which breaks the advertised wall-clock contract.
DISCOVERY_DEADLINE=$NOT_CONFIGURED_GRACE
if (( DISCOVERY_DEADLINE > TIMEOUT )); then
    DISCOVERY_DEADLINE=$TIMEOUT
fi
echo "Phase 1: waiting up to ${DISCOVERY_DEADLINE}s for checks to start..."

total=0
head_before=""
while :; do
    # Bracket discovery exactly as Phase 2 brackets the settle loop: NOT_CONFIGURED
    # is a TERMINAL verdict about CI on a specific commit, so it needs the same
    # attribution. A push during the grace period otherwise produces "this PR has
    # no CI" about a head nobody named.
    head_before=$(read_head_sha wait)

    read_rc=0
    checks=$(get_checks) || read_rc=$?
    if (( read_rc == 2 )); then
        echo "Budget expired before the checks could be read — nothing was observed."
        finish PENDING
    fi
    if (( read_rc != 0 )); then
        echo "Error: could not read CI checks for PR #${PR_NUMBER}." >&2
        echo "The API read FAILED — this is not the same as 'no checks exist'." >&2
        finish ERROR
    fi
    total=$(printf '%s' "$checks" | jq 'length')

    if (( total > 0 )); then
        echo "Found ${total} check(s) after ${SECONDS}s. Monitoring for completion..."
        break
    fi

    if (( SECONDS >= DISCOVERY_DEADLINE )); then
        break
    fi

    nap_until_deadline "$DISCOVERY_DEADLINE"
    if (( SECONDS < DISCOVERY_DEADLINE )); then
        echo "  No checks yet... (${SECONDS}s / ${DISCOVERY_DEADLINE}s discovery)"
    fi
done

if (( total == 0 )); then
    echo ""
    echo "No CI checks appeared on PR #${PR_NUMBER} within ${DISCOVERY_DEADLINE}s."
    echo "This PR has no CI configured to run on it. TERMINAL — do not keep waiting."
    echo "⚠️  This is NOT a pass. A merge gate that requires green CI is NOT satisfied"
    echo "    by the absence of CI; confirm that against the repo's branch protection."
    emit_head_sha "$head_before"
    finish NOT_CONFIGURED
fi

# --- Phase 2: wait for every check to settle ---
echo ""
echo "Phase 2: waiting for all checks to complete..."

while (( SECONDS < TIMEOUT )); do
    # Read the head BEFORE the checks read, every iteration, so the pair that
    # decides the verdict brackets it (see emit_head_sha). A failed or skipped
    # read leaves this empty, which forces PR_HEAD_SHA=unknown rather than a
    # SHA that might not be the one the checks were reported for.
    head_before=$(read_head_sha wait)

    # Branch on the RETURN CODE, exactly as Phase 1 does. `if ! ...` collapses
    # budget-expiry (2) into generic failure and would report a reachable,
    # authenticated setup as broken when the last read is killed at the deadline.
    read_rc=0
    checks=$(get_checks) || read_rc=$?
    if (( read_rc == 2 )); then break; fi   # budget expired -> loop ends as PENDING
    if (( read_rc != 0 )); then
        echo "Error: could not read CI checks for PR #${PR_NUMBER}." >&2
        echo "The API read FAILED — this is not the same as 'no checks exist'." >&2
        finish ERROR
    fi
    total=$(printf '%s' "$checks" | jq 'length')
    pending_count=$(count_by_bucket "$checks" "pending")

    # ⛔ AN EMPTY CHECK SET HERE IS NOT "everything passed".
    # Discovery already proved checks exist on this PR. If they have since vanished,
    # a new commit was almost certainly pushed and its workflows have not registered
    # yet. Falling through would give total=0, pending_count=0, failed_checks=0 and
    # emit TERMINAL_PASS — certifying a head that nothing has tested. Keep waiting
    # instead; the deadline still bounds it.
    if (( total == 0 )); then
        echo "  Checks vanished (likely a new push; workflows not registered yet) — waiting (${SECONDS}s / ${TIMEOUT}s)"
        nap_until_deadline "$TIMEOUT"
        continue
    fi

    echo "  Status: ${pending_count} pending, $((total - pending_count)) completed (${SECONDS}s / ${TIMEOUT}s)"

    if (( pending_count == 0 )); then
        echo ""
        echo "=== CI Check Results ==="

        failed_checks=$(count_by_bucket "$checks" "fail")
        cancelled_checks=$(count_by_bucket "$checks" "cancel")
        passed_checks=$(count_by_bucket "$checks" "pass")
        skipped_checks=$(count_by_bucket "$checks" "skipping")
        # Everything not green and not one of the named red buckets. pending is
        # already 0 here, so this is exactly the set no bucket above accounts for.
        unrecognised_checks=$(( total - passed_checks - skipped_checks - failed_checks - cancelled_checks ))
        not_green=$(( total - passed_checks - skipped_checks ))

        printf '%s' "$checks" | jq -r '.[] | "  \(.state): \(.name)"'

        echo ""
        emit_head_sha "$head_before"
        echo "CHECKS_TOTAL=${total}"
        echo "CHECKS_PASSED=${passed_checks}"
        echo "CHECKS_FAILED=${failed_checks}"
        echo "CHECKS_CANCELLED=${cancelled_checks}"
        echo "CHECKS_UNRECOGNISED=${unrecognised_checks}"
        echo "CHECKS_SKIPPED=${skipped_checks}"

        if (( not_green == 0 )); then
            echo ""
            echo "All CI checks passed."
            finish TERMINAL_PASS
        fi

        echo ""
        echo "=== Failed Checks ==="
        printf '%s' "$checks" | jq -r '.[] | select(.bucket != "pass" and .bucket != "skipping") | "  \(.bucket): \(.name) (\(.state))"'
        echo ""
        echo "${not_green} check(s) did not pass: ${failed_checks} failed, ${cancelled_checks} cancelled, ${unrecognised_checks} in an unrecognised bucket."
        finish TERMINAL_FAIL
    fi

    nap_until_deadline "$TIMEOUT"
done

echo ""
echo "CI checks had not completed within ${TIMEOUT}s (${SECONDS}s wall clock)."
echo "This is NOT a verdict and NOT a failure — checks are still running."
echo ""
echo "=== Last observed status ==="
# Reported from the LAST POLL, not from a fresh read. An extra API call here would
# be spent after the deadline has already passed, so a slow or stuck request would
# push the run past its advertised budget and delay the STATUS line — the budget has
# to bound every read, including the diagnostic ones.
printf '%s' "$checks" | jq -r '.[] | "  \(.bucket): \(.name) (\(.state))"'
echo ""
echo "Re-run to keep waiting. Never record this as 'CI passed'."
finish PENDING
