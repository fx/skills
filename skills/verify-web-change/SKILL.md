---
name: verify-web-change
description: "Explicit-use only — invoke when the user explicitly names this skill, or when an active explicitly invoked workflow calls it. Verifies specified web changes using the real application and Playwright."
---

# Verify Web Change

> **Path note:** `[SKILLS_DIR]` below is the directory holding this skill's own folder —
> the parent of the directory containing this `SKILL.md`. Substitute its absolute path;
> every skill referenced below is installed as a sibling there.

Verify that pull request changes work correctly in a running web application using browser automation.

## Critical Requirements

**Playwright MCP is MANDATORY.** This skill cannot function without it.

## Workflow

Execute these steps in order. Do not skip steps.

**Load the `shell` skill (Skill tool: skill='shell') before Step 1** and follow it for every command this workflow runs — Steps 2–8 run shell commands, and Steps 4.6–8 start and stop the dev server per its § Stop a process by PID or through what owns it, never by pattern.

### Step 1: Verify Playwright MCP Availability

**MUST exit if this step fails.**

Test Playwright MCP by attempting to list browser tabs:

```
mcp__playwright__browser_tabs
  action: "list"
```

If this tool:
- **Succeeds**: Continue to Step 2
- **Fails with "tool not found"**: EXIT immediately with message:
  ```
  ❌ VERIFICATION FAILED: Playwright MCP server is not installed.

  To install:
  1. Configure the MCP server command `npx @playwright/mcp@<version>`
     in Claude Code MCP settings, pinned to a released version
     (`npm view @playwright/mcp version`)
  2. Restart Claude Code
  ```
- **Fails with connection error**: EXIT with message about MCP server not running

**Do NOT proceed if Playwright MCP is unavailable.**

### Step 2: Analyze PR Changes

Before launching the application, understand what to verify.

#### 2.1 Get Changed Files

```bash
git diff main --name-only
git diff main --stat
```

#### 2.2 Understand the Changes (ULTRATHINK)

Read the changed files and related context to understand:
- What UI elements were added/modified?
- What user interactions should work?
- What visual changes should be visible?
- Are there related test files that show expected behavior?

```bash
# Check for existing Playwright/E2E tests
find . -name "*.spec.ts" -o -name "*.test.ts" -o -name "*.e2e.ts" | head -20
ls -la tests/ e2e/ playwright/ __tests__/ 2>/dev/null || true
```

If Playwright tests exist, read them to understand:
- What pages/routes are tested
- What elements are interacted with
- What assertions are made

#### 2.3 Define Verification Criteria

Create a mental checklist of what must be verified:
- [ ] Specific UI element(s) present
- [ ] Specific interaction(s) work
- [ ] No console errors
- [ ] Expected visual appearance

### Step 3: Ensure Docker is Running (if needed)

Before launching any services, check if the project needs Docker and ensure the daemon is running.

#### 3.0 Create the Run's Scratch Directory

Run this even when Step 3.1 finds no compose file. Every step from here records what this run starts or creates in `VERIFY_DIR`, so Step 8 undoes what those records say and leaves alone what this run found already there — a compose project someone else created, an `.env` the user wrote. Each record is written to a temporary name and moved into place, so a record is either complete or absent.

**What that guarantees, exactly:** ownership and identity are judged at the moment of each check. A concurrent process that changes the same compose project or `.env` between two consecutive commands of this run — between the inspection and `up`, or between the identity comparison and `rm` — is not guarded against.

Carry the printed `VERIFY_DIR` into every later step:

```bash
VERIFY_DIR=$(mktemp -d "${TMPDIR:-/tmp}/verify-web-change.XXXXXX")
echo "VERIFY_DIR=$VERIFY_DIR"
```

#### 3.1 Check for Compose Files

```bash
COMPOSE_FILE=""
for f in docker-compose.yml docker-compose.yaml compose.yml compose.yaml; do
    if [[ -f "$f" ]]; then
        COMPOSE_FILE="$f"
        break
    fi
done
echo "Compose file: ${COMPOSE_FILE:-none}"
```

If no compose file is found, skip to Step 4. Otherwise carry `COMPOSE_FILE` into every later step, and `COMPOSE_PROJECT` once Step 3.3 resolves it: every compose command this skill runs passes `-p "$COMPOSE_PROJECT" -f "$COMPOSE_FILE"` from the project directory, so setup, health checks and cleanup all address the project and file resolved once, rather than whatever `docker compose` would derive on its own.

#### 3.2 Verify Docker Daemon is Running

```bash
docker info > /dev/null 2>&1
```

If this fails, the Docker daemon is not running. Try to start it:

```bash
# Check current status
service docker status 2>/dev/null || systemctl status docker 2>/dev/null || true
```

If the daemon is stopped, start it:

```bash
# Try without sudo first; sudo -n fails at once instead of waiting on a password prompt
service docker start 2>/dev/null \
  || systemctl start docker 2>/dev/null \
  || sudo -n service docker start 2>/dev/null \
  || sudo -n systemctl start docker 2>/dev/null
```

**Wait for Docker to be ready after starting:**

```bash
for i in $(seq 1 10); do
    docker info > /dev/null 2>&1 && break
    echo "Waiting for Docker daemon... ($i/10)"
    sleep 2
done

# Final check
if ! docker info > /dev/null 2>&1; then
    echo "❌ Docker daemon failed to start. Start it manually and retry."
    echo "   Try: sudo systemctl start docker"
    echo "   Or:  sudo service docker start"
    # Continue without Docker — the app may still work without services
fi
```

#### 3.3 Start Compose Services

Skip this if Step 3.2 left Docker not running.

Claim the stack as this run's only when, at the moment of the check, its compose project has **no resources at all** — no container in any state and no project-labelled network. Anything already there belongs to whoever created it, stopped or not: `down` would remove a stopped container or a network this run never made.

**The project name is resolved once, here, and pinned from then on.** Compose otherwise re-derives it on every call from the directory, the environment and `.env` — and Step 4.2 may create a `.env` whose `COMPOSE_PROJECT_NAME` would send a later `down` to an unrelated project while this run's stack keeps running. So the first `config` resolves it, it goes into the ownership record, and every later command passes it with `-p`. A name that cannot be read stops this step: nothing after it could be pinned.

**Compose v2 (`docker compose`) is required.** The pinned name is the `name:` that v2's `config` resolves; this skill does not re-implement compose's name resolution to cover the standalone `docker-compose` v1, which is end-of-life. With only v1 installed, this step stops before any compose call: it claims nothing and runs no `up`.

**A project this run did not claim is used strictly as found: never run `up` on it.** `up -d` does not only start what is missing — it recreates any existing container whose configuration or image changed, which modifies resources this run did not create. Instead, check that every service the compose file defines is running. If any is not, stop: report which services are not running and the exact command the user could run to start them, and leave starting them to the user. Step 8 leaves an unclaimed project alone.

The ownership record is one file holding the project directory, the compose file and the project name, written to a temporary name and moved into place before `up` — Step 8 needs all three to run `down` on the same project, and refuses a record that lacks any.

Every read is checked on its own status. A failed `ps` — daemon down, invalid compose file — prints nothing, and nothing reads as "no resources", so a suppressed error would claim someone else's project. If this block fails, report it and go to Step 8.

```bash
if [[ -z "${COMPOSE_FILE:-}" ]]; then
    echo "❌ COMPOSE_FILE from Step 3.1 is not set — not starting or claiming the stack" >&2
    exit 1
fi
# Compose v2 only: the pinned project name comes from v2's resolved `name:`
if ! docker compose version > /dev/null 2>&1; then
    echo '❌ Compose v2 (`docker compose`) is required; standalone docker-compose v1 is not supported' >&2
    exit 1
fi
DC=(docker compose -f "$COMPOSE_FILE")
if ! COMPOSE_CONFIG=$("${DC[@]}" config); then
    echo "❌ compose config failed — not starting or claiming the stack" >&2
    exit 1
fi
# The one resolution of the project name; every later command pins it with -p
COMPOSE_PROJECT=$(printf '%s\n' "$COMPOSE_CONFIG" | sed -n 's/^name: *//p' | head -n 1)
if [[ ! "$COMPOSE_PROJECT" =~ ^[a-z0-9][a-z0-9_-]*$ ]]; then
    echo "❌ could not read the compose project name — not starting or using the stack" >&2
    exit 1
fi
echo "COMPOSE_PROJECT=$COMPOSE_PROJECT"
DC+=(-p "$COMPOSE_PROJECT")
if ! CONTAINERS=$("${DC[@]}" ps -a -q); then
    echo "❌ compose ps failed — not starting or claiming the stack" >&2
    exit 1
fi
if ! NETWORKS=$(docker network ls -q --filter "label=com.docker.compose.project=$COMPOSE_PROJECT"); then
    echo "❌ docker network ls failed — not starting or claiming the stack" >&2
    exit 1
fi
if [[ -z "$CONTAINERS$NETWORKS" ]]; then
    # Claimed. Record first: an `up` that fails halfway has still created resources.
    # One record, directory + file + project, moved into place so it is never half-written.
    if ! printf '%s\n%s\n%s\n' "$PWD" "$COMPOSE_FILE" "$COMPOSE_PROJECT" > "$VERIFY_DIR/compose-started.tmp" \
       || ! mv -f -- "$VERIFY_DIR/compose-started.tmp" "$VERIFY_DIR/compose-started"; then
        echo "❌ could not record the stack as this run's — not starting it" >&2
        exit 1
    fi
    "${DC[@]}" up -d
else
    # Not claimed: use it strictly as found — no `up`, which could recreate containers.
    echo "⚠️  Compose project $COMPOSE_PROJECT was not created by this run — using it as found; Step 8 leaves it alone."
    if ! SERVICES=$("${DC[@]}" config --services) \
       || ! RUNNING=$("${DC[@]}" ps --services --filter status=running); then
        echo "❌ could not read which compose services are running" >&2
        exit 1
    fi
    MISSING=""
    while IFS= read -r SVC; do
        [[ -z "$SVC" ]] && continue
        case $'\n'"$RUNNING"$'\n' in
            *$'\n'"$SVC"$'\n'*) ;;
            *) MISSING="$MISSING $SVC" ;;
        esac
    done <<< "$SERVICES"
    if [[ -n "$MISSING" ]]; then
        echo "❌ Services not running in a project this run did not create:$MISSING" >&2
        echo "   This run will not start them. To start them yourself:" >&2
        echo "   docker compose -p $COMPOSE_PROJECT -f $COMPOSE_FILE up -d$MISSING" >&2
        exit 1
    fi
fi
```

**Wait for services to be healthy** — don't just sleep. Every read is checked: a failed `ps` stops the step rather than reading as "no healthchecks", and a stack still not healthy after 30 checks stops it too, naming the services — it never falls through as if healthy. A service with no healthcheck reports an empty health and is not waited on.

```bash
HEALTH_CMD=(docker compose -p "$COMPOSE_PROJECT" -f "$COMPOSE_FILE" ps --format '{{.Service}} {{.Health}}')
if ! HEALTH=$("${HEALTH_CMD[@]}"); then
    echo "❌ compose ps failed while checking service health" >&2
    exit 1
fi
HAS_CHECKS=false
while read -r SVC STATE; do
    [[ -n "$STATE" ]] && HAS_CHECKS=true
done <<< "$HEALTH"
if ! "$HAS_CHECKS"; then
    echo "No healthchecks defined. Waiting 5s for services..."
    sleep 5
else
    NOT_HEALTHY=" (health never read)"
    for i in $(seq 1 30); do
        if ! HEALTH=$("${HEALTH_CMD[@]}"); then
            echo "❌ compose ps failed while checking service health" >&2
            exit 1
        fi
        NOT_HEALTHY=""
        while read -r SVC STATE; do
            if [[ -n "$STATE" ]] && [[ "$STATE" != healthy ]]; then
                NOT_HEALTHY="$NOT_HEALTHY $SVC ($STATE)"
            fi
        done <<< "$HEALTH"
        [[ -z "$NOT_HEALTHY" ]] && break
        echo "  Waiting for:$NOT_HEALTHY ($i/30)"
        sleep 2
    done
    if [[ -n "$NOT_HEALTHY" ]]; then
        echo "❌ Services not healthy after 30 checks:$NOT_HEALTHY" >&2
        exit 1
    fi
    echo "All services healthy."
fi
```

#### 3.4 Verify Key Services

After compose services start, check that critical ports are actually listening:

```bash
# Common service ports — check whatever the compose file exposes
docker compose -p "$COMPOSE_PROJECT" -f "$COMPOSE_FILE" ps --format "table {{.Name}}\t{{.Status}}\t{{.Ports}}"
```

If a database or API service failed to start, report it and decide whether to continue.

### Step 4: Launch Application Stack

#### 4.1 Detect Package Manager

```bash
if [[ -f "bun.lockb" ]] || [[ -f "bun.lock" ]]; then
    PM="bun"
elif [[ -f "pnpm-lock.yaml" ]]; then
    PM="pnpm"
elif [[ -f "yarn.lock" ]]; then
    PM="yarn"
else
    PM="npm"
fi
echo "Package manager: $PM"
```

#### 4.2 Check for Environment Files

Many apps won't start without environment configuration. Copy a template only when no env file exists, and record the copy so Step 8 can remove it; a `.env` that already existed is never recorded. Copy nothing through a symlink: `-f` follows links, so a dangling `.env` link reads as missing and a copy would write wherever it points, and a linked template would copy an out-of-repo file into `.env`.

Create `.env` with no-clobber (`set -C`), so the create itself fails if a `.env` appears between the check and the create, then copy the template into it. A copy that fails after the create — a full disk — leaves a partial file this run made: remove it at once and fail, rather than run on it or record it. Record ownership only after both succeeded. Record the copy's identity too — its inode and checksum, each read with its own status checked — in the same record, moved into place. Step 8 removes the file only if both still match when it checks: a `.env` replaced or edited before then is someone else's now.

```bash
# Check for env templates that need to be copied
if [[ -L ".env" ]]; then
    echo "⚠️  .env is a symlink — copying nothing"
elif [[ ! -e ".env" ]] && [[ ! -e ".env.local" ]]; then
    for tmpl in .env.example .env.template .env.sample; do
        if [[ -L "$tmpl" ]]; then
            echo "⚠️  $tmpl is a symlink — skipped"
        elif [[ -f "$tmpl" ]]; then
            echo "⚠️  Found $tmpl but no .env or .env.local — copying $tmpl to .env"
            # No-clobber create: fails if a .env appeared since the check above,
            # and succeeding proves this run made the file
            if ! ( set -C; : > .env ); then
                echo "⚠️  Could not create .env — this run recorded nothing; check .env by hand" >&2
                break
            fi
            # The copy can still fail (full disk): the partial file is this run's
            if ! cat -- "$tmpl" > .env; then
                if rm -f -- .env; then
                    echo "❌ Copying $tmpl into .env failed — removed the partial .env this run created" >&2
                else
                    echo "❌ Copying $tmpl into .env failed, and the partial $PWD/.env could not be removed — remove it by hand" >&2
                fi
                exit 1
            fi
            # Identity: inode and checksum, each read checked. `command ls`: an
            # aliased ls (eza, lsd) prints a different shape.
            ENV_ID=""
            if LS_OUT=$(command ls -di -- .env) \
               && read -r ENV_INODE ENV_REST <<< "$LS_OUT" \
               && [[ "$ENV_INODE" =~ ^[0-9]+$ ]] \
               && ENV_SUM=$(cksum < .env) \
               && [[ "$ENV_SUM" =~ ^[0-9]+[[:space:]][0-9]+$ ]]; then
                ENV_ID="$ENV_INODE $ENV_SUM"
            fi
            if [[ -z "$ENV_ID" ]] \
               || ! printf '%s\n%s\n' "$PWD/.env" "$ENV_ID" > "$VERIFY_DIR/env-created.tmp" \
               || ! mv -f -- "$VERIFY_DIR/env-created.tmp" "$VERIFY_DIR/env-created"; then
                echo "❌ Created $PWD/.env but could not record it — remove it by hand" >&2
                exit 1
            fi
            break
        fi
    done
fi

# Check if required env files exist
if [[ -f ".env.local" ]] || [[ -f ".env" ]] || [[ -f ".env.development" ]]; then
    echo "Environment file found."
else
    echo "⚠️  No .env file detected. App may fail if it requires environment variables."
fi
```

#### 4.3 Install Dependencies (if needed)

```bash
[[ -d "node_modules" ]] || $PM install
```

#### 4.4 Detect Dev Server Port

Detect the port BEFORE starting the server so we know where to navigate:

```bash
PORT=""

# 1. Check vite.config.ts / vite.config.js (most common for bun/vite stacks)
for cfg in vite.config.ts vite.config.js vite.config.mts; do
    if [[ -f "$cfg" ]]; then
        # Look for server.port or preview.port
        VITE_PORT=$(grep -oP 'port\s*:\s*\K\d+' "$cfg" | head -1)
        if [[ -n "$VITE_PORT" ]]; then
            PORT="$VITE_PORT"
            echo "Port $PORT detected from $cfg"
        fi
        break
    fi
done

# 2. Check package.json scripts for --port flags
if [[ -z "$PORT" ]] && [[ -f "package.json" ]]; then
    SCRIPT_PORT=$(grep -oP '"dev"\s*:\s*"[^"]*--port\s+\K\d+' package.json || true)
    if [[ -n "$SCRIPT_PORT" ]]; then
        PORT="$SCRIPT_PORT"
        echo "Port $PORT detected from package.json dev script"
    fi
fi

# 3. Check next.config.js/ts for custom port (rare)
if [[ -z "$PORT" ]]; then
    for cfg in next.config.js next.config.ts next.config.mjs; do
        if [[ -f "$cfg" ]]; then
            PORT="3000"  # Next.js default
            echo "Next.js detected, using default port $PORT"
            break
        fi
    done
fi

# 4. Check nuxt.config.ts
if [[ -z "$PORT" ]] && [[ -f "nuxt.config.ts" ]]; then
    NUXT_PORT=$(grep -oP 'port\s*:\s*\K\d+' nuxt.config.ts | head -1)
    PORT="${NUXT_PORT:-3000}"
    echo "Nuxt detected, using port $PORT"
fi

# 5. Fall back to framework defaults
if [[ -z "$PORT" ]]; then
    if [[ -f "vite.config.ts" ]] || [[ -f "vite.config.js" ]] || [[ -f "vite.config.mts" ]]; then
        PORT="5173"
    elif [[ -f "svelte.config.js" ]]; then
        PORT="5173"
    else
        PORT="3000"
    fi
    echo "Using default port $PORT"
fi

echo "Will verify at: http://localhost:$PORT"
```

#### 4.5 Detect Dev Command

```bash
DEV_CMD="dev"  # default
if [[ -f "package.json" ]]; then
    if grep -q '"dev"' package.json; then
        DEV_CMD="dev"
    elif grep -q '"start"' package.json; then
        DEV_CMD="start"
    elif grep -q '"serve"' package.json; then
        DEV_CMD="serve"
    fi
fi
```

#### 4.6 Start Dev Server with PID Tracking

Start the server in its own process group, so Step 8 can stop the server child the package-manager script launches, and keep its PID and log in the Step 3.0 `VERIFY_DIR` (`shell` → `references/process-control.md` § Start it in its own process group). The start runs in `bash` because zsh refuses `set -m` without a terminal.

The PID record holds the PID and, on its second line, the process's start time. **Every stop of the dev server — here, in Step 4.7 and in Step 8 — goes through one routine, `[SKILLS_DIR]/verify-web-change/scripts/stop-dev-server.sh`,** which signals the group only while the PID is provably the process this run started (its header states the rules), so a PID the system has since handed to another process is never signalled. Start time, not the command line: a Node process can rewrite its own command line (`process.title`), and `LC_ALL=C TZ=UTC` keeps the format stable between reads.

The start-time probe's status is checked. A server that cannot be recorded — the probe failed, or the record could not be written — is stopped at once through that routine, nothing is recorded, and the step fails. That stop uses `--fresh`, which skips the start-time comparison: the PID was taken from `$!` moments ago by the shell that launched it, which is the only identity available when the probe itself failed. A server that has already exited, process group and all, leaves nothing to stop or record; the step fails with its log:

```bash
if ! PM="$PM" DEV_CMD="$DEV_CMD" VERIFY_DIR="$VERIFY_DIR" \
     STOP="[SKILLS_DIR]/verify-web-change/scripts/stop-dev-server.sh" bash <<'EOF'
set -m
"$PM" run "$DEV_CMD" > "$VERIFY_DIR/dev-server.log" 2>&1 < /dev/null &
pid=$!
set +m
if start=$(env LC_ALL=C TZ=UTC ps -o lstart= -p "$pid") && [[ -n "$start" ]]; then
    if printf '%s\n%s\n' "$pid" "$start" > "$VERIFY_DIR/dev-server.pid.tmp" \
       && mv -f -- "$VERIFY_DIR/dev-server.pid.tmp" "$VERIFY_DIR/dev-server.pid"; then
        exit 0
    fi
    echo "❌ Could not record the dev server — stopping it; nothing recorded" >&2
    ident="$start"
elif kill -0 "$pid" 2>/dev/null || kill -0 -- "-$pid" 2>/dev/null; then
    echo "❌ Could not read the dev server's start time — stopping it; nothing recorded" >&2
    ident="--fresh"
else
    echo "❌ Dev server exited at once — nothing to stop or record. Last output:" >&2
    tail -n 20 "$VERIFY_DIR/dev-server.log" >&2
    exit 1
fi
rm -f -- "$VERIFY_DIR/dev-server.pid.tmp"
if ! bash "$STOP" "$pid" "$ident"; then
    echo "❌ Dev server (process group $pid) could not be stopped — stop it by hand" >&2
fi
exit 1
EOF
then
    exit 1
fi
DEV_PID=""; DEV_START=""
if [[ -L "$VERIFY_DIR/dev-server.pid" ]] \
   || ! { IFS= read -r DEV_PID && IFS= read -r DEV_START; } < "$VERIFY_DIR/dev-server.pid" \
   || [[ ! "$DEV_PID" =~ ^[1-9][0-9]*$ ]] || [[ -z "$DEV_START" ]]; then
    echo "❌ Unreadable dev server PID record" >&2
    exit 1
fi
echo "Dev server started (PID and process group: $DEV_PID)"
```

#### 4.7 Wait for Server to be Ready

**Do NOT use a fixed sleep.** Poll until the server answers 2xx/3xx. If it never does, this step stops the server's process group — through `stop-dev-server.sh`, with the recorded start time — and fails — do not go on to Step 5 against a server that is not ready. Report the failure (Step 7), then run Step 8 anyway: the compose stack and `.env` this run started or created still need undoing. `curl -f` is what makes a 500 count as not ready; plain `curl -s` exits 0 on any HTTP response.

```bash
DEV_PID=""; DEV_START=""
if [[ -L "$VERIFY_DIR/dev-server.pid" ]] \
   || ! { IFS= read -r DEV_PID && IFS= read -r DEV_START; } < "$VERIFY_DIR/dev-server.pid" \
   || [[ ! "$DEV_PID" =~ ^[1-9][0-9]*$ ]] || [[ -z "$DEV_START" ]]; then
    echo "❌ Unreadable dev server PID record" >&2
    exit 1
fi
echo "Waiting for server at http://localhost:$PORT..."
READY=false
for i in $(seq 1 30); do
    if curl -fsS -o /dev/null "http://localhost:$PORT" 2>/dev/null; then
        echo "Server is ready! (attempt $i)"
        READY=true
        break
    fi

    # Liveness probe only: has the dev server's process group died?
    if ! kill -0 -- "-$DEV_PID" 2>/dev/null; then
        echo "❌ Dev server exited unexpectedly. Last output:"
        tail -20 "$VERIFY_DIR/dev-server.log"
        exit 1
    fi

    echo "  Not ready yet... ($i/30)"
    sleep 2
done

if ! "$READY"; then
    echo "❌ Server not ready after 30 attempts:"
    curl -fsS -o /dev/null "http://localhost:$PORT" || true   # shows the error; decides nothing
    echo "Last output (log kept at $VERIFY_DIR/dev-server.log):"
    tail -20 "$VERIFY_DIR/dev-server.log"
    if ! bash "[SKILLS_DIR]/verify-web-change/scripts/stop-dev-server.sh" "$DEV_PID" "$DEV_START"; then
        echo "❌ Dev server not stopped — its PID record stays in $VERIFY_DIR for Step 8" >&2
    fi
    exit 1
fi
```

### Step 5: Verify Application Loads

#### 5.1 Navigate to Application

```
mcp__playwright__browser_navigate
  url: "http://localhost:$PORT"
```

Use the PORT detected in Step 4.4.

#### 5.2 Take Initial Snapshot

```
mcp__playwright__browser_snapshot
```

#### 5.3 Check for Errors

```
mcp__playwright__browser_console_messages
  level: "error"
```

If critical errors exist, report them and investigate.

#### 5.4 Verify Basic Functionality

Confirm the application loads and shows expected content. If it doesn't load:
- Check dev server logs: `tail -30 "$VERIFY_DIR/dev-server.log"`
- Check if server process is still running: `DEV_PID=""; [[ ! -L "$VERIFY_DIR/dev-server.pid" ]] && IFS= read -r DEV_PID < "$VERIFY_DIR/dev-server.pid"; [[ "$DEV_PID" =~ ^[1-9][0-9]*$ ]] && kill -0 -- "-$DEV_PID" 2>/dev/null && echo "running" || echo "dead, or unreadable PID record"`
- Check console for errors
- Check network requests for failures

### Step 6: Verify Specific Changes

This is the core verification step. Based on the PR changes identified in Step 2:

#### 6.1 Navigate to Affected Area

If the change affects a specific route/page:
```
mcp__playwright__browser_navigate
  url: "http://localhost:$PORT/affected-route"
```

#### 6.2 Snapshot and Verify Elements

```
mcp__playwright__browser_snapshot
```

Check the snapshot for:
- New UI elements mentioned in the PR
- Modified text/labels
- New columns, buttons, or interactive elements

#### 6.3 Test Interactions (if applicable)

For interactive changes, test the interaction:
```
mcp__playwright__browser_click
  element: "description of element"
  ref: "ref-from-snapshot"
```

Then snapshot again to verify the result:
```
mcp__playwright__browser_snapshot
```

#### 6.4 Run Existing Playwright Tests (if available)

If the codebase has Playwright tests covering the changed area, run them against the already-running dev server:

```bash
# Check if Playwright test config exists
if [[ -f "playwright.config.ts" ]] || [[ -f "playwright.config.js" ]]; then
    echo "Running existing Playwright tests..."
    # Point tests at the running dev server
    BASE_URL="http://localhost:$PORT" npx playwright test --reporter=line > "$VERIFY_DIR/playwright.log" 2>&1
    PW_EXIT=$?
    tail -30 "$VERIFY_DIR/playwright.log"
    echo "Playwright exit status: $PW_EXIT"
fi
```

If tests fail, note the failures in the report. If no test suite exists, rely on the manual verification from 6.1-6.3.

### Step 7: Report Results

#### Success Criteria

The ONLY success criteria is: **The actual changes made in the PR are verified to be present and working in the running application.**

#### Success Report

```
✅ VERIFICATION PASSED

Changes Verified:
- [specific change 1]: ✅ Working
- [specific change 2]: ✅ Working
- [specific change N]: ✅ Working

Evidence:
- [what was observed that confirms each change]
```

#### Failure Report

```
❌ VERIFICATION FAILED

Expected: [what should have been observed]
Actual: [what was actually observed]

Details:
- [specific issue 1]
- [specific issue 2]

Console Errors: [if any]
Dev Server Logs: [relevant lines from $VERIFY_DIR/dev-server.log]
```

### Step 8: Cleanup

Stop processes by their tracked PIDs, never by pattern — the `shell` skill's § Stop a process by PID or through what owns it, never by pattern says why. Stop the dev server's whole process group (`shell` → `references/process-control.md` § Stop the group). Then undo only what `VERIFY_DIR` records this run started or created — a compose project that already existed, or an `.env` that already existed or has changed by the time it is checked, is not this run's to remove (within the guarantee Step 3.0 states).

**Every step's status is checked, and any failure keeps `VERIFY_DIR`.** Its records are the only way to finish the cleanup later; deleting them after a partial failure turns a leftover into one nobody can attribute. An incomplete or unreadable record is a failure too, and nothing is undone from it — an empty directory would make `cd ""` stay where it is and run `down` on the wrong project, and a PID of `0` would make `kill -- -0` signal this shell's own process group.

**Mark each record before acting on it.** Before stopping, running `down` or removing anything, the record is renamed to `<name>.inflight`; if that rename fails, nothing is done. When the action succeeds the `.inflight` file is deleted; when it fails, the record is renamed back so a retry can act on it again. So a failed cleanup keeps only the records a retry still needs, and a record whose action succeeded can never be acted on twice — a retry must not run `down` on a project that has since taken the same name, or signal a PID the system has since given to another process. **A `*.inflight` file found at the start of a run means an earlier run stopped between acting and settling, and its outcome is unknown:** it is reported for the user to check by hand, never acted on, and the run fails with `VERIFY_DIR` kept.

A record that is a symlink, incomplete, or unreadable is refused: nothing is done from it, `VERIFY_DIR` is kept, and the step fails. Presence is tested with `-e` or `-L`, because a dangling symlink fails `-e` alone and would otherwise be skipped as though there were no record.

**The dev server is stopped through `stop-dev-server.sh`**, which signals it only while it is provably the one this run started (Step 4.6). A PID that now belongs to another process is not signalled; the server this run started has exited, so that counts as done.

```bash
CLEANUP_FAILED=false
if [[ -z "${VERIFY_DIR:-}" ]] || [[ -L "$VERIFY_DIR" ]] || [[ ! -d "$VERIFY_DIR" ]]; then
    echo "❌ VERIFY_DIR is unset, missing or a symlink — nothing to clean up from" >&2
    exit 1
fi
STOP="[SKILLS_DIR]/verify-web-change/scripts/stop-dev-server.sh"
has() { [[ -e "$VERIFY_DIR/$1" ]] || [[ -L "$VERIFY_DIR/$1" ]]; }
# Mark a record in flight before acting; never act when the mark fails
claim() {
    if ! mv -f -- "$VERIFY_DIR/$1" "$VERIFY_DIR/$1.inflight"; then
        echo "❌ Could not mark the $1 record in flight — not acted on" >&2
        CLEANUP_FAILED=true
        return 1
    fi
}
# The action succeeded: drop the in-flight record
settle() {
    if ! rm -f -- "$VERIFY_DIR/$1.inflight"; then
        echo "❌ $1 was cleaned up, but $VERIFY_DIR/$1.inflight could not be removed — delete it by hand" >&2
        CLEANUP_FAILED=true
    fi
}
# The action failed: put the record back so a retry can act on it again
restore() {
    CLEANUP_FAILED=true
    if ! mv -f -- "$VERIFY_DIR/$1.inflight" "$VERIFY_DIR/$1"; then
        echo "❌ Could not restore the $1 record — $VERIFY_DIR/$1.inflight now needs checking by hand" >&2
    fi
}

# An earlier run stopped between acting and settling: outcome unknown, never acted on
for REC in dev-server.pid compose-started env-created; do
    if has "$REC.inflight"; then
        echo "❌ $VERIFY_DIR/$REC.inflight: an earlier cleanup of this record did not finish and its outcome is unknown — not acted on; check it by hand, then delete the file" >&2
        CLEANUP_FAILED=true
    fi
done

# Stop the dev server's process group — only while it is provably this run's
if ! has dev-server.pid.inflight && has dev-server.pid; then
    DEV_PID=""; DEV_START=""
    if [[ -L "$VERIFY_DIR/dev-server.pid" ]] \
       || ! { IFS= read -r DEV_PID && IFS= read -r DEV_START; } < "$VERIFY_DIR/dev-server.pid" \
       || [[ ! "$DEV_PID" =~ ^[1-9][0-9]*$ ]] || [[ -z "$DEV_START" ]]; then
        echo "❌ Unreadable dev server PID record — nothing signalled" >&2
        CLEANUP_FAILED=true
    elif claim dev-server.pid; then
        STOP_RC=0
        bash "$STOP" "$DEV_PID" "$DEV_START" || STOP_RC=$?
        if [[ "$STOP_RC" == 0 ]] || [[ "$STOP_RC" == 3 ]]; then
            settle dev-server.pid      # stopped, or it had exited and its PID was reused
        else
            echo "❌ Dev server not stopped (stop-dev-server.sh exit $STOP_RC)" >&2
            restore dev-server.pid
        fi
    fi
fi

# Take the compose project down only if this run created it (Step 3.3).
# The record is three lines — project directory, compose file, project name — all
# required; the name is passed with -p, never re-derived from the directory or .env.
if ! has compose-started.inflight && has compose-started; then
    REC_DIR=""; REC_FILE=""; REC_PROJECT=""
    if [[ -L "$VERIFY_DIR/compose-started" ]] \
       || ! { IFS= read -r REC_DIR && IFS= read -r REC_FILE && IFS= read -r REC_PROJECT; } < "$VERIFY_DIR/compose-started" \
       || [[ -z "$REC_DIR" ]] || [[ -z "$REC_FILE" ]] \
       || [[ ! "$REC_PROJECT" =~ ^[a-z0-9][a-z0-9_-]*$ ]] \
       || [[ ! -d "$REC_DIR" ]] || [[ ! -f "$REC_DIR/$REC_FILE" ]]; then
        echo "❌ Incomplete or unreadable compose record — stack not stopped" >&2
        CLEANUP_FAILED=true
    elif ! docker compose version > /dev/null 2>&1; then
        echo '❌ Compose v2 (`docker compose`) is required; standalone docker-compose v1 is not supported — stack not stopped' >&2
        CLEANUP_FAILED=true
    elif claim compose-started; then
        if (cd "$REC_DIR" && docker compose -p "$REC_PROJECT" -f "$REC_FILE" down); then
            settle compose-started
        else
            echo "❌ Compose stack this run started in $REC_DIR did not stop" >&2
            restore compose-started
        fi
    fi
fi

# Remove the .env only if this run created it and it is unchanged (Step 4.2).
# The record is two lines — path, identity — and both are required.
if ! has env-created.inflight && has env-created; then
    ENV_FILE=""; ENV_WANT=""
    if [[ -L "$VERIFY_DIR/env-created" ]] \
       || ! { IFS= read -r ENV_FILE && IFS= read -r ENV_WANT; } < "$VERIFY_DIR/env-created" \
       || [[ -z "$ENV_FILE" ]] || [[ -z "$ENV_WANT" ]]; then
        echo "❌ Incomplete or unreadable .env record — nothing removed" >&2
        CLEANUP_FAILED=true
    elif [[ ! -e "$ENV_FILE" ]] && [[ ! -L "$ENV_FILE" ]]; then
        claim env-created && settle env-created     # already gone
    elif [[ -L "$ENV_FILE" ]] || [[ ! -f "$ENV_FILE" ]]; then
        echo "❌ $ENV_FILE is no longer a regular file — not removed" >&2
        CLEANUP_FAILED=true
    else
        # Same identity read as Step 4.2, each value checked
        ENV_ID=""
        if LS_OUT=$(command ls -di -- "$ENV_FILE") \
           && read -r ENV_INODE ENV_REST <<< "$LS_OUT" \
           && [[ "$ENV_INODE" =~ ^[0-9]+$ ]] \
           && ENV_SUM=$(cksum < "$ENV_FILE") \
           && [[ "$ENV_SUM" =~ ^[0-9]+[[:space:]][0-9]+$ ]]; then
            ENV_ID="$ENV_INODE $ENV_SUM"
        fi
        if [[ -z "$ENV_ID" ]]; then
            echo "❌ Could not read the identity of $ENV_FILE — not removed" >&2
            CLEANUP_FAILED=true
        elif [[ "$ENV_ID" != "$ENV_WANT" ]]; then
            echo "❌ $ENV_FILE was replaced or edited since this run created it — not removed" >&2
            CLEANUP_FAILED=true
        elif claim env-created; then
            if rm -f -- "$ENV_FILE"; then
                settle env-created
            else
                echo "❌ Could not remove $ENV_FILE" >&2
                restore env-created
            fi
        fi
    fi
fi

# Keep VERIFY_DIR while anything is left: the failed steps' records are what a retry needs
if "$CLEANUP_FAILED"; then
    echo "❌ Cleanup incomplete — kept $VERIFY_DIR with only the records still outstanding" >&2
    exit 1
fi
if ! rm -rf -- "${VERIFY_DIR:?}"; then
    echo "❌ Could not remove $VERIFY_DIR" >&2
    exit 1
fi
```

If Step 8 fails, report what survived, why, and the kept `VERIFY_DIR` to the user; do not report cleanup as done. Running Step 8 again acts only on the records still in `VERIFY_DIR`, and refuses any `.inflight` record until the user has checked it and deleted it.

## Reference

For detailed Playwright MCP tool documentation, see: `references/playwright-mcp.md`

## Bundled Scripts

- `scripts/launch-app-stack.sh` - Detect and launch application stack (standalone usage); prints the `VERIFY_DIR` that Step 8 cleans up from, with the same records Steps 3.3 and 4.2 write
- `scripts/stop-dev-server.sh` - The one routine every dev-server stop goes through (Steps 4.6, 4.7, 8 and `launch-app-stack.sh`): signals the process group only while the recorded PID still has its recorded start time
- `scripts/check-playwright-mcp.sh` - Verify Playwright MCP availability

## Common Application Ports

| Framework | Default Port | Config File |
|-----------|-------------|-------------|
| Vite | 5173 | `vite.config.ts` |
| Next.js | 3000 | `next.config.js` |
| Create React App | 3000 | — |
| TanStack Start | 3000 | `app.config.ts` |
| Remix | 5173 | `vite.config.ts` |
| Nuxt | 3000 | `nuxt.config.ts` |
| SvelteKit | 5173 | `vite.config.ts` |
| Angular | 4200 | `angular.json` |
| Astro | 4321 | `astro.config.mjs` |

## Troubleshooting

### Docker Daemon Not Running

```bash
# Check status
service docker status 2>/dev/null || systemctl status docker 2>/dev/null

# Start (try without sudo first; sudo -n never waits on a password prompt)
service docker start 2>/dev/null || sudo -n service docker start
systemctl start docker 2>/dev/null || sudo -n systemctl start docker

# Verify
docker info > /dev/null 2>&1 && echo "Docker is running"
```

### Docker Compose Services Won't Start

- Check logs: `docker compose -p "$COMPOSE_PROJECT" -f "$COMPOSE_FILE" logs`
- Check if ports are in use: `ss -tlnp | grep <port>`
- Check if images need pulling: `docker compose -p "$COMPOSE_PROJECT" -f "$COMPOSE_FILE" pull`
- Ensure Docker daemon is running first (see above)

### Playwright MCP Not Found
Install the MCP server and configure it in Claude Code settings.

### Application Won't Start
- Check dev server logs: `tail -30 "$VERIFY_DIR/dev-server.log"`
- Check if ports are already in use: `ss -tlnp | grep $PORT`
- Verify docker services are running: `docker compose -p "$COMPOSE_PROJECT" -f "$COMPOSE_FILE" ps`
- Check for missing environment variables — look for `.env.example`
- Review startup logs for errors

### Wrong Port Detected
- Check `vite.config.ts` for `server.port`
- Check `package.json` `dev` script for `--port` flag
- Check for `PORT` env var in `.env` files
- Override manually: navigate to the correct URL in Step 5.1

### Element Not Found in Snapshot
- The page may not have fully loaded; use `browser_wait_for`
- The element may be in a different route/page
- The element may require interaction to appear (expand, click, etc.)

### Console Errors Present
- Note errors but distinguish between critical and non-critical
- Pre-existing errors may not be related to the PR changes
- Focus on errors that appeared with the new changes
