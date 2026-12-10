#!/usr/bin/env bash
# Static checks + unit/widget tests + coverage gates. No device needed.
#   tool/check.sh          everything (Rust + Dart)
#   tool/check.sh rust     only the engine
#   tool/check.sh dart     only the app
#   tool/check.sh tool     only the test guard and the protect hook
source "$(dirname "$0")/_lib.sh"
what="${1:-all}"

if [[ "$what" == all || "$what" == tool ]]; then
  step "guard test"   bash "$ROOT/tool/guard_test.sh"
  step "protect test" bash "$ROOT/tool/protect_test.sh"
fi

if [[ "$what" == all || "$what" == rust ]]; then
  cd "$ROOT/engine"
  step "rust fmt"    cargo fmt --all -- --check
  step "rust clippy" cargo clippy --workspace --all-targets -- -D warnings
  step "rust test"   cargo test --workspace --quiet
  "$ROOT/tool/coverage.sh" rust
fi

if [[ "$what" == all || "$what" == dart ]]; then
  cd "$ROOT/app"
  mapfile -t dart_files < <(find lib test integration_test -name "*.dart" -not -path "lib/src/rust/*")
  step "dart format"  dart format --output=none --set-exit-if-changed "${dart_files[@]}"
  step "dart analyze" flutter analyze
  step "dart test"    flutter test --coverage
  "$ROOT/tool/coverage.sh"
fi
