#!/usr/bin/env bash
# Runs on the GitHub Actions runner (android-device.yml), with the KVM emulator
# already booted. Executes a request and publishes a short report to the
# device-results branch, which the session reads with tool/device.sh.
#
# The steps live in tool/device-steps.sh, read again from the commit under test
# on every request. A request is a list of words:
#   smoke            install the release APK and check it gets past the splash
#   maestro          every flow in app/maestro/      maestro:<flow>  only that one
#   e2e[:tier[:name]] the integration_test E2E on the device (profile build)
#   stop             ends a session
#
# MODE=once     runs $RUN at the checked-out commit, then exits.
# MODE=session  polls the device-request branch until $MINUTES pass or `stop`.
set -uo pipefail
# The checkout changes under a session: run a copy, never the file git rewrites.
if [[ "${0}" != /tmp/device-runner.sh ]]; then cp "$0" /tmp/device-runner.sh; exec bash /tmp/device-runner.sh "$@"; fi

ROOT="$GITHUB_WORKSPACE"
cd "$ROOT"
PKG=dev.pixelvault.pixelvault
OUT=/tmp/device-out
REPO_URL="https://x-access-token:${GH_TOKEN}@github.com/${GITHUB_REPOSITORY}"
MODE="${MODE:-once}"
export APK_PLATFORMS=android-x64

adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1

if [[ "$MODE" == once ]]; then
  read -ra words <<<"${RUN:-smoke}"
  source tool/device-steps.sh
  run_request "${REQUEST_ID:-once}" "${words[@]}"
  grep -q "^result: PASS" "$OUT/result.md"
  exit $?
fi

# Session: the device stays on; each new request on device-request runs here.
deadline=$((SECONDS + ${MINUTES:-60} * 60))
mkdir -p "$OUT/logs"; APK_PLATFORMS=android-x64 tool/apk.sh release >/dev/null 2>&1 # warm build: requests only rebuild what changed
last=""
source tool/device-steps.sh
rm -rf "$OUT"; mkdir -p "$OUT"
printf 'id: %s\nstatus: done\nsession: %s\nuntil: %s\n' "${REQUEST_ID:-ready}" "$GITHUB_RUN_ID" "$(date -u -d "+${MINUTES:-60} min" +%H:%M)Z" >"$OUT/result.md"
publish done
while ((SECONDS < deadline)); do
  if git fetch -q origin device-request 2>/dev/null; then
    req=$(git show FETCH_HEAD:request 2>/dev/null || true)
    id=$(sed -n 's/^id: //p' <<<"$req")
    if [[ -n "$id" && "$id" != none && "$id" != "$last" ]]; then
      last="$id"
      sha=$(sed -n 's/^sha: //p' <<<"$req")
      read -ra words <<<"$(sed -n 's/^run: //p' <<<"$req")"
      if [[ " ${words[*]} " == *" stop "* ]]; then
        rm -rf "$OUT"; mkdir -p "$OUT"; printf 'id: %s\nstatus: done\nresult: STOPPED\n' "$id" >"$OUT/result.md"; publish done; exit 0
      fi
      git fetch -q origin "$sha" && git checkout -qf "$sha"
      source tool/device-steps.sh
      run_request "$id" "${words[@]}"
    fi
  fi
  sleep 8
done
