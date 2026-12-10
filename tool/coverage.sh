#!/usr/bin/env bash
# Coverage gates from spec/07-testing.md. Prints the total and only the files below the bar.
#   tool/coverage.sh          Dart (reads app/coverage/lcov.info)
#   tool/coverage.sh rust     Rust (installs cargo-llvm-cov if missing)
source "$(dirname "$0")/_lib.sh"
# Fixed on purpose: no environment variable can lower them (tool/guard.sh).
readonly DART_MIN=85   # whole app
readonly FILE_MIN=70   # any single file
readonly RUST_MIN=90   # pv_core

if [[ "${1:-dart}" == rust ]]; then
  cd "$ROOT/engine"
  # The gate is never skipped: the first run installs the tool (~2 min).
  if ! cargo llvm-cov --version >/dev/null 2>&1; then
    step "install cargo-llvm-cov" bash -c "rustup component add llvm-tools-preview && cargo install --locked cargo-llvm-cov" || exit 1
  fi
  pct=$(cargo llvm-cov --package pv_core --summary-only --quiet 2>/dev/null | awk '/^TOTAL/ {gsub("%","",$10); print $10}')
  awk -v p="$pct" -v m="$RUST_MIN" 'BEGIN { if (p+0 < m) { printf "✗ rust coverage %.1f%% < %d%%\n", p, m; exit 1 } printf "✓ rust coverage %.1f%%\n", p }'
  exit
fi

awk -v min="$DART_MIN" -v fmin="$FILE_MIN" '
  # Skipped: generated code, and the thin bridge adapter only E2E can run (spec/07-testing.md).
  /^SF:/ { f = substr($0, 4); skip = (f ~ /lib\/src\/rust\// || f ~ /\.(freezed|g)\.dart$/ || f ~ /lib\/(engine\/rust_engine|data\/device_code_scanner|main)\.dart$/) }
  /^DA:/ && !skip { split($0, a, ","); t[f]++; T++; if (a[2] > 0) { h[f]++; H++ } }
  END {
    bad = 0
    for (f in t) if (100 * h[f] / t[f] < fmin) { printf "  %3d%% %s\n", 100 * h[f] / t[f], f; bad = 1 }
    pct = 100 * H / T
    if (pct < min || bad) { printf "✗ dart coverage %.1f%% (min %d%%, per file %d%%)\n", pct, min, fmin; exit 1 }
    printf "✓ dart coverage %.1f%%\n", pct
  }' "$ROOT/app/coverage/lcov.info"
