#!/usr/bin/env bash
# Android device in GitHub Actions (KVM emulator + Maestro), driven from the
# session with `gh api`. The commit under test must be pushed first.
#   tool/device.sh run "<words>"      one shot: start a runner, run, print the report (~6–10 min)
#   tool/device.sh start [minutes]    session: a runner stays on and waits for requests
#   tool/device.sh send "<words>"     session: run at the pushed HEAD, print the report (~2–4 min)
#   tool/device.sh stop               ends the session
#   tool/device.sh result             prints the last report again
#   tool/device.sh shot <path>        downloads a screenshot from the report to .logs/device/
# Words: smoke · maestro · maestro:<flow> · e2e[:tier[:name_with_underscores]] · screenshots (README)
source "$(dirname "$0")/_lib.sh"
cd "$ROOT"
REPO=$(git remote get-url origin | sed -E 's#.*github.com[:/]##; s#\.git$##')
WF=android-device.yml
OUT="$LOGS/device"; mkdir -p "$OUT"

api() { gh api "repos/$REPO/$@"; }
raw() { gh api "repos/$REPO/contents/$1?ref=device-results" -H "Accept: application/vnd.github.raw" 2>/dev/null; }

branch() { git rev-parse --abbrev-ref HEAD; }

pushed() {
  git fetch -q origin "$(branch)" 2>/dev/null
  [[ "$(git rev-parse HEAD)" == "$(git rev-parse FETCH_HEAD 2>/dev/null)" ]] || { echo "✗ push HEAD first: the device tests the pushed commit"; exit 1; }
}

dispatch() { # dispatch <mode> <run> <minutes> <id>
  api actions/workflows/$WF/dispatches -X POST -f "ref=$(branch)" \
    -f "inputs[ref]=$(git rev-parse HEAD)" -f "inputs[mode]=$1" -f "inputs[run]=$2" -f "inputs[minutes]=$3" -f "inputs[id]=$4" >/dev/null
}

# wait_result <id> <minutes>: polls the report until it carries this id and is done.
wait_result() {
  local id="$1" end=$((SECONDS + $2 * 60)) r
  while ((SECONDS < end)); do
    r=$(raw result.md || true)
    if grep -q "^id: $id$" <<<"$r" && grep -q "^status: done" <<<"$r"; then
      printf '%s\n' "$r" >"$OUT/result.md"
      sed '/^status:/d' "$OUT/result.md"
      grep -q "^result: \(PASS\|STOPPED\)" "$OUT/result.md" || grep -q "^id: ready-" "$OUT/result.md"
      return
    fi
    sleep 15
  done
  echo "✗ no report for $id after $2 min, last step: $(raw result.md | sed -n 's/^now: //p') ($(api "actions/workflows/$WF/runs?per_page=1" --jq '.workflow_runs[0] | .status + " " + (.conclusion // "") + " " + .html_url'))"
  return 1
}

newid() { echo "$(date +%s)-$RANDOM"; }

request() { # request <id> <run>: writes the device-request branch without touching the work tree
  local blob tree commit
  blob=$(printf 'id: %s\nsha: %s\nrun: %s\n' "$1" "$(git rev-parse HEAD)" "$2" | git hash-object -w --stdin)
  tree=$(printf '100644 blob %s\trequest\n' "$blob" | git mktree)
  commit=$(GIT_AUTHOR_NAME="$(git log -1 --format=%an)" GIT_AUTHOR_EMAIL="$(git log -1 --format=%ae)" \
    GIT_COMMITTER_NAME="$(git log -1 --format=%an)" GIT_COMMITTER_EMAIL="$(git log -1 --format=%ae)" \
    git commit-tree "$tree" -m "device request $1")
  git push -qf origin "$commit:refs/heads/device-request" 2>/dev/null
}

case "${1:-}" in
  wait) wait_result "$2" "${3:-40}" ;;
  run)
    pushed; id=$(newid)
    dispatch once "${2:-smoke maestro}" 0 "$id" && echo "… runner started ($id)"
    wait_result "$id" 40 ;;
  start)
    pushed; request "none" "" # a fresh session must not replay an old request
    id="ready-$(newid)"
    dispatch session "" "${2:-60}" "$id"
    echo "… starting a device session (${2:-60} min)"
    wait_result "$id" 20 ;;
  send)
    pushed; id=$(newid)
    request "$id" "${2:-smoke maestro}" && echo "… sent ($id)"
    wait_result "$id" 30 ;;
  stop)
    id=$(newid); request "$id" stop; wait_result "$id" 5 ;;
  result) cat "$OUT/result.md" ;;
  shot)
    raw "$2" >"$OUT/$(basename "$2")" && echo ".logs/device/$(basename "$2")" ;;
  *) sed -n 2,11p "$0"; exit 1 ;;
esac
