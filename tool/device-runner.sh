#!/usr/bin/env bash
# Runs on the GitHub Actions runner (android-device.yml), with the KVM emulator
# already booted. Executes a request and publishes a short report to the
# device-results branch, which the session reads with tool/device.sh.
#
# A request is a list of words:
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

line() { echo "$*" >>"$OUT/result.md"; }

publish() { # publish <status>
  sed -i "s/^status: .*/status: $1/" "$OUT/result.md"
  local tmp; tmp=$(mktemp -d)
  cp -r "$OUT"/. "$tmp"
  (
    cd "$tmp" && git init -q && git checkout -q -b device-results
    git config user.name "github-actions[bot]"
    git config user.email "41898282+github-actions[bot]@users.noreply.github.com"
    git add -A && git commit -qm "device $1" && git push -qf "$REPO_URL" device-results
  )
  rm -rf "$tmp"
}

# Visible texts from the accessibility tree: what the screen says, in one line.
screen_texts() {
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
  adb shell cat /sdcard/ui.xml 2>/dev/null | grep -oE '(text|content-desc|resource-id)="[^"]+"' | cut -d'"' -f2 | grep -v '^android:\|^com.android' | head -40 | tr '\n' '|'
}

shot() { adb exec-out screencap -p >"$OUT/shots/$1.png" && line "  shot: shots/$1.png"; }

flutter_errors() { adb logcat -d | grep -E " E flutter|FATAL EXCEPTION| E AndroidRuntime" | grep -v "EGL Error" | head -${1:-8}; }

timed() { # timed <label> <command...>: ✓/✗ with seconds; the log stays in logs/
  local label="$1"; shift
  local log="$OUT/logs/${label//[^a-zA-Z0-9_-]/_}.log" t=$SECONDS
  if "$@" >"$log" 2>&1; then line "✓ $label ($((SECONDS - t))s)"; return 0; fi
  line "✗ $label ($((SECONDS - t))s) · logs/$(basename "$log")"
  return 1
}

build_and_install() {
  timed "build apk" tool/apk.sh release || { grep -E "error|What went wrong|✗" -A2 "$OUT/logs/build_apk.log" | head -15 | sed 's/^/  /' >>"$OUT/result.md"; return 1; }
  timed "install" adb install -r app/build/app/outputs/flutter-apk/app-release.apk
}

smoke() {
  adb uninstall "$PKG" >/dev/null 2>&1
  adb install app/build/app/outputs/flutter-apk/app-release.apk >/dev/null
  adb logcat -c
  adb shell am start -n "$PKG/.MainActivity" >/dev/null
  local t=$SECONDS
  while ((SECONDS - t < 90)); do
    if flutter_errors 1 | grep -qE "Unhandled|FATAL"; then break; fi
    if screen_texts | grep -q "onboarding-skip"; then line "✓ smoke: past the splash in $((SECONDS - t))s"; return 0; fi
    sleep 2
  done
  line "✗ smoke: still on the splash after $((SECONDS - t))s"
  line "  screen: $(screen_texts)"
  flutter_errors | sed 's/^/  log: /' >>"$OUT/result.md"
  shot smoke
  return 1
}

# Reads Maestro's commands JSON: the first failed step and its error.
maestro_failure() {
  python3 - "$1" <<'PY'
import glob, json, sys
for f in sorted(glob.glob(sys.argv[1] + "/**/commands*.json", recursive=True)):
    for c in json.load(open(f)):
        meta = c.get("metadata", {})
        if meta.get("status") == "FAILED":
            cmd = next(iter(c.get("command", {})), "?")
            detail = json.dumps(c["command"][cmd], ensure_ascii=False)[:200] if cmd != "?" else ""
            err = (meta.get("error") or {}).get("message", "")[:300]
            print(f"  step: {cmd} {detail}\n  error: {err}")
            sys.exit()
PY
}

maestro_flow() { # maestro_flow <name>
  local name="$1" dir="$OUT/maestro/$1" t=$SECONDS
  mkdir -p "$dir"
  adb logcat -c
  if maestro test "app/maestro/$name.yaml" --test-output-dir "$dir" >"$OUT/logs/maestro-$name.log" 2>&1; then
    line "✓ maestro $name ($((SECONDS - t))s)"; return 0
  fi
  line "✗ maestro $name ($((SECONDS - t))s) · logs/maestro-$name.log"
  maestro_failure "$dir" >>"$OUT/result.md"
  line "  screen: $(screen_texts)"
  flutter_errors 5 | sed 's/^/  log: /' >>"$OUT/result.md"
  shot "maestro-$name"
  return 1
}

maestro_all() {
  local ok=0 f
  for f in app/maestro/*.yaml; do maestro_flow "$(basename "$f" .yaml)" || ok=1; done
  return $ok
}

e2e() { # e2e <tier> [name]
  local tier="${1:-smoke}" only="${2:-}" t=$SECONDS log="$OUT/logs/e2e-$tier.log"
  rm -f app/android/app/src/main/java/io/flutter/plugins/GeneratedPluginRegistrant.java
  if (cd app && flutter drive --profile -d emulator-5554 --driver=test_driver/integration_test.dart \
    --target=integration_test/app_e2e_test.dart --dart-define=PV_FAST_MOTION=true --dart-define=PV_FAST_TIME=true \
    --dart-define=PV_E2E="$tier" --dart-define=PV_E2E_ONLY="$only") >"$log" 2>&1; then
    line "✓ e2e $tier${only:+ \"$only\"} ($((SECONDS - t))s)"; return 0
  fi
  line "✗ e2e $tier${only:+ \"$only\"} ($((SECONDS - t))s) · logs/$(basename "$log")"
  grep -E "screen:|Expected|Actual|Exception|FAILED|timeout waiting|✗" "$log" | head -12 | sed 's/^/  /' >>"$OUT/result.md"
  shot "e2e-$tier"
  return 1
}

# Gallery content for the picker flows.
seed_media() {
  python3 - <<'PY'
import zlib, struct
w, h = 640, 480
rows = b"".join(b"\x00" + bytes(((x * 255 // w), (y * 255 // h), 160) for x in range(w)) for y in range(h))
def chunk(t, d): return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xffffffff)
png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b"")
open("/tmp/pv-photo.png", "wb").write(png)
PY
  adb push /tmp/pv-photo.png /sdcard/Pictures/pv-photo.png >/dev/null
  adb push /tmp/pv-photo.png /sdcard/Download/pv-photo.png >/dev/null
  # Index it so the system picker lists it (the old scan broadcast is ignored on API 30).
  adb shell content call --uri content://media --method scan_volume --arg external_primary >/dev/null 2>&1
  adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Pictures/pv-photo.png >/dev/null 2>&1
  sleep 3
}

media_line() { line "media: $(adb shell content query --uri content://media/external/images/media --projection _display_name 2>/dev/null | grep -oE '_display_name=[^,]+' | cut -d= -f2 | tr '\n' ' ')"; }

run_request() { # run_request <id> <words...>
  local id="$1"; shift
  local start=$SECONDS word fail=0
  rm -rf "$OUT"; mkdir -p "$OUT/shots" "$OUT/logs" "$OUT/maestro"
  cat >"$OUT/result.md" <<EOF
id: $id
status: running
sha: $(git rev-parse --short HEAD)
run: $*
actions: ${GITHUB_SERVER_URL}/${GITHUB_REPOSITORY}/actions/runs/${GITHUB_RUN_ID}

EOF
  media_line
  publish running
  if build_and_install; then
    for word in "$@"; do
      case "$word" in
        smoke) smoke || fail=1 ;;
        maestro) maestro_all || fail=1 ;;
        maestro:*) maestro_flow "${word#maestro:}" || fail=1 ;;
        e2e | e2e:*) IFS=: read -r _ tier only <<<"$word"; e2e "${tier:-smoke}" "${only//_/ }" || fail=1 ;;
        stop) ;;
        *) line "✗ unknown request word: $word"; fail=1 ;;
      esac
    done
  else
    fail=1
  fi
  line ""
  line "result: $([[ $fail == 0 ]] && echo PASS || echo FAIL) in $((SECONDS - start))s"
  publish done
}

seed_media
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1

if [[ "$MODE" == once ]]; then
  read -ra words <<<"${RUN:-smoke}"
  run_request "${REQUEST_ID:-once}" "${words[@]}"
  grep -q "^result: PASS" "$OUT/result.md"
  exit $?
fi

# Session: the device stays on; each new request on device-request runs here.
deadline=$((SECONDS + ${MINUTES:-60} * 60))
mkdir -p "$OUT/logs"; APK_PLATFORMS=android-x64 tool/apk.sh release >/dev/null 2>&1 # warm build: requests only rebuild what changed
last=""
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
      run_request "$id" "${words[@]}"
    fi
  fi
  sleep 8
done
