#!/usr/bin/env bash
# complexity-budget.sh — P0-1 source complexity budget ratchet (source-layer only)
# Measures 6 core metrics and fails (exit 1) if any metric exceeds .complexity-budget.
# Compatible with macOS Bash 3.2+, Linux, and Windows Git Bash / MSYS2.
set -euo pipefail
case "${AGENT_GUARD_FORCE_OS:-$(uname -s 2>/dev/null || echo unknown)}" in
  MINGW*|MSYS*|CYGWIN*) export MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*' ;;
esac

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
BUDGET_FILE="$ROOT/.complexity-budget"
mode="check"
budget_override=""

usage() {
  cat <<'EOF'
Usage: scripts/dev/complexity-budget.sh [--init | --json] [--budget <file>]

  (default)        compare current metrics against .complexity-budget; exit 1 if exceeded
  --init           write current metrics to .complexity-budget
  --json           output current metrics as single-line JSON (exit 0)
  --budget <file>  use an alternate budget file (for testing)
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --init)   mode="init" ;;
    --json)   mode="json" ;;
    --budget) shift; [[ $# -gt 0 ]] || { echo "complexity-budget: --budget requires a path" >&2; exit 2; }; BUDGET_FILE="$1" ;;
    --budget=*) BUDGET_FILE="${1#*=}" ;;
    -h|--help) usage; exit 0 ;;
    *) echo "complexity-budget: unknown option '$1'" >&2; exit 2 ;;
  esac
  shift
done

_trim_int() {
  printf '%s' "$1" | tr -d '[:space:]\r'
}

gate_lines=$(_trim_int "$(cat "$ROOT/resources/templates/agent-gate.sh" "$ROOT/resources/templates/lib-gate-staged.sh" "$ROOT/resources/templates/lib-gate-cold.sh" | wc -l)")
ds_bytes=$(_trim_int "$(wc -c < "$ROOT/resources/DEVELOPMENT_STANDARDS.md")")
skill_bytes=$(_trim_int "$(wc -c < "$ROOT/SKILL.md")")
ecodes=$(_trim_int "$(grep -hoE 'GATE-E[0-9]+' "$ROOT/resources/templates/agent-gate.sh" "$ROOT/resources/templates/lib-gate-staged.sh" "$ROOT/resources/templates/lib-gate-cold.sh" | LC_ALL=C sort -u | wc -l)")
templates=$(_trim_int "$(find "$ROOT/resources/templates" -type f ! -name '.DS_Store' | wc -l)")
test_lines=$(_trim_int "$(find "$ROOT/tests" -type f -name '*.sh' -exec cat {} + | wc -l)")

if [[ "$mode" == "json" ]]; then
  printf '{"gate_lines":%s,"ds_bytes":%s,"skill_bytes":%s,"ecodes":%s,"templates":%s,"test_lines":%s}\n' \
    "$gate_lines" "$ds_bytes" "$skill_bytes" "$ecodes" "$templates" "$test_lines"
  exit 0
fi

if [[ "$mode" == "init" ]]; then
  cat > "$BUDGET_FILE" <<EOF
gate_lines=$gate_lines
ds_bytes=$ds_bytes
skill_bytes=$skill_bytes
ecodes=$ecodes
templates=$templates
test_lines=$test_lines
EOF
  echo "complexity-budget: initialized $BUDGET_FILE"
  exit 0
fi

[[ -f "$BUDGET_FILE" ]] || { echo "complexity-budget: missing $BUDGET_FILE (run --init first)" >&2; exit 2; }

fail=0
check_metric() {
  local key="$1" cur="$2" max=""
  max=$(awk -F= -v k="$key" '$1==k {gsub(/[[:space:]\r]/,"",$2); print $2; exit}' "$BUDGET_FILE")
  [[ -n "$max" ]] || { echo "complexity-budget: FAIL missing '$key' in $BUDGET_FILE" >&2; fail=1; return; }
  if [[ "$cur" -gt "$max" ]]; then
    echo "complexity-budget: FAIL $key=$cur exceeds budget $max (+$((cur - max)))" >&2
    fail=1
  else
    echo "complexity-budget: OK   $key=$cur (budget <= $max)"
  fi
}

check_metric gate_lines "$gate_lines"
check_metric ds_bytes "$ds_bytes"
check_metric skill_bytes "$skill_bytes"
check_metric ecodes "$ecodes"
check_metric templates "$templates"
check_metric test_lines "$test_lines"

[[ "$fail" -eq 0 ]] || exit 1
