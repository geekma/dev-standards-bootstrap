#!/usr/bin/env bash
# rework-metric.sh — paperwork-rework reduction measurement (source layer, not shipped).
#
# Primary criterion (friction ledger, real runs only — never a back-filled baseline):
#   baseline = rows in .agent-state/gate-friction.tsv with kind==DIE and code in the
#              Tier3-Retire set of resources/templates/gate-policy.tsv, measured on the frozen tree
#              BEFORE the change lands.
#   measured = the same count on the tree under test.
#   target   = measured <= 0.4 * baseline  (i.e. a >= 60% reduction).
# Auxiliary (registered, not a criterion): rework_rounds_avg / first_pass_rate from
# `scripts/agent-gate metrics --summary --json`.
#
# If the ledger is absent the baseline is NOT recoverable: the script reports
# "baseline_not_recoverable" plus the structural alternative criterion and never claims the DoD.
#
# Usage: scripts/dev/rework-metric.sh [--ledger <path>] [--json]
set -euo pipefail
export LC_ALL=C

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
LEDGER="$ROOT/.agent-state/gate-friction.tsv"
JSON=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --ledger) shift; [[ $# -gt 0 ]] || { echo "rework-metric: --ledger needs a path" >&2; exit 2; }; LEDGER="$1" ;;
    --json) JSON=1 ;;
    -h|--help) sed -n '2,18p' "$0"; exit 0 ;;
    *) echo "rework-metric: unknown option '$1'" >&2; exit 2 ;;
  esac
  shift
done

POLICY="$ROOT/resources/templates/gate-policy.tsv"
[[ -s "$POLICY" ]] || { echo "rework-metric: gate-policy.tsv not found" >&2; exit 2; }

t3_codes=$(awk -F'\t' 'NR>1{gsub(/\r/,""); if($11=="Tier3-Retire") print $1}' "$POLICY" | LC_ALL=C sort -u)
t3_total=$(printf '%s\n' "$t3_codes" | sed '/^$/d' | wc -l | tr -d '[:space:]')

if [[ ! -s "$LEDGER" ]]; then
  status="baseline_not_recoverable"
  reason="friction ledger absent or empty ($LEDGER) — no pre-change Tier3 DIE count exists"
  die_rows=null; die_codes=0
else
  status="measurable"
  reason=""
  die_rows=$(awk -F'\t' 'NR==FNR{t3[$1]=1;next} NF>=4 && $4=="DIE" && ($1 in t3){n++} END{print n+0}' <(printf '%s\n' "$t3_codes") "$LEDGER")
  die_codes=$(awk -F'\t' 'NR==FNR{t3[$1]=1;next} NF>=4 && $4=="DIE" && ($1 in t3){c[$1]=1} END{print length(c)}' <(printf '%s\n' "$t3_codes") "$LEDGER")
fi

metrics_line=$(bash "$ROOT/scripts/agent-gate" metrics --summary --json 2>/dev/null | tail -1 || true)
ravg=$(printf '%s' "$metrics_line" | sed -n 's/.*"rework_rounds_avg":\([^,]*\).*/\1/p')
fpr=$(printf '%s' "$metrics_line" | sed -n 's/.*"first_pass_rate":\([^,]*\).*/\1/p')
[[ -n "$ravg" ]] || ravg=null
[[ -n "$fpr" ]] || fpr=null

if [[ "$JSON" -eq 1 ]]; then
  printf '{"status":"%s","reason":"%s","tier3_codes":%s,"tier3_die_rows":%s,"tier3_die_distinct_codes":%s,"rework_rounds_avg":%s,"first_pass_rate":%s,"target":"measured <= 0.4 * baseline","alternative_criterion":"(N - N_denylist) / N >= 60% over Tier3 DIE sites, plus measured Tier3 DIE rows == 0 outside the denylist"}\n' \
    "$status" "$reason" "$t3_total" "${die_rows:-null}" "${die_codes:-0}" "$ravg" "$fpr"
  exit 0
fi

echo "rework-metric: status=$status"
[[ -n "$reason" ]] && echo "  reason: $reason"
echo "  tier3_retire_codes=$t3_total"
echo "  tier3_die_rows=${die_rows:-null} (distinct codes=${die_codes:-0})"
echo "  auxiliary: rework_rounds_avg=$ravg first_pass_rate=$fpr"
cat <<'EOF'
  主判据：Tier3-Retire 码的 DIE 事件数，基线须在改动前于冻结树跑出并落盘；实测 <= 0.4 x 基线（下降 >= 60%）。
  禁止事后补造基线；ledger 缺失时本脚本只报 baseline_not_recoverable，不得声称达成。
  替代判据（基线不可复原时）：(N - N_denylist) / N >= 60%（N = Tier3 码的 DIE 站点数），
    且实测非 denylist Tier3 码的 DIE 行数 = 0。
  辅助登记（非判据）：rework_rounds_avg / first_pass_rate 前后对比值。
EOF
exit 0
