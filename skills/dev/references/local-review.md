# Local Review: Remediation and Convergence

Part of `dev` Step 4.5. Step numbers, and § sections this file does not hold, are `dev` SKILL.md's; `references/<x>.md` paths are relative to the `dev` skill directory.

## Remediation and Delta Verification

**Note every completed pass before fixing anything from it** (`references/local-review-comment.md` § Notes after each round).

**Record each finding's class, not just its location** (`references/scope-contract.md` § Fix the class, not the instance). A reviewer reports the instance it read; the ledger entry names the defect pattern and every site in the change's surface that exhibits it, so a fix closes the class rather than buying the next cycle its input. A ledger entry is not resolved while a sibling of its class is open, and a reviewer MUST NOT be re-run with a class half-closed.

Fix every **blocking** ledger entry (`references/scope-contract.md` § Blocking): everything classified `required-by-contract` or `regression-caused-by-change`, plus any entry blocking by tier — a reviewer-originated Material or Substantive finding blocks even where no written rule names it. After a fix commit:

1. Rerun the reviewer or check that originated the blocking finding.
2. Rerun tests affected by the delta.

A local finding settled with no change gets the review-rule entry `fx-review` Step 6 requires, where that step applies, in this same pre-push batch — the Step 4.7 push carries it, so the hosted reviewers meet the rule on their first pass.

Do not rerun the local reviewer merely because `HEAD` changed. Deduplicate repeated or reworded findings against the ledger; they do not start a new cycle. When `/dev` invokes reviewer subskills, this contract classification and bounded stopping policy takes precedence over generic instructions to resolve every actionable finding or rerun until clean.

**The materiality bar applies to judgment-originated findings only** — things a reviewer raised on its own reading, rather than violations of a rule the project wrote down (`references/scope-contract.md`). One of those must clear the bar before it can be treated as blocking. Materiality is a **separate ledger field**, not a fourth classification — every entry still carries exactly one of the three classifications in `references/finding-ledger.md`, plus a materiality tier. An observation that would change nothing if it shipped uncorrected is recorded as `follow-up/out-of-scope` with materiality `immaterial`, and never triggers a rerun.

<!--
duvet= docs/specs/review-protocol/index.md#req-016-a-written-rule-violation-blocks-whatever-its-size
duvet= type=implication
duvet# A review finding within the change's scope that violates a rule the project wrote down — a project rule, a security or privacy invariant, or another mandatory requirement it recorded, including a change document or a spec it links — MUST be treated as blocking, whatever its direct behavioural impact and whatever severity label its reviewer gave it.
-->

**Rule violations are blocking regardless of materiality.** Anything Step 2.5 defines as `required-by-contract` — project, security, privacy, test and merge rules the project wrote down — is blocking by virtue of being a rule, whatever its direct behavioural impact.
<!--
duvet= docs/specs/review-protocol/index.md#req-017-findings-are-judged-by-scope-then-contract-then-materiality
duvet= type=implication
duvet# A review finding MUST be judged first against the change's scope, then against the rules and documents the project wrote down, and only then against the materiality bar.
-->
The contract filter runs before the bar, exactly as `references/scope-contract.md` § Three filters specifies, so the coordinator can never demote a violation the reviewer correctly marked blocking. Two shapes in particular are non-findings and MUST NOT enter the ledger **at all**, at any tier — not as blocking, and not as an immaterial entry either: a missing entry in a list the artifact does not present as exhaustive, whether it says "for example" or declares the list illustrative, and a decision the artifact records with its rationale **where the disagreement is about preference**. Recording them as immaterial keeps the churn and merely renames it. They still go into the round notes, which are not the ledger (`references/local-review-comment.md`). The second, raised again in the very next pass, is an escalation rather than a third cycle (`references/scope-contract.md` § Convergence defines that trigger) — but a recorded rationale never makes a decision safe. The full carve-out is in `references/scope-contract.md` § Three things that are not findings and is not narrowed here: if the decision itself leaks a credential or private identifier, loses data, violates a security or privacy invariant, **or contradicts a contract the project mandates**, it is `required-by-contract` and stays blocking.

## Local-Convergence Stopping Condition

Proceed to Step 4.6 when all of the following are true:

1. Every **blocking** ledger entry is resolved with evidence. Blocking is defined once, in `references/scope-contract.md` § Blocking; this gate does not restate it.

   **A finding excluded at filter 1 can never carry a Material or Substantive tier.** The two fields are assigned by different filters and cannot disagree, so that one pair is illegal. Note the rule is about the *filter*, not the class name: `follow-up/out-of-scope` holds entries of two different origins, and all three tiers can be legal for it — a finding excluded at filter 1 never reaches the bar, so its tier is `n/a`; an in-scope observation that reached filter 3 and failed it is tier `immaterial`. A finding that reaches the bar at all is one no written rule covers — a written-rule violation stops at filter 2, unranked, as a contract blocker with tier `n/a` and class `required-by-contract`, and never reaches filter 3. So a finding ranked Material or Substantive is in scope by construction, is a defect in work this change actually did, and is *not* `required-by-contract`: it is `regression-caused-by-change` where the branch caused a regression, and otherwise — a two-way ambiguity in something this change wrote, say — it stays in this class and **still blocks, by tier**. The classification answers what obliges the fix; the tier answers whether it blocks, exactly as the stopping condition below states. What is illegal is that tier pair on a finding excluded at filter 1, which never reached the bar. **The filter outcome decides the resolver disposition — not the class name, and not the tier** (`references/scope-contract.md` § Resolver dispositions). Tier `n/a` is carried by two unrelated outcomes and so cannot pick one: a contract blocker is `n/a` because filter 2 stopped before the bar, and it is **blocking** — fixed and pushed; a finding excluded at filter 1 is `n/a` because it never reached the bar, and it is **deferred**, replied to with the exclusion. Tier `immaterial` settles as `immaterial`, replying with the materiality reasoning. Read the outcome, never the tier alone. Citing an exclusion for an in-scope observation invents one that does not exist. If you are about to record that pair, one of the two filters was misapplied — re-run them rather than writing an entry the gate can neither clear nor waive.
   <!--
   duvet= docs/specs/review-protocol/index.md#req-017-findings-are-judged-by-scope-then-contract-then-materiality
   duvet= type=implication
   duvet# A review finding MUST be judged first against the change's scope, then against the rules and documents the project wrote down, and only then against the materiality bar.
   -->
   Materiality never promotes an out-of-scope finding back into scope (`references/scope-contract.md` § Three filters); this rule is that principle applied to the ledger.
2. Contract-required tests and tests affected by the latest delta pass.
3. The local review pass completed its initial pass, or its unavailability is documented as a permitted degradation.
4. The review has **converged** as `references/scope-contract.md` § Convergence defines it — no blocking finding left unresolved, ledger-wide, not merely none new in the latest pass. As an additional gate, that state is confirmed by one verification pass over the latest affected delta.

`follow-up/out-of-scope` entries with tier `n/a` — the class and the tier together, which is what identifies a filter-1 exclusion — and immaterial observations, do not block PR creation. Tier `n/a` alone does not qualify: a `required-by-contract` entry carries it too, and blocks. Nothing else is waivable here: a reviewer-originated Material or Substantive finding blocks even though no written requirement names it, exactly as item 1 above and `references/scope-contract.md` § Blocking say. Each review channel caps at the single bound defined in `references/scope-contract.md` § The iteration bound, which counts the initial pass as iteration 1 and which no skill restates or overrides — count reviewer invocations in total, not remediation rounds on top of the first pass. **Convergence is the goal, and the bound is a runaway backstop, not a target.** Reaching it means the loop failed to converge; report it that way.
<!--
duvet= docs/specs/merge-gates/index.md#req-014-a-review-loop-that-reaches-its-bound-is-escalated-not-merged
duvet= type=implication
duvet# A review loop that reaches its bound MUST be escalated to the user, or in a `team` run to its coordinator, who replaces the change or leaves it blocked, and MUST NOT be treated as grounds to carry the pull request on toward merge.
-->
Reaching the bound is a failure to converge and does not authorize Step 5. STOP, report the per-pass trend and everything still open, and leave what happens next to whoever decides (`references/scope-contract.md` § Convergence) — including when every remaining entry is `follow-up/out-of-scope` with tier `n/a`. A blocking entry at the bound is always an escalation; the bound never waives one. A contract amendment may change product scope, but it cannot waive mandatory correctness, security, privacy, testing, or merge rules.

**Do not spend the headroom.** The bound is far above what a healthy channel needs; the signals that should actually end a loop — converged, the same disagreement in successive passes, and non-convergence (`references/scope-contract.md` § Convergence) — fire in single digits, as does a rising blocking count of one class, which is a cause to fix rather than an exit: address the cause and continue, and escalate only where the cause is a design choice with two defensible answers (`references/scope-contract.md` § The iteration bound) — unless `references/scope-contract.md` § Convergence's non-convergence signal has fired, which is checked first and stops the loop. A round that resolves only immaterial items is churn at any iteration number, and the convergence rule already forbids it.
