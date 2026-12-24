# Reviewer gates: waiters, wakes and degraded reviewers

Part of `team`: the detail of § Reviewer Gates (Gates 2 + 2b) under the MANDATORY MERGE GATE CHECKLIST. Read it before launching any reviewer waiter.

<!--
duvet= docs/specs/fx-dev-authority/index.md#req-004-implementer-delegates-do-not-drive-the-pull-request
duvet= type=implication
duvet# An agent acting in the `dev` Implementer role MUST NOT create or edit a pull request, or launch or wait on reviewers or CI.
-->

> Implementers do not run the local reviewer (`dev` Step 4.5): their role launches no reviewer. **Not `codex review --base main`** — that CLI rejects `--base` together with a prompt, so the promptless form cannot carry the brief and reports the work the change deliberately did not do. **Nor a hand-rolled `claude -p`** — the bundled script is what makes that run read-only and MCP-free. Prefer it **converged** (`[SKILLS_DIR]/dev/references/scope-contract.md` § Convergence — no blocking finding left unresolved, not zero output). **There is no local CodeRabbit pass; the `cr` CLI is not used.** Gate 2b is the PR-level CodeRabbit review, which applies only when the GitHub App is configured — its waiter reports `STATUS=NOT_CONFIGURED` otherwise, which is terminal and expected for most repos. If CodeRabbit rate-limits, resolve findings already received, record `skipped (rate-limited)`, and continue; never wait for its cooldown.

**Where waiters are children, they spend the same concurrency slots your implementers do.** Codex allows three live teammates, so holding waiters in all of them leaves the coordinator unable to advance any coding or fix work. A fourth child does not fail — it queues, and a queued waiter is indistinguishable from a hung one. That slot arithmetic is the local reason to follow **`[SKILLS_DIR]/dev/references/head-discipline.md` § Waiter scheduling order** here, one slot kept free. Skip any reviewer this run has already recorded `NOT_CONFIGURED` (`[SKILLS_DIR]/dev/references/head-discipline.md` § Reviewer availability is cached for the run).

```
# Claude Code spelling: every one run_in_background: true.
# On another host, same waiters, that host's shape (host-adapters.md § Long waits) —
# on Codex, one small-tier waiter child per script that you wait_agent on.
# Each command creates the log dir itself: if it does not exist the REDIRECT fails
# before the waiter ever starts, so you get no STATUS line at all — the one failure
# the whole protocol exists to prevent. `mkdir -p` is idempotent; never rely on an
# earlier step having created it.
# The order below is a draft's. A PR opened ready: head-discipline.md § Draft until
# Copilot converges.
Bash: mkdir -p [AGENT_DIR]/team/waits && bash [SKILLS_DIR]/fx-review/scripts/wait-for-copilot-review.sh <PR_NUMBER> \
        > [AGENT_DIR]/team/waits/copilot-<PR_NUMBER>.log 2>&1

# LATER — once Copilot has converged on this head and you marked the PR ready
# (head-discipline.md § Draft until Copilot converges):
Bash: mkdir -p [AGENT_DIR]/team/waits && bash [SKILLS_DIR]/dev/scripts/wait-for-ci-checks.sh <PR_NUMBER> \
        > [AGENT_DIR]/team/waits/ci-<PR_NUMBER>.log 2>&1

# THEN — on the CI verdict, unless recorded NOT_CONFIGURED:
Bash: mkdir -p [AGENT_DIR]/team/waits && bash [SKILLS_DIR]/fx-review/scripts/wait-for-coderabbit-review.sh <PR_NUMBER> \
        > [AGENT_DIR]/team/waits/rabbit-<PR_NUMBER>.log 2>&1
# On CI's terminal verdict — TERMINAL_PASS and NOT_CONFIGURED too; PENDING twice and
# ERROR are hand-backs to the user — `dev` Step 7.2: `resolve-pr-feedback`
# with `sources: ci,codecov`. It is the only Codecov pass in the lifecycle.
# Until that call returns CI's set, a reviewer's wake only collects; ci-loop.md § 7.2
# says that, and when nothing is left to fix.

# On each wake — a notification, or the wait_agent that returns: read the log,
# branch on its STATUS= line, classify its findings in the ledger, then combine
# every channel's outstanding blocking findings and review-rule entries
# (fx-review Step 6, which `dev` 6.3 per-reviewer step 2 records) into ONE set,
# hand that whole set to a SINGLE fix teammate, and push once (head-discipline.md § Batch findings)
# — one teammate for all channels, never one per channel. You never commit: the
# fix teammate lands the rules. Only AFTER that push do you invoke
# `resolve-pr-feedback` for each reviewer's source, with its blocking threads
# annotated `already fixed in <sha>` (scope-contract.md § Resolver dispositions)
# and threads whose rule that push landed annotated `review rule in <sha>`
# — handed an UN-fixed blocking disposition, it returns it to you unfixed and
# leaves its thread open. Where a scope-contract.md § Convergence signal fires,
# settle it before any of this (references/review-decisions.md): a change you
# replace or record as blocked gets no fix teammate, push or resolver call.
```

<!--
duvet= docs/specs/merge-gates/index.md#req-009-gate-evidence-covers-the-commit-being-merged
duvet= type=implication
duvet# A pull request MUST be merged only on evidence about the exact commit being merged: its check results taken on that commit, and review that covers every change that commit contains.
-->

**On every wake**, record the result against the SHA it observed and apply `[SKILLS_DIR]/dev/references/head-discipline.md` § Evidence is SHA-scoped — including stopping any CI waiter whose SHA the head has moved past, which also returns its slot to the wave.

**Before spawning a fix teammate**, apply `[SKILLS_DIR]/dev/references/head-discipline.md` § Batch findings across every channel that has reported for this head: local review, Copilot, CodeRabbit, browser verification, test-plan verification, and known CI failures go into one fix teammate and one push. Put a PR you marked ready back to draft first (§ Draft until Copilot converges).

**Run every waiter in the shape your host's row prescribes** (`[SKILLS_DIR]/dev/references/host-adapters.md` § Long waits) and under the discipline in `[SKILLS_DIR]/dev/references/background-waits.md`.

<!--
duvet= docs/specs/merge-gates/index.md#req-013-a-degraded-reviewer-s-delivered-feedback-still-gates
duvet= type=implication
duvet# Feedback an automated reviewer already delivered MUST be settled before merge even when that reviewer is later rate-limited or reported as not configured.
-->
**If CodeRabbit reports a rate/quota limit or cooldown at any point, stop its loop immediately, report once, record `skipped (rate-limited)`, and continue without waiting or escalating — after fixing the blocking findings it already delivered and settling every thread it already posted.** The degradation waives only the passes that never ran (`fx-review` → `references/coderabbit.md` § CodeRabbit is optional when rate-limited), never work already on the PR. Copilot must still satisfy its mandatory review gate.

<!--
duvet= docs/specs/merge-gates/index.md#req-013-a-degraded-reviewer-s-delivered-feedback-still-gates
duvet= type=implication
duvet# Feedback an automated reviewer already delivered MUST be settled before merge even when that reviewer is later rate-limited or reported as not configured.
-->

If CodeRabbit is not configured (its waiter reports `STATUS=NOT_CONFIGURED`, exit 3), report once and proceed — that status is terminal, so never retry or wait it out — after settling any CodeRabbit thread already on the PR (`fx-review` → `references/coderabbit.md`'s `NOT_CONFIGURED` row). Do not silently skip ordinary failures; the optional exception is specifically for CodeRabbit throttling.
