#!/usr/bin/env python3
"""PreToolUse hook: asks the person before an existing test or check file changes.

New test files stay free. Editing a test that exists, a Rust test module, or a
file that runs or gates the checks (check.sh, coverage.sh, the hooks, the
guard, the Claude settings, the lint rules) asks first. Shell commands are never
stopped here (the person prefers no prompts for them): the pre-push guard
(tool/guard.sh) catches what they change.
"""
import json
import os
import re
import sys

GATED = re.compile(
    r"^(tool/(check|coverage|guard|guard_test|protect_test)\.sh|\.githooks/.*|\.claude/settings\.json"
    r"|\.claude/hooks/.*|app/analysis_options\.yaml|engine/clippy\.toml|engine/\.cargo/.*)$"
)
TEST = re.compile(r"(^|/)(test|tests|integration_test)/|_test\.(dart|sh)$|^app/maestro/")


def rel(root, path):
    path = os.path.abspath(os.path.join(root, path))
    return os.path.relpath(path, root).replace(os.sep, "/")


def in_rust_tests(full, tool, args):
    """True when the edit touches a Rust file's #[cfg(test)] module."""
    try:
        text = open(full, encoding="utf-8").read()
    except OSError:
        return False
    mark = text.find("#[cfg(test)]")
    if mark < 0:
        return False
    if tool == "Write":
        return True
    olds = [args.get("old_string", "")] + [e.get("old_string", "") for e in args.get("edits", [])]
    return any(o and text.find(o) >= mark for o in olds)


def reason_for(root, tool, args):
    path = args.get("file_path") or args.get("notebook_path")
    if not path:
        return None
    full = os.path.abspath(os.path.join(root, path))
    if not full.startswith(root + os.sep):
        return None
    r = rel(root, full)
    if GATED.match(r):
        return f"{r} decides whether the checks pass"
    if not os.path.exists(full):
        return None  # a new test is always welcome
    if TEST.search(r):
        return f"{r} is an existing test"
    if r.endswith(".rs") and in_rust_tests(full, tool, args):
        return f"the edit touches the tests inside {r}"
    return None


def main():
    data = json.load(sys.stdin)
    root = os.path.abspath(os.environ.get("CLAUDE_PROJECT_DIR") or data.get("cwd") or os.getcwd())
    why = reason_for(root, data.get("tool_name", ""), data.get("tool_input") or {})
    if why:
        print(json.dumps({
            "hookSpecificOutput": {
                "hookEventName": "PreToolUse",
                "permissionDecision": "ask",
                "permissionDecisionReason": f"Protected tests: {why}. Approve only if the test itself was wrong; otherwise fix the code.",
            }
        }))


if __name__ == "__main__":
    main()
