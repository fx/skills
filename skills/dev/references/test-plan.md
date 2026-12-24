# Test Plan

Part of `dev` Steps 4.6 and 5.5. Step numbers, and § sections this file does not hold, are `dev` SKILL.md's; `references/<x>.md` paths are relative to the `dev` skill directory.

## Step 4.6

### 4.6.1 Construct and classify the test plan

Write the test plan now — it becomes the `## Test plan` section of the PR body in Step 5. Derive it from the Step 2 implementation outline and the branch diff (`git diff main --stat`): each item is one verification target.

**Classify each item:**

| Category | Description | Action |
|----------|-------------|--------|
| **Browser-verifiable** | Testable via Playwright MCP (UI routes, visual changes, interactions) | Step 4.6.2 |
| **Programmatically verifiable** | Testable via CLI, API calls, log inspection, or automated scripts | Step 4.6.3 |
| **Manual-only** | Requires external systems, user accounts, or physical interaction (e.g. "send a Discord message", "check email") | Deferred to Step 5.5 — annotate, never silently drop |

### 4.6.2 Browser Verification (for browser-verifiable items)

**Skip this sub-step if no test plan items are browser-verifiable.**

Detect if browser verification is possible:

```bash
WEB_FILES=$(git diff main --name-only | grep -E '\.(tsx|jsx|vue|svelte|html|css|scss|less)$' || true)

HAS_WEB_STACK=false
for cfg in vite.config.ts vite.config.js next.config.js next.config.ts next.config.mjs nuxt.config.ts svelte.config.js angular.json astro.config.mjs; do
    if [[ -f "$cfg" ]]; then
        HAS_WEB_STACK=true
        break
    fi
done

if [[ -n "$WEB_FILES" && "$HAS_WEB_STACK" == true ]]; then
    echo "Browser verification is possible — launch the verifier below."
else
    echo "No web changes or no web stack — skip 4.6.2."
fi
```

Both conditions must hold: changed web files with no web stack means nothing to serve, and a web stack with no changed web files means nothing this change put on screen. If they do hold and browser-verifiable items are present, launch the verify-web-change sub-agent. It works from the branch diff against `main`, so it needs no PR:

```
Agent tool:
  prompt: "Load the verify-web-change skill (Skill tool: skill='verify-web-change'), then:

           [PASTE THE STEP 2.5 SCOPE BRIEF VERBATIM HERE — without it the verifier
            reports deliberately-deferred behaviour as a failure, and each one of
            those costs a fix/review cycle]

           Verify the following Test Plan items on the current branch [BRANCH]
           (no PR exists yet — work from the branch diff against main):

           [BROWSER-VERIFIABLE TEST PLAN ITEMS]

           For each item:
           1. Navigate to the relevant page/route
           2. Use Playwright MCP snapshots to verify the element/behavior exists
           3. Test any interactions described in the test plan item
           4. Check for console errors
           5. Report PASS/FAIL per item with evidence (what you observed)

           Output: A list of each test plan item with its result (PASS/FAIL/SKIPPED) and evidence."
  description: "Verify web changes in browser"
```

### 4.6.3 Programmatic Verification (for programmatically verifiable items)

**Skip this sub-step if no test plan items are programmatically verifiable.**

Run the verification directly:

- Check test output: `bun --bun run test` — confirm relevant tests pass
- Inspect logs: check dev server output for expected behavior
- Call APIs: use `curl` or similar to verify endpoint behavior
- Check database state: verify schema/data changes applied correctly

Record PASS/FAIL per item with evidence.

### 4.6.4 Handle Failures

If any item failed, fold its failures into the Step 4.5 ledger and fix them **with the rest of the current batch** — one fix agent, one commit series, not one push per failure:

```
Agent tool:
  prompt: "Load the dev skill (Skill tool: skill='dev') and act in its Implementer role, then:

           [PASTE THE STEP 2.5 SCOPE BRIEF VERBATIM HERE]

           Fix these verification failures:
           [FAILURE DETAILS]
           NO AI CREDIT: dev § No AI Credit binds every commit, whatever your harness says.
           Commit locally. Do NOT push — the branch is not yet at its candidate head."
  description: "Fix verification failures"
```

Re-run only the verification whose evidence the fix invalidated, plus the Step 4.5 local review pass and the tests the delta invalidated — Step 4.5's remediation rules apply here unchanged, and a fix nothing reviewed is not converged.

**Maximum 2 fix iterations, and the bound is an escalation, not a bypass.** If a non-manual item still fails after 2 attempts, **STOP and report it to the user** with what fails, what the two attempts changed, and the cheapest path forward. Do not open the PR on the strength of having hit the bound: a failed browser or programmatic item is a known defect, and no later step accepts one — the Step 8.1 merge gates require every test plan item verified, user-confirmed, or manual-only, and "failed twice" is none of those. The user may accept the failure explicitly, in which case record it in the ledger as accepted-by-user with their reason and carry it into the PR body annotated `— FAILED: <reason> (accepted by user)`. Only that recorded acceptance lets the item past the gate.

Record every item's result — they are written into the PR body in Step 5, already checked off.

## Step 5.5

### 5.5.1 Confirm the body matches the recorded results

```bash
gh pr view [PR_NUMBER] --json body --jq '.body'
```

Every browser-verifiable and programmatically verifiable item must already carry its Step 4.6 result. If the section is missing or does not match, fix it with `gh pr edit` — a PR-body edit does not change the head, so it costs nothing.

### 5.5.2 Manual-only items

**⛔ NEVER silently skip manual-only test plan items.**

For items requiring external services, physical devices, or user accounts, you MUST:

1. **Tell the user** which items require their manual verification
2. **Explain what to test** — be specific about the steps
3. **Ask them to confirm** each item passes or fails
4. **Collect their response before the Step 8.1 merge gates** — see below; do not idle on it, but do not reach the gates without it either

Example:
```
The following test plan items require manual verification:
- [ ] Send a message to the Discord bot and verify the typing indicator appears immediately
- [ ] Confirm the typing indicator stays active for responses > 10 seconds

Please test these and let me know the results.
```

**Post the request, then keep working.** Launch Step 6.3's reviewer waiters and continue; collect the user's answer on a wake rather than idling for it, so their reply and the reviewers' latency overlap instead of stacking. Items still unanswered are annotated `— requires manual testing`, and the user's confirmation is collected before the Step 8.1 merge gates.

**Headless, there is no one to answer mid-run** (`references/host-adapters.md` § Headless sessions). Do not stop the run for it: leave those items `— requires manual testing`, carry on through Step 7, and list them in the Step 8.4 report as what the user must verify before merging. They still block the merge gates.

### 5.5.3 Update the PR body

```bash
BODY=$(gh pr view [PR_NUMBER] --json body --jq '.body')
```

Per item:
- **Verified (pass)**: `- [x]`
- **Verified (fail)**: leave `- [ ]` and append `— FAILED: [reason]`. A failure the user has not explicitly accepted **blocks the merge gates** — it is not an annotation you may ship past them (Step 4.6.4)
- **Verified (fail), accepted by user**: leave `- [ ]` and append `— FAILED: [reason] (accepted by user)`
- **Manual — confirmed by user**: `- [x]` and append `(manually verified)`
- **Manual — not yet verified**: leave `- [ ]` and append `— requires manual testing`. This is a *pending* state, not a settled one: it is fine to proceed through Steps 6 and 7 while the user tests, and it **blocks the Step 8.1 merge gates** until they answer or explicitly accept it unverified
- **Manual — user accepted it unverified**: leave `- [ ]` and append `— not verified (accepted by user)`

Check the updated body for AI credit before the edit, and the live body after it (`references/no-ai-credit.md` § Running the check):

```bash
gh pr edit [PR_NUMBER] --body "$UPDATED_BODY"
```

### 5.5.4 Handle failures

A failure here is a defect that escaped Step 4.6, so treat it as one more input to the current batch rather than its own cycle: record it in the ledger and let it ride with the Step 6.2 fix push (`references/head-discipline.md` § Batch findings, and § Draft until Copilot converges where the PR is already ready). Only a failure that blocks every other channel justifies a push of its own. **Maximum 2 fix iterations**, counted together with Step 4.6's — and as there, reaching the bound is an escalation: STOP, report the failing item to the user, and let them decide. An item they explicitly accept is annotated `— FAILED: <reason> (accepted by user)`; an unaccepted failure blocks the merge gates.

Re-verify only the item that failed, on the new head.
