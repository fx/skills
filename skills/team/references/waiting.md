# Waiting and reconciliation: stalls, the ledger and wakes

Part of `team`: the detail of STEP 3 § Waiting and reconciliation. Read it before STEP 2's first ledger row or your first wait, whichever comes first.

## ⛔ `idle` is not `completed` — silence is never progress

**A teammate whose status reads `idle` has STOPPED, and it will not resume on its own.** It has ended its turn — parked awaiting input, or reporting progress mid-task — and it sits there indefinitely until a message nudges it (op 4). A *completed* teammate is a different state, and only that one settles the wait you are holding.

Reading an idle teammate as "still working, it will tell me when it lands" produces a **mutual stall**: you go quiet waiting for a completion that will never fire, while the teammate waits for a message you will never send. Neither side is blocked, nothing errors, nothing is logged, and the run simply stops. Observed: a 49-minute stall in which the delegated work had finished within the first minute.

- **Suspect a stall whenever a teammate reports progress rather than a result** — check the artifact it says it is waiting on (log mtime, process, PR) yourself. This holds on every host, because it relies on nothing the host does for you. An idle notice saying it is waiting on its own background task or a completion notification is the commonest case — on Claude Code a teammate's own background command does not wake it (`[SKILLS_DIR]/dev/references/host-adapters.md` § A delegate's own long commands): if the process has exited and its log is complete, message it to read the log and finish (commit, report); if it is still running, message it to stop that command through the host and rerun it in the foreground, split under the cap, or to report it to you if it cannot be split.
- **On unexplained silence, call your host's agent-status listing before waiting any longer** — `TaskList` on Claude Code, `list_agents` on Codex (`[SKILLS_DIR]/dev/references/host-adapters.md` op 3). A teammate showing `idle` that you believe is still working needs a message, not more patience.
- **On Claude Code specifically, never file an `idle_notification` and go idle yourself.** That host notifies you for both idle and completion and the two read alike at a glance, but only completion ends your wait — so read it, then nudge or accept completion. On Codex nothing notifies you at all (see the Codex line in SKILL.md § Waiting and reconciliation), so the same stall arrives as pure silence, which is why the check above is a standing habit rather than a reaction to a notification.

## The ledger

Keep `[AGENT_DIR]/team/waits/ledger.json` — one row per tracked teammate and per tracked PR, recording its last known state and what you are waiting on for it. It exists so a wake is a cheap diff instead of a re-derivation of the whole run.

Each PR row also carries **the candidate head SHA** and, per channel, **the SHA that channel's last result observed** — the pair `[SKILLS_DIR]/dev/references/head-discipline.md` § Evidence is SHA-scoped is applied against. Keep one run-level row too, recording each reviewer's availability for `[SKILLS_DIR]/dev/references/head-discipline.md` § Reviewer availability is cached for the run.

## Reconcile on wake, never on a timer

When **any** wake arrives — a notification where the host sends one, or a `wait_agent` returning where it does not — do **one batched pass**:

1. Read the ledger.
2. Read every log whose waiter has completed since the last pass.
3. Update every row that changed, in one go.
4. Dispatch whatever is now unblocked.
5. Go idle again — or, in a headless session, block on the next outstanding wait.

**Batch the inspection.** One pass over all open PRs, not one `gh` call per PR per wake. While anything is in flight you get free wakes, so stall detection costs you no dedicated turns at all.

## The silence backstop

The only case reconcile-on-wake misses is *everything* going quiet at once. Guard it with a single long-interval `ScheduleWakeup` (~30 minutes) — **not** a `sleep`, which holds a turn open. This applies only where the host both schedules wakeups and keeps teammates alive across an idle coordinator; on a host where ending the turn ends the run (Codex), there is no idle to guard — the `wait_agent` you are already inside *is* the backstop, so give it a generous `timeout_ms` instead. Nor does it apply in a headless session on any host: nothing outlives your turn to be woken, so you are always blocked on some wait instead.

Every waiter has its own 900 s budget and always exits, so its wake — a notification, or the `wait_agent` on its waiter child — arrives well inside that window. The backstop should essentially never fire. **Do not shorten it**: a short interval is polling at full coordinator context wearing a different hat.

## Re-launching a `PENDING` waiter

<!--
duvet= docs/specs/merge-gates/index.md#req-010-gates-fail-closed
duvet= type=implication
duvet# A timeout, a pending result, a failed or partial read, or the absence of CI MUST NOT be treated as a passing merge gate.
-->

`STATUS=PENDING` means the reviewer or check is still running — not a verdict, not a failure. Relaunch it if you still need that gate — never on a PR under a no-change escalation (`[SKILLS_DIR]/dev/references/scope-contract.md` § Convergence) — in the same shape as the first launch (`[SKILLS_DIR]/dev/references/host-adapters.md` § Long waits): backgrounded on Claude Code, a fresh waiter child on Codex, in the foreground in a headless session (`[SKILLS_DIR]/dev/references/host-adapters.md` § Headless sessions).

**Prefer to have other work in flight while it runs.** If you have other PRs to advance, do that and pick the relaunched waiter up on its wake; that is strictly cheapest. Only when you have nothing else to do is it worth relaunching immediately and waiting on it alone. On a host where waiter children occupy concurrency slots, count the relaunch against the slot limit in `references/reviewer-gates.md` before starting it.
