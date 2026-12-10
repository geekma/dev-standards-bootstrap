#!/usr/bin/env bash
# eval-rescore — 评测集重打分（v3.75.0, CHG-099 / REQ-1109 / REQ-1110）
#
# 状态（v3.86.0）：实验性。评分只覆盖“已沉淀回归引用”的覆盖比，不含人工审批；
# 基线/收据落 .agent-state/（运行时产物、禁止入库）。
#
# 机制契约（唯一权威 = 本头注释）
#
# 口径（唯一，禁第二口径）：
#   score = covered / cases_total      覆盖比：已沉淀防回归用例的 case 占比
#   covered = 评测集中 regression_ref 非空的 case 数（引用存在性由 eval-cases 派生）
#   cases_total = 0  → score = null（禁臆造 0 或 1，§2.17.5 第 2 条）
#
# 结果绑定提交与漂移（N3）：
#   config_sha   = 治理面文件内容哈希——面 = **安装落点**的治理文本
#                  （AGENTS.md / <docs>/DEVELOPMENT_STANDARDS.md / <docs>/CLAUSE_REGISTRY.md /
#                   <docs>/METHODOLOGY.md / <docs>/STAGE_PLAYBOOK.md /
#                   <docs>/methodologies/** / <docs>/templates/**；
#                   <docs> = AGENT_GUARD_DOCS_DIR → .agent-governance.yml paths.docs → docs）
#                  （v3.78.0，CHG-102，REQ-1129：改前按源仓 resources/**+SKILL.md 取样，目标仓
#                   不存在这些路径 → 面清单为空 → config_sha 退化为常量、stale 永不真 = fail-open）
#   member_cksum = 评测集 case_id 集合哈希
#   commit_sha   = 当前 HEAD（可追溯用；漂移判据用内容哈希，避免"整仓提交即假漂移"）
#   stale = (config_sha != 基线 config_sha) || (member_cksum != 基线 member_cksum)
#   语义边界：只覆盖「校验/评分证据」——不含人工审批/放行结论绑定提交。
#
# 参数：
#   --cases <path>        评测集（默认 <repo>/.agent-state/eval-cases.tsv）
#   --baseline <path>     基线（默认 <repo>/.agent-state/eval-score-baseline.json）
#   --receipt <path>      收据落点（默认 <repo>/.agent-state/eval-score-receipt.json）
#   --face <dir>          治理面根（默认仓库根；测试可指向 fixture）
#   --update-baseline     以本次结果重建基线
#   --recall-eval <dir>  离线确定性召回核对：语料 = <corpus>/*/01-diagnosis.md 中带 `anchor:` 行的条目，
#                        命中 = <dir> 下任一评审件提到该 anchor（同一缺陷多评审件命中只计一次）
#   --recall-corpus <dir> 覆盖召回语料根（默认 <repo>/<docs>/bugs；用于脱敏历史集回放）
#   --min-cases <N>      召回语料下限（默认 AGENT_GUARD_EVAL_MIN_CASES=10）；不足则 status=insufficient
#   --dry-run             只计算与报告，零写盘
#   -h | --help
# 退出码：0 = 无漂移（或基线首次建立；**--dry-run 恒 0**——只报告不判定）；1 = 漂移（stale=true，告警语义，不阻断提交）；2 = usage/输入缺失
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'USAGE'
usage: eval-rescore [--cases <p>] [--baseline <p>] [--receipt <p>] [--face <dir>]
                    [--update-baseline] [--dry-run]
                    [--recall-eval <reviews dir>] [--recall-corpus <dir>] [--min-cases <N>]

  --cases <path>      评测集 tsv（默认 <repo>/.agent-state/eval-cases.tsv）
  --baseline <path>   基线 json（默认 <repo>/.agent-state/eval-score-baseline.json）
  --receipt <path>    收据 json（默认 <repo>/.agent-state/eval-score-receipt.json）
  --face <dir>        治理面根（默认仓库根）
  --update-baseline   以本次结果重建基线
  --dry-run           零写盘
  -h, --help
USAGE
}

root=$(git rev-parse --show-toplevel 2>/dev/null || true)
[[ -n "$root" ]] || root=$PWD

cases="$root/.agent-state/eval-cases.tsv"
baseline="$root/.agent-state/eval-score-baseline.json"
receipt="$root/.agent-state/eval-score-receipt.json"
face="$root"
dry=0
update=0
recall_dir=""
recall_corpus=""
recall_min="${AGENT_GUARD_EVAL_MIN_CASES:-10}"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --cases|--baseline|--receipt|--face)
      key=$1; shift
      [[ $# -gt 0 ]] || { echo "eval-rescore: $key requires a value" >&2; exit 2; }
      case "$key" in
        --cases) cases=$1 ;;
        --baseline) baseline=$1 ;;
        --receipt) receipt=$1 ;;
        --face) face=$1 ;;
      esac ;;
    --update-baseline) update=1 ;;
    --recall-eval)
      shift
      [[ $# -gt 0 ]] || { echo "eval-rescore: --recall-eval requires a reviews dir" >&2; exit 2; }
      recall_dir=$1 ;;
    --recall-corpus)
      shift
      [[ $# -gt 0 ]] || { echo "eval-rescore: --recall-corpus requires a corpus dir" >&2; exit 2; }
      recall_corpus=$1 ;;
    --min-cases)
      shift
      [[ $# -gt 0 && "$1" =~ ^[0-9]+$ ]] || { echo "eval-rescore: --min-cases requires an integer" >&2; exit 2; }
      recall_min=$1 ;;
    --dry-run) dry=1 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "eval-rescore: unknown argument: $1" >&2; usage >&2; exit 2 ;;
  esac
  shift
done

[[ -s "$cases" || -n "$recall_dir" ]] || { echo "eval-rescore: cases file not found or empty: $cases (run scripts/eval-cases first)" >&2; exit 2; }

cases_total=0
covered=0
members=""
if [[ -s "$cases" ]]; then
while IFS=$'\t' read -r cid src bid layer landing ref; do
  [[ "$cid" = "case_id" ]] && continue
  [[ -n "$cid" ]] || continue
  cases_total=$((cases_total + 1))
  [[ -n "${ref:-}" ]] && covered=$((covered + 1))
  members="$members$cid"$'\n'
done < "$cases"
fi

member_cksum=$(printf '%s' "$members" | cksum | awk '{print $1"-"$2}')

# ---- 治理面清单（v3.78.0，CHG-102，REQ-1129）--------------------------------
# 取样面 = 目标仓**真实存在**的治理文本（安装落点），不是源仓的 resources/**。
# docs 根解析顺序与其它脚本同法（agent-gate `cfg_path`）：AGENT_GUARD_DOCS_DIR →
#   .agent-governance.yml paths.docs → 默认 docs；取值去空白与**引号**（`docs: "specs"`
#   与 `docs: specs` 等价——留引号会让装点面全部落空并静默回落源仓路径 = 漂移告警失效）。
# v3.92.3 fix: paths.docs 只在 paths: 块内匹配。扁平 `docs:` 扫描会命中同名的
#   非路径键（profile.tests 同族事故），把取样面整体导向错误目录。
# 每一项取「安装落点 → 源仓回落」中第一个存在者：目标仓走前者（口径正确），
# 源仓自身（无安装落点）走后者（与变更前行为等价，既有 --face fixture 不回归）。
_ER_SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
for _gp in "$_ER_SELF_DIR/lib-gov-paths.sh" "$_ER_SELF_DIR/../resources/templates/lib-gov-paths.sh" "$root/scripts/lib-gov-paths.sh" "$root/resources/templates/lib-gov-paths.sh"; do
  [[ -f "$_gp" ]] && { . "$_gp"; break; }
done
docs_dir="${AGENT_GUARD_DOCS_DIR:-}"
if [[ -z "$docs_dir" ]] && command -v gov_path_yml >/dev/null 2>&1; then
  docs_dir=$(gov_path_yml "$face/.agent-governance.yml" docs)
fi
[[ -n "$docs_dir" ]] || docs_dir=docs

# ---- G-8 (v4.17.0, CHG-167): offline deterministic reviewer recall -----------------
# Corpus = docs/bugs/BUG-*/01-diagnosis.md carrying an `anchor: <token>` line. A bug is
# recalled when ANY review file under <dir> mentions its anchor (multi-reviewer hits on one
# bug count once). cases_total < --min-cases is reported `insufficient` and never a verdict.
if [[ -n "$recall_dir" ]]; then
  [[ -d "$recall_dir" ]] || { echo "eval-rescore: reviews dir not found: $recall_dir" >&2; exit 2; }
  _corpus="${recall_corpus:-$root/$docs_dir/bugs}"
  [[ -d "$_corpus" ]] || { echo "eval-rescore: recall corpus dir not found: $_corpus" >&2; exit 2; }
  r_total=0; r_hit=0
  for _bf in "$_corpus"/*/01-diagnosis.md; do
    [[ -f "$_bf" ]] || continue
    _anc=$(sed -n 's/^[-*[:space:]]*anchor:[[:space:]]*\([^[:space:]]*\).*/\1/p' "$_bf" | head -1)
    [[ -n "$_anc" ]] || continue
    r_total=$((r_total + 1))
    if grep -rqF -- "$_anc" "$recall_dir" 2>/dev/null; then r_hit=$((r_hit + 1)); fi
  done
  r_miss=$((r_total - r_hit))
  r_status=ok
  [[ "$r_total" -lt "$recall_min" ]] && r_status=insufficient
  if [[ "$r_total" -eq 0 ]]; then r_rate=null; else r_rate=$(awk -v h="$r_hit" -v t="$r_total" 'BEGIN { printf "%.4f", h / t }'); fi
  printf '{"status":"%s","cases_total":%d,"recalled":%d,"missed":%d,"recall":%s,"min_cases":%d}\n' "$r_status" "$r_total" "$r_hit" "$r_miss" "$r_rate" "$recall_min"
  exit 0
fi

face_list=""
face_add() { # <installed-relative> [<source-relative>]
  if [[ -f "$face/$1" ]]; then face_list="$face_list$face/$1"$'\n'; return 0; fi
  if [[ -n "${2:-}" && -f "$face/$2" ]]; then face_list="$face_list$face/$2"$'\n'; fi
  return 0
}
face_add AGENTS.md resources/AGENTS.md
face_add "$docs_dir/DEVELOPMENT_STANDARDS.md" resources/DEVELOPMENT_STANDARDS.md
face_add "$docs_dir/CLAUSE_REGISTRY.md" resources/CLAUSE_REGISTRY.md
face_add "$docs_dir/METHODOLOGY.md" resources/METHODOLOGY.md
face_add "$docs_dir/STAGE_PLAYBOOK.md" resources/STAGE_PLAYBOOK.md
# 目录面：优先安装落点，缺失才回落源仓同类目录（二选一，不叠加，避免双面重复计数）
for _d in "$face/$docs_dir/methodologies" "$face/resources/methodologies"; do
  [[ -d "$_d" ]] || continue
  while IFS= read -r f; do
    [[ -n "$f" ]] && face_list="$face_list$f"$'\n'
  done < <(find "$_d" -type f 2>/dev/null | sort)
  break
done
for _d in "$face/$docs_dir/templates" "$face/resources/templates"; do
  [[ -d "$_d" ]] || continue
  while IFS= read -r f; do
    [[ -n "$f" ]] && face_list="$face_list$f"$'\n'
  done < <(find "$_d" -type f 2>/dev/null | sort)
  break
done
config_sha=$(printf '%s' "$face_list" | sed '/^$/d' | while IFS= read -r f; do cat "$f" 2>/dev/null || true; done | cksum | awk '{print $1"-"$2}')

commit_sha=$(git -C "$root" rev-parse HEAD 2>/dev/null || echo unknown)

if [[ "$cases_total" -eq 0 ]]; then
  score=null
else
  score=$(awk -v c="$covered" -v t="$cases_total" 'BEGIN { printf "%.4f", c / t }')
fi
missed=$((cases_total - covered))

baseline_present=false
stale=false
if [[ -s "$baseline" ]]; then
  baseline_present=true
  b_cfg=$(sed -n 's/.*"config_sha"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$baseline" | head -1)
  b_mem=$(sed -n 's/.*"member_cksum"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$baseline" | head -1)
  if [[ "$b_cfg" != "$config_sha" || "$b_mem" != "$member_cksum" ]]; then
    stale=true
  fi
fi

sample_min="${AGENT_GUARD_EVAL_MIN_CASES:-10}"
[[ "$sample_min" =~ ^[0-9]+$ ]] || sample_min=10
sample_status=sufficient
[[ "$cases_total" -lt "$sample_min" ]] && sample_status=insufficient
now=$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || echo unknown)
line="{\"cases_total\":$cases_total,\"covered\":$covered,\"missed\":$missed,\"score\":$score,\"config_sha\":\"$config_sha\",\"member_cksum\":\"$member_cksum\",\"commit_sha\":\"$commit_sha\",\"baseline_present\":$baseline_present,\"stale\":$stale,\"generated_at\":\"$now\",\"sample_status\":\"$sample_status\"}"

if [[ "$dry" = 1 ]]; then
  printf '%s\n' "$line"
elif [[ "$update" = 1 ]]; then
  mkdir -p "$(dirname "$baseline")"
  printf '%s\n' "{\"cases_total\":$cases_total,\"covered\":$covered,\"score\":$score,\"config_sha\":\"$config_sha\",\"member_cksum\":\"$member_cksum\",\"generated_at\":\"$now\"}" > "$baseline"
  mkdir -p "$(dirname "$receipt")"
  printf '%s\n' "$line" > "$receipt"
  printf 'eval-rescore: baseline rebuilt (config_sha=%s member_cksum=%s cases=%s score=%s)\n' "$config_sha" "$member_cksum" "$cases_total" "$score" >&2
else
  mkdir -p "$(dirname "$receipt")"
  printf '%s\n' "$line" > "$receipt"
  if [[ "$stale" = true ]]; then
    printf 'eval-rescore: STALE — baseline drift detected (receipt=%s); re-baseline with --update-baseline after reviewing the change\n' "$receipt" >&2
    exit 1
  fi
fi

exit 0
