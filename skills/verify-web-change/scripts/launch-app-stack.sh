#!/bin/bash
# Detect and launch application stack for web applications
# Supports: bun, npm, yarn, pnpm, with Docker Compose v2 (`docker compose`) for services
#
# Usage: ./launch-app-stack.sh [project_dir]
#
# Outputs:
#   VERIFY_DIR=<absolute path> printed to stdout first — a fresh mktemp -d directory
#   DEV_PID written to $VERIFY_DIR/dev-server.pid (also the dev server's process
#     group), with the process's start time on line 2 — SKILL.md Step 8 signals
#     the group only while the PID still has that start time
#   Dev server logs written to $VERIFY_DIR/dev-server.log
#   $VERIFY_DIR/compose-started (project directory + compose file + project
#     name, passed with -p to every compose call) when this run started the
#     stack under its run-unique project name, $VERIFY_DIR/env-created (path +
#     identity) when it created .env from a template — each written to a .tmp
#     name and moved into place, so a record is complete or absent
#   A running default project is used as found (no up, no down, no record);
#     otherwise the stack starts under <default>-verify-<token>, a random token
#     recorded in VERIFY_DIR, after Docker confirms nothing carries that label,
#     with fresh volumes. The dev server and .env are judged
#     at the moment of each check; a concurrent change between two consecutive
#     commands of this run is not guarded against
#   Run SKILL.md Step 8 with that VERIFY_DIR after ANY exit: it stops the server
#     by its process group, never by pattern, and undoes only what those
#     records say this run started or created
#   Detected port printed to stdout
#
# Exit codes:
#   0 - Stack launched and the dev server answered 2xx/3xx
#   1 - Failed to launch stack, or the dev server never became ready
#       (its process group is stopped; the log stays in $VERIFY_DIR)
#   2 - The dev server never became ready and could not be stopped
#       (the PID stays in $VERIFY_DIR/dev-server.pid)
#
# Every stop of the dev server goes through cleanup-record.sh beside this
# script, which signals the group only while the PID still has its recorded
# start time, and marks the record in flight before it signals.

set -e

if ! SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd) \
   || [[ ! -f "$SCRIPT_DIR/cleanup-record.sh" ]]; then
    echo "❌ Cannot locate cleanup-record.sh beside this script" >&2
    exit 1
fi

PROJECT_DIR="${1:-.}"
cd "$PROJECT_DIR"

echo "=== Application Stack Launcher ==="
echo "Project directory: $(pwd)"
echo ""

# --- Docker daemon management ---

ensure_docker_running() {
    if docker info > /dev/null 2>&1; then
        echo "[Docker] Daemon is running."
        return 0
    fi

    echo "[Docker] Daemon is not running. Attempting to start..."

    # Try without sudo first, then sudo -n — it fails at once rather than
    # waiting on a password prompt nobody can answer
    if service docker start 2>/dev/null; then
        echo "[Docker] Started via 'service docker start'"
    elif systemctl start docker 2>/dev/null; then
        echo "[Docker] Started via 'systemctl start docker'"
    elif sudo -n service docker start 2>/dev/null; then
        echo "[Docker] Started via 'sudo -n service docker start'"
    elif sudo -n systemctl start docker 2>/dev/null; then
        echo "[Docker] Started via 'sudo -n systemctl start docker'"
    else
        echo "[Docker] ❌ Failed to start Docker daemon."
        echo "  Try manually: sudo systemctl start docker"
        echo "  Or:           sudo service docker start"
        return 1
    fi

    # Wait for daemon to be ready
    for i in $(seq 1 10); do
        if docker info > /dev/null 2>&1; then
            echo "[Docker] Daemon is ready."
            return 0
        fi
        echo "[Docker] Waiting for daemon... ($i/10)"
        sleep 2
    done

    echo "[Docker] ❌ Daemon started but not responding after 20s."
    return 1
}

# --- Detection functions ---

detect_package_manager() {
    if [[ -f "bun.lockb" ]] || [[ -f "bun.lock" ]]; then
        echo "bun"
    elif [[ -f "pnpm-lock.yaml" ]]; then
        echo "pnpm"
    elif [[ -f "yarn.lock" ]]; then
        echo "yarn"
    elif [[ -f "package-lock.json" ]] || [[ -f "package.json" ]]; then
        echo "npm"
    else
        echo ""
    fi
}

detect_dev_command() {
    if [[ -f "package.json" ]]; then
        if grep -q '"dev"' package.json; then
            echo "dev"
        elif grep -q '"start"' package.json; then
            echo "start"
        elif grep -q '"serve"' package.json; then
            echo "serve"
        fi
    fi
}

detect_compose_file() {
    for f in docker-compose.yml docker-compose.yaml compose.yml compose.yaml; do
        if [[ -f "$f" ]]; then
            echo "$f"
            return
        fi
    done
    echo ""
}

detect_port() {
    local port=""

    # 1. Vite config (most common for bun/vite stacks)
    for cfg in vite.config.ts vite.config.js vite.config.mts; do
        if [[ -f "$cfg" ]]; then
            port=$(grep -oP 'port\s*:\s*\K\d+' "$cfg" 2>/dev/null | head -1)
            if [[ -n "$port" ]]; then
                echo "$port"
                return
            fi
        fi
    done

    # 2. package.json dev script --port flag
    if [[ -f "package.json" ]]; then
        port=$(grep -oP '"dev"\s*:\s*"[^"]*--port\s+\K\d+' package.json 2>/dev/null || true)
        if [[ -n "$port" ]]; then
            echo "$port"
            return
        fi
    fi

    # 3. Nuxt config
    if [[ -f "nuxt.config.ts" ]]; then
        port=$(grep -oP 'port\s*:\s*\K\d+' nuxt.config.ts 2>/dev/null | head -1)
        echo "${port:-3000}"
        return
    fi

    # 4. Angular config
    if [[ -f "angular.json" ]]; then
        port=$(grep -oP '"port"\s*:\s*\K\d+' angular.json 2>/dev/null | head -1)
        echo "${port:-4200}"
        return
    fi

    # 5. Astro config
    for cfg in astro.config.mjs astro.config.ts astro.config.js; do
        if [[ -f "$cfg" ]]; then
            port=$(grep -oP 'port\s*:\s*\K\d+' "$cfg" 2>/dev/null | head -1)
            echo "${port:-4321}"
            return
        fi
    done

    # 6. Framework defaults
    if [[ -f "vite.config.ts" ]] || [[ -f "vite.config.js" ]] || [[ -f "vite.config.mts" ]] || [[ -f "svelte.config.js" ]]; then
        echo "5173"
    elif [[ -f "next.config.js" ]] || [[ -f "next.config.ts" ]] || [[ -f "next.config.mjs" ]]; then
        echo "3000"
    else
        echo "3000"
    fi
}

# Every step that starts or creates something records it in VERIFY_DIR first;
# without a usable one it must not act (SKILL.md Step 3.0)
require_verify_dir() {
    if [[ -z "${VERIFY_DIR:-}" ]] || [[ -L "$VERIFY_DIR" ]] || [[ ! -d "$VERIFY_DIR" ]]; then
        echo "❌ VERIFY_DIR is unset or not a directory — $1" >&2
        return 1
    fi
}

# --- Compose services ---

start_compose_services() {
    local compose_file="$1"

    if [[ -z "$compose_file" ]]; then
        return 0
    fi
    require_verify_dir "not starting or using the stack" || return 1

    # Compose v2 only: the pinned project name comes from v2's resolved `name:`,
    # and compose's own name resolution is not re-implemented for v1 (SKILL.md Step 3.3)
    if ! docker compose version > /dev/null 2>&1; then
        echo '[Compose] ❌ Compose v2 (`docker compose`) is required; standalone docker-compose v1 is not supported' >&2
        return 1
    fi
    local dc=(docker compose)

    # Never take over an existing project (SKILL.md Step 3.3): a default project
    # with running services is used exactly as found — no up, no down, no record;
    # otherwise the stack starts under a project name unique to this run, which
    # it owns by construction. Every read is checked on its own status.
    local config default project running services svc missing=""
    if ! config=$("${dc[@]}" -f "$compose_file" config); then
        echo "[Compose] ❌ compose config failed — not starting or using the stack" >&2
        return 1
    fi
    default=$(printf '%s\n' "$config" | sed -n 's/^name: *//p' | head -n 1)
    if [[ ! "$default" =~ ^[a-z0-9][a-z0-9_-]*$ ]]; then
        echo "[Compose] ❌ could not read the compose project name — not starting or using the stack" >&2
        return 1
    fi
    if ! running=$("${dc[@]}" -p "$default" -f "$compose_file" ps --services --filter status=running); then
        echo "[Compose] ❌ could not read which compose services are running" >&2
        return 1
    fi
    if [[ -n "$running" ]]; then
        project="$default"
        dc+=(-p "$project" -f "$compose_file")
        echo "[Compose] ⚠️  Project $project is already running — using it as found; cleanup leaves it alone."
        if ! services=$("${dc[@]}" config --services); then
            echo "[Compose] ❌ could not read the services the compose file defines" >&2
            return 1
        fi
        while IFS= read -r svc; do
            [[ -z "$svc" ]] && continue
            case $'\n'"$running"$'\n' in
                *$'\n'"$svc"$'\n'*) ;;
                *) missing="$missing $svc" ;;
            esac
        done <<< "$services"
        if [[ -n "$missing" ]]; then
            echo "[Compose] ❌ Services not running in a project this run did not start:$missing" >&2
            echo "[Compose]    This run will not start them. To start them yourself:" >&2
            echo "[Compose]    docker compose -p $project -f $compose_file up -d$missing" >&2
            return 1
        fi
    else
        if ! project=$(bash "$SCRIPT_DIR/cleanup-record.sh" project-name "$VERIFY_DIR" "$default"); then
            return 1
        fi
        dc+=(-p "$project" -f "$compose_file")
        # Record first: an `up` that fails halfway has still created resources.
        # One record, directory + file + project, moved into place so it is never half-written.
        if ! printf '%s\n%s\n%s\n' "$PWD" "$compose_file" "$project" > "$VERIFY_DIR/compose-started.tmp" \
           || ! mv -f -- "$VERIFY_DIR/compose-started.tmp" "$VERIFY_DIR/compose-started"; then
            echo "[Compose] ❌ could not record the run's compose project — not starting it" >&2
            return 1
        fi
        echo "[Compose] Starting services from $compose_file as project $project (fresh volumes, not the user's data)..."
        if ! "${dc[@]}" up -d; then
            echo "[Compose] ❌ docker compose up failed for $project — run SKILL.md Step 8 to remove what it started" >&2
            return 1
        fi
    fi

    # Wait for the stack: judged against the services the compose file defines
    # (config --services, read once), never from `ps` alone — a container that
    # exits drops out of `ps`. A defined service missing from `ps` is not healthy;
    # so is any health other than `healthy`. Every read is checked; a stack not
    # healthy after 30 checks fails naming the services (SKILL.md Step 3.3).
    local expected health svc state want found bad has_checks=false not_healthy=" (health never read)"
    if ! expected=$("${dc[@]}" config --services) || [[ -z "$expected" ]]; then
        echo "[Compose] ❌ could not read the services the compose file defines" >&2
        return 1
    fi
    if ! health=$("${dc[@]}" ps --format '{{.Service}} {{.Health}}'); then
        echo "[Compose] ❌ compose ps failed while checking service health" >&2
        return 1
    fi
    while read -r svc state; do
        [[ -n "$state" ]] && has_checks=true
    done <<< "$health"
    if ! "$has_checks"; then
        echo "[Compose] No healthchecks defined. Waiting 5s, then checking every service is running..."
        sleep 5
    fi
    for i in $(seq 1 30); do
        if ! health=$("${dc[@]}" ps --format '{{.Service}} {{.Health}}'); then
            echo "[Compose] ❌ compose ps failed while checking service health" >&2
            return 1
        fi
        not_healthy=""
        while read -r want; do
            [[ -z "$want" ]] && continue
            found=false; bad=""
            while read -r svc state; do
                [[ "$svc" == "$want" ]] || continue
                found=true
                if [[ -n "$state" ]] && [[ "$state" != healthy ]]; then bad="$state"; fi
            done <<< "$health"
            if ! "$found"; then
                not_healthy="$not_healthy $want (not running)"
            elif [[ -n "$bad" ]]; then
                not_healthy="$not_healthy $want ($bad)"
            fi
        done <<< "$expected"
        [[ -z "$not_healthy" ]] && break
        echo "[Compose]   Waiting for:$not_healthy ($i/30)"
        sleep 2
    done
    if [[ -n "$not_healthy" ]]; then
        echo "[Compose] ❌ Services not healthy after 30 checks:$not_healthy" >&2
        return 1
    fi
    echo "[Compose] All services running and healthy."

    echo "[Compose] Service status:"
    "${dc[@]}" ps
}

# --- Environment files ---

# Create .env from a template only when no env file exists, never through a
# symlink (-f follows links: a dangling .env link reads as missing and a copy
# writes wherever it points). The create is no-clobber (set -C), so it fails if
# a .env appears after the check; a copy that then fails leaves a partial file
# this run made, which is removed at once and fails the script. Ownership is
# recorded only after both succeeded,
# with the file's identity (inode + checksum, each read checked) so cleanup
# removes it only while it is unchanged. SKILL.md Step 4.2 is the same logic.
check_env_files() {
    require_verify_dir "not creating a .env it could not record" || return 1
    if [[ -L ".env" ]]; then
        echo "[Env] ⚠️  .env is a symlink — copying nothing"
    elif [[ ! -e ".env" ]] && [[ ! -e ".env.local" ]]; then
        for tmpl in .env.example .env.template .env.sample; do
            if [[ -L "$tmpl" ]]; then
                echo "[Env] ⚠️  $tmpl is a symlink — skipped"
            elif [[ -f "$tmpl" ]]; then
                echo "[Env] Found $tmpl but no .env or .env.local — copying to .env"
                if ! ( set -C; : > .env ); then
                    echo "[Env] ⚠️  Could not create .env — this run recorded nothing; check .env by hand" >&2
                    return 0
                fi
                if ! cat -- "$tmpl" > .env; then
                    if rm -f -- .env; then
                        echo "[Env] ❌ Copying $tmpl into .env failed — removed the partial .env this run created" >&2
                    else
                        echo "[Env] ❌ Copying $tmpl into .env failed, and the partial $PWD/.env could not be removed — remove it by hand" >&2
                    fi
                    return 1
                fi
                local ls_out env_inode env_rest env_sum env_id=""
                if ls_out=$(command ls -di -- .env) \
                   && read -r env_inode env_rest <<< "$ls_out" \
                   && [[ "$env_inode" =~ ^[0-9]+$ ]] \
                   && env_sum=$(cksum < .env) \
                   && [[ "$env_sum" =~ ^[0-9]+[[:space:]][0-9]+$ ]]; then
                    env_id="$env_inode $env_sum"
                fi
                if [[ -z "$env_id" ]] \
                   || ! printf '%s\n%s\n' "$PWD/.env" "$env_id" > "$VERIFY_DIR/env-created.tmp" \
                   || ! mv -f -- "$VERIFY_DIR/env-created.tmp" "$VERIFY_DIR/env-created"; then
                    echo "[Env] ❌ Created $PWD/.env but could not record it — remove it by hand" >&2
                    return 1
                fi
                return 0
            fi
        done
    fi

    if [[ -f ".env.local" ]] || [[ -f ".env" ]] || [[ -f ".env.development" ]]; then
        echo "[Env] Environment file found."
    else
        echo "[Env] ⚠️  No .env file detected. App may fail if it requires environment variables."
    fi
}

# --- Dependencies ---

install_dependencies() {
    local pm="$1"

    if [[ -z "$pm" ]]; then
        echo "[Dependencies] No package manager detected, skipping..."
        return 0
    fi

    if [[ -d "node_modules" ]]; then
        echo "[Dependencies] node_modules exists, skipping install..."
        return 0
    fi

    echo "[Dependencies] Installing with $pm..."
    $pm install
}

# --- Server startup and readiness ---

# Every stop goes through cleanup-record.sh. A recorded server: its dev-server
# routine (identity check, mark in flight, signal, settle). A server that was
# never recorded (the launch path whose record write failed): dev-server-unrecorded
# <pid> <start>. Nothing is ever signalled without a verified start time.
stop_recorded_dev_server() {
    if ! bash "$SCRIPT_DIR/cleanup-record.sh" dev-server "$VERIFY_DIR"; then
        echo "[Server] ❌ Dev server not stopped — see above; SKILL.md Step 8 reports what is left in $VERIFY_DIR" >&2
        return 1
    fi
}

stop_unrecorded_dev_server() {
    if ! bash "$SCRIPT_DIR/cleanup-record.sh" dev-server-unrecorded "$1" "$2"; then
        echo "[Server] ❌ Dev server (process group $1) could not be stopped — stop it by hand" >&2
        return 1
    fi
}

wait_for_server() {
    local port="$1"
    local pid="$2"
    local max_attempts=30

    echo "[Server] Waiting for http://localhost:$port..."

    for i in $(seq 1 $max_attempts); do
        # -f: an HTTP error such as 500 is not ready
        if curl -fsS -o /dev/null "http://localhost:$port" 2>/dev/null; then
            echo "[Server] Ready! (attempt $i)"
            return 0
        fi

        # Liveness probe only: has the dev server's process group died?
        if ! kill -0 -- "-$pid" 2>/dev/null; then
            echo "[Server] ❌ Process exited unexpectedly. Last output:"
            tail -20 "$VERIFY_DIR/dev-server.log" 2>/dev/null || true
            return 1
        fi

        echo "[Server]   Not ready... ($i/$max_attempts)"
        sleep 2
    done

    echo "[Server] ❌ Not ready after ${max_attempts} attempts:"
    curl -fsS -o /dev/null "http://localhost:$port" 2>&1 || true   # shows the error; decides nothing
    echo "[Server] Last output (log kept at $VERIFY_DIR/dev-server.log):"
    tail -20 "$VERIFY_DIR/dev-server.log" 2>/dev/null || true
    stop_recorded_dev_server || return 2
    return 1
}

# --- Main execution ---

# Created before anything is started, so every exit leaves a record to clean up
# from; if it cannot be created, stop before any setup
if ! VERIFY_DIR=$(mktemp -d "${TMPDIR:-/tmp}/verify-web-change.XXXXXX") \
   || [[ -z "$VERIFY_DIR" ]] || [[ ! -d "$VERIFY_DIR" ]]; then
    echo "❌ could not create the run's scratch directory — stopping before any setup" >&2
    exit 1
fi
echo "VERIFY_DIR=$VERIFY_DIR"

PACKAGE_MANAGER=$(detect_package_manager)
DEV_COMMAND=$(detect_dev_command)
COMPOSE_FILE=$(detect_compose_file)
PORT=$(detect_port)

echo "Detection results:"
echo "  Package manager: ${PACKAGE_MANAGER:-none}"
echo "  Dev command:     ${DEV_COMMAND:-none}"
echo "  Compose file:    ${COMPOSE_FILE:-none}"
echo "  Port:            ${PORT}"
echo ""

# 1. Docker services (if needed)
if [[ -n "$COMPOSE_FILE" ]]; then
    if ensure_docker_running; then
        start_compose_services "$COMPOSE_FILE"
    else
        echo "[Docker] Continuing without Docker services — app may not fully work."
    fi
fi

# 2. Environment files
check_env_files

# 3. Dependencies
if [[ -n "$PACKAGE_MANAGER" ]]; then
    install_dependencies "$PACKAGE_MANAGER"
fi

# 4. Start dev server
if [[ -n "$PACKAGE_MANAGER" ]] && [[ -n "$DEV_COMMAND" ]]; then
    echo ""
    echo "=== Starting dev server ==="
    echo "Running: $PACKAGE_MANAGER run $DEV_COMMAND"

    require_verify_dir "not launching a server it could not record" || exit 1

    # Own process group, so a group stop also reaches the server child the
    # package manager launches; killing only the PM's PID orphans it.
    set -m
    $PACKAGE_MANAGER run $DEV_COMMAND > "$VERIFY_DIR/dev-server.log" 2>&1 < /dev/null &
    DEV_PID=$!
    set +m
    if [[ ! "$DEV_PID" =~ ^[1-9][0-9]*$ ]]; then
        echo "[Server] ❌ No usable PID for the dev server: '$DEV_PID'" >&2
        exit 1
    fi
    # PID and start time, the probe's status checked, moved into place. A server
    # whose record cannot be written is stopped with its verified start time; one
    # whose start time cannot be read is never signalled — the user gets its PID
    # and the command to stop it.
    if DEV_START=$(env LC_ALL=C TZ=UTC ps -o lstart= -p "$DEV_PID") && [[ -n "$DEV_START" ]]; then
        if ! printf '%s\n%s\n' "$DEV_PID" "$DEV_START" > "$VERIFY_DIR/dev-server.pid.tmp" \
           || ! mv -f -- "$VERIFY_DIR/dev-server.pid.tmp" "$VERIFY_DIR/dev-server.pid"; then
            echo "[Server] ❌ Could not record the dev server — stopping it; nothing recorded" >&2
            rm -f -- "$VERIFY_DIR/dev-server.pid.tmp"
            stop_unrecorded_dev_server "$DEV_PID" "$DEV_START"
            exit 1
        fi
    elif kill -0 "$DEV_PID" 2>/dev/null || kill -0 -- "-$DEV_PID" 2>/dev/null; then
        echo "[Server] ❌ Could not read the dev server's start time, so it was not signalled and nothing is recorded." >&2
        echo "[Server]    It runs as process group $DEV_PID. Check it:  ps -o pid,lstart,args -g $DEV_PID" >&2
        echo "[Server]    then stop it:  kill -TERM -- -$DEV_PID" >&2
        exit 1
    else
        echo "[Server] ❌ Dev server exited at once — nothing to stop or record. Last output:" >&2
        tail -n 20 "$VERIFY_DIR/dev-server.log" >&2
        exit 1
    fi
    echo "Dev server PID: $DEV_PID"

    wait_for_server "$PORT" "$DEV_PID"

    echo ""
    echo "=== Stack is running ==="
    echo "  URL: http://localhost:$PORT"
    echo "  PID: $DEV_PID, also its process group (saved to $VERIFY_DIR/dev-server.pid)"
    echo "  Log: $VERIFY_DIR/dev-server.log"
else
    echo ""
    echo "[Warning] Could not detect how to start the application."
    echo "Please start the dev server manually."
    exit 1
fi
