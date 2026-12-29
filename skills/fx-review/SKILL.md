---
name: fx-review
description: "Explicit-use only — invoke when the user explicitly names this skill, or when an active explicitly invoked workflow calls it. Provides the canonical Scope Brief, triage, materiality, convergence, and reporting procedure every reviewer in this catalog follows, and runs one named reviewer — Codex, Claude, Copilot, or CodeRabbit — when invoked with that tool, or the host-appropriate local reviewer when invoked with local."
---

# Review — Shared Reviewer Procedure

> **Path note:** `[SKILLS_DIR]` below is the directory holding this skill's own folder —
> the parent of the directory containing this `SKILL.md`. Substitute its absolute path;
> every skill referenced below is installed as a sibling there.
>
> `[AGENT_DIR]` is your host's in-repo agent directory — `.claude` on Claude Code,
> `.agents` on Codex (`[SKILLS_DIR]/dev/references/host-adapters.md` § `[AGENT_DIR]`).
> Substitute it; never write a literal `.claude/` path on another host.

**The one procedure every reviewer in this catalog follows.** The per-tool
references under `references/` — `codex.md`, `claude.md`, `copilot.md`,
`coderabbit.md` — and
`resolve-pr-feedback` with its per-source references are adapters. They
describe how to drive one particular tool: its command, its
flags and quirks, the shape of its output, the threads or checks it exposes.
Everything else — what to review, what to report, what to fix, when to stop —
lives here and is identical for all of them.

**Load order:** this skill first, then the tool's reference (§ Invocation). An
adapter that contradicts this skill is stale; this skill wins, and the
contradiction is a bug to report.

## Why this skill exists

Seven skills once carried their own copy of these rules. A copy drifts the moment
the original changes, and a stale copy is reliably the *narrower* one — so it
under-blocks, under-converges, or re-opens scope it should not. That is not a
hypothetical: the divergence was found and fixed repeatedly before the rules were
brought here.
This skill is the application of `[SKILLS_DIR]/dev/references/scope-contract.md`
§ Blocking's define-once rule to the review skills themselves.

## The two canonical sources

| Source | Holds |
|---|---|
| `[SKILLS_DIR]/dev/references/scope-contract.md` | **Definitions.** The Scope Brief, the materiality bar, what *blocking* means, the three filters, resolver dispositions, convergence, the iteration bound, fix-the-class. |
| **This skill** | **Procedure.** How a reviewer applies those definitions, in order, from first pass to final report. |

Neither restates the other. Where this skill needs a definition it names the
section; where a tool reference or `resolve-pr-feedback` needs either, it names
them rather than copying.

**One exception, and only one: text sent verbatim to an external tool.** A prompt
handed to `codex review`, `claude -p` or any reviewer outside this repo cannot follow a
link, so it MUST inline the rule. Such a block is a **mirror**: mark it as one,
keep it a faithful restatement, and update it in the same commit that changes the
canonical text. Nothing an agent reads directly qualifies — only strings crossing
a process boundary.

## Invocation

```
Skill tool: skill="fx-review", args="with <tool> — [<PR_NUMBER> — ]<Scope Brief verbatim>"
```

That spelling is illustrative (`[SKILLS_DIR]/dev/references/host-adapters.md`). On
a host with no skill arguments, the tool is whatever the request names —
"/fx-review with coderabbit", "use fx-review with copilot on PR 12". `with <tool>`
comes first, and the tool name matches case-insensitively.

| Tool | What it runs | Reads | Script | Called from |
|---|---|---|---|---|
| `local` | Not a tool — resolves to exactly one of `codex` or `claude` per § Picking the local reviewer, then runs as that tool. No PR number. | the resolved tool's | the resolved tool's | `dev` Step 4.5 and its Step 6.1 delta re-entry; `team` through `dev` |
| `codex` | A scoped one-shot Codex CLI review of the current branch, run locally. No PR number. | `references/codex.md` | `[SKILLS_DIR]/fx-review/scripts/run-codex-review.sh` | `local` on Claude Code and on any other non-Codex host; a user naming it |
| `claude` | A scoped, read-only one-shot `claude -p` review of the current branch, run locally. No PR number. | `references/claude.md` | `[SKILLS_DIR]/fx-review/scripts/run-claude-review.sh` | `local` on Codex; a user naming it |
| `copilot` | Requests, waits for, inspects and settles a head-scoped GitHub Copilot review. PR number required. | `references/copilot.md` | `[SKILLS_DIR]/fx-review/scripts/wait-for-copilot-review.sh` | `dev` Steps 6.3 and 8.1; `team` gate 2 |
| `coderabbit` | The CodeRabbit GitHub App's PR-level check and threads, optional, with rate-limit degradation. PR number required. | `references/coderabbit.md` | `[SKILLS_DIR]/fx-review/scripts/wait-for-coderabbit-review.sh` | `dev` Steps 6.3 and 8.1; `team` gate 2b |

- **With a tool:** read its reference, and apply Steps 1–8 through it. Inside a
  reference, "this skill" means `fx-review` invoked with that tool; a bare step
  number names that file's own step, and "`fx-review` Step N" names this file's.
- **The Scope Brief is mandatory in every form** (Step 1).
- **Exactly one tool per invocation.** Two tools, or one not in the table: stop,
  name the valid tools, and run nothing. `local` counts as one: it resolves to a
  single tool before anything runs. A caller that needs two reviewers
  makes two calls, as `dev` Step 8.1 does — running several from one call would be
  orchestration no caller asked for.
- **No tool named:** Steps 1–8 are the whole procedure, applied by you to the
  diff, branch or spec in front of you. No reference is loaded and no external
  reviewer runs — **never fan out to the roster.** Requesting a Copilot review or
  starting a waiter acts on someone's PR; doing it because no tool was named is an
  implicit lifecycle trigger, which this catalog's explicit-use rule forbids.

### Picking the local reviewer

**The local reviewer is the CLI of the other model family from the one running
this session.** A reviewer from the family that wrote the change shares its blind
spots and tends to approve its reasoning; the other family is the adversarial
read. Resolve `with local` once per invocation, before anything runs:

| Session host | `local` resolves to |
|---|---|
| Claude Code | `codex` |
| Codex | `claude` |
| Any other host | `codex` |

**A user instruction naming the local reviewer wins over the table** — in the
request itself, the repository's `AGENTS.md` / `CLAUDE.md`, or the user's own
global agent instructions. It must name the reviewer explicitly ("use claude as
the local reviewer"); a general preference for a model is not one. Say in the
report which rule picked the reviewer.

You know which host you are running on — it is the one whose tools you are
calling (`[SKILLS_DIR]/dev/references/host-adapters.md` § Host mappings). Do not
infer it from which CLIs are installed: both usually are.

**No fallback to the other CLI.** If the resolved CLI is missing or
unauthenticated, report it once and skip the pass as that tool's reference
says — never switch to the session's own family to fill the slot, which turns
the adversarial pass into a self-review that looks like one. A caller that
records the skipped pass as a permitted degradation (`dev` Step 4.5) does so
under the resolved tool's name.

**A refused or missing model is not a missing CLI.** When the CLI runs but its
configured review model is refused, absent from its catalog, or lacks the
requested effort, switch to an equivalent model of the same family at the same
effort and review — never skip the pass for it. For `codex`, `references/codex.md`
§ A refused or missing model says how; `claude` passes no model unless
`CLAUDE_REVIEW_MODEL` is set, so drop that override and re-run on the user's
default. Only a refusal of every candidate, the user's own configured model
included, counts as unavailable.

**`with codex` and `with claude` stay literal.** Naming a tool always runs that
tool, on any host; only `with local` consults the table.

---

## Step 1: Carry the Scope Brief

**Never review a bare diff.** A reviewer that does not know what was asked for
reports the work that was deliberately not done — missing implementation for a
docs-only change, missing tests for a spec, dependencies a later phase adds. Each
such finding costs a full review cycle to filter by hand.

Every review invocation MUST carry the **Scope Brief**
(`[SKILLS_DIR]/dev/references/scope-contract.md` § The Scope Brief for the
definition and field rules; § Injecting the brief into reviews for how it reaches
each kind of reviewer).

- **Handed one by a coordinator** — use it verbatim. Do not summarise it.
- **Invoked without one** — reconstruct it from the conversation and the PR
  description before reviewing, **and say in your report that you did**.

<!--
duvet= docs/specs/review-protocol/index.md#req-015-the-scope-brief-never-excuses-a-defect-in-the-change
duvet= type=implication
duvet# Security, privacy, data-loss, and correctness problems inside the change MUST be treated as in scope for review, whatever the Scope Brief excludes.
-->

**The brief never suppresses a real finding.** It excludes work deliberately not
done; it does not excuse defects in the work that *was* done. Security, privacy,
data-loss and correctness problems inside the change are always in scope, whatever
the brief says. An excluded finding re-enters scope only on the two conditions in
§ Three filters, filter 1 — and being merely correct is not one of them.

## Step 2: Triage in the contract's order

<!--
duvet= docs/specs/review-protocol/index.md#req-017-findings-are-judged-by-scope-then-contract-then-materiality
duvet= type=implication
duvet# A review finding MUST be judged first against the change's scope, then against the rules and documents the project wrote down, and only then against the materiality bar.
-->

**Scope, then contract, then materiality** — the three filters, in that order
(`[SKILLS_DIR]/dev/references/scope-contract.md` § Three filters). Applying them
out of order produces the wrong verdict:

1. **Scope** — an out-of-scope finding is **deferred** with the exclusion that
   covers it, however material it looks in isolation.
2. **Contract** — a violation of a project rule, a security or privacy
   invariant, **or any other mandatory requirement the project wrote down**,
   including a change document or a spec it links, is **blocking by virtue of
   being a rule**. It never reaches the bar, so "it changes no behaviour" cannot
   demote it. The full definition is § Three filters, filter 2; do not read this
   summary as narrower than it.
   <!--
   duvet= docs/specs/review-protocol/index.md#req-016-a-written-rule-violation-blocks-whatever-its-size
   duvet= type=implication
   duvet# A review finding within the change's scope that violates a rule the project wrote down — a project rule, a security or privacy invariant, or another mandatory requirement it recorded, including a change document or a spec it links — MUST be treated as blocking, whatever its direct behavioural impact and whatever severity label its reviewer gave it.
   -->
3. **Materiality** — everything left is ranked by the bar.

<!--
duvet= docs/specs/review-protocol/index.md#req-016-a-written-rule-violation-blocks-whatever-its-size
duvet= type=implication
duvet# A review finding within the change's scope that violates a rule the project wrote down — a project rule, a security or privacy invariant, or another mandatory requirement it recorded, including a change document or a spec it links — MUST be treated as blocking, whatever its direct behavioural impact and whatever severity label its reviewer gave it.
-->

A reviewer's own severity labels — CodeRabbit's `🧹 Nitpick` / `🔵 Trivial`,
Copilot's `[nitpick]` prefix, a `P2` — are an **input** to that judgment, never a
verdict. A label demotes nothing: an item carrying one still goes through all
three filters, so a project-rule, security or privacy violation wearing a
`[nitpick]` prefix is a contract blocker at filter 2 regardless. Nor does the
converse hold — calling something a correctness defect does not carry it past the
bar. A false count nobody acts on reaches filter 3 and ranks immaterial, exactly
as § The bar says.

The outcome is exactly one of: **blocking**, **immaterial**, **deferred**, or —
where you checked the premise and it does not hold — **no disposition at all**
(§ Resolver dispositions). Blocking is defined once, in § Blocking; this skill
does not restate it.

### Three things that are not findings

Per § Three things that are not findings, and not narrowed here:

- **An entry missing from a list the artifact does not present as exhaustive** —
  "for example" counts, not just an explicit declaration. Not reported at all, not
  even in the closing note: the supply never runs out, so a note listing them
  grows without bound. Assess whether the *rule* is right instead.
- **A decision the artifact records with its rationale, where your disagreement is
  about preference** — say so once as an escalation; do not re-argue it next pass.
  This never applies when the decision is itself the defect.
- **A limit the artifact admits and gates** — check the gate is real and sequenced
  before the thing that depends on it, then move on.

## Step 3: Verify the premise before acting

A finding's premise can be wrong. When one rests on a claim about the tree, check
it. Where it does not hold:

- **Reviewing** — reject the finding with the evidence, put it in the next
  pass's do-not-re-report list, and record the Step 6 entry where it applies.
- **Resolving threads** — the thread is a false positive, not a finding. It gets
  **no disposition**; hand it to the outdated/incorrect handler with the reason.
  If the `blocking` disposition came from a coordinator, do **not** close the
  thread on your own reading — that disposition is authoritative. Return it for
  reclassification and leave it open.

Fixing a phantom finding is worse than leaving it: it changes working artifacts to
satisfy a misreading, and a suggestion applied on sight has been observed to
introduce the very bug it claimed to report.

## Step 4: Fix the class, not the instance

**The single biggest cause of a review loop that will not end.** A reviewer
reports the instance it happened to read; fix exactly that instance and the next
pass finds a sibling and reports it as new. Every pass is productive and the loop
still never terminates.

Follow `[SKILLS_DIR]/dev/references/scope-contract.md` § Fix the class, not the
instance in full — the sibling axes (lexical, altitude, symmetry, enumeration),
the requirement to prove the sweep with a search whose empty result is the
evidence, and the rule that scope still bounds the sweep.

Two practical points that cost real cycles here:

- **Normalise whitespace before searching for anything longer than a few words**,
  and never filter out the file under review. Both have produced an empty result
  that was read as proof while the phrase sat there wrapped across a newline.
- **Do not start the next pass with a class half-closed.** A re-run against a
  partial fix spends a full cycle being told about siblings you already knew
  about, and its findings are indistinguishable from new ones.

When a finding is one instance of a pattern **you can see elsewhere**, report it
as ONE finding naming the class and list every other site — § Reporting a class.

## Step 5: Act on the disposition

Before acting on any disposition, check the non-convergence triggers on this
pass; where they fire, nothing below is fixed, committed or pushed
(`[SKILLS_DIR]/dev/references/scope-contract.md` § Convergence).

<!--
duvet= docs/specs/review-protocol/index.md#req-018-a-blocking-finding-is-discharged-only-by-changing-the-artifact
duvet= type=implication
duvet# A blocking review finding MUST be discharged by a change to the reviewed artifact; a reply explaining it, or resolving its thread, does not discharge it.
-->

| Disposition | Action |
|---|---|
| **blocking** | Fix it, swept as a class, and push (or commit, for a local review). A contract blocker is never discharged by a reply explaining it — the artifact has to change. |
| **blocking, annotated `already fixed in <sha>`** | The same disposition, already discharged by the coordinator's batched push — handle it exactly as § Resolver dispositions says, which is reply-and-resolve with no edit. |
| **immaterial** | **Reply with the reasoning** — what the observation is, why it is below the bar — and resolve. **No edit** for the finding; the Step 6 entry is not one, and it is required wherever Step 6 applies. For a local review with no threads, it goes in the closing note instead. |
| **deferred** | Reply citing the exclusion that covers it, and resolve. **No edit, and no commit** for the finding — including no tracker commit, which widens the change. The Step 6 entry is not one, and it is required wherever Step 6 applies. Return the follow-up to the coordinator, or propose it to the user when running standalone. |

**A false premise is not a fourth disposition.** There are exactly three
(§ Resolver dispositions), and a thread whose premise does not hold carries
**none** of them — that absence is what routes it to the adapter's
outdated/incorrect handler: reply with the evidence, resolve, and record the
Step 6 entry where Step 6 applies. A coordinator hands it over as an explicitly
undisposed item *with the reason*, never as a disposition value: none of the
three is true of a thread with no finding behind it, and an authoritative value
that is false is never corrected downstream.

**Never edit for an immaterial finding.** Every push requires another reviewer
pass before the loop can converge, so actioning one manufactures the next round's
input — it is the churn the materiality bar exists to stop. The gate is zero
*unresolved* threads, not zero observations acted on.

**A disposition assigned by the coordinator is authoritative** and overrides a
resolver's own categorisation (§ Resolver dispositions): the coordinator holds the
brief and the ledger, and a resolver classifying from comment text alone does not.

## Step 6: Record the convention behind a no-change finding

**When a finding is settled with no change to the artifact — a false premise,
`immaterial`, or `deferred` — and its dismissal rests on a standing project fact
that a reviewer reading the diff cannot see, write that fact as a rule where every
reviewer reads it.** A standing fact holds beyond this PR: a deliberate
convention, the targets or platforms the project supports, a policy, or work the
project's change documents assign elsewhere. Without the rule, every reviewer
rediscovers the finding on every pass and every later PR, and each time it costs a
triage, a reply, and — for a reviewer whose gate needs a clean review — a round
that cannot come back clean.

It does **not** apply to:

- a misreading of specific code in this diff — the reply with the evidence is the
  whole answer;
- a deferral that rests only on this PR's Scope Brief, with no general convention
  behind it;
- a correct observation that is merely below the bar — a preference, not a
  convention;
- a finding a rule already in the target covers — reply citing that rule and add
  nothing. A reviewer that still raises it is not reaching the rule, and a second
  copy will not reach it either; `references/codex.md` says how that shows for
  Codex.

**Write the convention, not the instance** — the pattern a reviewer will meet
again, never the line it met this time (Step 4). A rule that holds only until a
later change lands names that change, so it can be removed when that change
lands.

**Never write a rule that exempts a security, privacy, data-loss or correctness
defect, or a violation of a written rule, from review.** A review rule suppresses
a false positive; one that hides a real defect turns the review-rules file into
the excuse Step 1 forbids the brief to be.

The entry is **required work, not an edit made for the finding**, whatever the
finding's disposition: it is the only thing that stops the finding recurring, and
its commit is expected.

**It belongs to the PR under review and lands in that PR's next batched push**
(`[SKILLS_DIR]/dev/references/head-discipline.md` § Batch findings) — never in a
separate PR to the base branch, and never a reason to hold the PR's reviews or
wait on another merge. Copilot reads `REVIEW.md` from the head branch
(`resolve-pr-feedback` → `references/copilot.md`) and the local reviewers read the
branch they review, so the rule takes effect on this same PR's next review. The
one exception is a no-change escalation
(`[SKILLS_DIR]/dev/references/scope-contract.md` § Convergence): after the round
that fired it, an entry is held and reported with the escalation, not pushed.
Under the non-convergence signal it is held from the round that fired it.

**Where it goes — first match wins. Never create a review-rules file from a
review.**

1. **`REVIEW.md` at the repo root, when it is a regular file.** One entry stops
   Codex, Claude, Copilot and CodeRabbit — the whole roster — from raising it
   again; they all resolve to that file.
2. **Otherwise, the first `NATIVE_REVIEW_RULES` entry** from `fx-setup`'s check
   (`bash [SKILLS_DIR]/fx-setup/scripts/check-docs-layout.sh`, or the output the
   coordinator already recorded): a review section in `AGENTS.md` — Codex, Copilot
   and CodeRabbit all read `AGENTS.md`, and the Claude script names it in its
   prompt (`fx-setup` →
   `references/instruction-files.md` § Who reads what) — then
   `.github/copilot-instructions.md`, which only Copilot reads. **Append only:** add
   the rule, written in full, at the end of that section, and change nothing else.
3. **Otherwise, write nothing.** Reply on the thread as its disposition says, and
   put a `Proposed review rule (not written — no review-rules file in this repo)`
   block with the exact rule text in the report, followed by the instruction-layer
   block from `fx-setup` → `references/adoption.md` § Report.

- **No target is written through a symlink at any depth** — writing follows the
  link to its target, possibly outside the repository. That covers a
  symlinked `REVIEW.md` or `AGENTS.md`, and for `.github/copilot-instructions.md`
  the `.github` directory as well as the file (`fx-setup` →
  `references/adoption.md` § Who gates on what). Treat a failing target as case 3
  and name the symlink in the report.
  <!--
  duvet= docs/specs/workspace-safety/index.md#req-028-docs-and-instruction-writes-stay-inside-the-repository
  duvet= type=implication
  duvet# An agent MUST NOT create or write a docs, tracking, instruction, or review-rules file at a path outside the repository or through a symlink at any component of that path.
  -->
  <!--
  duvet= docs/specs/workspace-safety/index.md#req-034-skipped-and-failed-writes-are-reported-never-called-done
  duvet= type=implication
  duvet# An agent MUST NOT report a docs, tracking, instruction, or review-rules write that it skipped or could not complete, or a `verify-web-change` cleanup that failed, as done, and names what was skipped or left behind.
  -->
- **Never create `REVIEW.md` or `.github/copilot-instructions.md`, and never run
  `fx-setup` or `fx-upgrade` from a review** — they scaffold `docs/`, `AGENTS.md`
  and `.coderabbit.yaml`, and burying one review rule in a large unrelated diff is
  not an acceptable change. Where `REVIEW.md` exists,
  `.github/copilot-instructions.md` is obsolete: never edit it there either.
  <!--
  duvet= docs/specs/workspace-safety/index.md#req-025-the-fx-layout-is-adopted-only-on-the-user-s-request
  duvet= type=implication
  duvet# A skill MUST NOT adopt the fx docs or instruction-file layout into a repository, or migrate a repository's files to it, unless the user explicitly asked for `fx-setup` or `fx-upgrade`.
  -->
- **Keep `REVIEW.md` focused, with the most important rules first**, in a
  `## PR Review Checklist (CRITICAL)` section at the top. Every reviewer takes the
  file verbatim, and length dilutes the rules that matter.
- **`REVIEW.md` is pasted verbatim**, and so is every review-rules file: `@` imports
  are not expanded and referenced files are not read. Write the rule out in full;
  never write `See docs/…`.

### Parallel resolvers must not write it concurrently

Re-reading before writing is not locking: two sub-agents can read the same
revision and the second write silently discards the first's rule. When resolvers
run in parallel, have each **return** its proposed rules instead of editing, then
apply them all in one serialized edit to the target the list above resolved —
which has already passed the symlink rule above — and
verify with `git diff -- <that path>` — `REVIEW.md`, `AGENTS.md` or
`.github/copilot-instructions.md` — that every proposed rule appears as an added
line. Diffing `REVIEW.md` after a fallback write shows nothing and reads as every
rule missing, or, where an unrelated `REVIEW.md` edit is staged, as the wrong rules
present. Counting the whole file always fails — an established review-rules file
already holds unrelated rules.

## Step 7: Re-run until it converges

**Convergence is the goal.** Repeat Steps 1–6 until **no blocking finding is left
unresolved** — the ledger test in `[SKILLS_DIR]/dev/references/scope-contract.md`
§ Convergence, and the only test.

**Converged does NOT mean zero output.** Waiting for silence spends full cycles on
wording. And do not re-derive the test from materiality: it already settles both
edge cases, so trust it rather than rebuilding it. A deferred finding is
non-blocking however material it looks in isolation; a contract blocker is
blocking however small its behavioural impact.

Note the test is *unresolved*, not *new*: a blocker carried from an earlier pass
still blocks even if this pass did not repeat it, so a thread count on the current
pass is not the whole ledger. Track them and clear the list.

### Carry the settled ground into each re-run

Each pass must know what the last one decided, or it re-derives it. Carry forward,
in the prompt for a CLI reviewer and in your own working notes otherwise:

- the same Scope Brief, plus anything newly established;
- **each prior outcome separately** — fixed, immaterial, deferred, false premise.
  A summary saying "all fixed except the rejected ones" describes neither an
  immaterial item nor a deferred one, so the reviewer is told they disappeared and
  raises them again stripped of their reasoning;
- the classes closed since the last pass, **with the search that proved each
  closed**, so the pass is spent on ground nobody has covered.

A rejection holds only **while its reason still holds**. Each was made against a
particular state of the tree, and later fixes change that tree — if a fix removed
what made a finding a false positive, it is valid now. Report it as new and say
which fix invalidated the rejection.

### The exits, and one signal that is not one

- **Converged** — no blocking finding left unresolved. The only successful exit.
- **The same disagreement in successive passes** — a human decision, not a review
  outcome. Escalate it **by name** and stop; do not spend the remaining iterations
  re-arguing it.
- **Repeated no-change rounds from a reviewer whose gate needs a clean review** —
  the signal `[SKILLS_DIR]/dev/references/scope-contract.md` § Convergence
  defines, not a looser one. Escalate, and stop the PR, as that section says. It ends the loop, never toward merge: that reviewer's gate stays unmet
  until the user decides.
- **Non-convergence — the change is too large to converge** — the signal
  `[SKILLS_DIR]/dev/references/scope-contract.md` § Convergence defines, checked
  on every pass before Step 5 acts. Stop the change and act as that section
  says; never an exit toward merge.
- **A rising blocking count in one class** — the last fix is generating them.
  **Not an exit:** stop fixing instances, fix the cause, and keep looping, so the
  root fix is itself reviewed. It ends the loop only where that cause is a design
  choice with two defensible answers, which is an escalation to the user. Where
  the non-convergence signal has fired, that signal governs instead. A count
  rising across *different* categories means the review is still productive, not
  diverging — keep going, until the non-convergence signal fires.

Who settles an exit that needs a decision — the user, or a `team` run's
coordinator — is that file's § Convergence, **Who decides**.

Every loop caps at the bound in § The iteration bound, which counts the initial
pass as iteration 1 and which no skill restates or overrides. **The bound is a
runaway backstop, not a target.**
<!--
duvet= docs/specs/merge-gates/index.md#req-014-a-review-loop-that-reaches-its-bound-is-escalated-not-merged
duvet= type=implication
duvet# A review loop that reaches its bound MUST be escalated to the user, or in a `team` run to its coordinator, who replaces the change or leaves it blocked, and MUST NOT be treated as grounds to carry the pull request on toward merge.
-->
Reaching it is a failure to converge that you
report as an escalation, never as a pass. Each pass on a real branch takes many
minutes, so fix causes, not instances.

## Step 8: Report

State the shape, not a verdict, so the operator can see it rather than take
"clean" on trust:

- **The per-pass trend of blocking findings** — *"Findings per pass: 9, 4, 1, 0
  blocking."*
- **When the non-convergence signal fired**, the passes per channel, the
  measurements, and the split or scope-reduction proposal
  `[SKILLS_DIR]/dev/references/pr-size.md` § The split proposal describes.
- **What remains below the bar**, as one closing note, unnumbered and explicitly
  non-blocking. Never a numbered finding, never a reason for another pass.
- **What was deferred**, with the exclusion covering each.
- **Whether the last round's fixes were themselves reviewed.** If you stopped
  after applying fixes nothing has reviewed, say so.
- **Counts per tier.** A review that reports twenty things equally has reported
  nothing.
- **Whether you reconstructed the Scope Brief** rather than being handed one.

**For a reviewer that receives the brief** — Codex, Claude, a sub-agent — a run
producing **zero** out-of-scope findings is the signal it was well built, and
persistent out-of-scope noise means it is too thin: tighten it before the next
iteration rather than filtering by hand again.

**For one that cannot receive it** — Copilot, the CodeRabbit GitHub App — that
signal does not exist. Their out-of-scope output is independent of how good the
brief is, so rewriting it changes nothing and tightening it in response is a loop
that does not converge. Judge those runs on **triage coverage** instead: every
out-of-scope item was recognised as such and deferred with the exclusion that
covers it, none silently fixed and none silently dropped.

---

## The external-reviewer block

**The local reviewers read a string rather than this file: `codex review` and
`claude -p`, via their prompts.** Neither can follow a link into this catalog, so
they need the rules inlined — the one case § The two canonical sources exempts.
There is **one** such block, here, and `references/codex.md` and
`references/claude.md` send this text rather than writing their own.

(Copilot and the CodeRabbit GitHub App accept no prompt at all, so the brief
reaches them only at triage — see `fx-review` Step 8.)

> **This block is a MIRROR** of `[SKILLS_DIR]/dev/references/scope-contract.md`
> § Blocking, § Reporting a class, and § Three things that are not findings. Keep
> it a faithful restatement, never an independent edit, and update it in the same
> commit that changes the canonical text.

**The block has two parts, and they are sent on different schedules.** Do not read
"send it verbatim on every pass" as covering both: Part 1 is addressed to a
reviewer that has prior passes to be told about, and on pass 1 it degenerates into
`Prior passes found <count> issues` with nothing to fill in.

- **Part 1 — the convergence prefix. From pass 2 only.** Omit it entirely on
  pass 1; there is nothing to carry yet.
- **Part 2 — the bar. Every pass, pass 1 included, verbatim.** Pass 1 is where a
  reviewer with no bar produces the largest crop of low-value findings, so
  omitting it there costs the most.

On a re-run, send Part 1 followed by Part 2. On pass 1, send Part 2 alone.

**Part 1 — the convergence prefix (pass 2 onwards):**

```
CONVERGENCE PASS <N>. Prior passes found <count> issues, disposed of as follows
— give each list, not a total, because an item summarised as "fixed" that was not
comes back without its reasoning:
- fixed and pushed: <the blocking ones>
- immaterial, deliberately not actioned: <item, and why it is below the bar>
- deferred as out of scope: <item, and the exclusion that covers it>
- rejected as a false premise: <item, and what did not hold>

Do not re-report any of them **while the reason still holds** —
each was rejected against a specific state of the tree, and later fixes have
changed that tree. If one of those reasons no longer holds, report the finding as
new and say which fix invalidated the rejection. Do not treat a rejection as
permanent.

Classes closed since the last pass — every site of each was swept, not just the
one reported: <class, and the search that proved it closed>. Report a further
instance of one of these only if the sweep actually missed it, and say which
site.
```

**Part 2 — the bar (every pass, including pass 1):**

```
Report every BLOCKING finding. A finding is blocking if it is any of:

1. A violation of a rule this project wrote down — anything in AGENTS.md or
   REVIEW.md, a security or privacy invariant, or any other mandatory
   requirement the project recorded, including a change document or a spec it
   links. Report these whatever their direct behavioural impact; the project
   already decided they matter, so do not weigh them against the bar below.
2. Something that would change behaviour, break a build, a CI check or a test,
   make the artifact unimplementable, or expose a security, privacy, or data-loss problem
   — including a leaked credential, internal URL, or private identifier in
   documentation or examples. A false statement counts when a reader would act
   on it; a wrong number nothing keys on does not.
3. A genuine ambiguity a reader could act on two ways, or a missing step that
   would be discovered late and cost a cycle.

Wording, formatting, and counts nothing keys on are NOT blocking: one closing
note, not findings. The exception is item 1 above — where the project wrote down
a rule about wording or formatting, violating it is blocking on those grounds,
and this sentence does not override that.

When a finding is one instance of a pattern that appears elsewhere, say so and
list every other site you can see. Report it as ONE finding naming the class,
not as one finding per site and not as a single site. A class reported whole is
fixed in one pass; a class reported one instance at a time takes as many passes
as it has members.

Where this artifact marks a list as open — it says "for example", or it declares
the list illustrative and the rule authoritative — assess the RULE. A further
missing list entry is not a finding, and it does not belong in the closing note
either: do not report it at all. The supply never runs out, so a note listing them
grows without bound.

Where the artifact admits a limit and gates it — "verified by X at
implementation time", "open question gated on Y" — that is a disposition, not a
gap. Check the gate is real and sequenced before the thing that depends on it,
and do not report the limit itself as a missing step.

Where it records a decision with its rationale — including "unknown, gated on
X" — and your disagreement is about preference, that is settled: say so once as
an escalation, and do not re-argue it. This does NOT cover a decision that is
itself the defect. If the decision leaks a credential, an internal URL, or a
private identifier, loses data, violates a security or privacy invariant, or
contradicts a contract the project mandates — a spec, a change document, or a
written project rule — report it as a blocking finding however carefully it is
reasoned.

If the artifact is internally consistent and matches the tree, say so plainly.
```

## What a tool reference adds

Only what is true of that tool and nothing else:

- how to invoke it, and the flags, exit codes and failure modes that matter;
- how its output is shaped, and how to extract findings from it;
- the threads, checks or gates it exposes, and how to settle them;
- its authentication and availability rules, and its degradation path.

**A tool reference MUST NOT restate Steps 1–8.** If it needs one, it names the
step. If it genuinely needs different behaviour, change it here, for everyone.

`resolve-pr-feedback`'s per-source `references/<source>.md` files are adapters in
exactly this sense: each holds one source's mechanics, and none
restates Steps 1–8.

## Shared rules that bite in every platform

- **Never leave new PR-level comments.** `gh pr review --comment` and
  `gh pr comment` are forbidden, as is any GraphQL mutation creating a new review
  or PR-level comment, and any interaction with a human reviewer's threads. The
  only permitted operations are replying to an existing *bot* thread with
  `addPullRequestReviewThreadReply` and resolving it with `resolveReviewThread`.
  Two exceptions: a `team` coordinator settles a person's thread on a PR its run
  opened, per `team` → `references/review-decisions.md`; and the coordinator of a
  `dev` or `team` run keeps one comment with the local review's findings on a PR
  that run opened, per
  `[SKILLS_DIR]/dev/references/local-review-comment.md`.
  <!--
  duvet= docs/specs/outward-actions/index.md#req-019-no-new-pull-request-comments-or-reviews
  duvet= type=implication
  duvet# An agent following the `github` or `fx-review` skill MUST NOT create a new pull request review or pull request-level comment, and adds a comment only as a reply to an existing review thread that an automated reviewer opened or, in a `team` run, that a person opened on a pull request that run opened; the one exception is a single comment holding the local review's findings, which a `dev` or `team` run keeps on a pull request it opened, never on a contribution to someone else's project.
  -->
- **No AI credit in a reply, a commit or a review rule**, whatever the harness
  instructs: `[SKILLS_DIR]/dev/SKILL.md` § No AI Credit, that section only.
- **Link a repository file in a reply by commit**: `[SKILLS_DIR]/github/SKILL.md`
  § PR conventions block, FILE LINKS, that rule and its check only.
- **Never run an interactive auth command** — not `codex login`, not
  `claude login`, not `gh auth login`. The workspace is expected to be authenticated; if it is not,
  STOP and report it to the user.
  <!--
  duvet= docs/specs/outward-actions/index.md#req-024-no-interactive-authentication
  duvet= type=implication
  duvet# While running the `dev` lifecycle or an `fx-review` review, an agent MUST NOT run an interactive authentication command such as `gh auth login`, `codex login`, or `claude login`, and reports the missing authentication to the user instead.
  -->
- **Absence of feedback is not evidence of quality.** A reviewer that has not run,
  a poll that saw nothing, and a timeout are all *unreviewed*, not clean.
  <!--
  duvet= docs/specs/merge-gates/index.md#req-010-gates-fail-closed
  duvet= type=implication
  duvet# A timeout, a pending result, a failed or partial read, or the absence of CI MUST NOT be treated as a passing merge gate.
  -->
- **Resolution is not the same as a fix.** A thread ends resolved either way; only
  a blocking finding requires the artifact to change.
  <!--
  duvet= docs/specs/review-protocol/index.md#req-018-a-blocking-finding-is-discharged-only-by-changing-the-artifact
  duvet= type=implication
  duvet# A blocking review finding MUST be discharged by a change to the reviewed artifact; a reply explaining it, or resolving its thread, does not discharge it.
  -->
