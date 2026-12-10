#!/usr/bin/env bash
# Tests for .claude/hooks/protect_tests.py: each case sends one tool call and
# checks whether the hook asks the person first.
set -uo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
hook="$root/.claude/hooks/protect_tests.py"
fails=0

# case <ask|allow> <name> <tool> <json input>
case_() {
  local out
  out=$(printf '{"tool_name":"%s","tool_input":%s,"cwd":"%s"}' "$3" "$4" "$root" | CLAUDE_PROJECT_DIR="$root" python3 "$hook")
  if [[ "$1" == ask && "$out" != *'"ask"'* || "$1" == allow && -n "$out" ]]; then
    echo "✗ $2 (expected $1): $out"; fails=$((fails + 1))
  else
    echo "✓ $2"
  fi
}

case_ ask   "editing an existing Dart test asks"      Edit  '{"file_path":"app/test/e2e_support_test.dart","old_string":"a","new_string":"b"}'
case_ allow "writing a new Dart test is free"          Write '{"file_path":"app/test/brand_new_case_test.dart","content":"x"}'
case_ allow "editing app code is free"                 Edit  '{"file_path":"app/lib/main.dart","old_string":"a","new_string":"b"}'
case_ ask   "editing check.sh asks"                    Edit  '{"file_path":"tool/check.sh","old_string":"a","new_string":"b"}'
case_ ask   "editing the Claude settings asks"         Write '{"file_path":".claude/settings.json","content":"{}"}'
case_ ask   "editing a Maestro flow asks"              Edit  '{"file_path":"app/maestro/smoke.yaml","old_string":"a","new_string":"b"}'
case_ ask   "editing a Rust test module asks"          Edit  '{"file_path":"engine/crates/pv_core/src/lock.rs","old_string":"#[cfg(test)]","new_string":"x"}'
case_ allow "editing Rust code above the tests is free" Edit '{"file_path":"engine/crates/pv_core/src/lock.rs","old_string":"/// Kind of lock, stored in the container header.","new_string":"/// Kind of lock."}'
case_ allow "sed -i on a test is left to the guard"                    Bash  '{"command":"sed -i s/a/b/ app/test/e2e_support_test.dart"}'
case_ allow "redirecting into a test is left to the guard"             Bash  '{"command":"echo x > app/test/e2e_support_test.dart"}'
case_ allow "running the tests is free"                Bash  '{"command":"cd app && flutter test test/e2e_support_test.dart 2>&1 | tail -5"}'
case_ allow "reading a test is free"                   Bash  '{"command":"grep -n expect app/test/e2e_support_test.dart"}'

((fails == 0)) || { echo "✗ $fails hook case(s) failed"; exit 1; }
