#!/usr/bin/env bash
# show-credit-lines.sh
# Lists lines that may credit an AI tool, for an agent to judge against
# dev/references/no-ai-credit.md. Read-only.
#
# Usage:
#   bash show-credit-lines.sh commits <base>..<head>  # and the lines they add
#   bash show-credit-lines.sh text <file>             # a PR body or a message
#   bash show-credit-lines.sh text -                  # the same, from stdin
#
# The mode is named, never guessed: a range that does not resolve must not fall
# back to a file of that name. Do not pipe a command that can fail into `text -`
# (its partial output reads as the whole text); capture it to a file first.
#
# IT LISTS CANDIDATES; IT DECIDES NOTHING. It matches the form of a credit line,
# never a vendor's name, because a list of names goes stale with the next
# release. So a person's co-author and sign-off trailers appear too, and stay.
# An empty list does not replace reading the text: credit can be worded in ways
# no pattern knows.
#
# Commit mode prints the configured author and committer identity, then for each
# commit its author, committer and:
#   IDENTITY  an author or committer other than the configured one
#   TRAILER   a "Some-Token: value" line anywhere in the message, not only in
#             the last paragraph: a trailer in the middle is still published
#   CREDIT    a "generated with"-style line, session link, badge or signature
# and CREDIT lines, by path and line, among those the commit itself adds to
# files, matched more narrowly, because code says "created by" for many other
# reasons. Each commit is compared with its parent, not the range's two ends: a
# line one commit adds and a later one removes is still published. A merge
# commit has no such diff, so a range with one also gets its net diff scanned at
# the end, which covers how conflicts were resolved.
# Text modes print TRAILER and CREDIT lines with their line numbers.
#
# Exit status: 0 when nothing was listed, 1 when there are lines to judge, 2 on
# a usage error or a failed read. A range with no commits and an input with no
# text are 2 as well: nothing was checked, and an unset variable or a failed
# command ahead of the pipe looks exactly like that.

set -u -o pipefail
# Bytes, not characters: input may be in any encoding, and awks differ on UTF-8.
export LC_ALL=C

usage() {
    echo "usage: show-credit-lines.sh commits <base>..<head> | text <file> | text -" >&2
    exit 2
}

die() {
    echo "$*; nothing can be concluded" >&2
    exit 2
}

g() { git --no-pager -c log.showSignature=false -c core.quotePath=true "$@"; }

# Drops colour codes and control characters: listed text cannot drive the
# terminal, and neither can hide a word from the patterns.
esc=$(printf "\033")
clean() { sed "s/$esc\\[[0-9;?]*[@-~]//g" | tr '\r\f\v' '   ' | tr -d '\000-\010\016-\037\177'; }

# Reads text on stdin and prints its candidate lines. $1 is "text" or "diff".
# Status: 0 nothing listed, 10 lines listed, 11 no text; anything else failed.
scan() {
    awk -v mode="$1" '
    BEGIN {
        verbs = "(generated|created|written|authored|co-?authored|made|assisted|powered|built|produced|crafted|drafted|coded|developed|implemented|prepared|composed|paired|signed-off)"
        gap = "[^a-z]+"
        preps = "(with|by|using|via)"
        word = "([^a-z]+[a-z]+)?"
        loose = "(^|[^a-z])" verbs word word gap preps "([^a-z]|$)"
        tight = "(^|[^a-z])" verbs gap preps "([^a-z]|$)"
        ai = "(^|[^a-z])(ai|llm|agent|bot|robot|machine|model|assistant)[- ]" verbs "([^a-z]|$)"
        help = "(^|[^a-z])(with|thanks to)[^a-z]+(the[^a-z]+)?(help|assistance|support)[^a-z]+(of|from)([^a-z]|$)"
        session = "https?://[^ ]*([/.]sessions?([/_.?#=-]|$)|/share/|/chat/|/conversations?/|/transcripts?/|[?&]session)"
        badge = "\\[!\\[|!\\[[^]]*badge|<img[^>]*(badge|shield)|://[^ ]*(badge|shields\\.)"
        determiner = "^(the|a|an|this|that|these|those|its|their|each|every|any|another|one|default|hand)([^a-z]|$)"
        # Robots and most pictographs start with these two bytes; then sparkles.
        emoji = "(\360\237|\342\234\250)"
    }

    # Which kind of candidate the line is, or "".
    function kind(line,    l, s) {
        gsub(/\302[\200-\237]/, "", line)          # C1 controls, as UTF-8
        shown = line
        l = tolower(line)
        s = l
        sub(/^[^a-z0-9\200-\377]+/, "", s)         # quote, list, comment markup

        if (mode == "diff") {
            if (s ~ /^(co-?authored|signed-off|generated|assisted)-by *:/) return "CREDIT"
            if (l ~ session || l ~ badge || l ~ ai) return "CREDIT"
            return named(line, l) ? "CREDIT" : ""
        }

        if (s ~ /^[a-z0-9]+(-[a-z0-9]+)+ *: *[^ ]/) return "TRAILER"
        if (s ~ /^[a-z0-9]+ *: .*<[^ >]+@[^ >]+>/) return "TRAILER"
        if (s ~ /^(author|agent|assistant|model|tool|generator|session|credits?) *: *[^ ]/) return "TRAILER"
        if (l ~ loose || l ~ ai || l ~ help) return "CREDIT"
        if (l ~ /co-?author/ || l ~ /sign(ed)?[- ]?off/) return "CREDIT"
        if (l ~ session || l ~ badge) return "CREDIT"
        if (l ~ ("^[^a-z0-9\200-\377]*" emoji) || s ~ /^:?[a-z_]+: / && l ~ /^[^a-z]*:[a-z_]+:/) return "CREDIT"
        # A short closing line: "-- Name", an em or en dash, "by Name", "via Name".
        if (length(l) <= 80 && (l ~ /^ *(--|\342\200[\223\224]) *[^- ]/ || s ~ /^(by|via)[ :]+[^ ]+( [^ ]+)?( [^ ]+)?$/)) return "CREDIT"
        return ""
    }

    # Added files: a credit names someone, so skip "generated by the build".
    function named(line, l,    rest, low) {
        while (match(l, tight)) {
            # Step back over the character the pattern used to end the word.
            rest = substr(line, RSTART + RLENGTH - 1)
            sub(/^[a-zA-Z]/, "", rest)
            low = tolower(rest)
            sub(/^[^a-z0-9]+/, "", low)
            if (low ~ /(^|[^a-z])(ai|llm)([^a-z]|$)/) return 1
            if (low != "" && low !~ determiner) return 1
            line = rest; l = tolower(rest)
        }
        return 0
    }

    function report(where, line,    k) {
        k = kind(line)
        if (k == "") return
        print "  " k " " where ": " shown
        listed = 1
    }

    mode == "text" {
        if ($0 ~ /[^ \t]/) seen = 1
        report(NR, $0)
        next
    }

    # Unified diff with no context. Counting each hunk down is what tells an
    # added line reading "++ x" from a file header.
    left > 0 {
        if ($0 ~ /^\+/) { report(path ":" at, substr($0, 2)); at++; left--; next }
        if ($0 ~ /^[-\\]/) next
    }
    /^\+\+\+ / { path = substr($0, 5); sub(/^b\//, "", path); sub(/\t$/, "", path); next }
    /^@@ / {
        split($3, h, ",")
        at = substr(h[1], 2) + 0
        left = ($3 ~ /,/) ? h[2] + 0 : 1
        next
    }
    /^Binary files / { print "  not scanned: " $0 }

    END {
        if (mode == "text" && !seen) exit 11
        if (listed) exit 10
    }'
}

# Turns the statuses of a "<read> | clean | scan" pipeline into `listed`.
settle() {
    local what=$1 read=$2 cleaned=$3 scanned=$4
    [ "$read" -eq 0 ] && [ "$cleaned" -eq 0 ] || die "could not read $what"
    case "$scanned" in
        0) ;;
        10) listed=1 ;;
        11) die "$what has no text" ;;
        *) die "could not scan $what" ;;
    esac
}

listed=0

# Scans the lines a diff adds. $1 names it, the rest is the git command for it.
# Every option pins something the user's git configuration could change; with
# diff.relative set, a run from a subdirectory would skip the rest of the tree.
scan_added() {
    local what=$1 st
    shift
    g "$@" -p --no-relative --no-color --no-ext-diff --no-textconv --submodule=short -M -U0 \
        --inter-hunk-context=0 --src-prefix=a/ --dst-prefix=b/ | clean | scan diff
    st=("${PIPESTATUS[@]}")
    settle "$what" "${st[@]}"
}

[ "$#" -eq 2 ] && [ -n "$2" ] || usage
mode=$1
target=$2

if [ "$mode" = text ]; then
    if [ "$target" = - ]; then
        cat | clean | scan text
        st=("${PIPESTATUS[@]}")
        settle stdin "${st[@]}"
    else
        [ ! -d "$target" ] && [ -r "$target" ] || die "cannot read $target"
        cat < "$target" | clean | scan text
        st=("${PIPESTATUS[@]}")
        settle "$target" "${st[@]}"
    fi
    exit "$listed"
fi
[ "$mode" = commits ] || usage

base= head=
case "$target" in
    -* | ..* | *..) ;;
    *..*)
        base=$(g rev-parse --verify --quiet "${target%%..*}^{commit}" 2>/dev/null) || base=
        head=$(g rev-parse --verify --quiet "${target#*..}^{commit}" 2>/dev/null) || head=
        ;;
esac

[ -n "$base" ] && [ -n "$head" ] || die "$target is not a range of two commits here"

commits=$(g rev-list --reverse "$base..$head") || die "could not list $target"
[ -n "$commits" ] || die "$target has no commits"

# git var, not git config: the environment overrides user.name and user.email.
author_ident=$(git var GIT_AUTHOR_IDENT) || die "no author identity is configured"
committer_ident=$(git var GIT_COMMITTER_IDENT) || die "no committer identity is configured"
author_ident=${author_ident% * *}
committer_ident=${committer_ident% * *}
printf 'configured author:    %s\nconfigured committer: %s\n' "$author_ident" "$committer_ident" | clean

merges=
while IFS= read -r sha; do
    facts=$(g log -1 --no-color --format='%h %s%n%an <%ae>%n%cn <%ce>' "$sha") || die "could not read commit $sha"
    { IFS= read -r subject; IFS= read -r author; IFS= read -r committer; } <<FACTS
$facts
FACTS
    printf '\ncommit %s\n  author:    %s\n  committer: %s\n' "$subject" "$author" "$committer" | clean
    if [ "$author" != "$author_ident" ]; then
        echo "  IDENTITY author is not the configured one"
        listed=1
    fi
    if [ "$committer" != "$committer_ident" ]; then
        echo "  IDENTITY committer is not the configured one"
        listed=1
    fi
    # A commit may have no message; the blank-text status is not a failure here.
    g log -1 --no-color --format=%B "$sha" | clean | scan text
    st=("${PIPESTATUS[@]}")
    [ "${st[2]}" -ne 11 ] || st[2]=0
    settle "the message of $sha" "${st[@]}"

    parents=$(g log -1 --no-color --format=%P "$sha") || die "could not read commit $sha"
    case "$parents" in
        *' '*) merges=1 ;;
        *) scan_added "the diff of $sha" diff-tree --root --no-commit-id "$sha" ;;
    esac
done <<COMMITS
$commits
COMMITS

if [ -n "$merges" ]; then
    git merge-base "$base" "$head" >/dev/null || die "$target has no common ancestor"
    printf "\nnet diff of %s, for its merge commits\n" "$target" | clean
    scan_added "the net diff of $target" diff "$base...$head"
fi

exit "$listed"
