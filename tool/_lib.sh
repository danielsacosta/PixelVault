# Shared helpers. Output rule: one line per step, details only on failure.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export PATH="/opt/flutter/bin:$HOME/.cargo/bin:$PATH"
LOGS="$ROOT/.logs"; mkdir -p "$LOGS"

# step <name> <command...>: runs quietly, prints ✓/✗, tails the log on failure.
step() {
  local name="$1"; shift
  local log="$LOGS/${name// /_}.log"
  if "$@" >"$log" 2>&1; then
    echo "✓ $name"
  else
    echo "✗ $name  (log: ${log#$ROOT/})"
    grep -E "error|Error|FAILED|failed|Expected|Actual|timeout waiting|panicked|✗" "$log" | grep -v "^\s*$" | head -n 25 || tail -n 25 "$log"
    return 1
  fi
}
