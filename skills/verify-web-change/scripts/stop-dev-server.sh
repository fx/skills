#!/bin/bash
# Stop the dev server's process group — the one routine every stop in this skill
# goes through (SKILL.md Steps 4.6, 4.7 and 8; launch-app-stack.sh).
#
# Usage: stop-dev-server.sh <pid> <recorded-start-time>
#        stop-dev-server.sh <pid> --fresh
#
# <recorded-start-time> is the process's `ps -o lstart=` under LC_ALL=C TZ=UTC,
# captured at launch. The group is signalled only while the PID is provably the
# process this run started:
#   - PID alive: its current start time must equal the recorded one. A different
#     start time means the PID now belongs to another process; an unreadable one
#     cannot be confirmed. Neither is signalled.
#   - PID gone, group alive: the group is signalled. On Linux a PID is not
#     reused while a process group still uses it as its ID, so the group is
#     still the one this run started.
#   - Both gone: nothing to stop.
# --fresh skips the start-time comparison. Use it only with a PID taken from `$!`
# moments ago by the shell that launched it, when no start time could be read.
#
# Exit codes:
#   0 - stopped, or nothing of it was left
#   1 - the group survived SIGKILL
#   2 - <pid> is not a strictly positive integer (`kill -- -0` would signal the
#       caller's own process group)
#   3 - the PID now belongs to another process; not signalled. The server this
#       run started has exited.
#   4 - the PID is alive but its identity cannot be confirmed; not signalled
set -u

pid="${1:-}"
want="${2:-}"

if [[ ! "$pid" =~ ^[1-9][0-9]*$ ]]; then
    echo "❌ Not a usable dev server PID: '$pid'" >&2
    exit 2
fi

if kill -0 "$pid" 2>/dev/null; then
    if [[ "$want" != "--fresh" ]]; then
        if [[ -z "$want" ]]; then
            echo "❌ PID $pid is alive but no start time was recorded — cannot confirm it is this run's; not signalled" >&2
            exit 4
        fi
        if ! now=$(env LC_ALL=C TZ=UTC ps -o lstart= -p "$pid") || [[ -z "$now" ]]; then
            echo "❌ Could not read the start time of PID $pid — cannot confirm it is this run's; not signalled" >&2
            exit 4
        fi
        if [[ "$now" != "$want" ]]; then
            echo "⚠️  PID $pid now belongs to another process — not signalled; the dev server this run started has exited" >&2
            exit 3
        fi
    fi
elif ! kill -0 -- "-$pid" 2>/dev/null; then
    exit 0      # leader and group both gone
fi

kill -TERM -- "-$pid" 2>/dev/null
for _ in $(seq 1 10); do
    kill -0 -- "-$pid" 2>/dev/null || exit 0
    sleep 0.5
done
kill -KILL -- "-$pid" 2>/dev/null
sleep 0.5
if kill -0 -- "-$pid" 2>/dev/null; then
    echo "❌ Dev server process group $pid survived SIGKILL" >&2
    exit 1
fi
exit 0
