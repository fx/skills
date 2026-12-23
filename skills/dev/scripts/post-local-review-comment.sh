#!/usr/bin/env bash
# post-local-review-comment.sh
# Creates the PR's one local review comment, or updates it where it already exists.
# When to run it and what the body holds: dev/references/local-review-comment.md.
#
# Usage: ./post-local-review-comment.sh <PR_NUMBER> <BODY_FILE>
#
# The existing comment is found by its marker, which must open the body, among the
# comments the authenticated account wrote: a quoted marker, or one in another
# account's comment, never matches. Where a race left several, the oldest is
# updated, the others' URLs are printed, and nothing is deleted.
#
# STATUS PROTOCOL: the LAST line of stdout is always one of
#   STATUS=POSTED    exit 0  the comment was created; its URL is on the line above
#   STATUS=UPDATED   exit 0  the existing comment was edited; URL as above
#   STATUS=FAILED    exit 1  bad arguments or body, a PR from a fork, or a failed
#                            read or write; the reason is on stderr
#
# A failed read of the existing comments posts nothing: posting without knowing
# what is there is how a second comment appears. A failed write is never retried
# here, because it may have landed. Re-running the script is safe: it reads first.

set -euo pipefail

STATUS=FAILED
trap 'echo "STATUS=$STATUS"' EXIT

fail() {
    echo "Error: $*" >&2
    exit 1
}

MARKER='<!-- local-review-findings:v1 -->'
TOTALS='^\*\*Local review:\*\* rounds [1-9][0-9]*, fixed [0-9]+, dismissed [0-9]+, false [0-9]+$'

[[ $# -eq 2 ]] || fail "usage: $0 <PR_NUMBER> <BODY_FILE>"
PR_NUMBER=$1
BODY_FILE=$2

[[ "$PR_NUMBER" =~ ^[1-9][0-9]*$ ]] || fail "PR_NUMBER must be a positive integer (got: '$PR_NUMBER')"
[[ -f "$BODY_FILE" && -r "$BODY_FILE" ]] || fail "cannot read body file '$BODY_FILE'"

line1='' line2='' line3='' has_three_lines=false
{ IFS= read -r line1 && IFS= read -r line2 && IFS= read -r line3 && has_three_lines=true; } < "$BODY_FILE" || true
[[ "$line1" == "$MARKER" ]] || fail "line 1 of the body must be exactly: $MARKER"
[[ "$line2" =~ $TOTALS ]] || fail "line 2 of the body must read: **Local review:** rounds N, fixed N, dismissed N, false N"
[[ "$has_three_lines" == true && -z "$line3" ]] || fail "line 3 of the body must be there and be blank"

pr=$(gh pr view "$PR_NUMBER" --json id,isCrossRepository --jq '"\(.id) \(.isCrossRepository)"') \
    || fail "could not read PR #$PR_NUMBER"
read -r pr_id is_fork <<< "$pr"
[[ "$is_fork" == false ]] || fail "PR #$PR_NUMBER comes from a fork, or that could not be read; nothing posted"

# A complete marker of any version matches, so a later format still updates a
# comment this one wrote.
# The assignment carries gh's own exit status: page 1 succeeding and page 2 failing
# prints page 1's matches and still lands in `fail`.
# shellcheck disable=SC2016  # $pr and $endCursor are GraphQL variables
found=$(gh api graphql --paginate -f pr="$pr_id" -f query='
    query($pr: ID!, $endCursor: String) {
      node(id: $pr) {
        ... on PullRequest {
          comments(first: 100, after: $endCursor) {
            nodes { id url body createdAt viewerDidAuthor }
            pageInfo { hasNextPage endCursor }
          }
        }
      }
    }' --jq '.data.node.comments.nodes[]
      | select(. != null and .viewerDidAuthor
          and ((.body // "") | test("^<!-- local-review-findings:v[0-9]+ -->")))
      | "\(.createdAt) \(.id) \(.url)"') \
    || fail "could not read the comments on PR #$PR_NUMBER; nothing posted"

if [[ -z "$found" ]]; then
    done_status=POSTED
    # shellcheck disable=SC2016
    url=$(gh api graphql -f pr="$pr_id" -F body=@"$BODY_FILE" -f query='
        mutation($pr: ID!, $body: String!) {
          addComment(input: {subjectId: $pr, body: $body}) { commentEdge { node { url } } }
        }' --jq '.data.addComment.commentEdge.node.url // empty') \
        || fail "creating the comment failed; it may still have landed, so re-run this script and post no other way"
else
    done_status=UPDATED
    found=$(sort <<< "$found")
    read -r _ comment_id _ <<< "$found"
    extras=$(tail -n +2 <<< "$found")
    if [[ -n "$extras" ]]; then
        echo "More than one local review comment exists. Updating the oldest; the others are left alone:" >&2
        cut -d ' ' -f 3 <<< "$extras" >&2
    fi
    # shellcheck disable=SC2016
    url=$(gh api graphql -f id="$comment_id" -F body=@"$BODY_FILE" -f query='
        mutation($id: ID!, $body: String!) {
          updateIssueComment(input: {id: $id, body: $body}) { issueComment { url } }
        }' --jq '.data.updateIssueComment.issueComment.url // empty') \
        || fail "updating the comment failed; re-running this script is safe"
fi

[[ -n "$url" ]] || fail "GitHub returned no comment URL; re-running this script is safe"
echo "$url"
STATUS=$done_status
