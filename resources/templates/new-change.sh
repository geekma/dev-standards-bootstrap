#!/usr/bin/env bash
# new-change — 变更管线入口骨架生成器（v3.38.0，规范 §2.17.1 入口件派发）
#
# 用法：scripts/new-change <change-id> --risk L0|L1|L2|L3
#
# 语义：
#   - 两段式（v3.52.0，沟通先行门 §2.17.2d）：第一段只生成 00-intent/00-governance/
#     00.5-communication.md（沟通稿+确认记录骨架）；检测到 00.5 含非空「用户整体确认
#     记录」（或 L0 单行声明）后才补齐 01-spec/02/03/03.5/04 五件——确认记录落盘前
#     不生成后续产物骨架。--allow-unconfirmed 供自动化入口显式越过（09 登记义务）。
#   - 专用目录形态：创建 <change_root>/<id>/ 并从 <docs>/templates/entry/ 复制
#     骨架（__CHANGE_ID__/__RISK__/__DATE__ 占位符随装随替；__DATE__ 取 UTC 日，
#     与批次判日同口径——v3.64.0⑥/CHG-085，FU-929）。
#   - 批次形态（§1.1）：当日 BATCH-YYYYMMDD 已存在且风险为 L0/L1 时，默认把
#     骨架以 `## <id>` 锚点小节追加进共享文件（00-governance.json 追加一行）；
#     L2/L3 一律专用目录（批次拒收 L2/L3）。独立目录须 AGENT_GUARD_ALLOW_INDEPENDENT=1
#     并在 09「重要上下文」登记理由（与 gate begin 豁免同键）。
#   - 布局（v5 默认）：5 核布局（01-brief~05-delivery）为默认——L0/L1 生成
#     00-governance.json + 01-brief.md + 03-verify.md，L2/L3 生成 00-governance.json
#     + 01-brief.md + 02-design.md + 03-verify.md + 04-review.md + 05-delivery.md；
#     两档均附机器托管 rtvm.json（RTVM 状态唯一机器源）。
#     `--legacy-layout` 强制回退 14 件旧路径；`--v5`/`--core-layout`
#     是显式同义；yml 里显式 `layout: legacy` 是唯一回退声明（与 --v5 互斥）。
#   - 铁律：本脚本只生成骨架与登记，不生成产物正文（§2.17.1.2）；占位符
#     PENDING 会被 agent-gate begin 拒绝——执行主体必须显式填写后才能 begin。
#
# 零依赖：bash 3.2+；docs 根解析链对齐五兄弟（v3.64.0⑦/CHG-086）：
# AGENT_GUARD_DOCS_DIR > .agent-governance.yml paths.docs > 默认 docs；
# AGENT_GUARD_CHANGE_ROOT / AGENT_GUARD_TEMPLATES_DIR 仍各自最高优先。
set -uo pipefail
created_dir=""; created_file=""

die() { printf 'new-change: %s\n' "$1" >&2; exit 2; }

# v3.62.0（CHG-080/REQ-1022）：NC-E10 拆分——NC-E10 只表「gate 二进制缺失」，
# NC-E11 表「check-confirm 执行失败（rc 非 0/1）」。批/独立两分支共用本函数，
# 两份文案收敛为单一来源，杜绝逐字漂移。
confirm_gate_run() { # $1 = change id; 输出 check-confirm 的 rc
  [[ -x "scripts/agent-gate" ]] || die "NC-E10: scripts/agent-gate not found — wave-2 confirmation gate moved into the gate (check-confirm, v3.55.0); run bootstrap --guard first"
  scripts/agent-gate check-confirm "$1"
}
die_check_confirm_failed() { # $1 = confirm_gate_rc
  die "NC-E11: check-confirm failed (rc=$1) — see scripts/agent-gate output above"
}

id="${1:-}"
[[ -n "$id" ]] || die "NC-E01: usage: scripts/new-change <change-id> --risk L0|L1|L2|L3 [--allow-unconfirmed]"
shift || true
risk=""
allow_unconfirmed=0
spec_delta=0
v5_layout=""
v5_flag=0
legacy_flag=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --risk)
      [[ $# -ge 2 && -n "${2:-}" ]] || die "NC-E02: --risk requires a value (L0|L1|L2|L3)"
      risk="$2"; shift 2 ;;
    --allow-unconfirmed)
      allow_unconfirmed=1; shift ;;
    --spec-delta)
      spec_delta=1; shift ;;
    --v5|--core-layout)
      v5_flag=1; shift ;;
    --legacy-layout)
      legacy_flag=1; shift ;;
    *) die "NC-E03: unknown argument '$1'" ;;
  esac
done
# REQ-1792：两种布局参数同时出现即拒——静默取后者会让"以为在用 v5"的调用生成 14 件。
[[ "$v5_flag" -eq 0 || "$legacy_flag" -eq 0 ]] || die "NC-E03: --v5/--core-layout and --legacy-layout are mutually exclusive (cannot combine; pick one layout)"
if [[ "$v5_flag" -eq 1 ]]; then v5_layout=1; elif [[ "$legacy_flag" -eq 1 ]]; then v5_layout=0; fi
[[ "$risk" =~ ^L[0-3]$ ]] || die "NC-E04: --risk L0|L1|L2|L3 required"
[[ "$spec_delta" -eq 0 || "$risk" =~ ^L[01]$ ]] || die "NC-E04: --spec-delta is only valid for L0/L1 (got $risk)"
[[ "$id" =~ ^[A-Za-z0-9][A-Za-z0-9_-]*$ ]] || die "NC-E05: invalid change id '$id' (start with [A-Za-z0-9], then alnum/_/-; no dots)"

_NC_SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
for _gp in "$_NC_SELF_DIR/lib-gov-paths.sh" "$_NC_SELF_DIR/../resources/templates/lib-gov-paths.sh"; do
  [[ -f "$_gp" ]] && { . "$_gp"; break; }
done
cfg_path() {
  if command -v gov_path_yml >/dev/null 2>&1; then
    local v; v=$(gov_path_yml ".agent-governance.yml" "$1")
    [[ -n "$v" ]] && printf '%s' "$v" || printf '%s' "$2"
  else
    printf '%s' "$2"
  fi
}
docs_dir="${AGENT_GUARD_DOCS_DIR:-$(cfg_path docs docs)}"
change_root="${AGENT_GUARD_CHANGE_ROOT:-$docs_dir/changes}"
tmpl_dir="${AGENT_GUARD_TEMPLATES_DIR:-$docs_dir/templates/entry}"
# FU-932 (CHG-045)：env/yml 把 TEMPLATES_DIR 指到 templates 根（缺 entry 层——目录存在
# 但没有入口模板件）时自动下探 entry/ 子目录并告警一行；仍找不到才 NC-E06——指错一层
# 不该直接死，更不该静默生成空骨架。探测锚=00-intent.md（八件之首）。
if [[ ! -s "$tmpl_dir/00-intent.md" && -s "$tmpl_dir/entry/00-intent.md" ]]; then
  echo "new-change: AGENT_GUARD_TEMPLATES_DIR 指向 ${tmpl_dir}，已自动改用 ${tmpl_dir}/entry" >&2
  tmpl_dir="$tmpl_dir/entry"
fi
[[ -d "$tmpl_dir" ]] || die "NC-E06: entry templates not found at $tmpl_dir (run bootstrap --core/--guard first; non-default docs root: set AGENT_GUARD_DOCS_DIR=<dir> or pin paths.docs in .agent-governance.yml and reinstall/upgrade)"
# v3.93.0 (CHG-130, REQ-1299): set -u only — an unchecked mkdir or redirect
# turned a permission/disk failure into "scaffolded" with a half-built directory.
write_fail() { # <path> — stop on a failed write (no partial state reported as created)
  # A dedicated directory created by THIS run is removed on failure; pre-existing
  # directories/files are never deleted (they may hold the author's work).
  [[ -n "${created_dir:-}" ]] && rm -rf "$created_dir" 2>/dev/null
  [[ -n "${created_file:-}" && -f "${created_file:-}" ]] && rm -f "$created_file" 2>/dev/null
  die "NC-E12: write failed: $1 — check permissions/free space (no artifacts were reported as created)"
}
[[ -d "$change_root" ]] || mkdir -p "$change_root" 2>/dev/null || write_fail "$change_root"

fill() { # <src> -> stdout with placeholders replaced
  local cuid sver=""
  case "$id" in
    CHG-[0-9]*) cuid="CHG-$(date -u +%Y%m%d)-${id#CHG-}" ;;
    *) cuid="$id-$(date -u +%Y%m%d)" ;;
  esac
  local _root; _root=$(git rev-parse --show-toplevel 2>/dev/null || printf '%s' "$_NC_SELF_DIR/..")
  for _svf in "$docs_dir/DEVELOPMENT_STANDARDS.md" "$_root/resources/DEVELOPMENT_STANDARDS.md" "$_root/SKILL.md"; do
    [[ -s "$_svf" ]] || continue
    sver=$(sed -nE 's/.*(规范版本：v|version:[[:space:]]*)([0-9]+\.[0-9]+\.[0-9]+).*/\2/p' "$_svf" 2>/dev/null | head -1)
    [[ -n "$sver" ]] && break
  done
  [[ -n "$sver" ]] || sver="${AGENT_GUARD_STANDARDS_VERSION:-}"
  [[ "$sver" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || sver="0.0.0"   # no anchor available: 0.0.0 = unknown (holistic stays armed, v5.0.1)
  sed -e "s/__CHANGE_ID__/$id/g" -e "s/__CHANGE_UID__/$cuid/g" \
      -e "s/__RISK__/$risk/g" -e "s/__DATE__/$(date -u +%Y-%m-%d)/g" \
      -e "s/__STANDARDS_VERSION__/$sver/g" \
      -e "s/__DISPATCH_CONTRACT__/v2/g" "$1"
}

# 沟通先行门两段式（v3.52.0 §2.17.2d）：wave1 = 入口三件；wave2 = 确认后五件
wave1_docs=(00-intent.md 00-governance.json 00.5-communication.md)
wave2_docs=(01-spec.md 02-code-impact-analysis.md 03-modification-plan.md 03.5-tasks.md 04-test-scripts.md)

# 确认检测下沉 gate（v3.55.0，CHG-068 REQ-1002）：check-confirm 子命令承载
# GATE-E83 语义单源（独立/批次锚点 scope+机校标记+L0-exclusive 声明+env 豁免），
# exit 0=确认在位 / 1=无确认（stderr reason）/ 2=错误。本脚本不再持有第二实现。

# 把一份骨架落入共享批次文件（存在即追加锚点节，不存在则建带头文件）
batch_put() { # <doc>
  local doc="$1"
  created_file=""
  if [[ ! -e "$batch/$doc" ]]; then
    created_file="$batch/$doc"
    if [[ "$doc" == 00-governance.json ]]; then
      # JSON 件无 markdown 头：读取器按行解析 JSON 对象，夹注释行即坏（fail-closed）
      fill "$tmpl_dir/$doc" > "$batch/$doc" || write_fail "$batch/$doc"
    else
      { printf '# BATCH-%s %s\n\n## %s\n\n' "$today" "$doc" "$id"; fill "$tmpl_dir/$doc"; } > "$batch/$doc" || write_fail "$batch/$doc"
    fi
  elif [[ "$doc" == 00-governance.json ]]; then
    fill "$tmpl_dir/$doc" >> "$batch/$doc" || write_fail "$batch/$doc"
  else
    { printf '\n## %s\n\n' "$id"; fill "$tmpl_dir/$doc"; } >> "$batch/$doc" || write_fail "$batch/$doc"
  fi
}

# REQ-1792：v5 是默认布局。显式 flag 最优先；yml 里显式 `layout: legacy` 是唯一的
# 回退声明；其余形态（无 layout 行 / 注释态 / layout: v5）一律按 v5 生成。
if [[ -z "$v5_layout" ]] && [[ -f ".agent-governance.yml" ]]; then
  if grep -qE '^[[:space:]]*layout:[[:space:]]*legacy([[:space:]#]|$)' ".agent-governance.yml" 2>/dev/null; then
    v5_layout=0
  elif grep -qE '^[[:space:]]*layout:[[:space:]]*v5([[:space:]#]|$)' ".agent-governance.yml" 2>/dev/null; then
    v5_layout=1
  fi
fi
[[ -n "$v5_layout" ]] || v5_layout=1
# v5 五核不含 spec-delta 件：v5 目录出现 spec-delta.md 会被 is_l1_spec_delta（缺 01-spec.md）
# 误判成 L1 spec-delta 形态——显式拒绝，绝不静默丢弃 --spec-delta 语义。
[[ "$spec_delta" -eq 0 || "$v5_layout" != "1" ]] || die "NC-E04: --spec-delta is not supported by the v5 core layout — re-run with --legacy-layout (or declare layout: legacy in .agent-governance.yml)"
if [[ "${v5_layout:-0}" == "1" ]]; then
  d="$change_root/$id"
  [[ ! -e "$d" ]] || die "NC-E08: $d already exists — open a new change id"
  mkdir -p "$d" 2>/dev/null || write_fail "$d"
  created_dir="$d"
  # REQ-1794：L2/L3 走 5 核全 5 件 + 00-governance.json（6 件，含交付件 05-delivery.md）。
  if [[ "$risk" == "L0" || "$risk" == "L1" ]]; then
    v5_docs=(00-governance.json 01-brief.md 03-verify.md rtvm.json)
  else
    v5_docs=(00-governance.json 01-brief.md 02-design.md 03-verify.md 04-review.md 05-delivery.md rtvm.json)
  fi
  for doc in "${v5_docs[@]}"; do
    if [[ -s "$tmpl_dir/$doc" ]]; then fill "$tmpl_dir/$doc" > "$d/$doc" || write_fail "$d/$doc"
    elif [[ "$doc" != rtvm.json ]]; then write_fail "$tmpl_dir/$doc"   # 缺模板即 fail-closed（REQ-1794 判据 3）；rtvm.json 走下方机器托管骨架
    fi
  done
  # rtvm.json 是机器托管件（与 00-governance.json 同类）：v5 的 01-brief RTVM 表无
  # 「验证状态」列，RTVM 状态唯一机器源=rtvm.json；无模板时写空行骨架，行由门禁工具补齐。
  [[ -s "$d/rtvm.json" ]] || printf '{"schema_version":1,"change_id":"%s","rows":[]}\n' "$id" > "$d/rtvm.json" || write_fail "$d/rtvm.json"
  echo "new-change: scaffolded v5 core layout (${v5_docs[*]}) in $d"
  exit 0
fi
today=$(date -u +%Y%m%d)
batch="$change_root/BATCH-$today"
if [[ "$spec_delta" -eq 1 ]]; then
  if [[ -d "$batch" && "${AGENT_GUARD_ALLOW_INDEPENDENT:-}" != "1" ]]; then
    if grep -qE "^##[[:space:]]+$id([[:space:]]|$)" "$batch/spec-delta.md" 2>/dev/null; then
      die "NC-E08: $batch/spec-delta.md already contains $id — open a new change id"
    fi
    batch_put 00-governance.json
    if [[ -s "$tmpl_dir/spec-delta.md" ]]; then
      batch_put spec-delta.md
    elif [[ ! -e "$batch/spec-delta.md" ]]; then
      { printf '# BATCH-%s spec-delta.md\n\n## %s\n\n## 目标\n- 待填\n\n## 改动范围与验证\n- 待填\n' "$today" "$id"; } > "$batch/spec-delta.md" || write_fail "$batch/spec-delta.md"
    else
      { printf '\n## %s\n\n## 目标\n- 待填\n\n## 改动范围与验证\n- 待填\n' "$id"; } >> "$batch/spec-delta.md" || write_fail "$batch/spec-delta.md"
    fi
    echo "new-change: batch-joined L1 spec-delta in $batch (## $id)"
    exit 0
  fi
  d="$change_root/$id"
  [[ ! -e "$d" ]] || die "NC-E08: $d already exists — open a new change id"
  mkdir -p "$d" 2>/dev/null || write_fail "$d"
  created_dir="$d"
  for doc in 00-governance.json spec-delta.md; do
    if [[ -s "$tmpl_dir/$doc" ]]; then
      fill "$tmpl_dir/$doc" > "$d/$doc" || write_fail "$d/$doc"
    elif [[ "$doc" == "spec-delta.md" ]]; then
      printf '# L1 Spec Delta：%s\n\n## 目标\n- 待填\n\n## 改动范围与验证\n- 待填\n' "$id" > "$d/$doc" || write_fail "$d/$doc"
    fi
  done
  if [[ "$id" != BATCH-* && "${AGENT_GUARD_ALLOW_INDEPENDENT:-}" != "1" ]]; then
    echo "new-change: NOTE — §1.1 当日首个 L0/L1 变更/缺陷（含 BUG-xxx）建议建批目录 BATCH-$today（例: scripts/new-change BATCH-$today --risk $risk --spec-delta）" >&2
  fi
  echo "new-change: scaffolded L1 spec-delta set in $d"
  exit 0
fi

use_batch=0
if [[ -d "$batch" ]]; then
  case "$risk" in
    L0|L1)
      if [[ "${AGENT_GUARD_ALLOW_INDEPENDENT:-}" == "1" ]]; then
        echo "new-change: AGENT_GUARD_ALLOW_INDEPENDENT=1 — dedicated dir; record the justification in 09「重要上下文」(standards §1.1)"
      else
        use_batch=1
      fi
      ;;
    *) echo "new-change: L2/L3 never join a batch (standards §1.1) — dedicated dir" ;;
  esac
elif [[ ( "$risk" == "L0" || "$risk" == "L1" ) && "$id" != BATCH-* && "${AGENT_GUARD_ALLOW_INDEPENDENT:-}" != "1" ]]; then
  echo "new-change: NOTE — §1.1 当日首个 L0/L1 变更/缺陷（含 BUG-xxx）建议直接建批目录 BATCH-$today（独立目录须在 begin 过 GATE-E86 或设 AGENT_GUARD_ALLOW_INDEPENDENT=1）" >&2
fi

if [[ "$use_batch" == 1 ]]; then
  if grep -qE "^##[[:space:]]+$id([[:space:]]|$)" "$batch/00-intent.md" 2>/dev/null; then
    # 已 wave1 的成员：仅当 wave2 有本成员缺失小节时才继续（否则重复脚手架）
    wave2_missing=()
    for doc in "${wave2_docs[@]}"; do
      grep -qE "^##[[:space:]]+$id([[:space:]]|$)" "$batch/$doc" 2>/dev/null || wave2_missing+=("$doc")
    done
    if [[ ${#wave2_missing[@]} -eq 0 ]]; then
      die "NC-E07: change $id is fully scaffolded in $batch — open a new change id (upgrading repo with pre-v3.52 members: hand-add the missing 00.5 anchor sections first)"
    fi
  else
    wave2_missing=("${wave2_docs[@]}")
    for doc in "${wave1_docs[@]}"; do
      batch_put "$doc"
    done
    scaffolded_wave1=1
    echo "new-change: batch-joined $batch (wave1 entry artifacts appended: ## $id)"
  fi
  if [[ ${#wave2_missing[@]} -gt 0 ]]; then
    confirm_gate_rc=0
    if [[ "$allow_unconfirmed" == 1 ]]; then
      echo "new-change: --allow-unconfirmed — register the justification in 09「重要上下文」(standards §2.17.2d)"
    else
      confirm_gate_run "$id" || confirm_gate_rc=$?
    fi
    if [[ "$allow_unconfirmed" == 1 || "$confirm_gate_rc" == 0 ]]; then
      for doc in "${wave2_missing[@]}"; do
        batch_put "$doc"
      done
      echo "new-change: wave2 scaffolded (${wave2_missing[*]})"
    elif [[ "$confirm_gate_rc" == 1 ]]; then
      if [[ "${scaffolded_wave1:-0}" == 1 ]]; then
        echo "new-change: wave2 withheld — record the user overall confirmation in $batch/00.5-communication.md (确认状态：已整体确认 or L0 single-line declaration, §2.17.2d), then re-run scripts/new-change $id --risk $risk" >&2
      else
        die "NC-E09: user-overall-confirmation not recorded in $batch/00.5-communication.md (## $id) — communication-first gate (standards §2.17.2d): present the round-1 communication, get overall confirmation, record it (确认状态：已整体确认 or L0 single-line declaration), then re-run scripts/new-change $id --risk $risk; --allow-unconfirmed is the explicit automation bypass; upgrading repo with pre-v3.52 batch members: hand-add the 00.5 anchor section to the shared file"
      fi
    else
      die_check_confirm_failed "$confirm_gate_rc"
    fi
  fi
  d="$batch"
else
  d="$change_root/$id"
  if [[ -e "$d" ]]; then
    # 已存在目录：全部 wave1+wave2 齐备 = 重复脚手架；否则补缺（wave2 仍过确认门）
    complete=1
    for doc in "${wave1_docs[@]}" "${wave2_docs[@]}"; do
      [[ -s "$d/$doc" ]] || { complete=0; break; }
    done
    [[ "$complete" == 1 ]] && die "NC-E08: $d already exists and is fully scaffolded — open a new change id (standards §2.15 rule 4)"
    for doc in "${wave1_docs[@]}"; do
      [[ -s "$d/$doc" ]] || { created_file="$d/$doc"; fill "$tmpl_dir/$doc" > "$d/$doc" || write_fail "$d/$doc"; created_file=""; }
    done
    wave2_missing=()
    for doc in "${wave2_docs[@]}"; do
      [[ -s "$d/$doc" ]] || wave2_missing+=("$doc")
    done
  else
    mkdir -p "$d" 2>/dev/null || write_fail "$d"
    created_dir="$d"
    for doc in "${wave1_docs[@]}"; do
      fill "$tmpl_dir/$doc" > "$d/$doc" || write_fail "$d/$doc"
    done
    wave2_missing=("${wave2_docs[@]}")
    scaffolded_wave1=1
    echo "new-change: scaffolded wave1 entry artifacts in $d"
  fi
  if [[ ${#wave2_missing[@]} -gt 0 ]]; then
    confirm_gate_rc=0
    if [[ "$allow_unconfirmed" == 1 ]]; then
      echo "new-change: --allow-unconfirmed — register the justification in 09「重要上下文」(standards §2.17.2d)"
    else
      confirm_gate_run "$id" || confirm_gate_rc=$?
    fi
    if [[ "$allow_unconfirmed" == 1 || "$confirm_gate_rc" == 0 ]]; then
      for doc in "${wave2_missing[@]}"; do
        created_file="$d/$doc"
        fill "$tmpl_dir/$doc" > "$d/$doc" || write_fail "$d/$doc"
        created_file=""
      done
      echo "new-change: wave2 scaffolded (${wave2_missing[*]})"
    elif [[ "$confirm_gate_rc" == 1 ]]; then
      if [[ "${scaffolded_wave1:-0}" == 1 ]]; then
        echo "new-change: wave2 withheld — record the user overall confirmation in $d/00.5-communication.md (确认状态：已整体确认 or L0 single-line declaration, §2.17.2d), then re-run scripts/new-change $id --risk $risk" >&2
      else
        die "NC-E09: user-overall-confirmation not recorded in $d/00.5-communication.md — communication-first gate (standards §2.17.2d): present the round-1 communication, get overall confirmation, record it (确认状态：已整体确认 or L0 single-line declaration), then re-run scripts/new-change $id --risk $risk; --allow-unconfirmed is the explicit automation bypass; upgrading repo with pre-v3.52 batch members: hand-add the 00.5 anchor section to the shared file"
      fi
    else
      die_check_confirm_failed "$confirm_gate_rc"
    fi
  fi
  # FU-933 (CHG-045)：不再自动脚手架 03.6-ui-spec.md——E92 已兜底「ui_change: true
  # 而 03.6 缺失」（gate staged/stop 拒），自动生成会让作者跳过十节规格设计
  #（§2.5 阶段 3 条 6，形状唯一权威=entry/03.6-ui-spec.md 模板）；需要时作者从
  # templates/entry/ 手动复制并填写，E92 红即提示。
  echo "new-change: scaffolded $d"
fi

cat <<'EOF'
next steps (gate begin refuses skeletons until they are filled):
  1. deep-dive first, then present the round-1 communication (00.5:
     findings/impact/risks/options>=2/test approach) and record the user
     overall confirmation in 00.5-communication.md (确认状态：已整体确认);
     L0 may use the single-line declaration instead (§2.17.2d);
  2. fill 00-intent.md (问题/预期结果/开放问题) and pick real owners in
     00-governance.json — PENDING placeholders are rejected by begin;
  3. fill 01-spec REQ- / 02 三维 / 03 DES-+选型 / 03.5 依赖+里程碑 / 04 TC-+SC-;
     ui_change: true 时另填条件件 03.6-ui-spec.md（IA/逐屏/四态/禁裸主键，§2.5 阶段 3）;
  4. run: scripts/agent-gate begin <change-id>
EOF
