#!/usr/bin/env bash
# Steps of a device request, sourced by tool/device-runner.sh from the commit
# under test on every request: a change here applies without restarting the
# device session. Expects ROOT, OUT, PKG, REPO_URL.

line() { echo "$*" >>"$OUT/result.md"; }

# The step running now, published so a hang shows where it is.
progress() { sed -i "s/^now: .*/now: $*/" "$OUT/result.md"; publish running; }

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

timed() { # timed <label> <seconds> <command...>: ✓/✗ with seconds; the log stays in logs/
  local label="$1" limit="$2"; shift 2
  local log="$OUT/logs/${label//[^a-zA-Z0-9_-]/_}.log" t=$SECONDS
  progress "$label"
  if timeout "$limit" "$@" >"$log" 2>&1; then line "✓ $label ($((SECONDS - t))s)"; return 0; fi
  (($? == 124)) && line "✗ $label: timed out after ${limit}s · logs/$(basename "$log")" && tail -5 "$log" | sed 's/^/  /' >>"$OUT/result.md" && return 1
  line "✗ $label ($((SECONDS - t))s) · logs/$(basename "$log")"
  return 1
}

build_and_install() {
  timed "build apk" 1200 tool/apk.sh release || { grep -E "error|What went wrong|✗" -A2 "$OUT/logs/build_apk.log" | head -15 | sed 's/^/  /' >>"$OUT/result.md"; return 1; }
  timed "install" 120 adb install -r app/build/app/outputs/flutter-apk/app-release.apk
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
  progress "maestro $name"
  if timeout 600 maestro test "app/maestro/$name.yaml" --test-output-dir "$dir" >"$OUT/logs/maestro-$name.log" 2>&1; then
    line "✓ maestro $name ($((SECONDS - t))s)"; return 0
  fi
  line "✗ maestro $name ($((SECONDS - t))s) · logs/maestro-$name.log"
  maestro_failure "$dir" >>"$OUT/result.md"
  line "  screen: $(screen_texts)"
  flutter_errors 5 | sed 's/^/  log: /' >>"$OUT/result.md"
  shot "maestro-$name"
  return 1
}

# README screenshots: runs app/maestro/readme/screenshots.yaml with the
# README photo in the gallery and records frames in the background (for the
# animations). Pictures land in shots/readme/, frames in shots/frames/.
readme_shots() {
  local dir="$OUT/maestro/readme" t=$SECONDS frames=/tmp/pv-frames flow="$PWD/app/maestro/readme/screenshots.yaml" i=0 f
  # A fresh copy: adb push keeps the file's date, and the picker lists the newest first.
  cp app/maestro/readme/photo.png /tmp/pv-readme.png && touch /tmp/pv-readme.png
  timeout 30 adb push /tmp/pv-readme.png /storage/emulated/0/Pictures/pv-readme.png >/dev/null
  timeout 30 adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d "file:///storage/emulated/0/Pictures/pv-readme.png" >/dev/null 2>&1
  sleep 3
  rm -rf "$frames"; mkdir -p "$frames" "$dir" "$OUT/shots/readme" "$OUT/shots/frames"
  # A phone-sized screen and a clean status bar (demo mode) for the pictures.
  adb shell wm size 1080x2280; adb shell wm density 440
  adb shell settings put global sysui_demo_allowed 1
  local demo="adb shell am broadcast -a com.android.systemui.demo -e command"
  $demo enter >/dev/null; $demo clock -e hhmm 0941 >/dev/null
  $demo battery -e level 100 -e plugged false >/dev/null
  $demo network -e wifi show -e level 4 -e mobile show -e level 4 -e datatype none >/dev/null
  $demo notifications -e visible false >/dev/null
  touch "$frames/.rec"
  ( while [[ -f "$frames/.rec" ]]; do timeout 10 adb exec-out screencap -p >"$frames/$(printf %04d $i).png"; i=$((i + 1)); sleep 0.3; done ) &
  progress "screenshots"
  local ok=0
  (cd "$dir" && timeout 1500 maestro test "$flow" --test-output-dir "$dir") >"$OUT/logs/screenshots.log" 2>&1 || ok=1
  rm -f "$frames/.rec"; wait
  $demo exit >/dev/null; adb shell wm size reset; adb shell wm density reset
  find "$dir" "$PWD" "$HOME" -maxdepth 5 -name 'readme-*.png' -newer "$OUT/result.md" 2>/dev/null | while read -r f; do mv "$f" "$OUT/shots/readme/"; done
  for f in "$frames"/*.png; do
    [[ -s "$f" ]] && ffmpeg -loglevel error -y -i "$f" -vf scale=540:-1 -q:v 3 "$OUT/shots/frames/$(basename "$f" .png).jpg"
  done
  local n; n=$(ls "$OUT/shots/readme" | wc -l)
  if ((ok == 0)); then
    line "✓ screenshots: $n pictures, $(ls "$OUT/shots/frames" | wc -l) frames ($((SECONDS - t))s)"
  else
    line "✗ screenshots ($((SECONDS - t))s, $n pictures) · logs/screenshots.log"
    maestro_failure "$dir" >>"$OUT/result.md"
    line "  screen: $(screen_texts)"
    shot "screenshots"
  fi
  return $ok
}

maestro_all() {
  local ok=0 f
  for f in app/maestro/*.yaml; do maestro_flow "$(basename "$f" .yaml)" || ok=1; done
  return $ok
}

e2e() { # e2e <tier> [name]
  local tier="${1:-smoke}" only="${2:-}" t=$SECONDS log="$OUT/logs/e2e-$tier.log"
  rm -f app/android/app/src/main/java/io/flutter/plugins/GeneratedPluginRegistrant.java
  progress "e2e $tier"
  if (cd app && timeout 2400 flutter drive --profile -d emulator-5554 --driver=test_driver/integration_test.dart \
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
rows = b"".join(b"\x00" + bytes(v for x in range(w) for v in (x * 255 // w, y * 255 // h, 160)) for y in range(h))
def chunk(t, d): return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xffffffff)
png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b"")
open("/tmp/pv-photo.png", "wb").write(png)
PY
  local f
  for f in Pictures Download; do
    timeout 30 adb push /tmp/pv-photo.png "/storage/emulated/0/$f/pv-photo.png" >/dev/null
    # Index it so the system picker lists it. The scanner wants the real path, not /sdcard.
    timeout 30 adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d "file:///storage/emulated/0/$f/pv-photo.png" >/dev/null 2>&1
  done
  # A 5-minute voice-like WAV and a 2-minute H.264 video: both longer than
  # the old limits (3 min and 1 min), well inside the 10-minute one.
  command -v ffmpeg >/dev/null || timeout 300 sudo apt-get install -y -qq ffmpeg >/dev/null 2>&1 || true
  if command -v ffmpeg >/dev/null; then
    # Voice-like: a gliding pitch with harmonics, a syllable rhythm and a little noise.
    local voice="(sin(2*PI*(140+30*sin(2*PI*0.7*t))*t)+sin(4*PI*(140+30*sin(2*PI*0.7*t))*t)/2+sin(6*PI*(140+30*sin(2*PI*0.7*t))*t)/3+sin(10*PI*(140+30*sin(2*PI*0.7*t))*t)/5+sin(16*PI*(140+30*sin(2*PI*0.7*t))*t)/8)*0.15*(0.5+0.5*sin(2*PI*3.1*t)^2)+0.02*(random(0)*2-1)"
    ffmpeg -loglevel error -y -f lavfi -i "aevalsrc=$voice:s=16000:d=300" -c:a pcm_s16le /tmp/pv-audio.wav
    ffmpeg -loglevel error -y -f lavfi -i testsrc2=size=640x360:rate=24 -t 120 -c:v libx264 -profile:v high -pix_fmt yuv420p /tmp/pv-video.mp4
    local item
    for item in Music/pv-audio.wav Download/pv-audio.wav Movies/pv-video.mp4 Download/pv-video.mp4; do
      timeout 60 adb push "/tmp/${item##*/}" "/storage/emulated/0/$item" >/dev/null
      timeout 30 adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d "file:///storage/emulated/0/$item" >/dev/null 2>&1
    done
  else
    line "media: ffmpeg could not be installed, hide-audio and hide-video have no clips"
  fi
  sleep 3
  # On a freshly booted emulator the first scan can land before the media
  # provider is ready: index the photo once more so the Photo Picker lists it.
  for f in Pictures Download; do
    timeout 30 adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d "file:///storage/emulated/0/$f/pv-photo.png" >/dev/null 2>&1
  done
  sleep 2
}

media_line() { line "media: $(timeout 30 adb shell content query --uri content://media/external/file --projection _display_name 2>/dev/null | grep -oE '_display_name=[^,]+' | cut -d= -f2 | tr '\n' ' ')"; }

run_request() { # run_request <id> <words...>
  local id="$1"; shift
  local start=$SECONDS word fail=0
  rm -rf "$OUT"; mkdir -p "$OUT/shots" "$OUT/logs" "$OUT/maestro"
  cat >"$OUT/result.md" <<EOF
id: $id
status: running
now: start
sha: $(git rev-parse --short HEAD)
run: $*
actions: ${GITHUB_SERVER_URL}/${GITHUB_REPOSITORY}/actions/runs/${GITHUB_RUN_ID}

EOF
  seed_media
  media_line
  publish running
  if build_and_install; then
    for word in "$@"; do
      case "$word" in
        smoke) smoke || fail=1 ;;
        maestro) maestro_all || fail=1 ;;
        maestro:*) maestro_flow "${word#maestro:}" || fail=1 ;;
        screenshots) readme_shots || fail=1 ;;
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
  sed -i '/^now: /d' "$OUT/result.md"
  publish done
}

