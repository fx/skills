#!/usr/bin/env bash
# check-write-target.sh
# Checks paths against fx-setup/references/adoption.md § Who gates on what's
# write rule before anything is created, written, moved or deleted there.
# Read-only.
#
# Usage:
#   bash check-write-target.sh <path>...   # paths relative to the repository root
#
# A path passes when it is relative, has no ".." component, and no component —
# ancestors and the final one alike — is a symlink, existing or dangling,
# checked from the repository root down. `test -f`, `mkdir -p`, `cp`, `>` and
# an editor's write all follow links, so checking only the last component lets
# `docs -> /elsewhere` turn a write to docs/changes/ into a write outside the
# repository.
#
# Output: one line per path, in argument order:
#   OK <path>
#   REFUSED <path>: <reason>
#
# Exit status: 0 when every path passed, 1 when any was refused, 2 on a usage
# error, outside a git repository, or when the repository root cannot be
# entered (nothing was checked). There is no fallback root: a path is "inside
# the repository" only relative to a root git reported, so with none, an OK
# would be a claim about a boundary nobody established.

set -u

if [ "$#" -eq 0 ]; then
    echo "usage: check-write-target.sh <path>..." >&2
    exit 2
fi

root=$(git rev-parse --show-toplevel 2>/dev/null)
if [ -z "$root" ]; then
    echo "not inside a git repository; nothing was checked" >&2
    exit 2
fi
if ! cd "$root" 2>/dev/null; then
    echo "could not enter $root; nothing was checked" >&2
    exit 2
fi

status=0
for target in "$@"; do
    case "$target" in
        "" | /*)
            echo "REFUSED $target: not a relative path"; status=1; continue ;;
        .. | ../* | */.. | */../*)
            echo "REFUSED $target: has a .. component"; status=1; continue ;;
    esac

    rest=$target
    walked=
    refused=
    while [ -n "$rest" ]; do
        component=${rest%%/*}
        if [ "$component" = "$rest" ]; then rest=; else rest=${rest#*/}; fi
        [ -z "$component" ] || [ "$component" = . ] && continue
        walked=${walked:+$walked/}$component
        if [ -L "$walked" ]; then
            refused="$walked is a symlink"
            break
        fi
    done

    if [ -n "$refused" ]; then
        echo "REFUSED $target: $refused"
        status=1
    else
        echo "OK $target"
    fi
done

exit "$status"
