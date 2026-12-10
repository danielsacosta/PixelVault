#!/usr/bin/env bash
# Tests for tool/guard.sh: each case builds a small repo, makes one change and
# checks whether the guard lets it through.
set -uo pipefail
guard="$(cd "$(dirname "$0")" && pwd)/guard.sh"
fails=0

# repo: a fresh repo with a Dart test, a Rust file with a test module, a Maestro
# flow and check.sh, committed as the base.
repo() {
  local dir; dir=$(mktemp -d)
  cd "$dir" || exit 1
  git init -q && git config user.name t && git config user.email t@t
  mkdir -p app/test app/lib app/maestro engine/src tool
  cat >app/test/a_test.dart <<'EOF'
void main() {
  test('adds', () {
    expect(1 + 1, 2);
    expect(2 + 2, 4);
  });
}
EOF
  printf 'int add(int a, int b) => a + b;\n' >app/lib/a.dart
  cat >engine/src/lib.rs <<'EOF'
pub fn add(a: u8, b: u8) -> u8 { a + b }
#[cfg(test)]
mod tests {
    #[test]
    fn adds() { assert_eq!(super::add(1, 1), 2); }
}
EOF
  printf 'appId: x\n---\n- launchApp\n- assertVisible: "Hola"\n' >app/maestro/smoke.yaml
  mkdir -p .githooks
  printf 'step "rust test" true\nstep "dart test" true\ntool/coverage.sh\n' >tool/check.sh
  printf 'readonly DART_MIN=85\nreadonly FILE_MIN=70\nreadonly RUST_MIN=90\n' >tool/coverage.sh
  printf 'tool/guard.sh\ntool/check.sh\n' >.githooks/pre-push
  printf 'echo guard\n' >tool/guard.sh
  git add -A && git commit -qm base
}

# expect <pass|fail> <name> [message]: commits the work tree and runs the guard.
expect() {
  git add -A && git commit -qm "${3:-change}" --allow-empty
  local out code
  out=$(bash "$guard" "$(git rev-list --max-parents=0 HEAD)" 2>&1); code=$?
  if [[ "$1" == pass && $code -ne 0 || "$1" == fail && $code -eq 0 ]]; then
    echo "✗ $2 (expected $1):"; echo "$out" | sed 's/^/    /'; fails=$((fails + 1))
  else
    echo "✓ $2"
  fi
  cd / && rm -rf "$OLDPWD"
}

repo; printf 'int sub(int a, int b) => a - b;\n' >>app/lib/a.dart
expect pass "a code change passes"

repo; sed -i 's/    expect(2 + 2, 4);/    expect(2 + 2, 4);\n    expect(3 + 3, 6);/' app/test/a_test.dart
expect pass "more assertions pass"

repo; sed -i '/expect(2 + 2, 4);/d' app/test/a_test.dart
expect fail "a removed expect is refused"

repo; sed -i "s/test('adds', () {/test('adds', skip: true, () {/" app/test/a_test.dart
expect fail "a new skip is refused"

repo; sed -i 's/    #\[test\]/    #[test]\n    #[ignore]/' engine/src/lib.rs
expect fail "a new #[ignore] is refused"

repo; sed -i 's/assert_eq!(super::add(1, 1), 2);/let _ = super::add(1, 1);/' engine/src/lib.rs
expect fail "a removed Rust assert is refused"

repo; printf 'int x = 0; // ignore: unused\n' >>app/lib/a.dart
expect fail "a new lint suppression is refused"

repo; git rm -q app/test/a_test.dart
expect fail "a deleted test file is refused"

repo; sed -i '/assertVisible/d' app/maestro/smoke.yaml
expect fail "a removed Maestro assertion is refused"

repo; sed -i '/dart test/d' tool/check.sh
expect fail "a step removed from check.sh is refused"

repo; printf 'step "lint" true\n' >>tool/check.sh
expect pass "a step added to check.sh passes"

repo; sed -i 's/RUST_MIN=90/RUST_MIN=60/' tool/coverage.sh
expect fail "a lower coverage gate is refused"

repo; sed -i 's/DART_MIN=85/DART_MIN=90/' tool/coverage.sh
expect pass "a higher coverage gate passes"

repo; sed -i '/guard.sh/d' .githooks/pre-push
expect fail "a pre-push that skips the guard is refused"

repo; printf 'echo more\n' >>tool/guard.sh
expect fail "a change to the guard itself is refused"

repo; mkdir -p app/test/b && git mv app/test/a_test.dart app/test/b/a_test.dart
expect pass "a test moved to another folder passes"

repo; sed -i '/expect(2 + 2, 4);/d' app/test/a_test.dart
expect pass "an approved change passes" $'change\n\nPruebas-aprobadas: the test checked the wrong value'

((fails == 0)) || { echo "✗ $fails guard case(s) failed"; exit 1; }
