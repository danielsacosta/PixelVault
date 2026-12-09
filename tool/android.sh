#!/usr/bin/env bash
# Android 16 emulator in a headless container without KVM: the CPU is emulated in
# software (TCG), with no window. Slow but real: the APK, the Rust engine for
# x86_64, the Android keystore, the file system and the native code.
#   tool/android.sh setup             SDK, NDK, emulator, image and AVD (idempotent, ~10 min the first time)
#   tool/android.sh boot              starts the emulator; after the first boot, from a snapshot
#   tool/android.sh smoke             release APK → install → the app gets past the splash, no errors
#   tool/android.sh e2e [tier] [name] the integration_test E2E on the emulator (profile build)
#   tool/android.sh shot [name]       screenshot to .logs/android/<name>.png
#   tool/android.sh stop
source "$(dirname "$0")/_lib.sh"
SDK="${ANDROID_HOME:-$HOME/android-sdk}"
export ANDROID_HOME="$SDK" ANDROID_SDK_ROOT="$SDK" ANDROID_I_WANT_MY_TCG=yes
AVD=pv36
IMAGE="system-images;android-36;default;x86_64"
NDK="28.2.13676358"
PKG=dev.pixelvault.pixelvault
ADB="$SDK/platform-tools/adb"
OUT="$LOGS/android"; mkdir -p "$OUT"
SCRATCH="${TMPDIR:-/tmp}/pv-android"; mkdir -p "$SCRATCH"

booted() { [[ "$("$ADB" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" == 1 ]]; }

# wait_for <seconds> <command...>: polls every 5 s.
wait_for() {
  local limit=$1; shift
  local end=$((SECONDS + limit))
  until "$@"; do
    ((SECONDS < end)) || return 1
    sleep 5
  done
}

setup() {
  if [[ ! -x "$SDK/cmdline-tools/latest/bin/sdkmanager" ]]; then
    mkdir -p "$SDK/cmdline-tools"
    curl -sSLo "$SCRATCH/clt.zip" https://dl.google.com/android/repository/commandlinetools-linux-13114758_latest.zip
    unzip -q -o "$SCRATCH/clt.zip" -d "$SCRATCH/clt"
    rm -rf "$SDK/cmdline-tools/latest"; mv "$SCRATCH/clt/cmdline-tools" "$SDK/cmdline-tools/latest"
  fi
  local sm="$SDK/cmdline-tools/latest/bin/sdkmanager"
  yes | "$sm" --sdk_root="$SDK" --licenses >/dev/null 2>&1 || true
  "$sm" --sdk_root="$SDK" platform-tools "platforms;android-36" "build-tools;36.0.0" "ndk;$NDK" emulator "$IMAGE" >/dev/null
  rustup target add aarch64-linux-android armv7-linux-androideabi x86_64-linux-android >/dev/null 2>&1
  flutter config --android-sdk "$SDK" --no-analytics >/dev/null 2>&1
  if [[ ! -d "$HOME/.android/avd/$AVD.avd" ]]; then
    echo no | "$SDK/cmdline-tools/latest/bin/avdmanager" create avd -n "$AVD" -k "$IMAGE" -d pixel_5 >/dev/null
    # 411×914 dp like the Linux E2E window, at fewer pixels: software rendering
    # is the bottleneck.
    cat >>"$HOME/.android/avd/$AVD.avd/config.ini" <<EOF
hw.lcd.width=720
hw.lcd.height=1600
hw.lcd.density=280
hw.ramSize=3072
hw.cpu.ncore=4
showDeviceFrame=no
EOF
  fi
}

boot() {
  if booted; then return 0; fi
  [[ -d "$HOME/.android/avd/$AVD.avd" ]] || setup
  local snap=()
  if [[ -d "$HOME/.android/avd/$AVD.avd/snapshots/pv" ]]; then snap=(-snapshot pv -no-snapshot-save); else snap=(-no-snapshot-load); fi
  nohup "$SDK/emulator/emulator" -avd "$AVD" -no-window -no-audio -no-boot-anim -accel off -gpu swiftshader_indirect \
    -cores 4 -memory 3072 "${snap[@]}" >"$OUT/emulator.log" 2>&1 &
  "$ADB" wait-for-device
  wait_for 1200 booted || { echo "✗ emulator did not boot (log: .logs/android/emulator.log)"; tail -5 "$OUT/emulator.log"; return 1; }
  if [[ "${snap[0]}" == -no-snapshot-load ]]; then
    # First boot: no animations, no "isn't responding" dialogs (a slow CPU
    # makes System UI late), screen always on. Then save the snapshot.
    for s in window_animation_scale transition_animation_scale animator_duration_scale; do "$ADB" shell settings put global $s 0; done
    "$ADB" shell settings put global hide_error_dialogs 1
    "$ADB" shell settings put global stay_on_while_plugged_in 7
    "$ADB" shell svc power stayon true
    sleep 30 # let the launcher settle before the snapshot
    "$ADB" emu avd snapshot save pv >/dev/null
  fi
  "$ADB" shell input keyevent 82 # unlock
  echo "✓ emulator ready ($(( SECONDS ))s)"
}

shot() { "$ADB" exec-out screencap -p >"$OUT/${1:-screen}.png" && echo "  screenshot: .logs/android/${1:-screen}.png"; }

# Visible texts, read from the accessibility tree (Flutter fills it in for uiautomator).
screen_texts() {
  "$ADB" shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1 || return 0
  "$ADB" shell cat /sdcard/ui.xml | grep -oE '(text|content-desc)="[^"]+"' | cut -d'"' -f2 | tr '\n' '|'
}

flutter_errors() { "$ADB" logcat -d | grep -E " E flutter|FATAL EXCEPTION|AndroidRuntime" | grep -v "EGL Error" | head -20; }

smoke() {
  "$ROOT/tool/apk.sh" release || return 1
  boot || return 1
  "$ADB" uninstall "$PKG" >/dev/null 2>&1 || true
  "$ADB" install "$ROOT/app/build/app/outputs/flutter-apk/app-release.apk" >/dev/null
  "$ADB" logcat -c
  "$ADB" shell am start -n "$PKG/.MainActivity" >/dev/null
  # Fresh install → onboarding. Its "Saltar" means the engine loaded and the
  # first frame is drawn (the splash is gone).
  local start=$SECONDS
  if wait_for 300 bash -c "[[ \"\$('$ADB' logcat -d | grep -cE ' E flutter.*Unhandled|FATAL EXCEPTION')\" != 0 ]] || '$ADB' shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1 && '$ADB' shell cat /sdcard/ui.xml | grep -q Saltar"; then
    if [[ -z "$(flutter_errors | grep -E 'Unhandled|FATAL')" ]]; then
      echo "✓ android smoke: app past the splash in $((SECONDS - start))s"; shot smoke; return 0
    fi
  fi
  echo "✗ android smoke: app did not get past the splash"
  echo "  screen: $(screen_texts)"; flutter_errors; shot smoke; return 1
}

e2e() {
  local tier="${1:-smoke}" only="${2:-}"
  boot || return 1
  cd "$ROOT/app"
  rm -f android/app/src/main/java/io/flutter/plugins/GeneratedPluginRegistrant.java
  local serial; serial=$("$ADB" devices | awk 'NR>1 && $2=="device"{print $1; exit}')
  # Profile = AOT: debug (JIT) is too slow on an emulated CPU.
  step "android e2e $tier" flutter drive --profile -d "$serial" \
    --driver=test_driver/integration_test.dart --target=integration_test/app_e2e_test.dart \
    --dart-define=PV_FAST_MOTION=true --dart-define=PV_FAST_TIME=true \
    --dart-define=PV_E2E="$tier" --dart-define=PV_E2E_ONLY="$only" || { shot e2e_failed; return 1; }
  grep -E "All tests passed|Some tests failed|[0-9]+ tests? passed" "$LOGS/android_e2e_$tier.log" | tail -1
}

stop() { "$ADB" emu kill >/dev/null 2>&1 || true; echo "✓ emulator stopped"; }

case "${1:-}" in
  setup) setup && echo "✓ android setup" ;;
  boot) boot ;;
  smoke) smoke ;;
  e2e) e2e "${2:-smoke}" "${3:-}" ;;
  shot) shot "${2:-screen}" ;;
  stop) stop ;;
  *) sed -n 2,11p "$0"; exit 1 ;;
esac
