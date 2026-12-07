#!/usr/bin/env bash
# Starts a Claude session in the worktree of each of my open ATS PRs that has
# a coworker review newer than the last one handled. Runs from a systemd timer.
set -euo pipefail

REPO="CareerPlug/ats"
ME="igray"
RESPONDED_LABEL="Ready to Merge"
CHECKOUT="$HOME/Work/cp/ats"
REMOTE="work-server"
PROMPT="please evaluate the pr review for this branch"
REREVIEW_PROMPT="A coworker posted a new review on this PR. Please evaluate the pr review for this branch again."
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/pr-review-watch"

QUERY='
query($q: String!) {
  search(query: $q, type: ISSUE, first: 100) {
    nodes {
      ... on PullRequest {
        number headRefName
        labels(first: 20) { nodes { name } }
        reviews(last: 100) {
          nodes { state body submittedAt comments { totalCount } author { __typename login } }
        }
      }
    }
  }
}'

log() { echo "$*" >&2; }

# One line per PR: number, branch, newest review time, labeled (true/false).
# A bare approval or bare comment needs no evaluation, so it doesn't count.
reviewed_prs() {
  gh api graphql -f query="$QUERY" -f q="repo:$REPO is:pr is:open author:$ME" |
    jq -r --arg me "$ME" --arg label "$RESPONDED_LABEL" '
      .data.search.nodes[]
      | { number, branch: .headRefName,
          labeled: any(.labels.nodes[]; .name == $label),
          stamp: ([.reviews.nodes[]
                   | select(.author.__typename != "Bot" and .author.login != $me)
                   | select(.state == "CHANGES_REQUESTED" or (.body | test("\\S")) or .comments.totalCount > 0)
                   | .submittedAt] | max) }
      | select(.stamp != null)
      | [.number, .branch, .stamp, .labeled] | @tsv'
}

worktree_on() {
  local branch="$1"
  awk -v ref="branch refs/heads/$branch" '/^worktree /{path=substr($0, 10)} $0 == ref {print path; exit}'
}

local_worktree() {
  git -C "$CHECKOUT" worktree list --porcelain | worktree_on "$1"
}

remote_worktree() {
  local listing
  listing=$(hc exec --on "$REMOTE" --cwd "$CHECKOUT" -- git worktree list --porcelain) || return 2
  worktree_on "$1" <<<"$listing"
}

local_commit_time() { git -C "$1" log -1 --format=%ct; }
remote_commit_time() { hc exec --on "$REMOTE" --cwd "$1" -- git log -1 --format=%ct; }

# Prints "<machine> <path>", machine being "local" or $REMOTE.
choose_worktree() {
  local number="$1" branch="$2" here there status=0
  here=$(local_worktree "$branch")
  there=$(remote_worktree "$branch") || status=$?
  if [ "$status" -ne 0 ]; then
    log "#$number: $REMOTE unreachable; retrying next run"
    return 1
  fi

  if [ -n "$here" ] && [ -n "$there" ]; then
    if [ "$(remote_commit_time "$there")" -gt "$(local_commit_time "$here")" ]; then
      echo "$REMOTE $there"
    else
      echo "local $here"
    fi
  elif [ -n "$there" ]; then
    echo "$REMOTE $there"
  elif [ -n "$here" ]; then
    echo "local $here"
  else
    log "#$number: no worktree for $branch; creating one"
    wt -C "$CHECKOUT" switch "pr:$number" --no-cd --yes >&2
    here=$(local_worktree "$branch")
    [ -n "$here" ] || { log "#$number: wt did not create a worktree for $branch"; return 1; }
    echo "local $here"
  fi
}

existing_session() {
  hc ls --json --label "pr=$1" | jq -r '.terminals[0].address // empty'
}

start_session() {
  local number="$1" branch="$2" machine path session
  session=$(existing_session "$number")
  if [ -n "$session" ]; then
    log "#$number: new review; telling $session"
    hc send "$session" "$REREVIEW_PROMPT" >/dev/null
    return
  fi

  read -r machine path < <(choose_worktree "$number" "$branch") || return 1
  log "#$number: starting session on $machine in $path"
  open_tab "$number" "$machine" "$path" && return

  log "#$number: no Herdr space for $machine; starting it without a tab"
  local on=()
  [ "$machine" = local ] || on=(--on "$machine")
  hc run --bg --no-parent "${on[@]}" --name "pr-$number" --label "pr=$number" \
    --cwd "$path" direnv exec "$path" claude "$PROMPT" >/dev/null
}

# A tab's pane must live in a space on the terminal's own machine.
herdr_space() {
  local machine=null
  [ "$1" = local ] || machine="\"$1\""
  herdr-app ls 2>/dev/null |
    jq -r --argjson m "$machine" '[.spaces[] | select(.machine == $m)] | (map(select(.name == "ats")) + .)[0].id // empty'
}

open_tab() {
  local number="$1" machine="$2" path="$3" space terminal focused argv
  space=$(herdr_space "$machine")
  [ -n "$space" ] || return 1
  focused=$(herdr-app status | jq -r '.focused_pane // empty')
  argv=$(jq -cn --arg path "$path" '["direnv", "exec", $path, "claude"]')
  terminal=$(herdr-app "do" tab.new --space "$space" --name "pr-$number" --folder "$path" \
    --argv "$argv" --task "$PROMPT" | jq -r '.terminal // empty')
  [ -n "$terminal" ] || return 1
  if [ -n "$focused" ]; then
    herdr-app "do" pane.focus --pane "$focused" >/dev/null || true
  fi
  hc label "$terminal" "pr=$number" >/dev/null
}

main() {
  local first_run=false prs number branch stamp labeled seen
  prs=$(reviewed_prs)
  [ -d "$STATE_DIR" ] || first_run=true
  mkdir -p "$STATE_DIR"

  while IFS=$'\t' read -r number branch stamp labeled; do
    [ -n "$number" ] || continue
    seen=$(cat "$STATE_DIR/$number" 2>/dev/null || true)
    [[ "$stamp" > "$seen" ]] || continue

    # The first run adopts PRs I already marked as answered instead of opening them all.
    if ! { $first_run && [ "$labeled" = true ]; }; then
      start_session "$number" "$branch" || continue
    fi
    echo "$stamp" >"$STATE_DIR/$number"
  done <<<"$prs"
}

main "$@"
