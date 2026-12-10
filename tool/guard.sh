#!/usr/bin/env bash
# Test guard (pre-push): the tests may not get weaker. It reads the end result
# of base..HEAD, however the change was made. Pushes stay automatic: adding or
# improving checks passes; it refuses only when
#   · a test file was deleted,
#   · the changed test files hold fewer tests or assertions than before,
#   · skips or lint/coverage suppressions grew anywhere in app/ or engine/,
#   · what runs the checks got weaker: a step left check.sh, a coverage gate went
#     down, the pre-push stopped calling the guard or check.sh, the Claude
#     settings lost the protect hook or the sub-agent ban, the lint rules relaxed,
#     the guard or hook tests lost cases, or this guard itself changed.
# The pre-push runs the guard as it is in base, so a change to the guard is
# judged by the guard that was already pushed.
# Override, only when the person approved it in the conversation: a commit in
# the range carries the trailer "Pruebas-aprobadas: <why>".
#   tool/guard.sh <base>        (default: the merge base with origin/main)
set -uo pipefail
cd "$(git rev-parse --show-toplevel)"
base="${1:-$(git merge-base HEAD origin/main 2>/dev/null || true)}"
[[ -n "$base" ]] && git cat-file -e "$base^{commit}" 2>/dev/null || { echo "✓ guard: nothing to compare against"; exit 0; }
[[ "$(git rev-parse "$base")" == "$(git rev-parse HEAD)" ]] && { echo "✓ guard: no new commits"; exit 0; }

problems=()

# Files that decide whether the checks pass: checked one by one (weaker()).
gated='^(tool/(check|coverage|guard|guard_test|protect_test)\.sh|\.githooks/.*|\.claude/settings\.json|\.claude/hooks/.*|app/analysis_options\.yaml|engine/clippy\.toml|engine/\.cargo/.*)$'
is_test() { [[ "$1" =~ (^|/)(test|tests|integration_test)/ || "$1" =~ _test\.(dart|sh)$ || "$1" =~ ^app/maestro/ ]]; }

# count <rev> <file> <regex>: matching lines in the file at that revision (0 if absent).
count() { git show "$1:$2" 2>/dev/null | grep -cE "$3" || true; }

# weaker <old> <new>: why a check file got weaker, or nothing.
weaker() {
  local o="$1" n="$2" a b
  [[ -z "$(git show "HEAD:$n" 2>/dev/null)" ]] && { echo "deleted $o"; return; }
  case "$n" in
    tool/guard.sh) echo "changed the guard itself" ;;
    tool/check.sh)
      a=$(count "$base" "$o" '^\s*step ') b=$(count HEAD "$n" '^\s*step ')
      ((b < a)) && echo "check.sh lost steps: $a → $b"
      ((a > 0 && $(count HEAD "$n" 'coverage\.sh') == 0)) && echo "check.sh no longer runs coverage.sh" ;;
    tool/coverage.sh)
      for g in DART_MIN FILE_MIN RUST_MIN; do
        a=$(git show "$base:$o" 2>/dev/null | sed -n "s/^readonly $g=\([0-9]*\).*/\1/p")
        b=$(git show "HEAD:$n" | sed -n "s/^readonly $g=\([0-9]*\).*/\1/p")
        [[ -n "$a" && ( -z "$b" || "$b" -lt "$a" ) ]] && echo "coverage gate $g went down: $a → ${b:-none}"
      done ;;
    .githooks/pre-push)
      for need in tool/guard.sh tool/check.sh; do
        (($(count HEAD "$n" "$need") == 0)) && echo "the pre-push no longer runs $need"
      done ;;
    .claude/settings.json)
      for need in protect_tests.py '"Agent"'; do
        (($(count "$base" "$o" "$need") > 0 && $(count HEAD "$n" "$need") == 0)) && echo "the Claude settings lost $need"
      done ;;
    tool/guard_test.sh|tool/protect_test.sh)
      a=$(count "$base" "$o" '^(expect|case_) ') b=$(count HEAD "$n" '^(expect|case_) ')
      ((b < a)) && echo "$n lost cases: $a → $b" ;;
    app/analysis_options.yaml|engine/clippy.toml|engine/.cargo/*)
      a=$(count "$base" "$o" 'ignore|false|exclude|allow') b=$(count HEAD "$n" 'ignore|false|exclude|allow')
      ((b > a)) && echo "$n relaxed the lint rules" ;;
  esac
}

TESTS='^\s*(test|testWidgets|e2e|group)\(|#\[test\]|#\[tokio::test\]'
ASSERTS='expect(Later)?\(|fail\(|throwsA|assert(_eq|_ne|_matches)?!|should_panic|^\s*-\s*assert|extendedWaitUntil|^\s*-\s*scrollUntilVisible'
SKIPS='skip:|@Skip|markTestSkipped|#\[ignore|#!?\[allow\(|// ?ignore(_for_file)?:|coverage:ignore'

old_t=0 new_t=0 old_a=0 new_a=0 old_s=0 new_s=0
while IFS=$'\t' read -r status path rest; do
  [[ "$status" == R* ]] && { old="$path"; path="$rest"; } || old="$path"
  if [[ "$path" =~ $gated || "$old" =~ $gated ]]; then
    if [[ "$status" != A* ]]; then
      while IFS= read -r why; do [[ -n "$why" ]] && problems+=("$why"); done < <(weaker "$old" "$path")
    fi
    continue
  fi
  if [[ "$status" == D* ]] && is_test "$path"; then problems+=("deleted a test file: $path"); fi
  if [[ "$status" == R* ]] && is_test "$old" && ! is_test "$path"; then problems+=("moved a test file out of the tests: $old"); fi
  case "$path" in app/*|engine/*|tool/*) ;; *) continue ;; esac
  case "$path" in *.dart|*.rs|*.yaml|*.sh) ;; *) continue ;; esac
  [[ "$path" == app/lib/src/rust/* ]] && continue
  if is_test "$path" || is_test "$old" || git show "HEAD:$path" 2>/dev/null | grep -q '#\[cfg(test)\]' || git show "$base:$old" 2>/dev/null | grep -q '#\[cfg(test)\]'; then
    ((old_t += $(count "$base" "$old" "$TESTS"), new_t += $(count HEAD "$path" "$TESTS")))
    ((old_a += $(count "$base" "$old" "$ASSERTS"), new_a += $(count HEAD "$path" "$ASSERTS")))
  fi
  ((old_s += $(count "$base" "$old" "$SKIPS"), new_s += $(count HEAD "$path" "$SKIPS")))
done < <(git diff --name-status -M "$base" HEAD)

((new_t < old_t)) && problems+=("fewer tests: $old_t → $new_t")
((new_a < old_a)) && problems+=("fewer assertions: $old_a → $new_a")
((new_s > old_s)) && problems+=("more skips or suppressions: $old_s → $new_s")

if ((${#problems[@]} == 0)); then
  echo "✓ guard: tests $old_t→$new_t, assertions $old_a→$new_a, no new skips"
  exit 0
fi
approved=$(git log --format=%B "$base..HEAD" | sed -n 's/^Pruebas-aprobadas: *//p' | head -1)
if [[ -n "$approved" ]]; then
  printf '⚠ guard: approved ("%s"):\n' "$approved"; printf '  · %s\n' "${problems[@]}"
  exit 0
fi
echo "✗ guard: the tests got weaker, or what runs them changed:"; printf '  · %s\n' "${problems[@]}"
echo "  Fix the code, not the test. If the person approved this change, add the trailer \"Pruebas-aprobadas: <why>\" to the commit."
exit 1
