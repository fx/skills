# Quick Reference and Success Criteria

Part of `dev`: a summary of its sub-agents and of when its lifecycle is complete. Step numbers, and § sections this file does not hold, are `dev` SKILL.md's; `references/<x>.md` paths are relative to the `dev` skill directory.

## Sub-Agent Quick Reference

All sub-agents are launched via the Agent tool. Each loads its skill via the Skill tool inside the sub-agent.

| Step | Skill to Load | Skill Name |
|------|---------------|------------|
| 2 | Requirements Analyzer | `requirements-analyzer` |
| 4,4.6.4,6.2 | Implementer | `dev`, in its **Implementer** role (Step 4 also writes the task-tracking update; Step 6.2 is ONE batched fix pass, not one per finding) |
| 4.5 | Pre-PR Self-Review | `fx-review with local` (`codex` or `claude` by host, the ONLY local reviewer) — initial pass complete, then one batched fix; blocking findings resolved, latest affected delta verified |
| 4.6.2 | Browser Verification | `verify-web-change` (pre-PR, against the branch) |
| 6.3 | Copilot Review | `fx-review with copilot` (waiter backgrounded, on the draft PR; PR opened ready: `references/head-discipline.md` § Draft until Copilot converges) |
| 6.3 | CodeRabbit Review | `fx-review with coderabbit` (PR-level only, waiter backgrounded, after Step 7.1's verdict on the ready PR; PR opened ready: as above; classify/deduplicate feedback and verify only affected deltas within bounds) |
| 6.3, 7.2 | PR Feedback Resolver | `resolve-pr-feedback` (coordinator session; scoped by `sources:` — `fx-review`'s Copilot and CodeRabbit references call it for their own source, Step 7.2 for `ci,codecov`; one round — it returns each source's next wait or re-request for you to run) |

**Pattern for every sub-agent call:**
```
Agent tool:
  prompt: "Load the [skill-name] skill (Skill tool: skill='[full-skill-name]'), then: [task]"
  description: "[summary]"
```

An implementation spawn names the role as well: `Load the dev skill (Skill tool: skill='dev') and act in its Implementer role, then: [task]`.


## Success Criteria

Workflow complete when ALL true:
- ✅ Feature branch created from main
- ✅ Requirements documented
- ✅ Implementation outline produced (or the approved change document's task list adopted as the plan)
- ✅ Code implemented by an Implementer sub-agent (`dev`, Implementer role) with atomic commits, task tracking included
- ✅ Pre-PR local review completed (or permitted degradation documented), findings classified in the shared ledger, blocking findings resolved, and the latest affected delta verified within the stopping bounds
- ✅ Browser and programmatic test-plan verification done BEFORE the PR was opened
- ✅ Candidate head frozen and recorded before hosted review and CI (Step 4.7)
- ✅ PR created with description (including links to related specs/changes and the verified test plan)
- ✅ Local review comment posted or updated, or the reason it was not is in the report
- ✅ ALL test plan items settled: browser-verified, programmatically verified, user-confirmed manual verification, or explicitly accepted by the user as a known failure or as knowingly unverified (NEVER silently skipped, and never shipped past the gates merely annotated)
- ✅ PR test plan items checked off or annotated with verification results in the PR description
- ✅ Head, metadata and integration check done (Step 6.1), findings batched into the same fix push as the hosted reviewers'
- ✅ Automated review feedback classified and settled; blocking findings resolved and the latest affected delta verified without unrelated review restarts
- ✅ PR marked ready once Copilot converged, CI waited on only after that (PR opened ready: `references/head-discipline.md` § Draft until Copilot converges), and green on the exact merge SHA (Step 8.1's rate-limited `CodeRabbit` exception aside)
- ✅ Task tracking docs verified present in the diff — not committed after the merge gates ran
- ✅ User notified, awaiting merge approval
