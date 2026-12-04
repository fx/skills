#!/bin/bash
# Undo one thing this run recorded in VERIFY_DIR. This is the single routine per
# record type: every caller that stops the dev server, takes the compose project
# down or removes the created .env goes through it (SKILL.md Steps 4.6, 4.7 and 8;
# launch-app-stack.sh), and none of them acts on its own.
#
# Usage:
#   cleanup-record.sh dev-server <VERIFY_DIR>   stop the recorded dev server
#   cleanup-record.sh compose    <VERIFY_DIR>   `down -v` the compose project this run created
#   cleanup-record.sh env        <VERIFY_DIR>   remove the .env this run created
#   cleanup-record.sh dev-server-unrecorded <pid> <start-time>
#       stop a dev server that was never recorded — only on the launch path whose
#       record write failed after its start time was read. Without a verified
#       start time nothing is ever signalled.
#   cleanup-record.sh project-name <VERIFY_DIR> <default-project-name>
#       print the run-unique compose project name, <default>-verify-<hex>, where
#       <hex> encodes VERIFY_DIR's random mktemp suffix. VERIFY_DIR names are
#       unique, so no other run or user has resources under that name: this run
#       owns everything in it by construction, and `compose` below acts only on a
#       name of exactly that form for this VERIFY_DIR.
#
# Exit codes: 0 — done, or no record of that type; 1 — not done (reason on stderr).
#
# Mark before act. Every check runs first; then, immediately before acting, the
# record is renamed to <record>.inflight — if the rename fails, nothing is done.
# On success the .inflight file is removed. Once the action has started and not
# succeeded, its outcome is unknown, so the .inflight file stays. Any .inflight
# file found on entry is refused for the user to check by hand: acting twice on
# one record could `down` a project that has since taken the same name, or signal
# a PID the system has since given to another process.
#
# The dev server is signalled only while the PID is provably the process this run
# started: a live PID must still have its recorded start time (`ps -o lstart=`
# under LC_ALL=C TZ=UTC — not the command line, which a Node process can rewrite);
# a dead leader whose process group is still alive is signalled, because on Linux
# a PID is not reused while a process group still uses it as its ID. A live PID
# with a different start time belongs to another process: not signalled, and the
# server this run started has exited.
set -u

has() { [[ -e "$1" ]] || [[ -L "$1" ]]; }

refuse() { echo "❌ $*" >&2; exit 1; }

# Open the record of one type; exits 0 when there is none
begin() {
    NAME="$1"
    REC="$VERIFY_DIR/$1"
    if has "$REC.inflight"; then
        refuse "$REC.inflight: an earlier cleanup of this record did not finish and its outcome is unknown — not acted on; check it by hand, then delete the file"
    fi
    has "$REC" || exit 0
    if [[ -L "$REC" ]] || [[ ! -f "$REC" ]]; then
        refuse "The $NAME record is a symlink or not a regular file — not acted on"
    fi
}

mark_inflight() {
    mv -f -- "$REC" "$REC.inflight" || refuse "Could not mark the $NAME record in flight — not acted on"
}

settle() {
    rm -f -- "$REC.inflight" || refuse "$NAME was cleaned up, but $REC.inflight could not be removed — delete it by hand"
    exit 0
}

unknown() {
    refuse "$* — outcome unknown; $REC.inflight kept for a check by hand"
}

# Decide whether <pid> may be signalled; sets VERDICT to signal, gone, reused or unconfirmed
judge() {
    local pid="$1" want="$2" now
    if kill -0 "$pid" 2>/dev/null; then
        if [[ -z "$want" ]]; then
            VERDICT=unconfirmed
        elif ! now=$(env LC_ALL=C TZ=UTC ps -o lstart= -p "$pid") || [[ -z "$now" ]]; then
            VERDICT=unconfirmed
        elif [[ "$now" != "$want" ]]; then
            VERDICT=reused
        else
            VERDICT=signal
        fi
    elif kill -0 -- "-$pid" 2>/dev/null; then
        VERDICT=signal      # leader gone, its group still alive
    else
        VERDICT=gone
    fi
}

# TERM, then KILL; succeeds only once the group is gone
signal_group() {
    local pid="$1"
    kill -TERM -- "-$pid" 2>/dev/null
    for _ in $(seq 1 10); do
        kill -0 -- "-$pid" 2>/dev/null || return 0
        sleep 0.5
    done
    kill -KILL -- "-$pid" 2>/dev/null
    sleep 0.5
    ! kill -0 -- "-$pid" 2>/dev/null
}

valid_pid() { [[ "$1" =~ ^[1-9][0-9]*$ ]]; }   # never 0: `kill -- -0` is the caller's own group

# Run-unique project name for VERIFY_DIR; sets RUN_PROJECT or refuses
run_project() {
    local dir="$1" base="$2" suffix hex
    suffix="${dir##*.}"
    [[ "$suffix" =~ ^[A-Za-z0-9]+$ ]] || refuse "VERIFY_DIR '$dir' has no mktemp suffix to name the run's project after"
    # Hex keeps the name lowercase without folding two suffixes that differ only in case
    if ! hex=$(printf '%s' "$suffix" | od -An -tx1) ; then
        refuse "Could not encode the VERIFY_DIR suffix"
    fi
    hex="${hex//[[:space:]]/}"
    [[ "$hex" =~ ^[0-9a-f]+$ ]] && (( ${#hex} == 2 * ${#suffix} )) || refuse "Could not encode the VERIFY_DIR suffix"
    RUN_PROJECT="$base-verify-$hex"
    [[ "$RUN_PROJECT" =~ ^[a-z0-9][a-z0-9_-]*$ ]] || refuse "'$RUN_PROJECT' is not a valid compose project name"
}

kind="${1:-}"

if [[ "$kind" == "project-name" ]]; then
    [[ "${3:-}" =~ ^[a-z0-9][a-z0-9_-]*$ ]] || refuse "Not a valid default compose project name: '${3:-}'"
    run_project "${2:-}" "$3"
    printf '%s\n' "$RUN_PROJECT"
    exit 0
fi

if [[ "$kind" == "dev-server-unrecorded" ]]; then
    pid="${2:-}"; want="${3:-}"
    valid_pid "$pid" || refuse "Not a usable dev server PID: '$pid'"
    judge "$pid" "$want"
    case "$VERDICT" in
        gone) exit 0 ;;
        reused|unconfirmed) refuse "PID $pid does not have the start time given — cannot confirm it is the dev server this run started; not signalled" ;;
    esac
    signal_group "$pid" || refuse "Dev server process group $pid survived SIGKILL"
    exit 0
fi

VERIFY_DIR="${2:-}"
if [[ -z "$VERIFY_DIR" ]] || [[ -L "$VERIFY_DIR" ]] || [[ ! -d "$VERIFY_DIR" ]]; then
    refuse "VERIFY_DIR '$VERIFY_DIR' is unset, missing or a symlink"
fi

case "$kind" in
dev-server)
    begin dev-server.pid
    pid=""; start=""
    if ! { IFS= read -r pid && IFS= read -r start; } < "$REC" \
       || ! valid_pid "$pid" || [[ -z "$start" ]]; then
        refuse "Unreadable dev server PID record — nothing signalled"
    fi
    judge "$pid" "$start"
    case "$VERDICT" in
        unconfirmed)
            refuse "PID $pid is alive but its start time cannot be read — cannot confirm it is this run's; not signalled" ;;
        gone)
            mark_inflight; settle ;;
        reused)
            echo "⚠️  PID $pid now belongs to another process — not signalled; the dev server this run started has exited" >&2
            mark_inflight; settle ;;
    esac
    mark_inflight
    signal_group "$pid" && settle
    unknown "Dev server process group $pid survived SIGKILL"
    ;;
compose)
    begin compose-started
    dir=""; file=""; project=""
    if ! { IFS= read -r dir && IFS= read -r file && IFS= read -r project; } < "$REC" \
       || [[ -z "$dir" ]] || [[ -z "$file" ]] \
       || [[ ! "$project" =~ ^[a-z0-9][a-z0-9_-]*$ ]] \
       || [[ ! -d "$dir" ]] || [[ ! -f "$dir/$file" ]]; then
        refuse "Incomplete or unreadable compose record — stack not stopped"
    fi
    # Only a project named for this very run: -verify-<this VERIFY_DIR's hex>
    run_project "$VERIFY_DIR" "${project%-verify-*}"
    if [[ "$project" != "$RUN_PROJECT" ]] || [[ "$project" != *-verify-* ]]; then
        refuse "The compose record names '$project', not this run's own project — not taken down"
    fi
    if ! docker compose version > /dev/null 2>&1; then
        refuse 'Compose v2 (`docker compose`) is required; standalone docker-compose v1 is not supported — stack not stopped'
    fi
    mark_inflight
    # -p and -f pinned from the record, run from the recorded directory. -v is safe:
    # a run-unique project's volumes were all created by this run.
    (cd "$dir" && docker compose -p "$project" -f "$file" down -v --remove-orphans) && settle
    unknown "docker compose down failed for project $project in $dir"
    ;;
env)
    begin env-created
    file=""; want=""
    if ! { IFS= read -r file && IFS= read -r want; } < "$REC" \
       || [[ -z "$file" ]] || [[ -z "$want" ]]; then
        refuse "Incomplete or unreadable .env record — nothing removed"
    fi
    if [[ ! -e "$file" ]] && [[ ! -L "$file" ]]; then
        mark_inflight; settle      # already gone
    fi
    if [[ -L "$file" ]] || [[ ! -f "$file" ]]; then
        refuse "$file is no longer a regular file — not removed"
    fi
    # Same identity read as SKILL.md Step 4.2, each value checked
    id=""
    if ls_out=$(command ls -di -- "$file") \
       && read -r inode rest <<< "$ls_out" \
       && [[ "$inode" =~ ^[0-9]+$ ]] \
       && sum=$(cksum < "$file") \
       && [[ "$sum" =~ ^[0-9]+[[:space:]][0-9]+$ ]]; then
        id="$inode $sum"
    fi
    [[ -n "$id" ]] || refuse "Could not read the identity of $file — not removed"
    [[ "$id" == "$want" ]] || refuse "$file was replaced or edited since this run created it — not removed"
    mark_inflight
    rm -f -- "$file" && settle
    unknown "Could not remove $file"
    ;;
*)
    refuse "Usage: cleanup-record.sh {dev-server|compose|env} <VERIFY_DIR> | dev-server-unrecorded <pid> <start-time> | project-name <VERIFY_DIR> <default>"
    ;;
esac
