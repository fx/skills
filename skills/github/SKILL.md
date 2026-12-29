---
name: github
description: "Explicit-use only — invoke when the user explicitly names this skill, or when an active explicitly invoked workflow calls it. Provides reference guidance for GitHub CLI, pull-request, review-thread, and GitHub API operations."
---

# GitHub CLI Expert

> **Path note:** `[SKILLS_DIR]` below is the directory holding this skill's own folder —
> the parent of the directory containing this `SKILL.md`. Substitute its absolute path;
> every skill referenced below is installed as a sibling there.

Comprehensive guidance for working with the GitHub CLI (`gh`) including common pitfalls, GraphQL patterns, and self-improvement workflows.

## Purpose

To provide reliable, tested patterns for GitHub operations and prevent repeating known mistakes with the `gh` CLI.

## Invocation Boundary

Use this skill only when the user explicitly invokes or names it, or when an active explicitly invoked workflow calls `github` by name. Do not auto-load it merely because a standalone request mentions GitHub, a pull request, `gh`, GraphQL, review threads, or merging. Handle ordinary GitHub operations directly unless the user selected this guidance or an active workflow requires it.

## Prerequisites

### GitHub CLI Version

**CRITICAL**: Many features require a recent `gh` CLI version. Before using this skill:

1. **Check current version:**
   ```bash
   gh --version
   ```

2. **Compare with latest release:**
   - Check https://github.com/cli/cli/releases for the current stable version
   - The hard floor for this skill is **2.48.0**: `references/graphql-patterns.md` § Pagination Pattern needs `--slurp`

3. **If it is too old, stop and tell the user** — the installed version, the version needed, and why. Do not upgrade `gh` yourself. The user upgrades it with their own package manager, pinned to a specific version. A global install you run unasked (`mise use -g`, `sudo apt install`) changes their machine outside the task, and a floating `latest` is not a pinned version.

4. **Verify after they upgrade:**
   ```bash
   gh --version
   ```

**Known version issues:**
- `gh < 2.20`: Limited GraphQL mutation support
- `gh < 2.40`: Missing `--body-file` flag on `gh pr edit`
- `gh < 2.50`: Incomplete review thread APIs

## ⛔ PR Comments Prohibition (CRITICAL)

<!--
duvet= docs/specs/outward-actions/index.md#req-019-no-new-pull-request-comments-or-reviews
duvet= type=implication
duvet# An agent following the `github` or `fx-review` skill MUST NOT create a new pull request review or pull request-level comment, and adds a comment only as a reply to an existing review thread that an automated reviewer opened or, in a `team` run, that a person opened on a pull request that run opened; the one exception is a single comment holding the local review's findings, which a `dev` or `team` run keeps on a pull request it opened, never on a contribution to someone else's project.
-->

**NEVER leave comments directly on GitHub PRs.** This is strictly forbidden, with the one local-review exception below:

- ❌ `gh pr review --comment` - FORBIDDEN
- ❌ `gh pr comment` - FORBIDDEN, always
- ❌ `gh api` mutations that create new reviews or PR-level comments - FORBIDDEN, except by the script below
- ❌ Responding to human review comments - FORBIDDEN, with the one `team` exception below

**The one PR-level comment allowed:** the coordinator of a `dev` or `team` run keeps a single comment with the local review's findings on a PR that run opened, posted and updated only by `[SKILLS_DIR]/dev/scripts/post-local-review-comment.sh`, as `[SKILLS_DIR]/dev/references/local-review-comment.md` says.

<!--
duvet= docs/specs/outward-actions/index.md#req-019-no-new-pull-request-comments-or-reviews
duvet= type=implication
duvet# An agent following the `github` or `fx-review` skill MUST NOT create a new pull request review or pull request-level comment, and adds a comment only as a reply to an existing review thread that an automated reviewer opened or, in a `team` run, that a person opened on a pull request that run opened; the one exception is a single comment holding the local review's findings, which a `dev` or `team` run keeps on a pull request it opened, never on a contribution to someone else's project.
-->

**The ONLY permitted interaction with review threads:**
- ✅ Reply to an EXISTING thread created by an **automated reviewer** using `addPullRequestReviewThreadReply`
- ✅ Resolve an automated reviewer's thread using `resolveReviewThread`

**The line is automated versus human, not Copilot versus everything else.** Copilot and CodeRabbit are the two `resolve-pr-feedback` has thread references for, and the merge gates below require CodeRabbit's delivered threads to be resolved — so a Copilot-only reading of this rule contradicts them. Any other bot a repo has configured is settled the same way, by hand, since no skill adapts it (`[SKILLS_DIR]/dev/references/scope-contract.md` § Injecting the brief into reviews).

**Never respond to or interact with human reviewer comments.** Human threads are out of scope and must never be touched, replied to, or resolved — only automated feedback is addressed. **One exception:** a `team` coordinator replies to and resolves a person's thread on a pull request its own run opened, as `team` → `references/review-decisions.md` says. No other agent, skill or pull request qualifies.

## ⛔ PR Merge Requirements (CRITICAL — BLOCKING)

**NEVER run `gh pr merge` without verifying ALL of the following gates. No exceptions for PR size, urgency, or any other reason.**

When you squash-merge, keep GitHub's default subject: pass no `--subject`, so the commit carries the PR's number. The one exception, and the check after the merge, are in `[SKILLS_DIR]/dev/references/no-ai-credit.md` § Merge.

<!--
duvet= docs/specs/merge-gates/index.md#merge-gates-apply-regardless-of-change-size
duvet= type=implication
duvet# The size, triviality, or follow-up status of a pull request MUST NOT be treated as grounds for waiving any merge gate.
-->

<!--
duvet= docs/specs/merge-gates/index.md#required-checks-gate-every-merge
duvet= type=implication
duvet# A pull request MUST NOT be merged while any required check on it is failing or has not completed, except a `CodeRabbit` check whose own result on the commit being merged names a rate limit as its only failure, once that degradation is recorded and everything CodeRabbit already delivered is settled.
-->

<!--
duvet= docs/specs/merge-gates/index.md#req-013-a-degraded-reviewer-s-delivered-feedback-still-gates
duvet= type=implication
duvet# Feedback an automated reviewer already delivered MUST be settled before merge even when that reviewer is later rate-limited or reported as not configured.
-->

| Gate | Verification | Blocking? |
|------|-------------|-----------|
| CI checks green | The PR is open, not a draft, and mergeable (`gh pr view <NUMBER> --json state,isDraft,mergeable`); `[SKILLS_DIR]/dev/scripts/wait-for-ci-checks.sh <NUMBER>` — run it where no workflow did — says `TERMINAL_PASS` for this head, or a `TERMINAL_FAIL` that is only the exception below, or a `NOT_CONFIGURED` cleared to either, the verdict and any clearance being current per `[SKILLS_DIR]/dev/references/ci-loop.md` § 7.1 (`gh pr checks` alone shows a job skipped on the draft as green); and `gh pr checks <NUMBER>` — every check passes, except the rate-limited `CodeRabbit` check `dev` Step 8.1 names as its one exception; its conditions are stated there, not here | ⛔ YES |
| Copilot review RECEIVED **for the commit being merged** | A Copilot review whose `commit_id` equals the PR's current `headRefOid` — see the scoped command below. A review of ANY older commit does NOT satisfy this gate. One that never arrives is a hand-back to the user, below | ⛔ YES |
| Copilot verdict READ | The newest reviewed body's verdict headline. *Approval recommended* and *Needs a closer look* both pass when that review opened no threads and none are open; an unrecognised headline passes only once its body is judged clean (`fx-review` → `references/copilot.md` Step 2b); *Changes recommended* never passes: settle it, then re-request until the newest review of the head is clean. A suppressed-comments block is ignored by default and gates nothing | ⛔ YES |
| Copilot comments RESOLVED | All **Copilot-authored** review threads resolved (0 unresolved). Filter on the Copilot login — a human thread is never part of this gate | ⛔ YES |
| CodeRabbit review attempted (if GitHub App configured) | Prefer a received review; explicit `skipped (rate-limited)` or `skipped, not reviewed` is acceptable | Optional when either is recorded |
| CodeRabbit comments resolved (if received) | Resolve **every** thread CodeRabbit already posted, rate limit or not. Throttling waives the review passes that never ran, never a thread already on the PR | ⛔ YES for delivered threads |
| No disallowed AI credit | None that `dev` § No AI Credit disallows in the PR title, body, changed files or merge message, checked and merged per `[SKILLS_DIR]/dev/references/no-ai-credit.md` § Merge | ⛔ YES |
| Codecov clean (if configured) | 0 missing lines in the Codecov comment for the head **and** `codecov/*` statuses pass — a passing `codecov/patch` alone is not enough, and a configured Codecov with no report on the head is unmet (`resolve-pr-feedback`'s `references/codecov.md` § Assess and § Configured; `dev` Step 7.2 assesses it) | ⛔ YES |

> **CodeRabbit is PR-level only** — see `fx-review with coderabbit`. There is no local CodeRabbit pass; the `cr` CLI is not used, and the only local pre-PR reviewer is the one `fx-review with local` picks (`dev` Step 4.5). The PR-level review applies only when the GitHub App auto-reviews PRs; its waiter reports `STATUS=NOT_CONFIGURED` otherwise, which is terminal and expected for most repos. **CodeRabbit is optional when it reports a rate/quota limit or cooldown:** report once, resolve findings already received **and settle every thread it already posted**, record `skipped (rate-limited)`, and continue without waiting or retrying. The degradation waives the passes that never ran, never work already on the PR. A `CodeRabbit` check failing on that rate limit gets past the CI row only under `dev` Step 8.1's named exception. Other merge gates remain mandatory.

Verify the Copilot gate with a **head-SHA-scoped** query — an unscoped one accepts a
review of a superseded commit as coverage for the code you are about to merge:

```bash
PR_NUMBER=$(gh pr view --json number --jq '.number')          # or set it explicitly: PR_NUMBER=123
REPO_NWO=$(gh repo view --json nameWithOwner --jq '.nameWithOwner')
HEAD_SHA=$(gh pr view "$PR_NUMBER" --json headRefOid --jq '.headRefOid')
set -o pipefail   # a failed read must not print a count
# Every page, counted once: --jq would count per page
gh api --paginate --slurp "/repos/${REPO_NWO}/pulls/${PR_NUMBER}/reviews" \
  | jq --arg head "$HEAD_SHA" '[.[][] | select(.user.login | IN("copilot-pull-request-reviewer", "copilot-pull-request-reviewer[bot]")) | select(.commit_id == $head)] | length' \
  || echo "READ FAILED: reviews — not a count"
```

A result of `0` means **the commit you are about to merge is UNREVIEWED**, whatever
older reviews the PR carries.

<!--
duvet= docs/specs/merge-gates/index.md#req-009-gate-evidence-covers-the-commit-being-merged
duvet= type=implication
duvet# A pull request MUST be merged only on evidence about the exact commit being merged: its check results taken on that commit, and review that covers every change that commit contains.
-->

**If a Copilot review of the current head has NOT been received:** WAIT — using
`fx-review with copilot`, which owns the head-SHA-aware waiter. **Do not hand-roll a
polling loop here.** Hand-rolled loops reliably accept a review of a superseded
commit and re-derive the broken `requested_reviewers` readiness check. Do NOT merge
without it.

**If the review never arrives** — including on a repository where Copilot code review
is not enabled, which no API can detect — follow `fx-review` → `references/copilot.md`'s
`PENDING` row: STOP and hand the PR back to the user. That is the one exit from this
gate. Never merge on the review's absence, and never keep waiting past that row's
re-run.

<!--
duvet= docs/specs/merge-gates/index.md#req-010-gates-fail-closed
duvet= type=implication
duvet# A timeout, a pending result, a failed or partial read, or the absence of CI MUST NOT be treated as a passing merge gate.
-->

**Incident context:** A "small follow-up" PR was merged without waiting for Copilot review. Copilot found 5 real bugs (timing drift, race conditions, missing tests) that shipped to main. PR size is NEVER a reason to skip review gates.

## ⛔ Release PR Prohibition (CRITICAL)

<!--
duvet= docs/specs/fx-dev-authority/index.md#req-002-release-pull-requests-are-the-user-s-to-merge
duvet= type=implication
duvet# An agent MUST NOT merge a release pull request, whatever merge authority its workflow otherwise holds.
-->

**NEVER merge release PRs.** This includes PRs created by:

- ❌ release-please (`chore(main): release X.Y.Z`)
- ❌ semantic-release
- ❌ changesets (`Version Packages`)
- ❌ Any automated versioning/release bot

Release PRs control package versioning. Merging them autonomously can publish unintended major/minor versions, which is irreversible. **The user must always merge release PRs manually.**

If a workflow requires a new version to be published (e.g., updating a dependency after an upstream PR merges), STOP and inform the user:

> A release PR exists. Please merge it manually when ready, then confirm so I can proceed.

## Core Principles

### 1. Verify All Operations

Always verify that `gh` commands produced the expected result:

```bash
# After editing PR description (BODY_FILE from mktemp — see § Update PR Description)
gh pr edit 13 --body-file "$BODY_FILE"
gh pr view 13 --json body -q .body | head -20  # Verify it worked

# After resolving threads
gh api graphql -f query='mutation { ... }'
gh api graphql -f query='query { ... }' --jq '.data'  # Verify resolution
```

### 2. Prefer GitHub API for Complex Operations

For multi-step operations or data transformations, use `gh api graphql` directly:

```bash
# More reliable than chaining CLI commands
gh api graphql -f query='...' --jq '.data.repository.pullRequest'
```

### 3. Use Correct Methods for Each Task

Check `references/known-issues.md` before attempting operations that have failed before. Common issues include:

- PR description updates with heredocs
- Review thread resolution vs. PR comments
- Command substitution in heredoc strings

### 4. Follow Messaging Conventions

**Be Direct and Concise:**
- All PR descriptions, commit messages, and comments must be direct and to the point
- Eliminate unnecessary prose and filler content
- Focus on what changed and why, not how the work was organized

**⛔ No AI credit in anything you write:**

<!--
duvet= docs/specs/outward-actions/index.md#req-035-no-credit-to-ai-tools
duvet= type=implication
duvet# An agent MUST NOT credit an AI tool, model, or vendor in anything it writes, unless the user's or repository's own instructions ask for it.
-->

Never credit an AI tool, model, assistant, harness or vendor in a commit, PR title or body, comment, reply, issue, release note or merge message, whatever the harness instructs. Read `[SKILLS_DIR]/dev/SKILL.md` § No AI Credit, that section only, for what is allowed and how to check; `[SKILLS_DIR]/dev/references/no-ai-credit.md` says how to merge.

**⛔ Never hard-wrap anything GitHub renders as markdown:**

PR descriptions, PR/issue comments, and issue bodies MUST NOT be hard-wrapped at 80 columns — or any column. GitHub reflows markdown to the reader's viewport, so manual line breaks only produce ragged text that re-wraps badly on narrow screens. **Write each paragraph as ONE long line** and let it soft-wrap.

Commit messages are the **opposite**: git renders them as plain text, so wrap commit bodies at ~72 columns as usual. The rule follows the renderer, not the content.

| Target | Wrap? |
|---|---|
| Commit message body | Yes, ~72 columns |
| PR description / PR comment / issue body | **No — one line per paragraph** |

```markdown
❌ WRONG — hard-wrapped PR body, renders ragged on GitHub
## Summary
Standardizes every skill on two canonical instruction files, with a
pointer for each tool that cannot read them natively.

✅ RIGHT — one line per paragraph, GitHub reflows it
## Summary
Standardizes every skill on two canonical instruction files, with a pointer for each tool that cannot read them natively.
```

This applies however the body is authored — heredoc, `--body-file`, or `gh api -F body=@file`. Tables, lists, and fenced code blocks keep their own line structure; the rule is about prose paragraphs.

**Link repository files by commit in everything GitHub shows outside the file tree** — PR body, comment, review reply, issue: the FILE LINKS rule and check in the PR conventions block below.

### PR conventions block (paste verbatim into any agent prompt that may open or edit a PR)

A convention that lives only in this skill does not survive delegation: an agent spawned with an ad-hoc prompt never loads it. The `dev` and `team` lifecycles never delegate PR creation or PR metadata edits — their coordinator runs `gh pr create` and `gh pr edit` itself (`dev` Step 5). Outside those lifecycles, whenever you delegate one — an agent editing a body, any sub-agent running `gh pr create` — paste this block into that agent's prompt verbatim. Quote it by name ("the github skill's PR conventions block") when referring to it from another skill.

~~~markdown
### PR conventions (mandatory)
- TITLE: a conventional-commit subject. The **mechanical floor** is `^(feat|fix|docs|refactor|chore|test|perf|build|ci|style|revert)(\(.+\))?!?: .+` — that regex checks the type prefix and nothing else, so passing it is necessary, not sufficient.
- TITLE: three more rules the floor regex cannot express. Two are checkable against the title (`printf '%s' "<title>" | grep -Eq '^[a-z]+(\(.+\))?!?: [a-z]'` must match — lowercase after the colon; `printf '%s' "<title>" | grep -Eq '\.$'` must NOT match — no trailing period). The third, **imperative mood** ("add", not "adds" or "added"), has no mechanical check: read the title and confirm it by eye.
- TITLE: no `#<number>` unless it references a real existing PR/issue, and no wave/phase/step/batch or change-doc number. Squash-merge bakes the title into the default branch, where `#N` auto-links permanently.
- TITLE: pick `type` from the dominant change — `feat` for a new capability, `fix` for a bug fix, otherwise `docs`, `refactor`, `chore`, `test`, … When the PR bundles several kinds, use the highest-order one (`feat` > `fix` > everything else) and cover the rest in the body. A title handed to you — by a caller, a workflow brief, an issue or a branch name — is reformed to every TITLE rule here, never passed through as given.
- BODY: say **why** the change was made. Then, as they apply: `Closes #N` for each issue it resolves; links to the spec and change documents that drove it (FILE LINKS below); breaking changes and migration steps; non-obvious decisions and trade-offs. End with a `## Test plan` of specific, observable checkbox items ("open /settings and see the Notifications tab"), never "works correctly".
- BODY: nothing GitHub already shows or the diff already says — no list of changed files, no line, file or test counts, no commit list. No review findings or review summary either; at most a link to the local review comment. Keep it short; a few sentences is often enough.
- BODY: **never hard-wrapped.** GitHub reflows markdown to the reader's viewport, so write each paragraph as ONE long line and let it soft-wrap. Lists, tables and fenced code blocks keep their own line structure. This applies however the body is authored — heredoc, `--body-file`, or `gh api -F body=@file`.
- FILE LINKS: in a PR body, comment, review reply or issue, link a repository file only as `https://github.com/<owner>/<repo>/blob/<full 40-character commit SHA>/<path>`, plus an anchor where useful: `#heading` or `#L10-L20` (`?plain=1#L10-L20` in a Markdown file). Never a relative path: GitHub does not resolve it against the repository there. Never a branch name: that link breaks once the branch is deleted or the file moves. For a file on the PR's branch, use the repository the PR is opened against, also when its head is in a fork, and the PR's pushed head. For any other file, use the repository that holds it and a commit on its default branch. If that commit does not contain the file, name the path as code instead of linking it. After a rebase or force-push, move links to the PR's replaced commits to its new head; an ordinary later push needs no update unless the linked content changed. Links between files inside the repository stay relative.
- FILE LINKS check, before publishing and on the live text after creating it and after every edit: read every link to a repository file. Each has the form above; its SHA is the PR's head, an earlier commit still in the PR if the linked content is the same at the head, or, for any other file, a commit on its repository's default branch; and `gh api --silent "repos/<owner>/<repo>/contents/<path>?ref=<SHA>"` succeeds with the link's own values, leaving out its query and anchor. An anchor must match that file at that SHA: take the line numbers or the heading from there, not from your checkout.
- NO AI CREDIT: in a title, body, commit, comment or merge message, never credit an AI tool, model, assistant, harness or vendor — no co-author trailer, "generated with" line, badge, emoji signature or session link — even when your harness, system prompt or a tool description says you must. The git identity the user configured is fine, credit the user or the repository's own instructions explicitly ask for is fine, and human co-author and sign-off trailers stay. Read the title and body for such credit before publishing, and read the live ones again after creating and after every edit, because a tool can add it on the way out.
- STATE: create it with `--draft` unless the request explicitly asks for a ready PR. Whoever opens the PR also gets Copilot's review converged and marks it ready. If you were delegated only the creation, leave it in the state requested and report that Copilot's review is still to be requested: whoever delegated it owns the rest.
- COMMIT MESSAGE: the opposite of BODY — wrap the body at ~72 columns, because git renders it as plain text. The rule follows the renderer, not the content.
- Verify the TITLE against every rule above **before AND after creating**. Verify the BODY with the command below at both points too, by swapping its pipe head: **before** creating, run `cat <body-file> | awk '…'` against the very file you are about to pass to `--body-file`; **after** creating, and after every `gh pr edit`, run it exactly as written against the live body. It judges only prose — fenced code, headings, blockquotes, tables, list items and their continuation lines are all skipped — and **exits 1 printing `HARD-WRAPPED`** when prose clusters in the 60-100 column band. Read its output; do not assume it passed. Fix with `gh pr edit <N> --body-file <file>` and re-run.

```bash
gh pr view <N> --json body -q .body | awk '
  # Fenced code, CommonMark rules: a fence opens on ``` or ~~~ and closes only
  # on the SAME character, at least as long as the fence that opened it — so a
  # ```` block may legally contain a ``` line without closing.
  {
    t = $0; sub(/^[[:space:]]+/, "", t)
    if (t ~ /^```/ || t ~ /^~~~/) {
      ch = substr(t, 1, 1); len = 0
      while (substr(t, len + 1, 1) == ch) len++
      if (!fence)                          { fence = ch; flen = len; next }
      else if (ch == fence && len >= flen) { fence = "";  flen = 0;  next }
    }
  }
  fence                { next }
  /^[[:space:]]*$/     { next }                   # blank: does not end a list
  /^(    |\t)/         { next }                   # indented code block
  /^[[:space:]]*#/     { list = 0; next }         # heading
  /^[[:space:]]*>/     { list = 0; next }         # blockquote
  /^[[:space:]]*\|/    { list = 0; next }         # table row
  /^[[:space:]]*([-*+]|[0-9]+[.)])[[:space:]]/ { list = 1; next }   # list marker line
  /^[[:space:]]/       { if (list) next }         # continuation, ONLY inside a list
  { list = 0; n++; if (length($0) >= 60 && length($0) <= 100) w++ }
  END {
    if (n == 0) { print "no prose lines to check"; exit 0 }
    printf "prose lines: %d; in the 60-100 col hard-wrap band: %d\n", n, w
    if (w * 2 > n) { print "HARD-WRAPPED - rewrite each paragraph as ONE long line"; exit 1 }
    print "OK - prose is not hard-wrapped"
  }'
```
~~~

**That command is the canonical "Mechanical body check"**, and `team` merge gate 5c refers to it by that name. Run it yourself after creating or editing any PR body, not only when delegating.

**It is a heuristic, not a Markdown parser, and that is deliberate.** It follows CommonMark on the two things that actually bite — a fence closes only on the same character at a length at least its opening, and an indented line is a continuation only inside a list — and it guesses at the rest. Treat a `HARD-WRAPPED` verdict as a prompt to *read* the body, not as proof. If you have read it and the prose genuinely is one line per paragraph, say so in your report and move on: **do not rewrite correct prose to satisfy the checker**, and do not extend the awk to chase a further Markdown construct. The supply of constructs does not run out, and the rule the gate enforces is the one in prose above it.

Do not substitute `awk '{print length}' | sort -rn | head -3`. The three longest lines in a body are usually a table row or a code line, both exempt, so it reports a healthy number for a body whose prose is entirely hard-wrapped.

**Use Conventional Formats:**
- **Commit messages**: Follow conventional commit format (`feat:`, `fix:`, `refactor:`, `docs:`, etc.)
- **PR titles**: MUST use conventional commit format — `type(scope): description` (e.g., `feat: add user authentication`, `fix(api): handle null token`). **BLOCKING**: on squash-merge the PR title becomes the commit subject, so a plain prose title (no `type:` prefix) permanently pollutes a conventional-commit history. **Canonical check** — every PR title, no matter who creates it (the `/dev` coordinator, a `/team` coordinator, or an agent working outside those lifecycles), MUST match this regex; verify before creating AND before merging:
  ```bash
  gh pr view <N> --json title -q .title | grep -Eq '^(feat|fix|docs|refactor|chore|test|perf|build|ci|style|revert)(\(.+\))?!?: .+' \
    && echo "OK: conventional" || echo "⛔ NOT conventional — gh pr edit <N> --title \"type(scope): …\""
  ```
  A prose title like `Add anti-fabrication grounding rules` is FORBIDDEN — reform it (`feat(scope): add anti-fabrication grounding rules`). Creating the PR yourself does NOT exempt you from this.
- **Branch names**: Use conventional naming (e.g., `feat/user-auth`, `fix/login-bug`)
- **Comments**: Use conventional comment markers where applicable

**Content Rules:**
- Describe the work being done and changes being made
- **Never mention** in the title: implementation phases, waves, steps of a process, project management terminology, workflow stages, or change-doc numbers
- **Never include** in the title: "Phase 1", "Step 2", "Part 3", "Wave 4", "First iteration", "Initial implementation", "0004-..."
- These belong in the PR **body** (description) if anywhere — never the title

### ⛔ The `#<number>` PR-Title Rule (CRITICAL — BLOCKING)

**A `#` immediately followed by a number — `#4`, `(#4)`, `#123` — in a PR title is a latent reference to PR/issue #N in the target repo.** The title bar itself renders it as plain text, so it looks harmless — but on **squash merge, GitHub's default commit subject is the PR title (or, on a one-commit PR, possibly that commit's title) plus the PR's own number**, and `#N` in a *commit message* DOES auto-link and create a hard cross-reference to PR/issue #N. So a title saying `(#4)` to mean "implementation wave 4" ends up permanently cross-linking your merged commit (and the PR) to whatever PR/issue #4 happens to be. This has repeatedly created messy, wrong cross-links on `main`.

**Rules — no exceptions:**

1. **NEVER put `#<number>` in a PR title to mean anything other than a real PR/issue reference.** Implementation waves, phases, steps, parts, iterations, change-doc numbers (`0004`), and task numbers are FORBIDDEN as `#N` in titles.
2. **A `#<number>` is allowed in a title ONLY if N is a genuine, existing PR or issue in the target repo that this PR is actually about** — and even then, prefer putting the reference in the body (`Closes #123`). If you're not certain the number maps to a real PR/issue on this exact repo, do NOT write it.
3. **Do NOT pre-add a `(#N)` suffix.** GitHub appends `(#<real-PR-number>)` to its default squash subject for you, which is why the merge passes no `--subject` — a hand-added `(#4)` either duplicates or contradicts it. Leave your title clean and let GitHub add the real number at merge time.
4. To reference a change document or wave in the body, link the file (FILE LINKS in the PR conventions block) or use plain words ("the second batch of tasks") — never `#0004`, `#4`, or `(#4)`.

**Examples:**

✅ **Good PR Title** (no `#N`, no wave/phase):
```
feat: add user authentication with JWT tokens
```

❌ **Bad PR Title** (`(#4)` means "wave 4" — becomes the squash-merge commit subject and cross-links to PR/issue #4):
```
feat: add user authentication (#4)
```

❌ **Bad PR Title** (phase/wave in title):
```
feat: add user authentication - Phase 1: Initial Implementation
```

✅ **Allowed** only when #123 is a real issue this PR resolves on this repo (prefer doing this in the body instead):
```
fix: resolve login timeout reported in #123
```

✅ **Good Commit Message:**
```
fix: resolve login timeout issue

- Increase session timeout to 30 minutes
- Add retry logic for failed auth requests

Fixes #456
```

❌ **Bad Commit Message:**
```
fix: resolve login timeout issue - Step 2 of authentication refactor

This is the second phase of our authentication improvements...
```

✅ **Good Branch Name:**
```
feat/jwt-authentication
fix/login-timeout
```

❌ **Bad Branch Name:**
```
feat/authentication-phase-1
fix/login-step-2
```

## Recognizing Repository References

When users refer to repositories, recognize the `owner/repo` shorthand format and expand it appropriately.

### Shorthand Format

The pattern `owner/repo` (e.g., `cli/cli`) refers to a GitHub repository. Always expand this to a full URL.

### Examples

| User says | Interpretation |
|-----------|----------------|
| "clone <owner>/<repo>" | Clone `git@github.com:<owner>/<repo>.git` |
| "look at cli/cli" | Repository at `github.com/cli/cli` |
| "fork vercel/next.js" | Fork from `github.com/vercel/next.js` |

### Clone Priority

When cloning, **always try SSH first**, then fall back to `gh` CLI:

```bash
# User: "clone <owner>/<repo>"

# 1. Try SSH first (preferred)
git clone git@github.com:<owner>/<repo>.git

# 2. If SSH fails, use gh CLI (handles auth automatically)
gh repo clone <owner>/<repo>
```

### URL Expansion Rules

| Shorthand | SSH URL | HTTPS URL |
|-----------|---------|-----------|
| `owner/repo` | `git@github.com:owner/repo.git` | `https://github.com/owner/repo.git` |

**When the user typed the `owner/repo` themselves, do not ask them to clarify it** — assume GitHub and proceed with cloning. That rule covers only a name the user gave you.
<!--
duvet= docs/specs/outward-actions/index.md#req-021-an-upstream-contribution-confirms-its-target-and-any-fork
duvet= type=implication
duvet# `upstream-contrib` MUST confirm the upstream repository and package with the user before cloning, and MUST ask the user before forking the upstream.
-->
A repository a workflow *resolved* — from a manifest, a registry, or a guess — is confirmed however that workflow says before anything is cloned (`upstream-contrib` Phase 0.2 confirms both upstream and package with the user), because a wrong guess sends work to someone else's project.

## Git Operations via `gh` CLI

When SSH keys aren't configured or `GIT_SSH_COMMAND` proxying fails, use `gh` CLI for git operations. The `gh` CLI handles authentication automatically when logged in.

### Check Authentication Status

Before using `gh` for git operations, verify authentication:

```bash
gh auth status
```

If authenticated, `gh` can handle cloning, pushing, and other git operations without SSH keys.

### Clone Repositories

**Preferred approach when SSH works:**
```bash
git clone git@github.com:owner/repo.git
```

**Alternative via `gh` (no SSH required):**
```bash
gh repo clone owner/repo
```

This uses HTTPS with automatic token authentication - no SSH key needed.

### Configure Git to Use `gh` for Authentication

Set up git to use `gh` as a credential helper for HTTPS:

```bash
gh auth setup-git
```

This configures git to use `gh` for HTTPS authentication, allowing standard git commands to work:

```bash
git clone https://github.com/owner/repo.git
git push origin main
```

### When to Use `gh` vs SSH

| Scenario | Use |
|----------|-----|
| SSH key configured and working | `git clone git@github.com:...` |
| No SSH key, but `gh auth status` shows logged in | `gh repo clone ...` or HTTPS with `gh auth setup-git` |
| Coder workspace with broken `GIT_SSH_COMMAND` | `gh repo clone ...` |
| CI/CD with `GITHUB_TOKEN` | HTTPS with token auth |

### Common `gh` Git Operations

```bash
# Clone
gh repo clone owner/repo
gh repo clone owner/repo -- --depth 1  # Shallow clone

# Fork and clone
gh repo fork owner/repo --clone

# View repo info
gh repo view owner/repo

# Create repo
gh repo create my-repo --private --clone
```

## Common Operations

### Create Pull Requests

**Create every PR as a draft, and mark it ready once Copilot has converged on it:** `[SKILLS_DIR]/dev/references/head-discipline.md` § Draft until Copilot converges, which also names the exceptions. A draft never excuses skipping a step of the review/CI cycle (Copilot, CodeRabbit, CI checks, codecov). Never include "draft" / "WIP" / "for review" language in the title or body.

**Workflow:**
1. Create the PR with `--draft`, omitted only for a PR opened ready
2. Run the full review/CI cycle, which marks a draft ready on the way — whoever delegated only the creation runs it (handled by `dev` Steps 6 and 7)
3. Merge once all gates pass, under the merge-approval rule of the workflow that invoked this skill — `dev` Step 8.4, or `team` § What `team` adds to `dev`. This skill sets no approval rule of its own: restating one here contradicts whichever workflow it does not match. With no workflow active, merge only when the user asks for it.

**Correct approach:**
```bash
# omit --draft only for a PR opened ready
gh pr create --draft --title "feat: add feature" --body "$(cat <<'EOF'
## Summary
...
EOF
)"
```

If the work isn't ready for review, don't open the PR yet — finish it first.

### Update PR Description

**Recommended approach** (most reliable):

```bash
# Write description to a fresh temp file first
BODY_FILE=$(mktemp)
cat > "$BODY_FILE" <<'EOF'
## Summary
...
EOF

# Update via GitHub API
gh api repos/owner/repo/pulls/13 -X PATCH -F body=@"$BODY_FILE"
rm -f -- "$BODY_FILE"
```

**Never write the body to a fixed path such as `/tmp/pr-body.md`.** Every run that uses the same name shares one file — `team` edits several PRs at once — so one run's body can be published on another run's PR. `mktemp` gives each invocation its own file, as `dev` Step 5 does.

See `references/known-issues.md` for failed approaches and why they don't work.

### Resolve Copilot Review Threads

**ONLY resolve threads created by an automated reviewer** (see the PR Comments Prohibition above). Never interact with human review threads, outside that section's one `team` exception.

Use GraphQL mutations to resolve an automated reviewer's threads:

```bash
# Get thread ID (an automated reviewer's thread, or one under the `team` exception)
THREAD_ID="<thread-node-id>"   # starts with RT_

# Resolve it
gh api graphql -f query='
  mutation($threadId: ID!) {
    resolveReviewThread(input: {threadId: $threadId}) {
      thread { id isResolved }
    }
  }' -f threadId="$THREAD_ID"
```

**Reminder:** `gh pr review --comment` is FORBIDDEN. See the PR Comments Prohibition section above.

### Get PR Information

```bash
# Simple PR view
gh pr view 13

# Get specific fields as JSON
gh pr view 13 --json title,body,state,headRefOid
```

**`gh pr view` cannot return review threads** — `--json reviewThreads` fails with `Unknown JSON field: "reviewThreads"`. Read threads through GraphQL with `references/graphql-patterns.md` § Pagination Pattern, which fails closed on an error or a short read.

<!--
duvet= docs/specs/merge-gates/index.md#req-010-gates-fail-closed
duvet= type=implication
duvet# A timeout, a pending result, a failed or partial read, or the absence of CI MUST NOT be treated as a passing merge gate.
-->

## Copilot Review Management

GitHub Copilot can automatically review pull requests. This section covers how to check review status and manage Copilot reviews.

### Key Facts

- **Copilot username**: `copilot-pull-request-reviewer` (GraphQL review and thread authors) or `copilot-pull-request-reviewer[bot]` (REST `/pulls/N/reviews`). REST `/pulls/N/comments` reports the same comments as `Copilot`. Never match bare `Copilot` against GraphQL threads or REST reviews — neither reports it — and categorise threads through GraphQL, never from the comments endpoint
- **Review state**: Copilot only leaves `COMMENTED` state reviews, never `APPROVED` or `CHANGES_REQUESTED`
- **Reviews are per-commit**: each review carries a `commit_id`. A review of an earlier commit says nothing about the current head.
- **Pushing does NOT re-trigger a review** unless the repo's ruleset enables "Review new pushes". Assume it does not.

### Request Copilot to Review a PR

**A Copilot review CAN be requested via the API** — add the bot as a requested reviewer:

```bash
PR_NUMBER=$(gh pr view --json number --jq '.number')          # or set it explicitly: PR_NUMBER=123
REPO_NWO=$(gh repo view --json nameWithOwner --jq '.nameWithOwner')
gh api --method POST "/repos/${REPO_NWO}/pulls/${PR_NUMBER}/requested_reviewers" \
  --input - <<'EOF'
{"reviewers":["copilot-pull-request-reviewer[bot]"]}
EOF
```

**The response to this POST is not evidence of anything.** It returns 200 with an
empty `requested_reviewers` array regardless, and a `422` is equally
uninformative — neither tells you whether a review is coming. Issue it and ignore
the result. The only sound signal is a review whose `commit_id` equals the PR's
current `headRefOid`; see `fx-review` → `references/copilot.md` ("Known GitHub API Behaviour",
D1–D3) and use `fx-review with copilot`, which wraps this together with a head-SHA-aware waiter.

**Do this again after every push to the PR branch, and after settling any review that was not clean — opened threads, recommended changes, or had an unrecognised headline not judged clean (`fx-review` → `references/copilot.md` Step 2b) — push or not.** Copilot will not reliably look at new commits on its own, a stale review must never be read as coverage for the current head, and only a newer review says settled feedback came back clean.

Other ways a review can be triggered, none of which replace the request above:

1. **Automatic reviews via repository rulesets**
   - Configure in repo Settings → Rules → Rulesets
   - Enable "Automatically request Copilot code review" (first review on PR open only)
   - Optionally enable "Review new pushes" for re-reviews on each commit — **off by default**
2. **GitHub UI** — Open PR → Reviewers → "Copilot"; the re-request button (🔄) forces a fresh pass

### ⛔ There Is No Way to Check Whether a Copilot Review Is "Pending"

**Do not try.** `reviewRequests` / `requested_reviewers` is **empirically always
empty** for the Copilot bot — 200 with `requested_reviewers: []` every time, and the
GraphQL `reviewRequests` node is empty too, including while a review is genuinely on
its way and after it has landed. See `fx-review` → `references/copilot.md` (**D1**/**D3**).

Because that field is always empty, an "if non-empty → pending" check has only one
reachable branch: the negative one. Wired into a workflow it concludes "nobody asked
Copilot to review" on every PR, forever — which is exactly the false conclusion
**D3** forbids, and it made an earlier waiter report "no review requested" against
reviews that had already been delivered.

**The only sound signal is the review itself, scoped to the commit** — nothing has to
be "requested" for that to become true, and nothing being there yet does not mean
nothing was requested. Absence is never a verdict.

### Check Whether Copilot Has Reviewed the Current Head

This is the real check. Note the `commit_id` scoping — without it you learn only that
Copilot reviewed *something*, which says nothing about the code in front of you:

```bash
PR_NUMBER=$(gh pr view --json number --jq '.number')          # or set it explicitly: PR_NUMBER=123
REPO_NWO=$(gh repo view --json nameWithOwner --jq '.nameWithOwner')
HEAD_SHA=$(gh pr view "$PR_NUMBER" --json headRefOid --jq '.headRefOid')

set -o pipefail   # a failed read must not print an empty list

# Reviews of the CURRENT head — this is coverage. Every page: --jq would run per page.
gh api --paginate --slurp "/repos/${REPO_NWO}/pulls/${PR_NUMBER}/reviews" \
  | jq --arg head "$HEAD_SHA" '[.[][] | select(.user.login | IN("copilot-pull-request-reviewer", "copilot-pull-request-reviewer[bot]")) | select(.commit_id == $head) | {state, submitted_at}]' \
  || echo "READ FAILED: reviews — not evidence"

# Every Copilot review with its commit — diagnostic, to see whether a review exists
# but covers an older commit. NOT a pass signal.
gh api --paginate --slurp "/repos/${REPO_NWO}/pulls/${PR_NUMBER}/reviews" \
  | jq '[.[][] | select(.user.login | IN("copilot-pull-request-reviewer", "copilot-pull-request-reviewer[bot]")) | {commit_id, state, submitted_at}]' \
  || echo "READ FAILED: reviews — not evidence"
```

Or via GraphQL — include `commit { oid }`, otherwise the result is unscoped and
cannot answer the question:

```bash
# Replace OWNER, REPO, PR_NUMBER with actual values. `-f query='...'` is single-quoted,
# so nothing inside it is shell-expanded — these are literal substitutions, not shell
# variables. The `$head` in the --jq below is a *jq* variable and stays as written.
gh api graphql -f query='
query {
  repository(owner: "OWNER", name: "REPO") {
    pullRequest(number: PR_NUMBER) {
      headRefOid
      reviews(first: 20) {
        nodes {
          author { login }
          state
          submittedAt
          commit { oid }
        }
      }
    }
  }
}' --jq '.data.repository.pullRequest | .headRefOid as $head | [.reviews.nodes[] | select(.author.login == "copilot-pull-request-reviewer") | {state, submittedAt, oid: .commit.oid, covers_head: (.commit.oid == $head)}]'
```

**Prefer `fx-review with copilot` over any of the above.** It wraps the request and a
head-SHA-aware wait, and it prints the review body so the verdict headline — which
no thread query surfaces — can be read.

### Full Copilot Review Status Summary

Query all Copilot-related information in one call. Note there is deliberately **no
`reviewRequests` node**: it is always empty for the Copilot bot (**D1**), so including
it only invites the "no request → nobody asked" misreading. `headRefOid` and
`commit { oid }` are what make the result answerable.

```bash
# Replace OWNER, REPO, PR_NUMBER with actual values (GraphQL body — no shell expansion here)
gh api graphql -f query='
query {
  repository(owner: "OWNER", name: "REPO") {
    pullRequest(number: PR_NUMBER) {
      headRefOid
      reviews(first: 20) {
        nodes {
          author { login }
          state
          submittedAt
          commit { oid }
        }
      }
      reviewThreads(first: 100) {
        totalCount
        nodes {
          id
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
}'
```

Then filter for Copilot status. **This summary reads one page only — the first 20 reviews and the first 100 threads — so it is a diagnostic, never a gate:** a `0` from it is not evidence. A count a decision rests on comes from the reads above, or from `references/graphql-patterns.md` § Pagination Pattern for threads.

```bash
# Reviews covering the CURRENT head — the only pass signal
jq '.data.repository.pullRequest | .headRefOid as $head | [.reviews.nodes[] | select(.author.login == "copilot-pull-request-reviewer" and .commit.oid == $head)]'

# All Copilot reviews with their commits — diagnostic only, NOT a pass signal
jq '.data.repository.pullRequest | .headRefOid as $head | [.reviews.nodes[] | select(.author.login == "copilot-pull-request-reviewer") | {state, oid: .commit.oid, covers_head: (.commit.oid == $head)}]'

# Unresolved Copilot threads
jq '[.data.repository.pullRequest.reviewThreads.nodes[] | select(.isResolved == false and .comments.nodes[0].author.login == "copilot-pull-request-reviewer")] | length'
```

### Status Interpretation

Every row keys off a **delivered review and its commit**. No row keys off a review
*request*: that field is always empty (**D1**), so any rule reading it fires its
negative branch on every PR (**D3**).

| Condition | Meaning |
|-----------|---------|
| Review whose `commit_id` == the PR's `headRefOid` | Review completed **for the code you are about to merge**. Read its verdict headline (**D4**) |
| Review exists, but its `commit_id` is an older commit | **Current head is UNREVIEWED.** Nudge, then wait via `fx-review with copilot` — do not treat this as reviewed |
| No Copilot review at all | **Nothing has reviewed this PR yet.** Wait via `fx-review with copilot`. This is not "clean", and it is *not* evidence that no review was requested — you cannot determine that at all (**D1**) |
| Unresolved threads with Copilot author | Feedback needs attention |
| Zero unresolved threads | Clean **once** a review covers the current head — on an older commit it says nothing about the code being merged |
| `reviewRequests` / `requested_reviewers` empty | **Means nothing.** It is always empty. Do not derive any status from it (**D1**) |

## Bundled References

### references/known-issues.md

Documents solutions to issues encountered during development:

- PR description update methods (what works, what doesn't)
- Heredoc escaping problems
- Review thread vs PR comment distinction
- Self-improvement template for new issues

**When to read:** Encountering errors with `gh` commands, before attempting complex operations.

### references/graphql-patterns.md

Common GraphQL query and mutation patterns:

- PR operations (get details, review threads)
- Thread management (resolve, unresolve, reply)
- Copilot review workflows
- Batch operations and pagination
- Error handling patterns

**When to read:** Need to query GitHub data, work with review threads, perform batch operations.

## Self-Improvement Workflow

When encountering a new `gh` CLI issue:

1. **Document the problem**
   - What command was run?
   - What was the error or unexpected behavior?
   - What was the intended outcome?

2. **Find the solution**
   - Try alternative approaches
   - Check GitHub CLI documentation
   - Use GraphQL API directly if needed

3. **Update this skill**
   - Read `references/known-issues.md`
   - Add the new issue using the provided template
   - Include both the failed approach and working solution
   - Explain the root cause

4. **Update SKILL.md if needed**
   - If it's a common pattern, add brief guidance to SKILL.md
   - Link to the detailed documentation in references files

### Self-Improvement Example

**Problem encountered:**
```bash
gh pr edit 13 --body "$(cat <<'EOF'
$(cat "$BODY_FILE")
EOF
)"
# Result: Literal string "$(cat "$BODY_FILE")" in PR description
```

**Solution found:**
```bash
gh api repos/owner/repo/pulls/13 -X PATCH -F body=@"$BODY_FILE"
# Result: PR description correctly updated
```

**Documentation added to references/known-issues.md:**
- Failed approach with explanation
- Working approach with example
- Root cause analysis
- Alternative solutions

This ensures the same mistake is never repeated.

## Best Practices

1. **Read references before complex operations** - Check if the pattern is already documented
2. **Verify all changes** - Always confirm `gh` commands had the intended effect
3. **Use GraphQL for data queries** - More powerful than chaining CLI commands
4. **Document new solutions** - Update `references/known-issues.md` when encountering new problems
5. **Prefer `-F` over `-f` for file inputs** - Use `@filename` syntax for reliable file reading

## Integration with Other Skills

- **resolve-pr-feedback**: Settles one round of automated review threads (Copilot, CodeRabbit, Codecov) and diagnoses failing CI; its caller owns every wait and re-request
- **dev** Step 5: PR creation, under the PR conventions block above
