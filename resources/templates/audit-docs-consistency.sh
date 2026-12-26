#!/usr/bin/env bash
# audit-docs-consistency.sh（通用层模板 —— 复制到目标仓库 tests/ 后使用）
#
# 【能力定位】跨文档一致性机器审计：规范要求"同一事实多处落点必须同步"
# （§3↔§4 同源声明、§1.2 编号顺序规则、门禁 4 双落点、§2.5 阶段 6 双登记），
# 此前只有 B 层人工核对。本脚本把这些一致性不变量固化为确定性断言，
# 与 agent-gate（单产物 A 层标记）互补——gate 管"单件合格"，本脚本管"多件互证"。
#
# 【审计范围】<docs>/DEVELOPMENT_STANDARDS.md + AGENTS.md + <docs>/bugfix-log.md + 产物目录。
# **产物目录按"不变量是否时间不变"分两类**（详见下方"审计单元"节，这是本文件的核心划分）：
#   G1 版本链：AGENTS.md 页脚版本 == 规范页脚版本（§2.16.4 第 6 条的机器化）
#   G2 编号体系：REQ/DES/TC/SC/CHG/CFG/DB/FU 连续递增、无跳号（§1.2 / 自检第 3 条）
#      —— 时间不变，故作用于 **功能目录 ∪ 变更目录**（`<change_root>/<变更号>/`）
#   G3 §3↔§4 同源：09-changelog 最新 CHG 归档清单标签与规范 §3 完全一致（§3 同源声明）
#   G4 bugfix 双登记互证：log 每条 BUG 有对应 CHG；每个 CHG 的 BUG 行已登记 log（§2.5 阶段 6）
#      —— **两个方向都遍历全树 09-changelog**（含 `<change_root>/<变更号>/` 深度 2，v3.21.0）
#   G5 RTVM 双落点：最新 CHG 追踪矩阵短引用中的 REQ 均已回填 01.5-rtvm-matrix（门禁 4；最新 CHG 无 REQ 引用时豁免建矩阵）
#   G6 §4 必填节完整：最新 CHG 含 追踪矩阵映射/现象/分析/根因/方案/测试结论/角色签署/ReAct/检查清单/未动项
#      —— G3/G5/G6 比对的是**当前规范版本**，故只作用于**活文档（功能目录）**：
#         冻结的变更目录按 §2.15 硬性规则 4 / §2.16.5「已闭合 CHG 禁止改写」不可回填，
#         事后按当前 §3/§4 判它们只会产出**永久无法清除的红**。变更轨由门禁在创建时兜住。
#   G7 变更批次自洽（v3.18.0；v3.19.0 修正判定方向）：<change_root>/BATCH-YYYYMMDD/ 的治理记录、
#      入口分节、风险等级、跨批次唯一性互相自证（§1.1 同天 L0/L1 合并）——批次把"一个变更
#      一套产物"放宽为"一套产物承载多个变更"，放宽的代价必须由机器盯住，否则批次会变成
#      绕过 A 层门禁的暗道。**判定一律从权威名单（00-governance.json 的 change_id）正向出发**，
#      不从 `## <标题>` 反向推断——后者分不清变更小节与结构小节（§2.16.2 的 `## Observation`）。
#   G8 缺陷六件套存在性（v3.28.0，CHG-071/BUG-040~055 复盘）：`<bugs_root>/BUG-*/` 凡起组
#      必须六件齐——此前六件套"刻意排除"出审计面、委托给门禁，而门禁只在变更轨 bug_ref
#      声明时校验，纯 bug 轨处置 16 组只写 01-diagnosis 亦无红灯。**委托必须落在会跑的
#      执法点上，否则就是循环踢皮球**：审计直接接管（存在性是时间不变量）。豁免 = 登记
#      `<bugs_root>/.gate-allowlist`（一行一 id，行尾注释写理由），登记组仍逐行点名可见。
#   G9 项目级总册存在与自证（v3.35.0，§1.3；v3.67.0 十三册）+ 功能目录表外 reviews/ 拦截（v3.37.1，§1.3 第 6 条）：
#      13 册在位/自证/评审成对/最新变更回填清单；功能目录（01-spec 或 01.5 信号）内出现
#      reviews/ 即红（FU-105：评审唯一落点=变更轨 07 + 总册 reviews/，表外默认禁止）
#   G11 UJ↔REQ 双向覆盖 / G12 五方证据（v3.67.0，§2.5 阶段 1/8）：仅 `ui_change: true`
#      的变更参与——缺 UJ-xxx 或 03.6-ui-spec.md 即红（G11）；07 缺「用户可用性验收」或
#      「建议人类走查（非阻塞）」行即红（G12）。非界面变更不参与（条件门，不追溯既往）。
#   G15 来源物映射闭合（v3.84.0 CHG-111，N2）：仅 01-spec「外部来源物」声明非未命中的变更参与
#   G16 未入账改动检测（v3.89.0 CHG-117，§2.17.2b 信号③）：本地仓 git status -uall 源码路径面，
#      无活跃变更且无当日缺陷组 → FAIL 点名；干净/非 git → 显式空转声明（--only-fail 不打印，
#      DES-1959）；排除面与 gate is_code_path 同表同源（三处互钉，见 G16 块注释）
#   G13 三维对照族（v3.68.0，CHG-043，§2.5 阶段 1/2/4/7/8）：G13a 事件流切分 / G13b 数据流
#      规格表 / G13c+G14d 拆除豁免登记簿 / G13d 否定测试抽查 / G13e 评审运行时走查 / G13f 逐 UJ
#      运行痕迹——执法点=agent-gate begin（E99/E100/E105/E106）与 stop（E101–E104/E107/E108），
#      触发面=01-spec origin_artifact/chain_change/ui_change 声明；未声明变更不参与（条件门，不追溯既往）。
#   G14 源对照族（v3.68.0，CHG-043）：G14a 原始锚点（白名单五源+hash 防腐）/ G14b 行为对等清单
#      （behavior-extract.sh 机械抽取，三态标注，遗漏/孤儿即停）/ G14c 剧本回放（源×运行交叉门，
#      裁判=原始工件）/ G14d 裁定显式（豁免不得传递）——机器核=agent-gate 三方对账；下游校验必须
#      至少一次直连原始批准工件，绕过全部中间转述（CHG-042 根因补丁）。
#   A20 变更目录溯源盖章互证（v3.28.0）：①同目录 ≥1 件已盖而其余未盖 = 盖章半途而废
#      （时间不变的不一致，CHG-071 实测 2/9）；②`standard_version >= v3.26.0` 的变更目录
#      必须全 `*.md` 盖章（其规范版本自身要求）。**不触发历史回填禁令**：不要求 v3.26 前
#      老目录补章——A20 只抓"半途"与"新版未执行"，不抓"时代如此"。
#   A21 缺陷六件套溯源盖章（v3.28.0）：六件套同用环境真值证据头（`stamp-provenance.sh
#      --bug` 写入，禁手写）；缺失组即回填清单——`--bug` 写入的是当下真值，不是伪造历史。
#
# 【"空转"必须显式声明】（v3.21.0）产物目录用**正信号**识别（见"审计单元"节），不用
#   "是 <docs>/ 的子目录"取全集。任一组的目录集合为空时，本脚本**打印一行 `VACUOUS SKIP`
#   明确告知那一组没有覆盖本仓库**，而不是静默跳过。**静默空转 = 假绿**，是本文件最该防的
#   失效模式：旧实现在 <docs>/ 存在任意非功能子目录（如 docs/changes、docs/review）时让
#   G2/G3/G5/G6 一条断言都不执行、也不打印任何行，操作者读到 "N passed" 会以为它们都过了。
#   实测：一个 01-spec.md 带 REQ 跳号的仓库**通过**了审计。**读到 "VACUOUS SKIP" 就必须
#   知道：那一组没有覆盖本仓库，不能当"通过"理解。**
#
# 【更新语义】文档修订（活文档类）与批次保留冲突时以规范 §2.15 为准；存量仓库首跑
# 可能大量失败——失败项即 §2.14 存量回填清单，逐项处置或在 §2.13.4 走例外留痕。
#
# 零依赖：bash 3.2+、grep、awk、sort、comm。macOS/Linux 均可。
#
# Usage: tests/audit-docs-consistency.sh [--only-fail] [--incremental] [--recent N] [--since <ref>] [repo_root]   # 默认当前仓库根
#   --only-fail（v3.23.0）：只打印 FAIL 行、skip/空转声明行与最终汇总，ok 行抑制——
#   存量历史缺口永久 FAIL 的仓库反复复跑时，不必每次全量重放所有 ok 行。
#   **skip / VACUOUS SKIP 行豁免抑制**（v3.21.0"空转必须显式声明"硬约束不被本 flag 绕过）。
#   FAIL 行、最终汇总行与 exit code 语义与默认模式完全一致；默认（无 flag）逐字节不变。
# 路径根（docs 等）由 <repo_root>/.agent-governance.yml 的 paths.* 决定；
# 未配置即用内置默认 docs/，行为与 v3.14.0 一致（v3.15.0）。
set -uo pipefail
case "${AGENT_GUARD_FORCE_OS:-$(uname -s 2>/dev/null || echo unknown)}" in
  MINGW*|MSYS*|CYGWIN*) export MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*' ;;
esac

ROOT=""
only_fail=0
since_ref=""
incremental=0
recent_n=3
fix_mode=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --only-fail) only_fail=1 ;;
    --fix) fix_mode=1 ;;
    --incremental) incremental=1 ;;
    --recent)
      [[ -n "${2:-}" && "${2:-}" =~ ^[0-9]+$ && "${2:-}" -ge 1 ]] \
        || { echo "audit: --recent requires a positive integer (usage: --recent N)" >&2; exit 2; }
      recent_n="$2"; incremental=1; shift ;;
    # v3.90.1 (CHG-123, P0-4): incremental audit. It NEVER silently narrows a
    # real audit: when the changed set misses this audit's subject files the run
    # is a declared no-op; when it touches them the FULL audit still runs.
    --since)
      since_ref="${2:-}"
      [[ -n "$since_ref" ]] || { echo "audit: --since requires a ref (usage: --since <ref>)" >&2; exit 2; }
      shift ;;
    *) ROOT="$1" ;;
  esac
  shift
done
ROOT="${ROOT:-$(pwd)}"
_ADC_SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
for _gp in "$_ADC_SELF_DIR/lib-gov-paths.sh" "$_ADC_SELF_DIR/../resources/templates/lib-gov-paths.sh" "${ROOT:-.}/scripts/lib-gov-paths.sh" "${ROOT:-.}/resources/templates/lib-gov-paths.sh"; do
  [[ -f "$_gp" ]] && { . "$_gp"; break; }
done
cfg_path() { # key default
  if command -v gov_path_yml >/dev/null 2>&1; then
    local v; v=$(gov_path_yml "$ROOT/.agent-governance.yml" "$1")
    [[ -n "$v" ]] && printf '%s' "$v" || printf '%s' "$2"
    return 0
  fi
  local k="$1" d="$2" v="" f="$ROOT/.agent-governance.yml"
  [[ -f "$f" ]] && v=$(awk -F: -v k="$k" '/^paths:[[:space:]]*$/{p=1;next} /^[^[:space:]#]/{p=0} (p||k!~"^(docs|scripts|tests|githooks)$")&&$1~"^[[:space:]]*"k"[[:space:]]*$"{sub(/#.*/,"",$2);gsub(/[[:space:]"\047\r]/,"",$2);print $2;exit}' "$f" 2>/dev/null)
  printf '%s' "${v:-$d}"
}
DOCS_DIR="${AGENT_GUARD_DOCS_DIR:-$(cfg_path docs docs)}"; DOCS_DIR="${DOCS_DIR%"${DOCS_DIR##*[!/]}"}"   # strip every trailing slash
SCRIPTS_DIR="${AGENT_GUARD_SCRIPTS_DIR:-$(cfg_path scripts scripts)}"; SCRIPTS_DIR="${SCRIPTS_DIR%"${SCRIPTS_DIR##*[!/]}"}"
TESTS_DIR="${AGENT_GUARD_TESTS_DIR:-$(cfg_path tests tests)}"; TESTS_DIR="${TESTS_DIR%"${TESTS_DIR##*[!/]}"}"

# v4.25 --fix auto-repair mode: stamp provenance & backfill P10-change-ledger.md
if [[ "$fix_mode" -eq 1 ]]; then
  _af=$( (cd "$ROOT" && git rev-parse --git-path agent-governance/active-change 2>/dev/null) || true )
  [[ -n "$_af" && "$_af" != /* ]] && _af="$ROOT/$_af"
  if [[ -s "$_af" ]]; then
    _cid=$(tr -d '[:space:]' < "$_af" 2>/dev/null || true)
    if [[ -n "$_cid" ]]; then
      if [[ -x "$ROOT/$SCRIPTS_DIR/stamp-provenance.sh" ]]; then
        ( cd "$ROOT" && "$SCRIPTS_DIR/stamp-provenance.sh" --all "$_cid" >/dev/null 2>&1 ) && echo "audit --fix: stamped provenance for $_cid"
      fi
      _cr="${AGENT_GUARD_CHANGE_ROOT:-$(cfg_path change_root "")}"; _cr="${_cr%"${_cr##*[!/]}"}"
      _dr="${AGENT_GUARD_DOCS_DIR:-$(cfg_path docs "")}"; _dr="${_dr%"${_dr##*[!/]}"}"
      _p10="${_dr:-${_cr:+${_cr%/changes}}}"
      _p10="${_p10:-docs}/project/P10-change-ledger.md"
      [[ "$_p10" == /* ]] || _p10="$ROOT/$_p10"
      [[ -s "$_p10" ]] || echo "audit --fix: ledger $_p10 not found — create it or fix paths.docs (no row appended)" >&2
      if [[ -s "$_p10" ]] && ! grep -qF "| $_cid |" "$_p10" 2>/dev/null; then
        printf '| %s | %s | auto-recorded | - |\n' "$_cid" "$(date -u +%Y-%m-%d 2>/dev/null || echo unknown)" >> "$_p10" 2>/dev/null && echo "audit --fix: appended $_cid to P10-change-ledger.md"
      fi
    fi
  fi
fi

if [[ -n "$since_ref" ]]; then
  # An unresolvable ref must never read as "nothing changed" (review CHG-123 #3).
  if ! (cd "$ROOT" && git rev-parse --verify -q "$since_ref^{commit}" >/dev/null 2>&1); then
    echo "audit: --since ref '$since_ref' does not resolve — fix the ref, or omit the flag for a full audit" >&2
    exit 2
  fi
  _changed=$( (cd "$ROOT" && { git diff --name-only "$since_ref"; git ls-files --others --exclude-standard; }) 2>/dev/null || true )
  if [[ -z "$_changed" ]]; then
    echo "since: no changed files (tracked or untracked) vs $since_ref — nothing to audit (declared no-op)"
    exit 0
  fi
  _subject_hit=$(printf '%s\n' "$_changed" | grep -cE "^(README|SKILL|AGENTS\.md|${DOCS_DIR}/(DEVELOPMENT_STANDARDS|STANDARDS_CHANGELOG|METHODOLOGY|STAGE_PLAYBOOK|CLAUSE_REGISTRY|bugfix-log)\.md|resources/|${SCRIPTS_DIR}/|${TESTS_DIR}/(run-tests|audit)|\.agent-governance\.yml)" || true)
  if [[ "$_subject_hit" -eq 0 ]]; then
    echo "since: $(printf '%s\n' "$_changed" | grep -c . ) changed file(s) vs $since_ref, none in this audit's subject (README/SKILL/resources/scripts/tests/yml) — declared no-op"
    echo "since-uncovered: whole-repo sweeps (G-group inventory) were NOT run — use the full audit before release"
    exit 0
  fi
  echo "since: $_subject_hit subject file(s) changed vs $since_ref — running the full audit (incremental narrowing is never silent)"
fi

DOCS="$ROOT/$DOCS_DIR"
STD="${AGENT_GUARD_STD_FILE:-$DOCS/DEVELOPMENT_STANDARDS.md}"
AGENTS="$ROOT/AGENTS.md"
# 源仓模式（v3.86.0）：本仓的规范正文只以 resources/ 形式发布，docs/ 是 gitignore 的
# 私有台账且没有 DEVELOPMENT_STANDARDS.md。旧逻辑因此整脚本 SKIP——源仓自己的台账
# 审计从未执行过（假绿）。规范缺失而 resources/ 副本在位时，用发布副本做法，并把
# AGENTS 切到随版本维护的模板副本（根 AGENTS.md 是刻意保留的指针，不含版本页脚）。
if [[ ! -f "$STD" && -f "$ROOT/resources/DEVELOPMENT_STANDARDS.md" ]]; then
  STD="$ROOT/resources/DEVELOPMENT_STANDARDS.md"
  if ! grep -q '规范版本：v' "$AGENTS" 2>/dev/null; then
    AGENTS="$ROOT/resources/AGENTS.md"
  fi
fi
BFLOG="$DOCS/bugfix-log.md"
# 变更根（v3.18.0 批次审计用）：默认 = <docs>/changes，与门禁同一套解析规则。
CHANGE_DIR="${AGENT_GUARD_CHANGE_ROOT:-$(cfg_path change_root "$DOCS_DIR/changes")}"; CHANGE_DIR="${CHANGE_DIR%"${CHANGE_DIR##*[!/]}"}"   # strip every trailing slash
CHANGES="$ROOT/$CHANGE_DIR"
BUGS_DIR="${AGENT_GUARD_BUGS_ROOT:-$(cfg_path bugs_root "$DOCS_DIR/bugs")}"; BUGS_DIR="${BUGS_DIR%"${BUGS_DIR##*[!/]}"}"   # strip every trailing slash

# v4.6.0 (CHG-151, REQ-1411): --incremental narrows change-dir historical sweeps
# to (active change + recent N change dirs) and ALWAYS announces the scope
# explicitly (never silent narrowing); living docs (G4/G8/G9/G10/G16/A21) stay full.
INC_ALLOWED_NL=""
if [[ "$incremental" -eq 1 && -d "$CHANGES" ]]; then
  inc_active=""
  inc_af=$( (cd "$ROOT" && git rev-parse --git-path agent-governance/active-change 2>/dev/null) || true )
  case "$inc_af" in
    "") inc_af="" ;;
    /*) ;;
    *) inc_af="$ROOT/$inc_af" ;;
  esac
  [[ -n "$inc_af" && -s "$inc_af" ]] && inc_active=$(tr -d '[:space:]' < "$inc_af" 2>/dev/null || true)
  inc_total=$(find "$CHANGES" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | wc -l | tr -d ' ')
  inc_list=""
  [[ -n "$inc_active" && -d "$CHANGES/$inc_active" ]] && inc_list="${inc_active}"$'\n'
  while IFS= read -r _rd; do
    [[ -n "$_rd" ]] || continue
    _rd_b=$(basename "${_rd%/}")
    case $'\n'"$inc_list" in
      *$'\n'"$_rd_b"$'\n'*) ;;
      *) inc_list="${inc_list}${_rd_b}"$'\n' ;;
    esac
  done < <(ls -1dt "$CHANGES"/*/ 2>/dev/null | head -n "$recent_n")
  INC_ALLOWED_NL="$inc_list"
  inc_cnt=$(printf '%s' "$INC_ALLOWED_NL" | grep -c . || true)
  echo "incremental: audited ${inc_cnt}/${inc_total} change dir(s) (active + recent ${recent_n}); run without --incremental for full sweep"
fi
inc_dir_allowed() { # <dir>
  [[ "$incremental" -eq 1 ]] || return 0
  case "$1" in
    "$CHANGES"/*)
      local _b; _b=$(basename "$1")
      case $'\n'"$INC_ALLOWED_NL" in
        *$'\n'"$_b"$'\n'*) return 0 ;;
        *) return 1 ;;
      esac ;;
    *) return 0 ;;
  esac
}

pass=0
fail=0
failed_names=()

report() { # name expected actual
  local name="$1" expected="$2" actual="$3"
  if [[ "$expected" == "$actual" ]]; then
    pass=$(( pass + 1 ))
    # --only-fail（v3.23.0）：ok 行抑制，但 skip / VACUOUS SKIP 类行豁免——
    # 空转声明（v3.21.0）属于"读到它不能当通过"的正信号，吞掉它就是假绿复活。
    if [[ "$only_fail" -eq 1 ]] && [[ "$name" != *SKIP* && "$name" != *skip* ]]; then
      return 0
    fi
    printf 'ok   %s\n' "$name"
  else
    fail=$(( fail + 1 ))
    failed_names+=("$name")
    printf 'FAIL %s (expected %s, got %s)\n' "$name" "$expected" "$actual" >&2
  fi
}

at_least() { # name min actual_count
  if [[ "$3" -ge "$2" ]]; then report "$1" ok ok; else report "$1" ">=$2" "$3"; fi
}

[[ -f "$STD" ]] || { echo "SKIP: $STD 不存在（本仓库未接入 dev-standards-bootstrap）"; exit 0; }

# ---------- G1 版本链 ----------
SV=$(grep -oE '规范版本：v[0-9.]+' "$STD" | head -1 | grep -oE '[0-9.]+')
AV=$(grep -oE '规范版本：v[0-9.]+' "$AGENTS" 2>/dev/null | head -1 | grep -oE '[0-9.]+' || echo "")
report "G1 AGENTS.md footer version == standards footer version" "$SV" "$AV"

# ---------- 规范 §3 清单标签（按章节标题锚定 fence，防序号法空转） ----------
S3TMP=$(mktemp)
awk '/^## 3\. 变更执行全流程检查清单/{w=1} w && /^```markdown$/{f=1; w=0; next} f==1{ if(/^```$/){exit} print }' "$STD" \
  | grep -oE '【[^】]+】' | sort > "$S3TMP"

# ---------- G2 编号体系：连续、无跳号 ----------
# 说明：重号（同一编号重复定义）无法在纯文本层面与"引用"可靠区分（TC/REQ 被下游
# 文档合法多次引用），故本脚本只做机器可验的连续性核查；重号核查留 §1.2 编号顺序
# 核对表（B 层/人工）。
#
# 【v3.21.0 两处修正——旧实现对本仓真实产物误报 695 处"缺号"】
#
# ① **只数"定义式"出现，不数"引用"**。旧实现 grep 全文件的 `PREFIX-N`，把正文里的
#    引用也算成编号。实测（本仓 16 个变更目录的 01-spec.md）：
#      · CHG-006 定义 `REQ-033`~`REQ-041`（连续 9 个），但正文引用"`REQ-024`~`REQ-032`"
#        （依赖项/需求变更说明）→ 编号集合被撑到 24..41 → 区间内凭空多出 8 个"缺号"；
#      · CHG-002 定义 `REQ-002`~`REQ-013`，但首行写"REQ 从 `REQ-002` 起（CHG-001 已用
#        `REQ-002`~`REQ-008`）"→ 集合变成 {2,7,8..13} → 报 6 个"缺号"。
#    定义式形状 = 行首是标题（`#`~`######`）/ 表格首列（`| `）/ 列表项（`- `），紧跟
#    `PREFIX-N`；引用（出现在句中、第二列起）不再计入。**实测：全仓 61 个产物文件
#    （16 REQ + 15 DES + 16 TC + 14 SC）用定义式规则误报 0 处。**
#    **v3.86.0 移除"裸行首编号"形态**：段首 `CHG-046 遗留…` 是引用句，不是定义；
#    旧正则把它当定义，令 CHG-093 的 09 凭空出现 46..93 的 47 个"缺号"（源仓实测）。
#    变更定义的唯一合法形状是标题（`### CHG-xxx`），裸行首一律按引用处理。
#
# ② **区间基线是文件自身的 min，不是 1**。旧实现 `seq 1 "$max"` 假定被审文件独占
#    从 1 开始的整个编号空间，而 §1.2 的编号空间是**全仓全局**的：任何不始于 1 的
#    文件都被判"1..max 全是缺号"。本仓 CHG-016 的 01-spec.md 定义 080~083 连续，
#    却报 79 个缺号。改为 `seq "$min" "$max"`——只要求"文件自己定义的号段无空洞"，
#    这才是"跳号"的正确语义（REQ-002 与 REQ-004 同现而缺 003 = 真跳号，仍被抓）。
#
# 两处修正缺一不可：只改 ② 仍有引用污染（CHG-006 报 8），只改 ① 仍被 1..max 判死
# （CHG-003 定义 14..18 报 13 个缺号）。
DEF_RE() { # <prefix> -> 定义式编号行的正则
  printf '^#{1,6}[[:space:]]*%s-[0-9]+|^\\|[[:space:]]*`?%s-[0-9]+`?[[:space:]]*\\||^-[[:space:]]*`?%s-[0-9]+' "$1" "$1" "$1"
}

# G2 历史豁免（v3.86.0）：编号不变量是时间不变的，但**已冻结台账**里存在两类
# 无法回填的事实——(a) 编号空间全局分配留下的未使用号（§1.2 视之为跳号，但补号
# 等于伪造历史）；(b) 台账表格/“既有”清单被定义式启发式误读为定义。两类都只能
# 显式登记，不能改历史。豁免写 `<change_root>/.gate-allowlist`：
#   G2 <目录名> <前缀> <理由>
# 登记项仍逐条打印（allowlisted legacy），不静默吞掉；未登记即照常红。
g2_allowed() { # <dir> <prefix>
  local wl
  for wl in "$CHANGES/.gate-allowlist" "$DOCS/.gate-allowlist"; do
    [[ -f "$wl" ]] || continue
    awk -v d="$(basename "$1")" -v p="$2" \
      '$1=="G2" && $2==d && $3==p {found=1} END{exit !found}' "$wl" && return 0
  done
  return 1
}

check_seq() { # feature_dir prefix file_path label
  local dir="$1" prefix="$2" glob="$3" label="$4"
  local res min max missing
  # v4.5.0 (CHG-149, REQ-1392): single-awk pass replaces 6-process grep/sort/uniq/head/tail pipeline.
  res=$(awk -v p="$prefix" '
    BEGIN {
      re1 = "^#{1,6}[ \t]*" p "-[0-9]+"
      re2 = "^\\|[ \t]*`?" p "-[0-9]+`?[ \t]*\\|"
      re3 = "^-[ \t]*`?" p "-[0-9]+"
      mn = -1; mx = -1; cnt = 0
    }
    $0 ~ re1 || $0 ~ re2 || $0 ~ re3 {
      if (match($0, p "-[0-9]+")) {
        s = substr($0, RSTART + length(p) + 1, RLENGTH - length(p) - 1)
        n = s + 0
        if (!(n in seen)) {
          seen[n] = 1
          cnt++
          if (mn < 0 || n < mn) mn = n
          if (n > mx) mx = n
        }
      }
    }
    END {
      if (cnt == 0) print "EMPTY"
      else print mn, mx, (mx - mn + 1 - cnt)
    }
  ' "$glob" 2>/dev/null || echo "EMPTY")
  [[ -z "$res" || "$res" == "EMPTY" ]] && { report "$label (no numbers, skip)" ok ok; return; }
  read -r min max missing <<< "$res"
  if [[ "$max" -le 9999 ]]; then
    if [[ "$missing" -gt 0 ]] && g2_allowed "$dir" "$prefix"; then
      echo "     G2 allowlisted legacy: $(basename "$dir") $prefix — ${min}..${max} has $missing gap(s)"
      report "$label allowlisted legacy (counted, not hidden)" ok ok
      return
    fi
    report "$label continuous ${min}..${max} (no gaps)" 0 "$missing"
  else
    report "$label continuity (max=${max} skip)" ok ok
  fi
}

# ---------- 审计目录识别（v3.21.0） ----------
# 用**正信号**识别，不按"是 docs/ 的子目录"取全集：`docs/changes`、`docs/bugs`、
# `docs/review` 都是子目录，但 `docs/changes` 自己不是产物目录（它的**子目录**才是）。
# 旧实现取全集，于是只要 docs/ 下存在任意一个子目录，"没有产物目录"的空转分支就不
# 触发，G2/G3/G5/G6 **一条断言都不执行、也不打印任何行**——操作者读到 "4 passed" 会
# 以为它们都过了。实测（v3.21.0）：一个 `01-spec.md` 里带 REQ 跳号的仓库**通过**了
# 审计（假绿），同时 G4 因为找不到 `docs/changes/09-changelog.md` 误报**假红**。
# 正信号与门禁 `check_delivery_doc` 的"看起来像功能目录"判据同源（CHG-004 为修同族
# 假绿而引入：裸 `<docs>/*/` glob 会让任意占位文件永久放行）。
#
# 规范 §2.17「产物目录双轨约定」：`docs/<feature>/` 是功能级长期文档（05/06/07/09、
# 01.5 矩阵、06.5 等）的权威落点；`docs/changes/<变更号>/` 是变更管线产物（管线入口件
# 与门禁必检 8 件）的落点。
#
# 【审计单元按"不变量对冻结历史的适用性"分两类，这是本文件最核心的划分】
#
#   · **G2 编号连续性 → 功能目录 ∪ 变更目录**。这条不变量是**时间不变**的：`REQ-002`
#     与 `REQ-004` 同现而缺 `003`，在写下那天就是错的，今天仍是错的，与"当时规范怎么写"
#     无关。所以对两轨都成立、都该查。**这是本次修复的靶心**：旧实现只取功能目录，于是
#     `docs/changes/<CHG>/` 布局的仓库里 G2 一条断言都不执行、也不打印任何行，一个
#     01-spec.md 带 REQ 跳号的仓库**通过**了审计（假绿）。
#
#   · **G3/G5/G6 → 只取功能目录（活文档）**。这三组是拿**当前规范版本**去比对：G3 比
#     §3 归档清单标签、G6 比 §4 必填节、G5 比 01.5 矩阵回填。而 §2.15 硬性规则 4 与
#     §2.16.5「已闭合 CHG 禁止改写，勘误/补充一律新开一组变更文档」**明令历史变更目录
#     不可回填**——拿今天的 §3 去判 CHG-002 的归档清单，是**时代错置**：它只会产出
#     **永久无法清除的红**（本仓实测：CHG-002/CHG-005/CHG-007 共 4 条，且按规范不许改）。
#     永久红比漏报更坏：它训练操作者忽略审计。变更轨的这三类一致性由**门禁在创建时**
#     （`begin`/`staged`/`ci`/`stop`，那时产物还可修）承担，不由事后审计承担。
#     功能目录的 09-changelog 是**活文档**（累积 CHG，最新一条即当前变更）→ 可行动。
#
# 「变更目录」按**结构**判定（直接位于 `<change_root>/` 下一层），不按目录名猜——
# 变更号允许自定义形状（含 `BUG-<UTC 时间戳>` 等事故重入号），名字判据不可靠。
looks_like_audit_dir() { # <dir> -> 0 当且仅当它承载变更/功能产物
  [[ -f "$1/01-spec.md" || -f "$1/01.5-rtvm-matrix.md" || -f "$1/09-changelog.md" ]]
}

# 正信号 = 承载 01-spec / 01.5 矩阵 / 09-changelog 之一；`docs/bugs/<BUG-xxx>/` 的六件套
# 不命中本信号——v3.28.0 起其**存在性与盖章**由 G8 / A21 直接审计（不再"刻意排除"后
# 委托给可能不跑的门禁），其编号/§3/§4 同源类一致性仍归门禁与 B 层 Review。
# sort -u 去重：change_root 配成 docs 根时两路枚举会重叠。
audit_dirs=""   # G2：功能目录 ∪ 变更目录
g36_dirs=""     # G3/G5/G6：仅活文档（不在 <change_root>/ 下的产物目录）
for base in "$DOCS" "$CHANGES"; do
  while IFS= read -r d; do
    [[ -n "$d" ]] || continue
    inc_dir_allowed "$d" || continue
    looks_like_audit_dir "$d" || continue
    audit_dirs="$audit_dirs$d"$'\n'
    # 变更根下的目录 = 冻结历史 → 不进 G3/G5/G6。
    case "$d" in "$CHANGES"/*) ;; *) g36_dirs="$g36_dirs$d"$'\n' ;; esac
  done <<< "$(find "$base" -mindepth 1 -maxdepth 1 -type d 2>/dev/null || true)"
done
audit_dirs=$(printf '%s' "$audit_dirs" | sort -u)
g36_dirs=$(printf '%s' "$g36_dirs" | sort -u)

if [[ -z "$audit_dirs" ]]; then
  # **显式声明"这些组没跑"**。静默空转 = 假绿，是本文件最该防的失效模式：旧实现只在
  # `<docs>/` 连一个子目录都没有时才打这一行，而 `docs/changes`、`docs/bugs`、
  # `docs/review` 都算"子目录"——它们一存在，G2/G3/G5/G6 就**一条断言都不执行、也不打
  # 任何行**，操作者读到 "4 passed" 会以为这几组都过了。实测：一个 01-spec.md 带 REQ
  # 跳号的仓库**通过**了审计。此行故意写得啰嗦：它不是"通过"，是"未覆盖"。
  report "G2 VACUOUS SKIP — no artifact dir under $DOCS_DIR/ or $CHANGE_DIR/, so G2 did NOT run (do NOT read this as a pass)" ok ok
else
  # v4.6.0 (CHG-151, REQ-1410): batch single-awk scan across all existing files
  # in $audit_dirs to avoid ~900 per-file awk process spawns while preserving exact labels/order.
  g2_tsv=$(mktemp)
  g2_req=$(mktemp)
  g2_files=()
  while IFS= read -r d; do
    [[ -n "$d" ]] || continue
    fname=$(basename "$d")
    for _pair in \
      "01-spec.md:REQ" \
      "03-modification-plan.md:DES" \
      "04-test-scripts.md:TC" \
      "04-test-scripts.md:SC" \
      "09-changelog.md:CHG" \
      "06.5-deployment-config.md:CFG" \
      "06.5-deployment-config.md:DB" \
      "06-delivery-summary.md:FU"; do
      _gf="${_pair%%:*}"; _gp="${_pair#*:}"
      if [[ -f "$d/$_gf" ]]; then
        printf '%s\t%s\t%s\t%s\n' "$d/$_gf" "$_gp" "$fname" "G2 $_gp numbering in $fname" >> "$g2_req"
        g2_files+=("$d/$_gf")
      fi
    done
  done <<< "$audit_dirs"
  if [[ ${#g2_files[@]} -gt 0 ]]; then
    _wl_args=()
    for _wlp in "$CHANGES/.gate-allowlist" "$DOCS/.gate-allowlist"; do
      [[ -f "$_wlp" ]] && _wl_args+=("$_wlp")
    done
    awk -v reqf="$g2_req" '
      function check_pfx(f, p,   s, n, key) {
        if ($0 ~ ("^#{1,6}[ \t]*" p "-[0-9]+") || $0 ~ ("^\\|[ \t]*`?" p "-[0-9]+`?[ \t]*\\|") || $0 ~ ("^-[ \t]*`?" p "-[0-9]+")) {
          if (match($0, p "-[0-9]+")) {
            s = substr($0, RSTART + length(p) + 1, RLENGTH - length(p) - 1)
            n = s + 0
            key = f SUBSEP p
            if (!(key SUBSEP n in seen)) {
              seen[key SUBSEP n] = 1
              cnt[key]++
              if (!(key in mn) || n < mn[key]) mn[key] = n
              if (!(key in mx) || n > mx[key]) mx[key] = n
            }
          }
        }
      }
      FILENAME == reqf {
        rcnt++
        split($0, _rf, "\t")
        r_file[rcnt] = _rf[1]; r_pfx[rcnt] = _rf[2]; r_dir[rcnt] = _rf[3]; r_lbl[rcnt] = _rf[4]
        want[_rf[1]] = 1
        next
      }
      !(FILENAME in want) {
        if ($1 == "G2" && $2 != "" && $3 != "") wl[$2 SUBSEP $3] = 1
        next
      }
      {
        fn = FILENAME
        b = fn; sub(/^.*\//, "", b)
        if (b == "01-spec.md") check_pfx(fn, "REQ")
        else if (b == "03-modification-plan.md") check_pfx(fn, "DES")
        else if (b == "04-test-scripts.md") { check_pfx(fn, "TC"); check_pfx(fn, "SC") }
        else if (b == "09-changelog.md") check_pfx(fn, "CHG")
        else if (b == "06.5-deployment-config.md") { check_pfx(fn, "CFG"); check_pfx(fn, "DB") }
        else if (b == "06-delivery-summary.md") check_pfx(fn, "FU")
      }
      END {
        for (i = 1; i <= rcnt; i++) {
          f = r_file[i]; p = r_pfx[i]; dn = r_dir[i]; lbl = r_lbl[i]
          k = f SUBSEP p
          if ((cnt[k] + 0) == 0) {
            printf "EMPTY\t%s\t%s\t%s\t0\t0\t0\n", dn, p, lbl
          } else {
            miss = mx[k] - mn[k] + 1 - cnt[k]
            alw = ((miss > 0 && mx[k] <= 9999 && ((dn SUBSEP p) in wl)) ? 1 : 0)
            printf "VAL\t%s\t%s\t%s\t%d\t%d\t%d\t%d\n", dn, p, lbl, mn[k], mx[k], miss, alw
          }
        }
      }
    ' "$g2_req" ${_wl_args[@]+"${_wl_args[@]}"} "${g2_files[@]}" > "$g2_tsv" 2>/dev/null || true
    while IFS=$'\t' read -r kind dn pfx lbl min max missing alw; do
      if [[ "$kind" == "EMPTY" ]]; then
        report "$lbl (no numbers, skip)" ok ok
      elif [[ "$max" -le 9999 ]]; then
        if [[ "$alw" == "1" ]]; then
          echo "     G2 allowlisted legacy: $dn $pfx — ${min}..${max} has $missing gap(s)"
          report "$lbl allowlisted legacy (counted, not hidden)" ok ok
        else
          report "$lbl continuous ${min}..${max} (no gaps)" 0 "$missing"
        fi
      else
        report "$lbl continuity (max=${max} skip)" ok ok
      fi
    done < "$g2_tsv"
  fi
  rm -f "$g2_tsv" "$g2_req"
fi

# G2b 变更身份全局唯一（v3.86.0，CHG-113）：短号 CHG-NNN 允许在历史批次/独立目录
# 出现“同号不同变更”的既有事实（源仓 CHG-043~046 实测），但 §1.2 的“不重号”语义
# 要求每个**变更实例**有唯一身份。新变更在 00-governance.json 声明日期限定的
# change_uid；历史实例由别名表登记（一行：短号<TAB>change_uid<TAB>说明）。两条断言：
#   ① 非空 change_uid 不得重复；② 短号若在多份治理记录中出现，别名表必须给出 ≥2 个
#      不同 change_uid（只登记一个 = 没解释清哪个是哪个，仍红）。
# 目标仓无重号时两条均自然通过；别名表是源层可选文件（不随 Skill 下发）。
if [[ -d "$CHANGES" ]]; then
  g2_uid_rows=$(find "$CHANGES" -name '00-governance.json' -type f -exec \
    grep -hoE '"change_uid"[[:space:]]*:[[:space:]]*"[^"]+"' {} \; 2>/dev/null \
    | sed -E 's/.*"([^"]+)"$/\1/' || true)
  g2_uid_dup=$(printf '%s\n' "$g2_uid_rows" | grep -v '^$' | sort | uniq -d | wc -l | tr -d ' ')
  report "G2b change_uid values are globally unique (v3.86.0)" 0 "$g2_uid_dup"
  g2_id_rows=$(find "$CHANGES" -name '00-governance.json' -type f -exec \
    grep -hoE '"change_id"[[:space:]]*:[[:space:]]*"CHG-[0-9]+"' {} \; 2>/dev/null \
    | sed -E 's/.*"(CHG-[0-9]+)"$/\1/' || true)
  g2_id_dups=$(printf '%s\n' "$g2_id_rows" | grep -v '^$' | sort | uniq -d || true)
  g2_alias_bad=0
  if [[ -n "$g2_id_dups" ]]; then
    g2_alias="${AGENT_GUARD_CHANGE_ID_ALIASES:-$ROOT/tests/change-id-aliases.tsv}"
    while IFS= read -r dup_id; do
      [[ -n "$dup_id" ]] || continue
      n_alias=0
      [[ -f "$g2_alias" ]] && n_alias=$(awk -F'\t' -v id="$dup_id" '$1==id && $2!="" {print $2}' "$g2_alias" | sort -u | wc -l | tr -d ' ')
      if [[ "$n_alias" -lt 2 ]]; then
        g2_alias_bad=$((g2_alias_bad+1)); echo "     G2b short id reused without a two-entry alias: $dup_id (found $n_alias)"
      fi
    done <<< "$g2_id_dups"
  fi
  report "G2b reused short ids carry a two-entry alias (v3.86.0)" 0 "$g2_alias_bad"
else
  report "G2b VACUOUS SKIP — no change root, so G2b did NOT run" ok ok
fi

# G3/G5/G6 的空转声明（与 G2 分开声明：两组的覆盖面不同，合并成一句会让操作者
# 误判"哪几组没跑"）。只落变更目录的仓库会命中这一行——那是**设计如此**（见上方划分），
# 不是缺陷，但必须让操作者知道这三组没覆盖本仓库。
if [[ -z "$g36_dirs" ]]; then
  report "G3/G5/G6 VACUOUS SKIP — no living-doc dir (feature dir) outside $CHANGE_DIR/; these groups did NOT run (by design: frozen change dirs are the gate's job, see header)" ok ok
fi

# ---------- G3 §3↔§4 同源 + G5 RTVM + G6 必填节（逐活文档目录的 09-changelog 最新 CHG） ----------
# 迭代 **$g36_dirs**（活文档），不是 $audit_dirs：见上方"审计单元分两类"——拿当前 §3/§4
# 判冻结的变更目录是时代错置。
while IFS= read -r c; do
  chg="$c/09-changelog.md"
  [[ -f "$chg" ]] || continue
  fname=$(basename "$c")
  CHG_BLOCK=$(mktemp)
  awk 'BEGIN{f=0} f==1 && /^## /{exit} /^## /{f=1} f==1{print}' "$chg" > "$CHG_BLOCK"
  # G6 §4 必填节
  for sec in "#### 追踪矩阵映射" "#### 现象" "#### 分析" "#### 根因" "#### 方案" "#### 测试脚本与结论" "#### 角色签署与独立性" "#### 执行记录（ReAct" "#### 变更执行检查清单" "#### 未动项"; do
    grep -q "$sec" "$CHG_BLOCK" && report "G6 $fname latest CHG has '$sec'" ok ok \
      || report "G6 $fname latest CHG has '$sec'" ok missing
  done
  # G3 归档清单标签同源
  L4TMP=$(mktemp)
  awk '/^#### 变更执行检查清单/{f=1; next} f==1 && /^#### /{exit} f==1{print}' "$CHG_BLOCK" \
    | grep -oE '【[^】]+】' | sort > "$L4TMP"
  if diff -q "$S3TMP" "$L4TMP" >/dev/null 2>&1; then
    report "G3 $fname archived checklist labels == standards §3" ok ok
  else
    report "G3 $fname archived checklist labels == standards §3" ok diff
  fi
  n3=$(wc -l < "$L4TMP" | tr -d ' ')
  report "G3 $fname archived checklist non-empty (防恒真空转)" 1 "$([[ "$n3" -gt 0 ]] && echo 1 || echo 0)"
  rm -f "$L4TMP"
  # G5 RTVM 短引用 ⊆ 01.5 矩阵（门禁 4：只改 changelog 不回填矩阵视为未闭环）。
  # §2.17：该矩阵**单落点于功能目录**（不双落变更目录），而本循环的审计单元正是功能
  # 目录（活文档）→ 就地取即正确，不需要全树兜底。**若这里改成"全树任意矩阵"兜底，
  # 会掩盖"矩阵被放错落点"这一真实问题**——那正是 G5 想抓的分叉。
  if [[ -f "$c/01.5-rtvm-matrix.md" ]]; then
    unreached=0
    for r in $(grep -oE 'REQ-[0-9]+' "$CHG_BLOCK" | sort -u); do
      grep -qE "^\| \`?${r}\`?" "$c/01.5-rtvm-matrix.md" || unreached=$(( unreached + 1 ))
    done
    report "G5 $fname CHG REQ rows all backfilled in 01.5 matrix" 0 "$unreached"
    # v3.42.0 (REQ-956): G5 second assertion — the matrix's REQ set must be a
    # subset of the feature's own 01-spec definitions (single-source upstream,
    # FU-106③). 01-spec absent → exempt (aligned with the fail-open ladder).
    if [[ -f "$c/01-spec.md" ]]; then
      undefined=0
      for r in $(grep -oE 'REQ-[0-9]+' "$c/01.5-rtvm-matrix.md" | sort -u); do
        # F4 (review): digit-boundary match — a bare substring grep would let
        # REQ-95 satisfy via REQ-9550 (prefix collision false-green).
        grep -qE "${r}([^0-9]|$)" "$c/01-spec.md" || undefined=$(( undefined + 1 ))
      done
      report "G5 $fname 01.5 REQ rows all defined in 01-spec" 0 "$undefined"
    else
      report "G5 $fname 01.5 REQ subset check exempt (01-spec absent)" ok ok
    fi
  elif grep -qE 'REQ-[0-9]+' "$CHG_BLOCK"; then
    report "G5 $fname CHG references REQ but 01.5-rtvm-matrix.md missing (gate 4 backfill)" 0 1
  else
    report "G5 $fname no REQ refs in latest CHG (matrix exempt)" ok ok
  fi
  rm -f "$CHG_BLOCK"
done <<< "$g36_dirs"

# ---------- G7 变更批次自洽（v3.18.0） ----------
# 批次目录 = <change_root>/BATCH-YYYYMMDD/（§1.1 同天 L0/L1 合并）。它把"一个变更
# 一套产物"放宽为"一套产物承载多个变更"，放宽的代价必须由机器盯住，否则批次会变成
# 绕过 A 层门禁的暗道。四条不变量，全部纯文本可验（无需 JSON 解析器）：
#   a) 记录 ⊆ 入口锚点：每条 change_id 必须在批次 00-intent.md 有自己的 `## <id>`
#      小节（§2.17 管线入口按变更分节；缺了就是"登记了却没说要做啥"）
#   b) 记录 ⊆ 锚点：每条 change_id 必须能在批次内某 *.md 找到锚点（否则是孤儿记录）
#   c) 风险等级 ∈ {L0,L1}：批次是低风险专用通道，L2/L3 必须在独立目录
#   d) 变更号跨批次唯一：同一 id 出现在两个批次 → 检索与归属二义
# 锚点形状与门禁 anchors_in_file 用同一条 sed 表达式，防止"审计认得的锚点"和
# "门禁认得的锚点"悄悄分叉（分叉会让审计通过而门禁拒绝，或反之）。
#
# 【v3.19.0 修正】原 a) 是"批次内任一 *.md 的 `## <id>` 必须有治理记录"，即把
# **每一个** `## <ascii 单词>` 标题都当作变更号。这条方向在批次里站不住：规范
# §2.16.2 强制 `09-changelog.md` 含 Observation 记录，作者写成 `## Observation`
# 时它就是一条合法标题——审计会把它当成"未登记的变更"报红（实测假红），门禁
# 也会拿 "Observation" 去查治理记录并拒绝整批（同一根因）。`## <标题>` 在文本
# 层面无法区分"变更小节"与"结构小节"，所以这条反向不变量被**替换**为 a)：
# 只从权威名单（00-governance.json 的 change_id）出发，不再反向推断。
# 代价如实记录："写了一个没登记的 `## CHG-903` 小节"不再由审计发现——但它本来
# 也由门禁兜住：任何变更号被 begin/staged/ci 用到时，validate_governance_state
# 都会因"没有治理记录"而 fail-closed（比按标题形状猜更准）。
batch_dirs=$(find "$CHANGES" -mindepth 1 -maxdepth 1 -type d \
  -name 'BATCH-[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]' 2>/dev/null | sort || true)
if [[ -z "$batch_dirs" ]]; then
  report "G7 no change batches (vacuous skip)" ok ok
else
  b_noentry=0; b_unanchored=0; b_badrisk=0; b_dup=0
  seen_ids=$(mktemp)
  while IFS= read -r bd; do
    [[ -d "$bd" ]] || continue
    bname=$(basename "$bd")
    gov="$bd/00-governance.json"
    if [[ ! -s "$gov" ]]; then
      report "G7 $bname carries 00-governance.json" ok missing
      continue
    fi
    report "G7 $bname carries 00-governance.json" ok ok
    # 权威名单：只从治理记录取变更号（见文件头 v3.19.0 修正说明）。
    ids=$(grep -oE '"change_id"[[:space:]]*:[[:space:]]*"[A-Za-z0-9._-]+"' "$gov" 2>/dev/null \
      | sed -E 's/.*"([A-Za-z0-9._-]+)"$/\1/' | sort -u || true)
    # v3.86.0：批次自身的容器记录（change_id == 批次目录名）不是批次成员，不要求
    # 在 00-intent 有 `## BATCH-...` 锚点（历史批次 BATCH-20260921 实测假红）。
    ids=$(printf '%s\n' "$ids" | grep -vx "$bname" || true)
    anchors=$(sed -nE 's/^##[[:space:]]+([A-Za-z0-9][A-Za-z0-9_-]*)([[:space:]].*)?$/\1/p' \
      "$bd"/*.md 2>/dev/null | sort -u || true)
    # a) 管线入口按变更分节（只查 00-intent.md，不查全部 *.md —— 后者会把
    #    `## Observation` 这类结构标题算成变更小节）。
    entry_anchors=$(sed -nE 's/^##[[:space:]]+([A-Za-z0-9][A-Za-z0-9_-]*)([[:space:]].*)?$/\1/p' \
      "$bd/00-intent.md" 2>/dev/null | sort -u || true)
    for i in $ids; do
      grep -qx "$i" <<< "$entry_anchors" || b_noentry=$(( b_noentry + 1 ))
    done
    for i in $ids; do
      grep -qx "$i" <<< "$anchors" || b_unanchored=$(( b_unanchored + 1 ))
    done
    for r in $(grep -oE '"risk_level"[[:space:]]*:[[:space:]]*"[^"]*"' "$gov" 2>/dev/null \
      | sed -E 's/.*"([^"]*)"$/\1/' || true); do
      case "$r" in L0|L1) ;; *) b_badrisk=$(( b_badrisk + 1 )) ;; esac
    done
    for i in $ids; do
      if grep -qx "$i" "$seen_ids" 2>/dev/null; then
        b_dup=$(( b_dup + 1 ))
      else
        printf '%s\n' "$i" >> "$seen_ids"
      fi
    done
  done <<< "$batch_dirs"
  report "G7 every batch change has a section in the batch 00-intent.md" 0 "$b_noentry"
  report "G7 every batch governance record has an anchor" 0 "$b_unanchored"
  report "G7 batch risk levels are L0/L1 only" 0 "$b_badrisk"
  report "G7 change ids unique across batches" 0 "$b_dup"
  rm -f "$seen_ids"
fi

# ---------- G4 bugfix 双登记互证 ----------
if [[ -f "$BFLOG" ]]; then
  # 陈旧模板占位自检：旧版模板占位标题含数字（### BUG-001：<一句话现象标题>），
  # 会被规范阶段 6 A 层 ^### BUG-[0-9] 计入 → 恒真统计。存在即判未替换。
  report "G4 stale numeric placeholder absent" 0 "$(grep -cE '^### BUG-0+1：<一句话现象标题>' "$BFLOG" 2>/dev/null || true)"
  # v3.48.0（CHG-058）：历史相似字段增量执法——最新一条 BUG 登记须含「历史相似」行
  # （沿用/推翻裁决或"未命中（检索词）"）；存量条目不追（升级零回填义务，§2.14）；无登记=空转绿。
  # v3.86.0：最新 = **登记日期最大**的条目，不是文件第一条。源仓实测日志顺序违反
  # "新条目置顶"（BUG-904 2026-09-25 位于文件末尾），按首条判定会误指 BUG-005。
  # 日期取块内首个 YYYY-MM-DD（标题或「日期」字段）；全无日期时回退文件首条。
  g4_hist=0
  if grep -q '^### BUG-' "$BFLOG" 2>/dev/null; then
    g4_tmp=$(mktemp)
    awk '
      /^### BUG-/ {
        if (id != "") print date "\t" seq "\t" id "\t" hist
        id=$2; date=""; hist=""; seq++
        if (match($0, /20[0-9][0-9]-[0-9][0-9]-[0-9][0-9]/)) date=substr($0, RSTART, RLENGTH)
        next
      }
      id != "" && hist == "" && /历史相似/ { hist="1" }
      id != "" && date == "" {
        if (match($0, /20[0-9][0-9]-[0-9][0-9]-[0-9][0-9]/)) date=substr($0, RSTART, RLENGTH)
      }
      END { if (id != "") print date "\t" seq "\t" id "\t" hist }
    ' "$BFLOG" > "$g4_tmp"
    g4_hist=$(awk -F'\t' '
      $1 ~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]$/ && $1 > best { best=$1; h=$4; got=1 }
      END { if (got) print (h=="1"?1:0); else print "NODATE" }
    ' "$g4_tmp")
    if [[ "$g4_hist" == "NODATE" ]]; then
      g4_hist=$(awk -F'\t' 'NR==1 {print ($4=="1"?1:0)}' "$g4_tmp")
    fi
    rm -f "$g4_tmp"
  fi
  report "G4 newest BUG entry carries history-similarity field (incremental)" 1 "$g4_hist"
  # E-7 / E-8 (v4.15.0, CHG-164): bugfix-log structure, reverse-chronological order, and 30d repeat-class countermeasure
  g4_struct_bad=0; g4_order_bad=0; g4_class_bad=0
  if grep -q '^### BUG-[0-9]' "$BFLOG" 2>/dev/null; then
    read -r g4_struct_bad g4_order_bad g4_class_bad <<< "$(awk '
      function daynum(ds,   a, y, m, d) {
        if (split(ds, a, "-") != 3) return -1
        y=a[1]+0; m=a[2]+0; d=a[3]+0
        if (m <= 2) { y--; m += 12 }
        return 365*y + int(y/4) - int(y/100) + int(y/400) + int((153*(m-3)+2)/5) + d
      }
      function flush_entry(   dn) {
        if (cur_id == "") return
        if (!has_tbl_sep || tbl_rows < 1) struct_bad++
        if (cur_date != "") {
          if (prev_date != "" && cur_date > prev_date) order_bad++
          prev_date = cur_date
          if (cur_cls != "" && cur_cls !~ /^</ && cur_cls !~ /false-green.*stale-snapshot/) {
            dn = daynum(cur_date)
            if (dn >= 0) {
              n_cls++
              c_cls[n_cls] = cur_cls
              c_dn[n_cls] = dn
              c_cm[n_cls] = cur_cm
            }
          }
        }
      }
      /^### BUG-[0-9]/ {
        flush_entry()
        cur_id=$2; cur_date=""; cur_cls=""; cur_cm=""; has_tbl_sep=0; tbl_phase=0; tbl_rows=0
        if (match($0, /20[0-9][0-9]-[0-9][0-9]-[0-9][0-9]/)) cur_date=substr($0, RSTART, RLENGTH)
        next
      }
      cur_id != "" {
        if ($0 ~ /^[[:space:]]*$/) next
        if (tbl_phase == 0) {
          if ($0 ~ /^[[:space:]]*\|/) { tbl_phase = 1 }
          else { tbl_phase = -1 }
        }
        if (tbl_phase == 1) {
          if ($0 ~ /^[[:space:]]*\|[[:space:]:-]+(\|[[:space:]:-]+)*\|?[[:space:]]*$/) { has_tbl_sep = 1 }
          else if ($0 ~ /^[[:space:]]*\|/) {
            if (has_tbl_sep == 1) tbl_rows++
            split($0, c, "|")
            k=c[2]; v=c[3]
            gsub(/<!--[^>]*-->/,"",k); gsub(/^[[:space:]]+|[[:space:]]+$/,"",k)
            gsub(/<!--[^>]*-->/,"",v); gsub(/^[[:space:]]+|[[:space:]]+$/,"",v)
            if (k == "class") cur_cls = v
            else if (k == "类级对策") cur_cm = v
          } else {
            tbl_phase = 2
          }
        }
        if (cur_date == "" && match($0, /20[0-9][0-9]-[0-9][0-9]-[0-9][0-9]/)) cur_date=substr($0, RSTART, RLENGTH)
      }
      END {
        flush_entry()
        for (i = 1; i <= n_cls; i++) {
          for (j = i + 1; j <= n_cls; j++) {
            if (c_cls[i] == c_cls[j] && (c_dn[i] - c_dn[j] <= 30 && c_dn[j] - c_dn[i] <= 30)) {
              if (c_cm[i] == "" || c_cm[i] ~ /^</ || c_cm[i] ~ /^首次出现/) { class_bad++; break }
            }
          }
        }
        printf "%d %d %d\n", struct_bad+0, order_bad+0, class_bad+0
      }
    ' "$BFLOG" 2>/dev/null || echo "0 0 0")"
  fi
  report "G4 bugfix-log entries have intact heading+table structure" 0 "$g4_struct_bad"
  report "G4 bugfix-log entries are in reverse-chronological order" 0 "$g4_order_bad"
  report "G4 bugfix-log repeat class within 30d carries class countermeasure" 0 "$g4_class_bad"
  # 两个方向都必须遍历**全树** changelog，而不只是功能目录：变更轨的 09-changelog
  # 落在 <change_root>/<变更号>/（深度 2），而旧实现只看 <docs>/ 下一层的
  # `$c/09-changelog.md`。**同一根因**造成一对不对称的假判定：
  #   · "每条已登记 BUG 都被某 CHG 引用" → **假红**（CHG 明明引用了，却找不到 changelog）；
  #   · "每条 CHG 的 BUG 行都已登记 log" → **空转假绿**（一个 changelog 都没读到，unlogged 恒为 0）。
  # v3.21.0 修正。
  all_changelogs=$(find "$DOCS" \( -name '09-changelog.md' -o -name '05-delivery.md' \) -type f 2>/dev/null || true)
  # v4.6.0 (CHG-151, REQ-1410): single-pass awk replaces O(bugs * changelogs) grep loop (~5,700 forks -> 1).
  g4_res="0 0"
  if [[ -n "$all_changelogs" ]]; then
    g4_cl_list=()
    while IFS= read -r chg; do
      [[ -n "$chg" ]] && g4_cl_list+=("$chg")
    done <<< "$all_changelogs"
    if [[ ${#g4_cl_list[@]} -gt 0 ]]; then
      g4_res=$(awk -v bf="$BFLOG" '
        FILENAME == bf {
          if ($0 ~ /^### BUG-[0-9]+/) {
            s = $0; sub(/^### BUG-0*/, "", s); match(s, /^[0-9]+/)
            if (RSTART > 0) { n = substr(s, 1, RLENGTH) + 0; logged[n] = 1 }
          }
          next
        }
        FILENAME != prev_f { prev_f = FILENAME; saw_bug_line = 0; delete file_unlogged }
        {
          s = $0
          while (match(s, /BUG-[0-9]+/)) {
            tok = substr(s, RSTART + 4, RLENGTH - 4) + 0
            referenced[tok] = 1
            s = substr(s, RSTART + RLENGTH)
          }
          if (!saw_bug_line && index($0, "对应缺陷") > 0) {
            saw_bug_line = 1
            s2 = $0
            while (match(s2, /BUG-[0-9]+/)) {
              tok2 = substr(s2, RSTART + 4, RLENGTH - 4) + 0
              if (!(tok2 in logged) && !(tok2 in file_unlogged)) {
                file_unlogged[tok2] = 1
                unlogged++
              }
              s2 = substr(s2, RSTART + RLENGTH)
            }
          }
        }
        END {
          orphans = 0
          for (b in logged) if (!(b in referenced)) orphans++
          printf "%d %d\n", orphans, unlogged + 0
        }
      ' "$BFLOG" "${g4_cl_list[@]}" 2>/dev/null || echo "0 0")
    fi
  else
    orphans=$(grep -oE '^### BUG-[0-9]+' "$BFLOG" 2>/dev/null | grep -oE '[0-9]+' | awk '{printf "%d\n", $1}' | sort -n | uniq | wc -l | tr -d ' ')
    g4_res="$orphans 0"
  fi
  read -r orphans unlogged <<< "$g4_res"
  report "G4 every logged BUG referenced by some CHG" 0 "$orphans"
  report "G4 every CHG BUG line registered in log" 0 "$unlogged"
else
  report "G4 no $DOCS_DIR/bugfix-log.md (skip; Bug 修复须先按 §2.5 阶段 6 建立)" ok ok
fi

# ---------- G8 缺陷六件套存在性 + A20/A21 溯源盖章互证（v3.28.0） ----------
BUGS_DIR="${AGENT_GUARD_BUGS_ROOT:-$(cfg_path bugs_root "$DOCS_DIR/bugs")}"; BUGS_DIR="${BUGS_DIR%"${BUGS_DIR##*[!/]}"}"   # strip every trailing slash
BUGS="$ROOT/$BUGS_DIR"
ALLOW="$BUGS/.gate-allowlist"
SIX="01-diagnosis.md 02-impact.md 03-test-plan.md 04-matrix.md 05-config.md 06-tasks.md"

if [[ -d "$BUGS" ]]; then
  incomplete=0; allow_n=0
  # v3.35.0 (BUG-005): sweep BOTH layouts — standalone and day-batched groups.
  for g in "$BUGS"/BUG-*/ "$BUGS"/BATCH-*/BUG-*/; do
    [[ -d "$g" ]] || continue
    any=0
    for doc in $SIX; do [[ -e "$g/$doc" ]] && any=1; done
    [[ "$any" == 1 ]] || continue
    gid=$(basename "$g"); miss=""
    for doc in $SIX; do [[ -s "$g/$doc" ]] || miss="$miss $doc"; done
    [[ -z "$miss" ]] && continue
    listed=""
    [[ -f "$ALLOW" ]] && listed=$(grep -vE '^[[:space:]]*(#|$)' "$ALLOW" 2>/dev/null | awk '{print $1}' | grep -Fx "$gid" || true)
    if [[ -n "$listed" ]]; then
      allow_n=$((allow_n+1)); echo "     G8 allowlisted legacy: $gid — missing:$miss"
    else
      incomplete=$((incomplete+1)); echo "     G8 incomplete: $gid — missing:$miss (补六件，或登记理由进 $ALLOW)"
    fi
  done
  # v3.36.0 (BUG-006): FLAT day-batches — six pieces directly in BATCH-*/,
  # members separated by `## <BUG-id>` anchors; anchor-based completeness.
  for g in "$BUGS"/BATCH-*/; do
    [[ -s "${g}01-diagnosis.md" ]] || continue
    for gid in $(sed -nE 's/^##[[:space:]]+(BUG-[A-Za-z0-9._-]+)([[:space:]].*)?$/\1/p' "${g}01-diagnosis.md" | sort -u); do
      miss=""
      for doc in $SIX; do
        grep -qE "^##[[:space:]]+${gid}([[:space:]]|\$)" "$g/$doc" 2>/dev/null || miss="$miss $doc"
      done
      [[ -z "$miss" ]] && continue
      listed=""
      [[ -f "$ALLOW" ]] && listed=$(grep -vE '^[[:space:]]*(#|$)' "$ALLOW" 2>/dev/null | awk '{print $1}' | grep -Fx "$gid" || true)
      if [[ -n "$listed" ]]; then
        allow_n=$((allow_n+1)); echo "     G8 allowlisted legacy: $gid — missing:$miss"
      else
        incomplete=$((incomplete+1)); echo "     G8 incomplete: $gid — missing:$miss (扁平批次锚点缺件；补齐 $g 六件锚点，或登记理由进 $ALLOW)"
      fi
    done
  done
  report "G8 bug doc groups complete (six-piece)" 0 "$incomplete"
  report "G8 allowlisted legacy groups (counted, not hidden)" "$allow_n" "$allow_n"
else
  report "G8 VACUOUS SKIP — no $BUGS_DIR/ directory, so G8 did NOT run (do NOT read this as a pass)" ok ok
fi

vge() { awk -v a="$1" -v b="$2" 'BEGIN{split(a,x,".");split(b,y,".");for(i=1;i<=3;i++){x[i]+=0;y[i]+=0;if(x[i]>y[i])exit 0;if(x[i]<y[i])exit 1}exit 0}'; }

if [[ -d "$CHANGES" ]]; then
  partial=0; era=0; allow20=0
  wl20="$CHANGES/.gate-allowlist"
  # v4.6.0 (CHG-151, REQ-1410): single-pass awk across all change dirs (~1,800 forks -> 1)
  a20_dirs=()
  for cd_ in "$CHANGES"/*/; do
    [[ -d "$cd_" ]] || continue
    inc_dir_allowed "${cd_%/}" || continue
    a20_dirs+=("${cd_%/}")
  done
  if [[ ${#a20_dirs[@]} -gt 0 ]]; then
    a20_flist=$(mktemp)
    a20_files=()
    for cd_ in "${a20_dirs[@]}"; do
      for pf_ in "$cd_"/*.md; do
        [[ -f "$pf_" ]] || continue
        printf '%s\tMD\n' "$pf_" >> "$a20_flist"
        a20_files+=("$pf_")
      done
      [[ -f "$cd_/00-governance.json" ]] && a20_files+=("$cd_/00-governance.json")
    done
    [[ -f "$wl20" ]] && a20_files+=("$wl20")
    if [[ ${#a20_files[@]} -gt 0 ]]; then
      a20_out=$(awk -v fl="$a20_flist" -v wl="$wl20" '
        function dir_of(p,   a, n) { n = split(p, a, "/"); return (n >= 2 ? a[n-1] : p) }
        function vge326(v,   x) {
          split(v, x, ".")
          x[1]+=0; x[2]+=0; x[3]+=0
          if (x[1] > 3) return 1
          if (x[1] < 3) return 0
          if (x[2] > 26) return 1
          if (x[2] < 26) return 0
          return (x[3] >= 0)
        }
        FILENAME == fl {
          d = dir_of($1)
          tot[d]++
          dirs[d] = 1
          next
        }
        FILENAME == wl {
          if ($1 == "A20" && $2 != "") allow[$2] = 1
          next
        }
        {
          fn = FILENAME
          b = fn; sub(/^.*\//, "", b)
          d = dir_of(fn)
          if (b == "00-governance.json") {
            gov_raw[d] = gov_raw[d] $0
            next
          }
          if ($0 ~ /^<!-- provenance$/ && !(fn in prov_done)) {
            prov_done[fn] = 1
            have[d]++
          }
        }
        END {
          p=0; e=0; a=0
          n=0
          for (d in dirs) list[++n] = d
          for (i=1; i<=n; i++) for (j=i+1; j<=n; j++) if (list[i] > list[j]) { t=list[i]; list[i]=list[j]; list[j]=t }
          for (i=1; i<=n; i++) {
            d = list[i]
            t = tot[d] + 0; h = have[d] + 0
            if (t == 0) continue
            sv = ""
            if (d in gov_raw) {
              if (match(gov_raw[d], /"(standard_version|standards_version_at_begin)"[ \t]*:[ \t]*"v?[0-9.]+"/)) {
                s = substr(gov_raw[d], RSTART, RLENGTH)
                sub(/^"(standard_version|standards_version_at_begin)"[ \t]*:[ \t]*"v?/, "", s)
                sub(/"$/, "", s)
                sv = s
              }
            }
            ph = (h > 0 && h < t) ? 1 : 0
            eh = (sv != "" && vge326(sv) && h < t) ? 1 : 0
            if (!ph && !eh) continue
            if (d in allow) {
              a++
              printf "MSG\t     A20 allowlisted legacy: %s — %d/%d stamped (理由已登记)\n", d, h, t
              continue
            }
            if (ph) { p++; printf "MSG\t     A20 partial stamping: %s — %d/%d stamped\n", d, h, t }
            if (eh) { e++; printf "MSG\t     A20 v3.26+ change not fully stamped: %s (std %s) — %d/%d\n", d, sv, h, t }
          }
          printf "COUNTS\t%d\t%d\t%d\n", p, e, a
        }
      ' "$a20_flist" "${a20_files[@]}" 2>/dev/null || printf 'COUNTS\t0\t0\t0\n')
      while IFS= read -r _line; do
        case "$_line" in
          MSG$'\t'*) printf '%s\n' "${_line#MSG$'\t'}" ;;
          COUNTS$'\t'*) IFS=$'\t' read -r _ partial era allow20 <<< "$_line" ;;
        esac
      done <<< "$a20_out"
    fi
    rm -f "$a20_flist"
  fi
  if [[ "$partial" -gt 0 || "$era" -gt 0 ]]; then
    # v5.2.10 (CHG-190, REQ-1905): the A20 remedy must not lead into a dead end —
    # backfilling stamps on a CLOSED change dies at GATE-E71 (closed-CHG
    # immutability lock) and stamp-provenance now refuses too. Name both exits:
    # the allowlist row for legacy dirs, reopen for genuinely active ones.
    echo "     A20 fix: closed/committed dirs must NOT be re-stamped (stamp-provenance refuses; pre-commit dies GATE-E71). Register a legacy dir as an allowlist row instead: add 'A20 <dir> <reason>' to $CHANGES/.gate-allowlist (same file this audit consumes); genuinely active dirs: finish stamping via scripts/stamp-provenance.sh --all <CHG>"
  fi
  report "A20 change-dir stamping complete once started (no half-stamped dirs)" 0 "$partial"
  report "A20 v3.26.0+ change dirs fully stamped" 0 "$era"
  report "A20 allowlisted legacy dirs (counted, not hidden)" "$allow20" "$allow20"
else
  report "A20 VACUOUS SKIP — no change root, so A20 did NOT run (do NOT read this as a pass)" ok ok
fi

if [[ -d "$BUGS" ]]; then
  unprov=0; allow21=0
  # v3.35.0 (BUG-005): both layouts — standalone and day-batched groups.
  for g in "$BUGS"/BUG-*/ "$BUGS"/BATCH-*/BUG-*/; do
    [[ -d "$g" ]] || continue
    gid=$(basename "$g")
    # 历史豁免（v3.86.0）：与 G8 共用 docs/bugs/.gate-allowlist（一行一 id）。
    # v3.28.0 之前建组、且已冻结的旧组不补章（补写=伪造当时真值）；登记后仍点名。
    listed21=""
    [[ -f "$ALLOW" ]] && listed21=$(grep -vE '^[[:space:]]*(#|$)' "$ALLOW" 2>/dev/null | awk '{print $1}' | grep -Fx "$gid" || true)
    if [[ -n "$listed21" ]]; then
      allow21=$((allow21+1)); echo "     A21 allowlisted legacy: $gid — pre-v3.28 group, provenance not backfilled"
      continue
    fi
    for pf_ in "$g"*.md; do
      [[ -f "$pf_" ]] || continue
      grep -q '^<!-- provenance$' "$pf_" 2>/dev/null || { unprov=$((unprov+1)); echo "     A21 unstamped: $pf_"; }
    done
  done
  # v3.36.0 (BUG-006): flat batches — the six pieces live directly in BATCH-*/
  # (nested subgroups are covered by the loop above, not by their parent).
  for g in "$BUGS"/BATCH-*/; do
    [[ -s "${g}01-diagnosis.md" ]] || continue
    for pf_ in "$g"*.md; do
      [[ -f "$pf_" ]] || continue
      grep -q '^<!-- provenance$' "$pf_" 2>/dev/null || { unprov=$((unprov+1)); echo "     A21 unstamped: $pf_"; }
    done
  done
  report "A21 bug doc groups carry provenance (stamp --bug)" 0 "$unprov"
  report "A21 allowlisted legacy groups (counted, not hidden)" "$allow21" "$allow21"
else
  report "A21 VACUOUS SKIP — no $BUGS_DIR/ directory" ok ok
fi

# ---------- G9 项目级总册存在与自证（v3.35.0，§1.3；v3.67.0 十三册加 P12） ----------
# 13 册在位、逐册自证（总册编号 + 独立完整声明）、评审记录成对；最新变更 09 含
# 回填清单节（存量回填清单语义，§2.14——失败项即回填清单，不产生"永久红"的
# 历史改写义务：总册是活文档，缺什么补什么即可）。
PROJECT_DIR="$ROOT/$DOCS_DIR/project"
if [[ -d "$PROJECT_DIR" ]]; then
  gm_missing=0; gself=0; grev=0
  _g9_masters="P02-architecture-master.md P10-change-ledger.md P11-decision-log.md"
  if [[ -f "$PROJECT_DIR/P00-project-charter.md" ]] || { [[ -f "$ROOT/.agent-governance.yml" ]] && grep -qE '^[[:space:]]*governance_profile:[[:space:]]*enterprise-audit([[:space:]]|$)' "$ROOT/.agent-governance.yml" 2>/dev/null; }; then
    _g9_masters="P00-project-charter.md P01-requirements-master.md P02-architecture-master.md P03-interface-registry.md P04-data-dictionary.md P05-task-plan.md P06-test-master.md P07-test-verdicts.md P08-deployment-master.md P09-risk-register.md P10-change-ledger.md P11-decision-log.md P12-product-context.md"
  fi
  for f in $_g9_masters; do
    pm="$PROJECT_DIR/$f"
    if [[ ! -s "$pm" ]]; then
      gm_missing=$((gm_missing+1)); echo "     G9 missing master: project/$f"
      continue
    fi
    px="${f%%-*}"
    grep -q "总册编号：${px}" "$pm" || { gself=$((gself+1)); echo "     G9 no master id: project/$f (expect 总册编号：$px)"; }
    grep -q "独立完整声明" "$pm" || { gself=$((gself+1)); echo "     G9 no self-containment claim: project/$f (expect 独立完整声明)"; }
    rev="$PROJECT_DIR/reviews/$f.review.md"
    [[ -s "$rev" ]] || { grev=$((grev+1)); echo "     G9 missing review record: reviews/$f.review.md"; }
  done
  report "G9 project masters complete" 0 "$gm_missing"
  report "G9 project masters self-attesting (id + 独立完整声明)" 0 "$gself"
  report "G9 project masters review records paired" 0 "$grev"
  # 最新变更 09 含回填清单节（仅在仓库已有变更目录时核；v5.2.10 CHG-190/REQ-1904
  # 弃 mtime —— mtime 被 touch/checkout/盖章翻转，审计结论不可复现。改为确定性
  # 编号序：取「有 09 的最大编号」目录（先按数字后缀、再按前缀），任何 touch/
  # restore 都不翻转结论）。
  g9_ledger=0
  latest_chg=$(
    for cd2 in "$CHANGES"/*; do
      [[ -d "$cd2" ]] || continue
      n=${cd2##*/}
      [[ "$n" =~ ^(CHG|BUG|BATCH)-[0-9]+$ ]] || continue
      cf="$cd2/09-changelog.md"
      [[ -s "$cf" ]] || { cf="$cd2/05-delivery.md"; [[ -s "$cf" ]] && grep -qE '^##[[:space:]]+CHG-[0-9]+([[:space:]]|$)' "$cf"; } || continue
      num=${n##*-}
      if [[ "$n" == BATCH-* ]]; then
        num=$(grep -oE '^##[[:space:]]+CHG-[0-9]+' "$cf" | grep -oE '[0-9]+$' | sort -n | tail -1 || true)
        num=${num:-0}
      fi
      printf '%s\t%s\n' "$num" "$cf"
    done | sort -t $'\t' -k1,1n -k2,2 | tail -1 | cut -f2-
  )
  if [[ -n "$latest_chg" ]]; then
    grep -q "项目总册回填清单" "$latest_chg" || g9_ledger=1
    report "G9 latest change carries 项目总册回填清单 ($(basename "$(dirname "$latest_chg")"))" 0 "$g9_ledger"
  else
    report "G9 latest-change ledger check VACUOUS SKIP — no change dirs with 09 yet" ok ok
  fi
else
  report "G9 VACUOUS SKIP — no $DOCS_DIR/project/ directory (masters not initialized; init on next change, standards §1.3)" ok ok
fi

# ---------- G9 功能目录表外子目录 sweep（v3.37.1 CHG-037/FU-105，§1.3 第 6 条执法面） ----------
# 评审留痕唯一落点 = 变更轨 07-review-report.md + 总册 reviews/（§1.3 第 6 条）；功能目录
# （含 01-spec.md 或 01.5-rtvm-matrix.md，与 gate "看起来像功能目录"判据同源）内出现
# reviews/ 等表外子目录即红。表外文件默认禁止——本断言只拦 FU-105 裁定的 reviews/ 形态。
# 结构目录与隐藏目录豁免；功能目录集合为空时显式空转（防静默假绿，§1.1）。
ooot=0; ofeat=0
for d2 in "$ROOT/$DOCS_DIR"/*/; do
  b2=$(basename "$d2")
  case "$b2" in changes|bugs|project|templates|methodologies|review) continue ;; esac
  [[ -f "$d2/01-spec.md" || -f "$d2/01.5-rtvm-matrix.md" ]] || continue
  ofeat=$((ofeat+1))
  if [[ -d "$d2/reviews" ]]; then
    ooot=$((ooot+1))
    echo "     G9 out-of-table reviews/ in feature dir $b2 (spec §1.3 rule 6: unique locations = change-track 07 + project reviews/)"
  fi
done
if [[ "$ofeat" -gt 0 ]]; then
  report "G9 feature dirs carry no out-of-table reviews/ (spec §1.3 rule 6)" 0 "$ooot"
else
  report "G9 out-of-table feature-dir sweep VACUOUS SKIP — no feature dirs under $DOCS_DIR/ (did NOT run; do not read this as a pass)" ok ok
fi

# ---------- G10 废弃条款 sweep（v3.40.0 CHG-048 / FU-106⑥，减法机制执法面） ----------
# 规范只加不减 = 无限膨胀（A11 上界多次重校准为证）。本门只做可确定性判定的
# 形态校验：DEVELOPMENT_STANDARDS.md / AGENTS.md 内每一行含「废止」字样的文字，
# 必须同行携带被替代版本指向（v3. 数字），使被替代条款可追溯、可清扫；缺指向
# 的废止标记 = 只废未清，FAIL 并列行。「加一删一」预算本身是政策层
# （MAINTAINER §5.2，B 层），不在此机校（防过度设计，METHODOLOGY M2）。
g10_bad=0; g10_hits=0
for f10 in "$STD" "$AGENTS"; do
  [[ -f "$f10" ]] || continue
  while IFS= read -r l10; do
    g10_hits=$((g10_hits+1))
    grep -qE 'v[3-9]\.[0-9]' <<< "$l10" \
      || { g10_bad=$((g10_bad+1)); echo "     G10 废止标记缺版本指向: $(basename "$f10"): $(printf '%s' "$l10" | cut -c1-72)"; }
  done < <(grep -Fn "废止" "$f10" 2>/dev/null | sed 's/^[0-9]*://')
done
if [[ "$g10_hits" -gt 0 ]]; then
  report "G10 every 废止 marker carries a superseding v3.x pointer" 0 "$g10_bad"
else
  report "G10 废止-marker sweep VACUOUS SKIP — no markers in STD/AGENTS (did NOT run; do not read this as a pass)" ok ok
fi

# ---------- G11 UJ↔REQ 双向覆盖 / G12 五方证据（v3.67.0 CHG-090，§2.5 阶段 1/8） ----------
# 条件门：仅当变更 01-spec 声明 `ui_change: true` 时成立。非界面变更不参与，避免
# 对存量/后端变更产生"永久红"（不追溯既往）。G11 缺 UJ-xxx 或无 03.6-ui-spec.md =
# 需求/设计未承载；G12 07 缺「用户可用性验收」或「建议人类走查」= 五方证据不全。
g11_bad=0; g12_bad=0; g_ui=0
if [[ -d "$CHANGES" ]]; then
  while IFS= read -r spec_; do
    [[ -s "$spec_" ]] || continue
    cd_="${spec_%/*}"
    sed 's/<!--[^>]*-->//g' "$spec_" 2>/dev/null | grep -qE '^[[:space:]]*[-*][[:space:]]*\*\*ui_change\*\*(：|:)[[:space:]]*`?true`?([[:space:]]|$|）|\))' || continue
    g_ui=$((g_ui+1))
    if ! grep -qE 'UJ-[0-9A-Za-z]+' "$spec_" 2>/dev/null || [[ ! -s "$cd_/03.6-ui-spec.md" ]]; then
      g11_bad=$((g11_bad+1)); echo "     G11 $(basename "$cd_") ui_change:true 但缺 UJ-xxx 或 03.6-ui-spec.md"
    fi
    _rv12="$cd_/07-review-report.md"; [[ -s "$_rv12" ]] || _rv12="$cd_/04-review.md"
    if [[ -s "$_rv12" ]]; then
      if ! { grep -q "用户可用性验收" "$_rv12" && grep -q "建议人类走查" "$_rv12"; }; then
        g12_bad=$((g12_bad+1)); echo "     G12 $(basename "$cd_") ui_change:true 但 $(basename "$_rv12") 缺用户可用性验收/人类走查行"
      fi
    fi
  done < <(grep -rlE 'ui_change.*true' "$CHANGES"/*/01-spec.md "$CHANGES"/*/01-brief.md 2>/dev/null || true)
fi
if [[ "$g_ui" -gt 0 ]]; then
  report "G11 UI-change requirements carry UJ + 03.6-ui-spec (v3.67.0)" 0 "$g11_bad"
  report "G12 UI-change reviews carry five-party usability evidence (v3.67.0)" 0 "$g12_bad"
else
  report "G11 UI-change UJ+03.6 sweep VACUOUS SKIP — no ui_change:true changes (did NOT run; do not read this as a pass)" ok ok
  report "G12 UI-change five-party sweep VACUOUS SKIP — no ui_change:true changes (did NOT run; do not read this as a pass)" ok ok
fi

# ---------- G15 来源物映射闭合（v3.84.0 CHG-111，REQ-1164，N2） ----------
# 条件门：仅当变更 01-spec 声明「外部来源物」非未命中时参与。RTVM 原则在来源物段
# 的实例化：每个来源条目必须同时有实现位（文件:行）与证据位（05 运行痕迹引用）。
# 行级正确性归 B 层评审；本 sweep 只查闭合性（缺节/零数据行/空列）。
g15_bad=0; g_src=0
if [[ -d "$CHANGES" ]]; then
  while IFS= read -r spec_; do
    [[ -s "$spec_" ]] || continue
    cd_="${spec_%/*}"
    src_=$(sed 's/<!--[^>]*-->//g' "$spec_" 2>/dev/null | grep -E '^[[:space:]]*[-*][[:space:]]*\*\*外部来源物\*\*(：|:)' | head -1)
    [[ -n "$src_" ]] || continue
    case "$src_" in *未命中*) continue ;; esac
    # v3.84.0 对齐 E123 闸：仅 ui_change 变更参与（非 UI 变更无 03.6，声明面由模板约束保持未命中）
    sed 's/<!--[^>]*-->//g' "$spec_" 2>/dev/null | grep -qE '^[[:space:]]*[-*][[:space:]]*\*\*ui_change\*\*(：|:)[[:space:]]*`?true`?([[:space:]]|$|）|\))' || continue
    g_src=$((g_src+1))
    ui_="$cd_/03.6-ui-spec.md"
    if [[ ! -s "$ui_" ]] || ! sed 's/<!--[^>]*-->//g' "$ui_" 2>/dev/null | grep -q "来源物映射"; then
      g15_bad=$((g15_bad+1)); echo "     G15 $(basename "$cd_") 声明外部来源物但 03.6 缺「来源物映射」节"
      continue
    fi
    map_rows=$(sed 's/<!--[^>]*-->//g' "$ui_" 2>/dev/null | grep -E '^\|' | grep -vE '^\|[[:space:]]*[-:]+' | grep -v '来源物条目' | grep -v '[<>]')
    if [[ -z "$map_rows" ]]; then
      g15_bad=$((g15_bad+1)); echo "     G15 $(basename "$cd_") 来源物映射节零数据行（占位未回填）"
      continue
    fi
    while IFS= read -r row_; do
      cols_=$(printf '%s' "$row_" | awk -F'|' '{n=0; for(i=2;i<=NF-1;i++){gsub(/[[:space:]]/,"",$i); if($i!="")n++}; print n}')
      [[ "$cols_" -ge 3 ]] || { g15_bad=$((g15_bad+1)); echo "     G15 $(basename "$cd_") 映射行缺实现位或证据位: $row_"; }
    done <<< "$map_rows"
  done < <(grep -rlE 'ui_change.*true' "$CHANGES"/*/01-spec.md 2>/dev/null || true)
fi
if [[ "$g_src" -gt 0 ]]; then
  report "G15 external-source mapping rows carry impl+evidence columns (v3.84.0)" 0 "$g15_bad"
else
  report "G15 source-mapping sweep VACUOUS SKIP — no 外部来源物 declarations (did NOT run; do not read this as a pass)" ok ok
fi

# ---------- G16 未入账改动检测（v3.89.0 CHG-117，REQ-1201，DES-1959） ----------
# 本地仓（git rev-parse 成功）取 `git status --porcelain -uall` 的**源码路径面**
# （-uall 列出未跟踪目录内容——折叠的 `?? dir/` 形态会把新目录里的源码文件藏住），
# 判定三态：无账（无活跃变更、无当日缺陷组）→ FAIL 点名；干净 → 显式空转声明行；
# 有账（活跃变更或当日缺陷组在场）→ 绿。
# 【排除面同源钉】与 scripts/agent-gate is_code_path / scripts/session-gate.sh
# sg_is_code_path **同表同源**——gate 不能被 source（其顶层有 git 与目录解析副作用），
# 三处各留注释互钉：改任一侧的排除面/扩展名表，必须同步另两处。
# 【--only-fail 语义】G16 的干净/非 git 声明行**不打印**（DES-1959：--only-fail 下
# SKIP 态不打印）——与全局 report 的 skip 豁免规则相反（该规则的空转声明服务对象是
# "没覆盖本仓"的组；G16 干净树是"查过且无事"的正态，session-gate start 的
# --only-fail 面不需要它）。实现：声明行用不含 skip 子串的等价 ok 行，两态各恰一次
# report 调用，执行计数与模式无关（A10 基线口径不受影响）。
g16_re_escape() { printf '%s' "$1" | sed 's/[.[\*^$]/\\&/g'; }
g16_files=""
g16_active=""
g16_state="clean"   # clean | dirty | accounted | non-git
if (cd "$ROOT" && git rev-parse --is-inside-work-tree >/dev/null 2>&1); then
  g16_docs_re=$(g16_re_escape "$DOCS_DIR")
  g16_scripts_re=$(g16_re_escape "$(cfg_path scripts scripts)")
  g16_tests_re=$(g16_re_escape "$(cfg_path tests tests)")
  g16_githooks_re=$(g16_re_escape "$(cfg_path githooks .githooks)")
  g16_ext_re='c|cc|cpp|cs|go|java|js|jsx|kt|kts|php|py|rb|rs|scala|sh|sql|swift|ts|tsx|vue'
  g16_extra_ext=$(cfg_path code_extensions "" 2>/dev/null | tr -d '[:space:]"'"'" || true)
  if [[ -n "$g16_extra_ext" && "$g16_extra_ext" =~ ^[A-Za-z0-9_+]+(,[A-Za-z0-9_+]+)*$ ]]; then
    g16_extra_re="${g16_extra_ext//,/|}"
    g16_extra_re="${g16_extra_re//+/\\+}"
    g16_ext_re="${g16_ext_re}|${g16_extra_re}"
  fi
  g16_non_code_re="^(${g16_docs_re}/|\\.github/|${g16_githooks_re}/|README|AGENTS\\.md|AGENTS\\.lite\\.md|CLAUDE\\.md|GEMINI\\.md|\\.agent-state/|\\.agent-governance\\.yml$|${g16_scripts_re}/(agent-gate|check-standards-compliance\\.sh|session-gate\\.sh|lib-[a-z0-9-]+\\.(sh|py)|audit-docs-consistency\\.sh)|${g16_tests_re}/audit-docs-consistency\\.sh)"
  command -v gov_non_code_regex >/dev/null 2>&1 && g16_non_code_re=$(gov_non_code_regex "$g16_docs_re" "$g16_scripts_re" "$g16_tests_re" "$g16_githooks_re")
  g16_files=$( (cd "$ROOT" && git status --porcelain -uall 2>/dev/null) | cut -c4- \
    | sed -E 's/.* -> //; s/^"//; s/"$//' \
    | grep -vE "$g16_non_code_re" \
    | grep -E "\.(${g16_ext_re})$" || true)
  g16_af=$( (cd "$ROOT" && git rev-parse --git-path agent-governance/active-change 2>/dev/null) || true )
  # linked worktree 下 --git-path 返回绝对路径；普通仓为相对路径——两种形态都解析
  if [[ -n "$g16_af" && "$g16_af" != /* ]]; then g16_af="$ROOT/$g16_af"; fi
  if [[ -n "$g16_af" && -s "$g16_af" ]]; then
    g16_active=$(tr -d '[:space:]' < "$g16_af" 2>/dev/null || true)
  fi
  if [[ -n "$g16_files" ]]; then
    if [[ -n "$g16_active" ]] || [[ -d "$ROOT/$BUGS_DIR/BATCH-$(date -u +%Y%m%d)" ]]; then
      g16_state="accounted"
    else
      g16_state="dirty"
    fi
  fi
else
  g16_state="non-git"
fi
if [[ "$g16_state" == "non-git" ]]; then
  if [[ "$only_fail" -eq 1 ]]; then
    report "G16 non-git worktree declaration (--only-fail suppressed face)" ok ok
  else
    report "G16 VACUOUS SKIP — not a git worktree (status face unavailable; did NOT run; do NOT read this as a pass)" ok ok
  fi
elif [[ "$g16_state" == "clean" ]]; then
  if [[ "$only_fail" -eq 1 ]]; then
    report "G16 clean-worktree declaration (--only-fail suppressed face)" ok ok
  else
    report "G16 VACUOUS SKIP — worktree has no source-path changes (clean tree; do NOT read this as a pass)" ok ok
  fi
elif [[ "$g16_state" == "accounted" ]]; then
  report "G16 local source changes are accounted (active-change ${g16_active:-none} / same-day defect batch present; standards §2.17.2b)" 0 0
else
  report "G16 unaccounted source-path changes in the local worktree (no active change, no same-day defect batch — 修完不留痕; standards §2.17.2b signal ③, v3.89.0 CHG-117)" 0 1
  echo "     G16 unaccounted files (first 10):"
  printf '%s\n' "$g16_files" | head -10 | sed 's/^/       /'
fi

rm -f "$S3TMP"
echo
echo "$pass passed, $fail failed"
# v3.90.3 (CHG-125, FU-959): audit is a measurable action too — one append-only
# ledger row (columns unchanged; write failure never changes the verdict).
_lg="$ROOT/.agent-state/cost-ledger.tsv"
if mkdir -p "$(dirname "$_lg")" 2>/dev/null; then
  # v3.91.0 (CHG-127, G1): 13-column schema; the first 8 stay compatible.
  _rk="$(id -un 2>/dev/null || echo user)@$(hostname 2>/dev/null || echo host)/$(basename "$ROOT")"
  if [[ -s "$_lg" ]] && ! head -1 "$_lg" | grep -q 'asserts'; then
    awk -F'\t' -v rk="$_rk" 'BEGIN{OFS="\t"}
      NR==1 {print "ts","kind","id","suite_key","cost_s","setup_s","cache","exit","asserts","rc","outcome","repo_key","model_id","ctx_window"; next}
      { o=($8=="0"?"green":"red"); if ($6=="0" && $8=="0") o="wasted"; print $0,"-1",$8,o,rk,"","" }' \
      "$_lg" > "$_lg.mig" 2>/dev/null && mv -f "$_lg.mig" "$_lg"
  fi
  [[ -s "$_lg" ]] || printf 'ts\tkind\tid\tsuite_key\tcost_s\tsetup_s\tcache\texit\tasserts\trc\toutcome\trepo_key\tmodel_id\tctx_window\n' > "$_lg" 2>/dev/null || true
  _out="green"; _rc=0; [[ "$fail" -eq 0 ]] || { _out="red"; _rc=1; }
  # v3.93.0 (CHG-130, REQ-1290): 14 columns, one per header field
  # (ts kind id suite_key cost_s setup_s cache exit asserts rc outcome repo_key
  # model_id ctx_window). The v3.91.0 header migration updated the header and the
  # rotation but not this writer: 8 placeholders / 7 values shifted every column
  # right (rc held "green", outcome held the repo key, repo_key was empty).
  # `exit` stays the process exit of the measuring run (always 0 here — this lane
  # ends with `[[ "$fail" -eq 0 ]]`); the audit *verdict* lives in `rc`/`outcome`.
  printf '%s\taudit\t%s\t%s\t%s\t0\tnone\t0\t%s\t%s\t%s\t%s\t\t\n' \
    "$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || echo unknown)" \
    "${since_ref:-full}" "$( (cd "$ROOT" && git rev-parse --short HEAD 2>/dev/null) || true )" \
    "${SECONDS:-0}" "$(( pass + fail ))" "$_rc" "$_out" "$_rk" >> "$_lg" 2>/dev/null || true
  # v3.91.1 (CHG-127 self-audit, final-plan §2.2): header + last 500 rows.
  _ln=$(wc -l < "$_lg" 2>/dev/null | tr -d ' ')
  case "$_ln" in ''|*[!0-9]*) _ln=0 ;; esac
  if [[ "$_ln" -gt 501 ]]; then
    # v3.91.2 erratum: never prune `run-full` rows — they are the whole-run cost
    # baseline that `plan` consumes.
    awk 'NR==1 {print; next}
         $2=="run-full" {rf[++n]=$0; next}
         {a[++m]=$0}
         END { for (i=1;i<=n;i++) print rf[i]; s=(m>500?m-499:1); for (i=s;i<=m;i++) print a[i] }' \
      "$_lg" > "$_lg.rot" 2>/dev/null && mv -f "$_lg.rot" "$_lg" 2>/dev/null || rm -f "$_lg.rot" 2>/dev/null
  fi
fi
[[ "$fail" -eq 0 ]]
