#!/bin/bash
# Undo one thing this run recorded in VERIFY_DIR. This is the single routine per
# record type: every caller that stops the dev server, takes the compose project
# down or removes the created .env goes through it (SKILL.md Steps 4.6, 4.7 and 8;
# launch-app-stack.sh), and none of them acts on its own.
#
# Usage:
#   cleanup-record.sh dev-server <VERIFY_DIR>   stop the recorded dev server
#   cleanup-record.sh compose    <VERIFY_DIR>   take down the compose project this run started
#   cleanup-record.sh env        <VERIFY_DIR>   remove the .env this run created
#   cleanup-record.sh dev-server-unrecorded <pid> <start-time>
#       stop a dev server that was never recorded — only on the launch path whose
#       record write failed after its start time was read. Without a verified
#       start time nothing is ever signalled.
#   cleanup-record.sh project-name <VERIFY_DIR> <default-project-name>
#       print a run-unique compose project name, <default>-verify-<token>, where
#       <token> is 64 random bits from /dev/urandom recorded in VERIFY_DIR
#       (compose-token; an existing valid token is reused). Before printing, it
#       asks Docker directly whether anything already carries that project label
#       — containers in any state (one-off `compose run` containers included),
#       networks, volumes — and refuses if anything does or any read fails. The
#       probe only confirms a fresh name is unused; it never adopts a project.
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

# The run's token, read from VERIFY_DIR; sets TOKEN or refuses
read_token() {
    local t="$VERIFY_DIR/compose-token"
    TOKEN=""
    if [[ -L "$t" ]] || [[ ! -f "$t" ]] || ! IFS= read -r TOKEN < "$t" || [[ ! "$TOKEN" =~ ^[0-9a-f]{16}$ ]]; then
        refuse "No readable compose-token in $VERIFY_DIR"
    fi
}

# Anything at all labelled with compose project <name>? Every read checked.
label_in_use() {
    local name="$1" out kind
    for kind in "ps -a" "network ls" "volume ls"; do
        # shellcheck disable=SC2086
        if ! out=$(docker $kind -q --filter "label=com.docker.compose.project=$name"); then
            refuse "Could not ask Docker whether project $name is in use ($kind) — not starting it"
        fi
        [[ -z "$out" ]] || return 0
    done
    return 1
}

kind="${1:-}"

if [[ "$kind" == "project-name" ]]; then
    VERIFY_DIR="${2:-}"; base="${3:-}"
    if [[ -z "$VERIFY_DIR" ]] || [[ -L "$VERIFY_DIR" ]] || [[ ! -d "$VERIFY_DIR" ]]; then
        refuse "VERIFY_DIR '$VERIFY_DIR' is unset, missing or a symlink"
    fi
    [[ "$base" =~ ^[a-z0-9][a-z0-9_-]*$ ]] || refuse "Not a valid default compose project name: '$base'"
    if ! has "$VERIFY_DIR/compose-token"; then
        if ! token=$(od -An -N8 -tx1 /dev/urandom); then
            refuse "Could not read /dev/urandom for the run's project token"
        fi
        token="${token//[[:space:]]/}"
        [[ "$token" =~ ^[0-9a-f]{16}$ ]] || refuse "Could not read /dev/urandom for the run's project token"
        if ! printf '%s\n' "$token" > "$VERIFY_DIR/compose-token.tmp" \
           || ! mv -f -- "$VERIFY_DIR/compose-token.tmp" "$VERIFY_DIR/compose-token"; then
            refuse "Could not record the run's project token"
        fi
    fi
    read_token
    name="$base-verify-$TOKEN"
    [[ "$name" =~ ^[a-z0-9][a-z0-9_-]*$ ]] || refuse "'$name' is not a valid compose project name"
    if label_in_use "$name"; then
        refuse "Docker already has containers, networks or volumes labelled with project $name — not starting it"
    fi
    printf '%s\n' "$name"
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
    # Only the project named for this very run: -verify-<the token recorded in VERIFY_DIR>
    read_token
    if [[ "$project" != *"-verify-$TOKEN" ]]; then
        refuse "The compose record names '$project', not this run's own project — not taken down"
    fi
    if ! docker compose version > /dev/null 2>&1; then
        refuse 'Compose v2 (`docker compose`) is required; standalone docker-compose v1 is not supported — stack not stopped'
    fi
    mark_inflight
    # -p and -f pinned from the record, run from the recorded directory. No -v: a
    # volume with its own `name:` is not scoped by project, and `down -v` would
    # delete a pre-existing one. Volumes are removed below, by label only.
    if ! (cd "$dir" && docker compose -p "$project" -f "$file" down --remove-orphans); then
        unknown "docker compose down failed for project $project in $dir"
    fi
    # Compose labels a volume with the project that created it; a pre-existing
    # volume carries another project's label or none, and is never listed here.
    if ! vols=$(docker volume ls -q --filter "label=com.docker.compose.project=$project"); then
        unknown "Could not list the volumes of project $project"
    fi
    if [[ -n "$vols" ]]; then
        mapfile -t vol_ids <<< "$vols"
        docker volume rm -- "${vol_ids[@]}" || unknown "Could not remove the volumes of project $project"
    fi
    settle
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
