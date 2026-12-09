#!/usr/bin/env bash
# E2E on a virtual display: Linux desktop build + Xvfb + the real Rust engine.
# Works in headless containers (no KVM needed). Mobile-only behaviour is tested by hand on a device.
#   tool/e2e.sh smoke          launch + navigation          (~1 min with a warm build)
#   tool/e2e.sh full           every flow                   (default)
#   tool/e2e.sh full "name"    only tests whose name matches
source "$(dirname "$0")/_lib.sh"
tier="${1:-full}"; filter="${2:-}"
cd "$ROOT/app"
command -v xvfb-run >/dev/null || { echo "✗ xvfb-run missing (apt-get install -y xvfb)"; exit 1; }
args=(test integration_test -d linux --dart-define=PV_FAST_MOTION=true --dart-define=PV_FAST_TIME=true --dart-define=PV_E2E="$tier" --reporter expanded)
[[ -n "$filter" ]] && args+=(--plain-name "$filter")
step "e2e $tier" xvfb-run -a -s "-screen 0 1280x1024x24" flutter "${args[@]}"
grep -oE "\+[0-9]+( ~[0-9]+)?( -[0-9]+)?: (All tests passed|Some tests failed)" "$LOGS/e2e_$tier.log" | tail -1
