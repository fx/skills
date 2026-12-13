# Codex

`fx-review` loads this file when it is invoked `with codex`, or `with local` on
a host that resolves to Codex (its § Picking the local reviewer).
It holds Codex's mechanics only — how to drive the `codex` CLI, and nothing else.
The procedure — carrying the Scope Brief, triaging in filter order, sweeping a
class, converging, reporting — is `fx-review` Steps 1–8, and none of it is
restated here.

In this file, **"this skill" means `fx-review` invoked `with codex`**. A bare step
number names a step of this file; "`fx-review` Step N" names the procedure's.

Codex is a **local, one-shot** reviewer against the current branch. Where
`with local` resolves to it — every host except Codex itself — it is the entire
pre-PR review pass (`dev` Step 4.5), run before the PR is created (`dev` Step 5).
On a Codex host the same slot goes to `references/claude.md` instead; the two
never both run.

> There is no local CodeRabbit pass — the `cr` CLI is not used anywhere. CodeRabbit
> applies only at the PR level, and only when the repo's GitHub App is installed.
> `/simplify` and `/code-review` are not part of this lifecycle either, so nothing
> runs before the local reviewer here.

## Project conventions: Codex is the one reviewer that needs a bridge

Codex reads `AGENTS.md`. It does **not** read `REVIEW.md` or `CLAUDE.md`. Every
other reviewer reaches `REVIEW.md` on its own — Claude because its script names the
file in the prompt; Codex is the exception. The bridge
is a `## Code Review Rules` section in `AGENTS.md` pointing at `REVIEW.md`, which
`fx-setup` and `fx-upgrade` create when the user runs them.

**The bundled script checks the bridge on every run, from the repository root**
(§ Running it) — do not re-check it by hand. It reports one of three states: no
`REVIEW.md` → there is nothing to bridge, and it prints one informational line
with no remediation; `REVIEW.md` without the pointer → a warning naming
`fx-upgrade`'s M1.4 — report it with the instruction-layer block from `fx-setup` →
`references/adoption.md` § Report and keep reviewing on defaults (never run
`fx-setup` or `fx-upgrade` from here; `fx-review` Step 6 explains why); pointer
present → its `present` line and nothing more.

If Codex flags something `REVIEW.md` explicitly permits, the pointer is not
landing — say so rather than silently applying the finding.

## The prompt IS the Scope Brief

`codex review` takes a prompt, so unlike Copilot or the CodeRabbit App, Codex can
receive the brief directly. Build it per `fx-review` Step 1 and pass it as the
prompt, in this order:

1. **Verbatim user request** — the user's own words, quoted, not paraphrased.
2. **What this change is** — deliverable type, and what it is meant to accomplish.
3. **OUT OF SCOPE** — each deliberate omission *with the reason it is deliberate*.
   "Do not flag missing tests" invites an override; "this change is spec-only,
   implementation is task 2 of change 0007" does not.
4. **IN SCOPE** — the dimensions worth reviewing for this deliverable.
5. **Established facts** — anything verified this session, so Codex does not
   relitigate it.
6. **`fx-review` § The external-reviewer block, verbatim** — Part 2 (the bar)
   on pass 1 as well as every re-run; Part 1 (the convergence prefix) on top of
   it from pass 2 only.

The prompt file and the review log are named per branch, because `team` runs this
review on several branches at once and a fixed path would be shared by all of
them. `<key>` in the paths below is the branch as a readable slug plus the first 8
hex digits of the SHA-1 of the exact branch name — a slug alone maps `feature/a`
and `feature-a` to the same file. Compute it once and substitute the printed value
(`sha1sum` on Linux, `shasum` on macOS):

```bash
b=$(git rev-parse --abbrev-ref HEAD) && \
printf '%s-%.8s\n' "$(printf '%s' "$b" | tr -c 'A-Za-z0-9._-' '-')" \
  "$(printf '%s' "$b" | { sha1sum 2>/dev/null || shasum -a 1; })"
```

```bash
# Write the brief to a file, then hand the FILE to the script. Never invoke
# `codex review` directly — see "Running it" below.
mkdir -p [AGENT_DIR]/team/waits && \
cat > [AGENT_DIR]/team/waits/codex-prompt-<key>.md <<'PROMPT'
SCOPE — READ CAREFULLY BEFORE REVIEWING.

The user asked: "<verbatim request>"

This change is <deliverable type>: <one line on what it does>.

OUT OF SCOPE — do NOT report any of these:
- <deliberate omission, and why it is deliberate>
- Anything about files not modified on this branch.

IN SCOPE — review for:
- <dimension>

Established this session and not to be relitigated:
- <verified fact>

<fx-review § The external-reviewer block, Part 2 — verbatim, on pass 1 too.
 On a re-run, Part 1 goes above this.>
PROMPT
```

**A Codex run without the scope prompt is an incomplete pass.** Rerun it with one
rather than filtering the output by hand.

## ⛔ ALWAYS disable MCP servers — otherwise the run can hang forever

**A `codex review` that inherits the user's MCP servers can block indefinitely on
its very first action, producing zero output** — not slow, not partial: stalled at
~0% CPU until something kills it. Observed twice on 0.147.0, each time sitting
16+ minutes having emitted nothing.

The mechanism: a review invoked non-interactively still reaches for MCP tools, and
a tool call that stalls, fails, or wants an answer has **nobody to answer it** —
there is no TTY, and `codex review` has no approval-policy flag of its own. The
call never settles, so the turn never advances. Two things make this the normal
case rather than an edge case:

- A global `~/.codex/AGENTS.md` telling every session to do something through an
  MCP tool at startup guarantees the first action is an MCP call, before any
  review work happens.
- Codex's **code mode** batches those calls (`tools.mcp__*` inside a
  `Promise.all`), so one unsettled call strands the whole batch.

A code reviewer needs no MCP servers. Disabling them removes the whole failure
class instead of dodging one trigger, and it starts faster. Do not "try without it
first."

### The override that works — per server, by name

**`-c 'mcp_servers={}'` does NOT work. Do not use it.** Verified on 0.147.0: the
map is merged, not replaced, so every server stays loaded and every tool stays
available. It looks like it worked because a run that happens not to call a tool
shows no MCP output — the servers are still there. Setting `CODEX_HOME` to a
sanitized directory does not work either.

What works is disabling each server **individually** by name.

**`scripts/run-codex-review.sh` does exactly this**, emitting one
`-c mcp_servers.<name>.enabled=false` per server enumerated from
`codex mcp list --json`. Do not hand-roll it: the script also treats an
enumeration *failure* as a setup failure and refuses to run, whereas a hand-rolled
loop silently yields an empty flag set and reproduces the hang. This paragraph
documents the mechanism; the script is the only supported way to apply it.

**`enabled=false` alone breaks on a server that is not in `config.toml`.** A
bundled plugin or the desktop app can contribute servers; for those the override
creates an entry with no transport, and codex refuses to load any config at all
(`invalid transport in mcp_servers.<name>`, observed on 0.162.1). The script
therefore also gives every override a transport — `command="/bin/false"` for a
stdio server, `url="http://127.0.0.1:9/"` for any other — then **verifies
the flag set** with `codex <flags> mcp list --json` — the config must load, and
the listing must name exactly the enumerated servers, each once, each with
`enabled` literally `false` — and refuses to run (exit 3) otherwise. A server
missing from the listing, an extra or duplicate name, an absent or null
`enabled`, or a listing that is not an array is a server in an unknown state,
not a disabled one.

**Enumerate with `codex mcp list --json`, never by parsing `config.toml`.** Not
every active server is declared there — servers can also arrive from
project-scoped or managed configuration, and a `config.toml` scrape silently
misses those. That produces a *partial* flag set, the worst outcome: the command
looks correct, most servers are disabled, and the one it missed hangs the run
exactly as before. `codex mcp list` is the resolved, authoritative view.

The script echoes the resolved server list before running, so a PARTIAL set is
visible. A short list on a machine you know has more servers means the enumeration
returned less than it should — stop and fix that before starting a long review.

Codex may also expose its own hosted tools not declared in `config.toml`; those
survive this and are expected to. The hazard is the locally-configured servers.

These are per-invocation overrides. **Never** "fix" this by editing the user's
`~/.codex/config.toml` or `~/.codex/AGENTS.md` — those are theirs, machine-wide,
and a review has no business rewriting them.

### Diagnosing a stalled review

No output for several minutes means stalled, not slow, and it will never recover.
Do not wait it out:

**Confirm it from the log, per
`[SKILLS_DIR]/dev/references/background-waits.md` § When a wait seems hung.** That
section owns this check and is the only place it is written down — the two answer
the same question and must not diverge again. A process check belongs nowhere in
this diagnosis: one stood here, self-matched, and spun for 13 minutes after the
reviewed process had already finished (`background-waits.md` § Never invent your
own wait).

```bash
# Find its last action — the newest rollout records every step.
ls -t ~/.codex/sessions/*/*/*/rollout-*.jsonl | head -1
```

In that rollout, a `custom_tool_call` with **no matching `custom_tool_call_output`
after it** is the stalled call, and its `input` names the tool that never
returned. Kill the run, re-invoke via the script, and tell the user what stalled
rather than silently retrying.

## Running it

**Use the bundled script.** It encodes the MCP enumeration, the prompt-only
invocation, and the `AGENTS.md` pointer check, so none of them can be
half-remembered:
```bash
mkdir -p [AGENT_DIR]/team/waits && \
bash [SKILLS_DIR]/fx-review/scripts/run-codex-review.sh \
  [AGENT_DIR]/team/waits/codex-prompt-<key>.md \
  > [AGENT_DIR]/team/waits/codex-review-<key>.log 2>&1
```

Write the scope prompt (built as below) to a file and pass its path, or pass `-`
to read it from stdin. The script applies the model and effort defaults below
per invocation (`CODEX_REVIEW_TIER` / `CODEX_REVIEW_EFFORT` override them, and
`CODEX_REVIEW_MODEL` pins one model); it
never edits the user's `~/.codex/config.toml`. `CODEX_REVIEW_OUT=<path>` also tees the review to a file;
`CODEX_REVIEW_DRY_RUN=1` prints the resolved command without running it, which is
the fastest way to confirm the MCP flag set is complete.

The script picks the current branch, diffs it against its base, and prints the
review (highest-risk first) to stdout. It never modifies your working tree.

**⛔ Run it as a long wait** (`[SKILLS_DIR]/dev/references/host-adapters.md`
§ Long waits) — on Claude Code, `run_in_background: true` and let the completion
notification wake you — **and never hand-roll the wait**:
`[SKILLS_DIR]/dev/references/background-waits.md` holds the rule in full,
including the self-matching `pgrep -f` loop that has deadlocked a run for 49
minutes. Codex is a worse case than most: a review of a real branch takes many
minutes and `codex` buffers, so the capture file stays empty until it finishes.

### Read the `STATUS=` line

The script's last stdout line is always `STATUS=<state>`. Branch on that line, not
on prose, not on how much output the log holds, and never on how fast the launch
returned — **a log with no `STATUS=` tail is a running or dead run, never a finished
one.**

| STATUS | Exit | What to do |
|---|---|---|
| `COMPLETED` | codex's own, whatever it is — the script passes it through unchanged and asserts nothing about any particular value, so 126, 127 and 137 are as reachable as 0/1/2 — **or 128+N if a signal killed the runner after the outcome was recorded** (see the ERROR row for the narrow gap just before that recording, which still reports ERROR) | The review ran to completion. **Read the findings on stdout** and triage them per `fx-review`. A `CODEX_EXIT=<n>` line accompanies it; report that number rather than `$?`, and do not read a verdict into it — a non-zero `codex` exit does not tell you whether the reviewer failed or merely had opinions, only the findings do. |
| `DRY_RUN` | 0 | `CODEX_REVIEW_DRY_RUN=1` was set, so no review ran. Confirm the resolved MCP flag set, then launch the real pass. Never record it as a completed review. |
| `ERROR` | 3 (documented setup failures), 4 (the runner aborted internally), or 128+N (a signal killed it **before the outcome is recorded** — SIGTERM gives 143; recording is a separate statement immediately after the pipeline returns, so a signal in that single-assignment gap reports ERROR for a review that had, in fact, already finished — known, and not closable in bash, since trap dispatch happens between commands) | The review never started, or it died mid-flight. Fix what the log names and re-run. **Not a clean pass** — there is no review to converge. |

The ERROR exit code is deliberately not a fixed set — branch on `STATUS=`, which is emitted on every one of those paths, and treat the number as diagnosis only. A signalled runner still prints a sentinel but keeps the signal's own 128+N status, because an `exit` inside an EXIT trap cannot override one; the script's header says why that is left alone. It also terminates `codex` and confirms it is gone before writing that line — `codex` outlives a signalled runner and still holds the log's file descriptor, so without that step it appends review prose *after* the sentinel and a run that finished reads as one that never did. `SIGKILL` is the exception that proves the contract — no trap runs, so there is no `STATUS=` tail, which is the "running or dead" case above.

**The exit code and the `STATUS=` line answer different questions**: the exit code says how the *runner* died, `STATUS=` says whether the *review* finished. A signal that arrives after the review completed — while the runner is still writing the `tee` warning, the `CODEX_EXIT=` line and the sentinel itself — gives `STATUS=COMPLETED` at exit 143, because the findings are already in the log. Read them; do not re-run. `143` plus `STATUS=COMPLETED` is a well-formed outcome, not a contradiction, and it is the one case where the exit code is not codex's own — which is why you report `CODEX_EXIT=`. The one exception is the recording statement itself: a signal landing there still reports `STATUS=ERROR` for a review that had, in fact, finished — see the `ERROR` row above.

The script has **no timeout**: Codex is one-shot and its runtime is its own. It
exits 3 on a usage error (missing or empty scope prompt, `codex` not on PATH) or
when every model candidate is refused (see the model fallback below) —
deliberately not 1 or 2, which `codex` itself uses, so "the reviewer failed" never
looks like "the reviewer had opinions".

### ⛔ Scope flags and a custom prompt are mutually exclusive

Verified on 0.146.0, both of these are rejected:

```
error: the argument '--base <BRANCH>' cannot be used with '[PROMPT]'
```

The usage line prints `codex review --base <BRANCH> [PROMPT]`, which looks like it
should work — it does not. **Since the scope prompt is mandatory, the prompt-only
form is the ONLY correct invocation**, and it needs the changes committed on a
branch so Codex can derive the diff itself. If the work is uncommitted, commit it
to a branch first (never review from a bare `main` with a dirty tree) and say you
did.

**⛔ There is no prompt-less fallback.** `--base` and `--uncommitted` exist, but
reaching for either means abandoning the Scope Brief, and a run without the brief
is an incomplete pass by definition — it reports the work the change deliberately
did not do, and you then filter its output by hand, which is the cost the brief
exists to avoid. If the work is uncommitted, **commit it to a branch** and run the
script with a prompt; that is always available, so the fallback never has a case.
Route every invocation through `scripts/run-codex-review.sh`, which refuses to
start without a non-empty prompt.

### Pick the model and effort — the default is far too slow

`codex review` inherits `model` and `model_reasoning_effort` from the user's
`~/.codex/config.toml`, and a reasoning-heavy default turns every pass into a
10–15 minute wait. Override them **per invocation** with `-c`; never edit the
user's config (see the MCP section — same reasoning).

The script applies these defaults itself. Override per run via env:

```bash
CODEX_REVIEW_TIER=terra CODEX_REVIEW_EFFORT=high \
  bash [SKILLS_DIR]/fx-review/scripts/run-codex-review.sh \
  [AGENT_DIR]/team/waits/codex-prompt-<key>.md
```

`CODEX_REVIEW_MODEL=<id>` pins one model instead and wins over the tier; leave it
unset unless a run needs that exact model.

**Default to `terra` at `medium`, resolved at run time to the newest `-terra`
model in `codex debug models`** — the tier is the choice, the version is not, so
no model id is written down here to go stale. The script prints the model it
resolved as `MODEL_RESOLVED: <id>`; report it with the findings. `terra` at
`medium` takes roughly a tenth of the
wall clock of a `sol`/`xhigh` default and is still substantive. Do not trade down to `luna` for
the extra speed: it reported "no blocking defect" on a branch where `terra` at
`medium` found a genuine P1, and a reviewer that finishes fast by finding nothing
is not faster. Reach for `terra`/`high` when you want every site of a class
enumerated and can afford roughly triple the wait. Effort above `high` is not
worth it for review — it found nothing more, and a 15-minute pass makes the
convergence loop unaffordable long before the iteration bound.

The measurements behind this choice are in the commit that made it
(`git log -S gpt-5.6-terra`), not
here: they are one branch on one machine at one point in time, and they date the
moment the models change. They were taken on `gpt-5.6-terra`; the newer `terra`
models the script now resolves to have not been re-measured.

### ⛔ A refused or missing model is a fallback, never a skipped review

Model ids churn faster than this file. The resolved model, or a pinned one, can
still be refused by the API, absent from an older `codex`'s catalog, or
unavailable to the user's account — and **none of those is grounds to skip the pass.** Keep the effort and
find an equivalent model for it. The script does this itself before the review:
it probes each candidate with a one-line read-only `codex exec` at the requested
effort and reviews with the first one accepted, in this order:

1. `CODEX_REVIEW_MODEL`, when it pins one.
2. Same-tier models in `codex debug models` (same last `-` segment, e.g.
   `-terra`), newest first — with no pinned model, the first of these is the
   default above. Where the catalog lists no model of the tier, or cannot be
   read, the script prints `MODEL_RESOLVED: none` and goes straight to steps 3
   and 4 — step 4 alone when the catalog cannot be read.
3. The catalog's own `upgrade.model` successors of those.
4. The model in the user's codex config, with only the effort overridden.

Candidates the catalog lists without the requested effort are skipped unprobed. A
model *absent* from the catalog is still probed — the catalog can be stale, and a
stale catalog is not a refusal. The order never steps down a tier on its own,
which is the "do not trade down to `luna`" rule above.

A substitution prints `MODEL_FALLBACK: requested <a>, reviewing with <b>.` —
**report it with the findings**, so a reader knows which model produced them.
Only when step 4 is refused too does the script stop with `STATUS=ERROR` (exit 3),
printing a `Model refused: <model> — <reason>` line per candidate. Read them: the
cause is auth or network, or no model on this account supports the requested
effort. Either way no review ran — report that cause to the user once and skip
the pass, as the unavailable rule below says; never report it as a clean pass.

Running by hand instead of through the script is no excuse to skip: on a
model error, pick the equivalent the same way and re-run.

### Flags and availability

- Verified on 0.147.0, `codex review` accepts exactly nine options:
  `--strict-config`, `-c/--config`, `--uncommitted`, `--base`, `--enable`,
  `--commit`, `--disable`, `--title`, `-h/--help`. There is **no** `--json`/`-o`
  and **no** `--dangerously-bypass-approvals-and-sandbox` (that is `codex exec`).
  Check `codex review --help` before reaching for anything else.
- Requires `codex` installed and already authenticated. If it is not, STOP and
  report to the user — never run `codex login`.
- If the CLI is unavailable or unauthenticated, report once and skip this pass.
  A refused or missing *model* is not this case — see the fallback above.

## The BLOCKING block — carried in every prompt

Send **`fx-review` § The external-reviewer block, verbatim**, as the last part
of every prompt — the first pass as well as every re-run. That block is the single
mirror both external reviewers use; this skill does not keep its own copy, and
must not paraphrase it.

That section is in two parts, sent on different schedules: **Part 2 (the bar) goes
in every prompt, pass 1 included; Part 1 (the convergence prefix) goes on top of it
from pass 2 only.** On pass 1 send Part 2 alone — Part 1 has nothing to carry and
asks the reviewer to honour a list of prior findings that does not exist.

**Part 1 is also how a re-run gets scoped to a delta** — together with the prior
pass's recorded revision, named in the prompt as the boundary. There is no flag for
it (§ Scope flags and a custom prompt are mutually exclusive), so every run reads
the whole branch and only the prompt narrows what it reports; `dev` Step 6.1 states
that contract in full and is where a caller should read it.


## Codex-specific triage notes

Everything general is in `fx-review` Steps 2–5. Two things are peculiar to a
local run:

- **There are no threads to resolve.** Resolution here means the code is fixed, or
  the finding is a recorded non-issue. An immaterial observation goes straight
  into the closing note rather than into a reply.
- **A fix is a commit, not a push.** Make atomic commits, and re-run `fx-review` Step 7's loop
  against them.

## The gate

A **converged** Codex review — no blocking finding left unresolved
(`[SKILLS_DIR]/dev/references/scope-contract.md` § Convergence) — is the local gate
to PR creation (`dev` Step 4.5 → Step 5) wherever `with local` resolved to Codex.
It is the only local gate; there is no local CodeRabbit review, and no Claude pass,
to converge alongside it. Outstanding **immaterial** observations do not hold the PR; carry them
into its description as a closing note.
