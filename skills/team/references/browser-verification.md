# Browser verification: the verify-agent spawn

Part of `team`: the spawn template for the Browser Verification Gate (Gate 6). Read it before spawning a verify agent.

```
Agent tool:
  name: "verify-<slug>"                 # REQUIRED — addressable handle
  model:     "<medium — see the size table>"  # verification is mechanical
  prompt: "Load the verify-web-change skill (Skill tool: skill='verify-web-change').

           <STEP 0 SCOPE BRIEF, VERBATIM — mandatory for verify prompts too, per
            'Build the Scope Brief' in SKILL.md; without it the verifier reports
            deliberately-deferred behaviour as a failure>

           Verify branch <branch-name> in <ABS_WORKTREE_PATH> (no PR exists yet —
           work from the branch diff against main).
           Start the dev server and confirm the app loads without errors.
           Report back whether verification passed or failed, with details of any errors."
  description: "Verify <branch-name> in browser"
```
