#!/usr/bin/env bash
# bootstrap.sh — dev-standards-bootstrap 清单驱动安装器
#
# 把本 Skill 的治理文件按分层清单复制到目标仓库固定落点，替代 SKILL.md 中
# 的手工逐条复制（防接入遗漏）。清单即单一权威源：SKILL.md 只引用本脚本，
# 不再逐条枚举复制步骤。
#
# 设计：
#   - 幂等：目标文件与源一致时跳过并提示 "up to date"。
#   - 防覆盖：目标已有不同内容时展示 diff 并以退出码 2 拒绝；--force 覆盖。
#     例外（v3.50.0）：AGENTS.md 永不覆盖用户内容——有托管标记=只更新标记块
#     （用户区块保留）；无标记差异=保留原文（kept），--force 不越，删除重装可刷新。
#     安装清单（v3.51.0）：<target>/.dev-standards-manifest 记录每文件自安装基线
#     （cksum）——--upgrade 时用户改过的文件一律 kept（--force 显式越），legacy 仓
#     差异文件保守 kept（--force 一次同步并采纳清单）。
#   - 零依赖：bash 3.2+ + cp + diff（macOS/Linux）。
#   - 分层 flags 与 SKILL.md 步骤 4 的可选增强一一对应。
#   - 路径根可配置（v3.15.0）：默认值即历史写死值，不传参 = 行为不变。
#
# Usage:
#   bash scripts/bootstrap.sh [target_root]
#   bash scripts/bootstrap.sh --core|--claude|--ci|--guard|--pipeline|--all [--force] [target_root]
#   bash scripts/bootstrap.sh --docs-dir <path> [--scripts-dir <p>] [--tests-dir <p>] \
#                            [--githooks-dir <p>] [flags] [target_root]
#
# target_root 缺省为当前目录；--core 为默认层（核心文档层）。
set -u
case "${AGENT_GUARD_FORCE_OS:-$(uname -s 2>/dev/null || echo unknown)}" in
  MINGW*|MSYS*|CYGWIN*) export MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*' ;;
esac

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
SKILL_ROOT=$(cd "$SCRIPT_DIR/.." && pwd)
skill_git() (cd "$SKILL_ROOT" && git "$@")
_bs_git_path() {
  case "${AGENT_GUARD_FORCE_OS:-$(uname -s 2>/dev/null || echo unknown)}" in
    MINGW*|MSYS*|CYGWIN*) command -v cygpath >/dev/null 2>&1 && cygpath -m "$1" 2>/dev/null && return 0 ;;
  esac
  printf '%s' "$1"
}
if [[ -f "$SKILL_ROOT/resources/templates/lib-json.sh" ]]; then
  # shellcheck source=/dev/null
  . "$SKILL_ROOT/resources/templates/lib-json.sh"
fi
if [[ -f "$SKILL_ROOT/resources/templates/lib-gov-paths.sh" ]]; then
  # shellcheck source=/dev/null
  . "$SKILL_ROOT/resources/templates/lib-gov-paths.sh"
fi

usage() {
  cat <<'EOF'
Usage: scripts/bootstrap.sh [flags] [target_root]

Flags (layers; default --core when none given):
  --core       核心文档层: AGENTS.md, DEVELOPMENT_STANDARDS.md, CLAUSE_REGISTRY.md, STANDARDS_CHANGELOG.md, METHODOLOGY.md,
               <docs>/STAGE_PLAYBOOK.md (阶段执行手册, v3.61.0),
               methodologies/ (6: development / data-structures / state-trigger-audit / expert-capabilities / project-masters / review-intelligence),
               bugfix-log.md, <docs>/bugs/_templates/ (6),
               <docs>/templates/project/ (3 核总册 P02/P10/P11 + 评审模板; 全量 13 册见 --pack enterprise-masters),
               <docs>/templates/entry/ (变更入口骨架 8 件 + spec-delta.md + 条件件 03.6-ui-spec.md + 形状件 4: 01.5/05/07/09),
               <docs>/README.md (一页文档地图, v3.37.0),
               <docs>/06.5-deployment-config.md, <docs>/06-delivery-summary.md
               (八类最低文档集里原先无模板的两类，CHG-004),
               <tests>/audit-docs-consistency.sh (通用层审计)
  --claude     CLAUDE.md 一行导入
  --ci         工程化兜底: PULL_REQUEST_TEMPLATE.md, <scripts>/check-standards-compliance.sh
  --guard      强制执行包: <scripts>/agent-gate (+ gate-policy.tsv + lib-json.sh + lib-fastpath.py + lib-gov-paths.sh + lib-gate-{staged,docs,evidence,review,ui}.sh + lib-gate-cold.sh), <scripts>/stamp-provenance.sh (文件溯源盖章, v3.17.0), <scripts>/run-and-stamp.sh (运行时证据签名, P2-4),
               <scripts>/ui-probe.sh (可选 UI 几何探针, v4.16.0),
               <scripts>/new-change (变更入口骨架脚手架, v3.38.0),
               <scripts>/session-gate.sh + <scripts>/install-hook-adapter + <scripts>/install-ci-adapter (会话/CI动态适配, v4.7.0),
               <scripts>/bug-autointent (缺陷发现入口, v3.28.0),
               <scripts>/generate-reading-pack.sh (阅读包生成, v3.46.0),
               <githooks>/ (pre-commit/pre-push/commit-msg),
               <scripts>/uninstall-standards (一键卸载: 三层分类+标记核验+共享资产备份移动, v3.41.0),
               <github>/workflows/agent-governance.yml (按目标仓默认分支动态适配),
               .agent-governance.yml, <tests>/governance-smoke.sh (目标仓轻量冒烟自检, v4.9.0; 源仓 run-tests.sh + suite-01..08 自 v5.2.8 起不再下发),
               <tests>/fresh-clone-check.sh (G-ENV 环境等价检查, 随强制包, v3.92.3),
               <scripts>/lib-suite-tree-fingerprint.sh (收据树指纹 lib, 随 fresh-clone-check.sh 同包, v3.79.0; lib-suite-lock.sh/shard-sum.sh/evidence-round.sh 自 v5.2.9 起仅源仓保留)
  --pipeline   管线自动化: artifact-pipeline.yml (按默认分支动态适配 + 单源复制 entry 骨架),
               incident-to-intent.yml, regression-to-bug.yml
  --pack <name[,name]|all>           动态安装 packs/ 扩展包（如 enterprise-masters、standards-modules、all；可用包随 packs/* 目录动态发现）
  --rules-dir <relpath>              为任意 Agent 生成/更新渐进披露规则切片目录（如 .claude/rules、.cursor/rules、.agents/rules；配合 --rules-ext / --rules-glob-key）
  --rules-ext <ext>                  规则切片文件扩展名（可选；默认按目录特征动态推断 .mdc/.md）
  --rules-glob-key <key>             规则切片路径作用域键名（可选；默认按扩展名动态推断 globs/paths）
  --adapt-agent                      按当前运行时与目标仓特征动态探测并合成适合本 Agent 的规则切片
  --extras                           安装实验/可选扩展包（extras/: eval-cases/eval-rescore/behavior-extract/github-reviewer-rescore.yml/mcp-governance-server.sh；默认 --all 不含）
  --all        core + claude + ci + guard + pipeline（不含 --extras；需实验资产请显式加 --extras）
  --upgrade    升级已接入仓库：治理自有文件（规范/方法论/模板/脚本/hooks/workflows/tests）
               更新到本 Skill 携带版本；跳过 live/用户文件（bugfix-log、06-delivery-summary、
               06.5、.agent-governance.yml、governance.local.yml、<docs>/changes/**、<docs>/bugs/BUG-*/）；随后重跑自动接线。
               生成/更新单一真源 governance.manifest.json（兼容迁移旧 .dev-standards-manifest）。
  --merge      与 --upgrade 联用：对有本地修改的托管文件执行冲突安全 3-way merge（base/ours/theirs）；
               无冲突自动融合，重叠冲突写标准冲突标记并退出 1（绝不静默覆盖，支持 --rollback）。
               AGENTS.md 托管块合并（用户区块保留，v3.50.0）。**安装清单归因（v3.51.0）**：
               安装后未改→updated；用户改过→kept 保留（--force 显式越）；legacy 无清单→
               差异文件保守 kept+提示（--force 一次同步并采纳清单）。
               升级前请先提交目标仓库（git history 即备份）。打印版本迁移。
               **只升级用户未显式指定的层**：`--core --upgrade` 就只升 core；一个层 flag 都不给
               才按全量 5 层升级（v3.16.0 修正：此前会静默扩为全量）。
  --check      只读三处版本比对并退出：Skill 携带版本 / Skill 源 vs 远端 / 目标仓已装版本。
               有漂移即 exit 1（可入 CI），无漂移 exit 0。不写任何文件。
  --self-update 只更新 Skill 自身的 git 克隆（pull --ff-only）并退出，不动任何目标仓库。
               用于回答"我的 Skill 副本是不是落后了"——这是与"目标仓要不要升级"不同的问题。
  --derived-report 只读列出从本 Skill 派生出去的 Skill（同目录下声明了 derived_from 的）：
               路径 / derived_from / derived_at / derived_from_version + 本 Skill 携带版本。
               用于判断派生资产是否需要跟上。不写任何文件。
  --print-profile-contract [TARGET]  只读探测目标仓后缀/Monorepo/测试目录并输出画像 JSON 契约（ITEM-15）。
  --verify-profile [TARGET]          只读校验 .agent-governance.yml 中 code_extensions 与 scopes 合法性（ITEM-15）。
  --recommend-profile [TARGET]       只读评估目标仓场景（新项目/存量/升级）并推荐预设 profile（solo-fast|startup|enterprise-audit）。
  --manifest                         只读输出随包下发的规范/模板/脚本相对路径清单（每行一条，exit 0）。
  --json                             与 --recommend-profile 联用时输出单行 JSON。
  --dry-run                          预览安装/升级变更（打印 [dry-run] 计划与统计，不改动目标仓磁盘）。
  --profile <solo-fast|startup|enterprise-audit|auto>
                                     预设治理强度（auto 自动按场景推荐；省略时保留既有配置）。
  --model-tier <high|mid|low>        指定模型能力档位（low 自动落盘 AGENTS.lite.md 并启用单步 ≤2KB 向导）。
  --wizard [--answers <t,c,m>]       交互式 3 问题初始化向导（默认 7 天 advisory 观察期，自动配置 profile/tier）。
  --entry-file <relpath>             为非原生读 AGENTS.md 的客户端生成/同步轻量入口桥接文件（可重复；
                                     含 AGENT_GUARD_ENTRY_FILE 与运行时自动探测，升级自动跟随）。
  --rollback                         回退最近一次升级快照（支持 --rollback [<id>] <目标> 或 --snapshot <id>）
  --force      覆盖目标仓库中内容不同的既有文件（默认冲突时展示 diff 并拒绝）。
               **不越过派生保护**——--force 的语义是"覆盖内容不同的既有文件"，
               不是"覆盖别人派生出来的资产"。
               **对 AGENTS.md 不越（v3.50.0）**——托管块合并/用户版保留语义见 --core。
               **对用户改过的文件（v3.51.0 清单核对）**：--force 是唯一显式覆盖通道，
               覆盖后刷新清单基线；无 --force 一律 kept。
  -h, --help   本帮助

自进化契约（v3.16.0）：派生 Skill 在自己的 SKILL.md frontmatter 声明
  derived_from: dev-standards-bootstrap
后，安装器与升级的**每一条**写入路径都跳过该目录并打印 `derived (skip)`。
源仓不写入该标记，也绝不回收到派生资产。

Path roots (v3.15.0) — 只配置**目录根**：
  --docs-dir <p>       文档根            默认 docs
  --scripts-dir <p>    治理脚本根        默认 scripts
  --tests-dir <p>      测试/审计脚本根   默认 tests
  --githooks-dir <p>   Git Hook 根       默认 .githooks
  解析优先级：CLI flag > 环境变量 AGENT_GUARD_<KEY>_DIR > 目标仓 .agent-governance.yml
              > 内置默认（= 历史写死值）。**不传即用默认，行为与升级前逐字节一致。**
  非默认根会同步写入目标仓 .agent-governance.yml 的 paths.*，并改写模板**内部**的
  路径引用（hooks/adapter 按路径调门禁、workflows 与规范模板按路径引用文档），
  否则门禁会按默认根去找文件而与安装落点不一致（该文件不存在时会一并落一份）。
  刻意不可配置：`.github/`（平台强制位置，换名即流水线失效）与全部契约名
  （AGENTS.md 名、agent-gate 落点名、变更 15 件产物名、缺陷六件套名、
  required-check 名）——可配即失去跨仓比对与迁移能力。

任何层遇到冲突文件时退出 2（fail-closed），已复制的文件保留，重跑 --force 覆盖。
变更起编使用的入口骨架落 <docs>/templates/entry/（8 件 + 条件件 03.6 + 形状件 4：01.5/05/07/09，v3.70.0 CHG-045）、沟通稿正式模板落
<docs>/templates/communication.md（v3.52.0）；它们由 scripts/new-change 与 SKILL.md
指导使用，不随变更号动态落盘。
EOF
}

force=false
upgrade=false
merge_mode=false
dry_run=false
rollback_mode=false
opt_snapshot=""
check_mode=false
self_update=false
derived_report=false
print_profile_contract=false
verify_profile=false
recommend_profile=false
manifest_mode=false
json_out=false
layers=""
layers_explicit=false
target=""
opt_docs=""
opt_scripts=""
opt_tests=""
opt_githooks=""
opt_profile=""
opt_model_tier=""
wizard_mode=false
opt_answers=""
opt_advisory_days=""
opt_packs=()
opt_rules_dir=""
opt_rules_ext=""
opt_rules_glob_key=""
adapt_agent=false
opt_entry_files=()
pending=""
for arg in "$@"; do
  # 取值型 flag：消费紧随其后的一个参数（保持 "$@" 原样，供 --upgrade 重入使用）
  if [[ -n "$pending" ]]; then
    case "$pending" in
      docs)       opt_docs="$arg" ;;
      scripts)    opt_scripts="$arg" ;;
      tests)      opt_tests="$arg" ;;
      githooks)   opt_githooks="$arg" ;;
      snapshot)   opt_snapshot="$arg" ;;
      profile)    opt_profile="$arg" ;;
      model-tier) opt_model_tier="$arg" ;;
      answers)    opt_answers="$arg" ;;
      pack)       opt_packs+=("$arg") ;;
      rules-dir)  opt_rules_dir="$arg" ;;
      rules-ext)  opt_rules_ext="$arg" ;;
      rules-glob-key) opt_rules_glob_key="$arg" ;;
      entry-file) opt_entry_files+=("$arg") ;;
    esac
    pending=""
    continue
  fi
  case "$arg" in
    --core)     layers="$layers core";     layers_explicit=true ;;
    --claude)   layers="$layers claude";   layers_explicit=true ;;
    --ci)       layers="$layers ci";       layers_explicit=true ;;
    --guard)    layers="$layers guard";    layers_explicit=true ;;
    --pipeline) layers="$layers pipeline"; layers_explicit=true ;;
    --extras)   extras_requested=true ;;
    --all)      layers="core claude ci guard pipeline"; layers_explicit=true ;;
    # D4 (v3.16.0): --upgrade must NOT clobber an explicit layer selection.
    # It used to rewrite `layers` unconditionally, so `--core --upgrade` silently
    # became a full 5-layer install. The full set is now applied after parsing,
    # and only when the user named no layer at all.
    --upgrade)  upgrade=true ;;
    --merge)    merge_mode=true ;;
    --dry-run)  dry_run=true ;;
    --rollback) rollback_mode=true ;;
    --snapshot) pending=snapshot ;;
    --snapshot=*) opt_snapshot="${arg#*=}" ;;
    --check)          check_mode=true ;;
    --self-update)    self_update=true ;;
    --derived-report) derived_report=true ;;
    --print-profile-contract) print_profile_contract=true ;;
    --verify-profile) verify_profile=true ;;
    --recommend-profile) recommend_profile=true ;;
    --manifest)       manifest_mode=true ;;
    --json)           json_out=true ;;
    --force)    force=true ;;
    --docs-dir)     pending=docs ;;
    --scripts-dir)  pending=scripts ;;
    --tests-dir)    pending=tests ;;
    --githooks-dir) pending=githooks ;;
    --docs-dir=*)     opt_docs="${arg#*=}" ;;
    --scripts-dir=*)  opt_scripts="${arg#*=}" ;;
    --tests-dir=*)    opt_tests="${arg#*=}" ;;
    --githooks-dir=*) opt_githooks="${arg#*=}" ;;
    --profile)        pending=profile ;;
    --profile=*)      opt_profile="${arg#*=}" ;;
    --model-tier)     pending=model-tier ;;
    --model-tier=*)   opt_model_tier="${arg#*=}" ;;
    --wizard)         wizard_mode=true ;;
    --answers)        pending=answers ;;
    --answers=*)      opt_answers="${arg#*=}" ;;
    --pack)           pending=pack ;;
    --pack=*)         opt_packs+=("${arg#*=}") ;;
    --rules-dir)      pending=rules-dir ;;
    --rules-dir=*)    opt_rules_dir="${arg#*=}" ;;
    --rules-ext)      pending=rules-ext ;;
    --rules-ext=*)    opt_rules_ext="${arg#*=}" ;;
    --rules-glob-key) pending=rules-glob-key ;;
    --rules-glob-key=*) opt_rules_glob_key="${arg#*=}" ;;
    --adapt-agent)    adapt_agent=true ;;
    --entry-file)     pending=entry-file ;;
    --entry-file=*)   opt_entry_files+=("${arg#*=}") ;;
    -h|--help)  usage; exit 0 ;;
    -*)         echo "bootstrap: unknown flag '$arg'" >&2; usage >&2; exit 2 ;;
    *)          if [[ "$rollback_mode" == true && -n "$target" && -z "$opt_snapshot" ]]; then
                  opt_snapshot="$target"
                fi
                target="$arg" ;;
  esac
done
if [[ -n "$pending" ]]; then
  echo "bootstrap: --${pending} requires a path/value argument" >&2
  exit 2
fi
if [[ -n "$opt_profile" ]]; then
  case "$opt_profile" in
    solo-fast|startup|enterprise-audit|auto) ;;
    *) echo "bootstrap: invalid --profile '$opt_profile' (allowed: solo-fast|startup|enterprise-audit|auto)" >&2; exit 2 ;;
  esac
fi
if [[ -n "$opt_model_tier" ]]; then
  case "$opt_model_tier" in
    high|mid|low) ;;
    *) echo "bootstrap: invalid --model-tier '$opt_model_tier' (allowed: high|mid|low)" >&2; exit 2 ;;
  esac
fi
_discover_packs() {
  local d
  for d in "$SKILL_ROOT/packs"/*/; do
    [[ -d "$d" ]] || continue
    d="${d%/}"
    printf '%s\n' "${d##*/}"
  done
}
resolved_packs=()
if [[ ${#opt_packs[@]} -gt 0 ]]; then
  _avail_packs=$(_discover_packs | tr '\n' ' ')
  for _pk_raw in "${opt_packs[@]}"; do
    _old_ifs="$IFS"; IFS=','
    for _pk in $_pk_raw; do
      [[ -n "$_pk" ]] || continue
      if [[ "$_pk" == "all" ]]; then
        while IFS= read -r _dp; do
          [[ -n "$_dp" ]] && resolved_packs+=("$_dp")
        done < <(_discover_packs)
      elif [[ "$_pk" != *"/"* && "$_pk" != *".."* && -d "$SKILL_ROOT/packs/$_pk" ]]; then
        resolved_packs+=("$_pk")
      else
        IFS="$_old_ifs"
        echo "bootstrap: invalid --pack '$_pk' (available: ${_avail_packs% })" >&2; exit 2
      fi
    done
    IFS="$_old_ifs"
  done
fi
if [[ -n "$opt_rules_dir" ]]; then
  opt_rules_dir="${opt_rules_dir#./}"
  opt_rules_dir="${opt_rules_dir%/}"
  if [[ -z "$opt_rules_dir" || "$opt_rules_dir" == /* || "$opt_rules_dir" == *".."* ]]; then
    echo "bootstrap: invalid --rules-dir '$opt_rules_dir' (must be a safe relative path)" >&2; exit 2
  fi
fi
if [[ -n "$opt_rules_ext" ]]; then
  [[ "$opt_rules_ext" == .* ]] || opt_rules_ext=".$opt_rules_ext"
  if [[ "$opt_rules_ext" == *"/"* || "$opt_rules_ext" == *".."* || "$opt_rules_ext" == "." ]]; then
    echo "bootstrap: invalid --rules-ext '$opt_rules_ext'" >&2; exit 2
  fi
fi
if [[ -n "$opt_rules_glob_key" ]]; then
  if [[ ! "$opt_rules_glob_key" =~ ^[A-Za-z0-9_-]+$ ]]; then
    echo "bootstrap: invalid --rules-glob-key '$opt_rules_glob_key'" >&2; exit 2
  fi
fi
if [[ "$upgrade" == true && "$layers_explicit" != true ]]; then
  layers="core claude ci guard pipeline"
fi
if [[ "${extras_requested:-false}" == true ]]; then
  if [[ -n "$layers" ]]; then layers="$layers extras"; else layers="extras"; fi
fi
[[ -n "$layers" ]] || layers="core"
[[ -n "$target" ]] || target="$PWD"

# --- shared readers (v3.16.0) -----------------------------------------------
# Three version sources, read the same way everywhere:
#   carried   — the version THIS skill copy ships (standards footer, sole authority)
#   installed — what the target repo currently has
#   source    — whether the skill checkout itself is behind its git upstream
carried_version() {
  grep -oE '规范版本：v[0-9.]+' "$SKILL_ROOT/resources/DEVELOPMENT_STANDARDS.md" 2>/dev/null \
    | head -1 | grep -oE '[0-9.]+' || true
}
installed_version() { # <target-root> <docs-dir>
  grep -oE '规范版本：v[0-9.]+' "$1/$2/DEVELOPMENT_STANDARDS.md" 2>/dev/null \
    | head -1 | grep -oE '[0-9.]+' || true
}
# Numeric dotted compare, up to 3 fields, BSD/GNU-portable (no `sort -V`).
# ver_ge a b -> success when a >= b.
ver_ge() {
  local a="$1" b="$2" i x y
  local -a A B
  IFS='.' read -r -a A <<< "$a" 2>/dev/null || A=()
  IFS='.' read -r -a B <<< "$b" 2>/dev/null || B=()
  for i in 0 1 2; do
    x="${A[$i]:-0}"; y="${B[$i]:-0}"
    [[ "$x" =~ ^[0-9]+$ ]] || x=0
    [[ "$y" =~ ^[0-9]+$ ]] || y=0
    (( 10#$x > 10#$y )) && return 0
    (( 10#$x < 10#$y )) && return 1
  done
  return 0
}
# skill_source_state -> up-to-date | behind:<n> | diverged | unknown:<why>
# Never mutates the checkout: fetch is read-only, and a dirty tree short-circuits
# (we must not compare, let alone pull, on top of uncommitted local evolution).
skill_source_state() {
  if [[ ! -e "$SKILL_ROOT/.git" ]]; then printf 'unknown:not-a-git-checkout'; return 0; fi
  if ! command -v git >/dev/null 2>&1; then printf 'unknown:git-not-found'; return 0; fi
  if [[ -n "$(skill_git status --porcelain 2>/dev/null)" ]]; then
    printf 'unknown:working-tree-dirty'; return 0
  fi
  GIT_TERMINAL_PROMPT=0 skill_git fetch --quiet 2>/dev/null \
    || { printf 'unknown:fetch-failed'; return 0; }
  skill_git rev-parse --abbrev-ref --symbolic-full-name '@{u}' >/dev/null 2>&1 \
    || { printf 'unknown:no-upstream'; return 0; }
  local behind ahead
  behind=$(skill_git rev-list --count 'HEAD..@{u}' 2>/dev/null || echo 0)
  ahead=$(skill_git rev-list --count '@{u}..HEAD' 2>/dev/null || echo 0)
  if [[ "$behind" -gt 0 && "$ahead" -gt 0 ]]; then printf 'diverged'
  elif [[ "$behind" -gt 0 ]]; then printf 'behind:%s' "$behind"
  else printf 'up-to-date'; fi
}
# --- Agent self-evolution contract (v3.16.0) --------------------------------
# A skill derived from this one declares `derived_from:` in its SKILL.md
# frontmatter. That voluntary marker is the ONLY protection it has: the source
# repo never writes it, and the installer never writes INTO such a directory.
# Rationale: derived skills are optimised for one project/agent and evolve
# independently — overwriting them destroys work this repo cannot reconstruct.
#
# Parse the FRONTMATTER ONLY. A whole-file grep would also match the worked
# example inside SKILL.md's own "Agent 自进化契约" section — which made this
# report the source repo as a derived skill of itself (and would have made the
# write guard refuse a legitimate install into this very repo).
frontmatter() { # <skill-md> -> frontmatter block only
  local f="$1"
  [[ -f "$f" ]] || return 0
  awk 'NR==1 && /^---[[:space:]]*$/ { infm=1; next }
       infm && /^---[[:space:]]*$/ { exit }
       infm { print }' "$f" 2>/dev/null
}
fm_get() { # <skill-md> <key> -> frontmatter value, or empty
  local f="$1" k="$2"
  frontmatter "$f" | sed -nE "s/^${k}:[[:space:]]*//p" 2>/dev/null \
    | head -n 1 | tr -d "[:space:]\"'" || true
}
derived_of() { # <dir> -> declared derived_from value, or empty
  fm_get "$1/SKILL.md" derived_from
}
derived_skills_in() { # <parent-dir> -> "path|derived_from|derived_at|derived_from_version"
  local d="$1" sub f df da dv
  [[ -d "$d" ]] || return 0
  for sub in "$d"/*/; do
    [[ -d "$sub" ]] || continue
    f="$sub/SKILL.md"
    [[ -f "$f" ]] || continue
    df=$(derived_of "${sub%/}")
    [[ -n "$df" ]] || continue
    da=$(fm_get "$f" derived_at)
    dv=$(fm_get "$f" derived_from_version)
    printf '%s|%s|%s|%s\n' "${sub%/}" "$df" "${da:-未声明}" "${dv:-未声明}"
  done
  return 0
}

# --- --self-update (v3.16.0, D3) --------------------------------------------
# Pull the skill checkout itself and nothing else. Exists because --upgrade
# conflates two different questions ("is my skill copy current?" vs "is this
# target repo current?"); --check answers both, --self-update acts on the first.
if [[ "$self_update" == true ]]; then
  st=$(skill_source_state)
  echo "self-update: skill dir   $SKILL_ROOT"
  echo "self-update: carried     v$(carried_version)"
  case "$st" in
    up-to-date)
      echo "self-update: source      already up to date"
      exit 0 ;;
    behind:*)
      echo "self-update: source      behind upstream by ${st#behind:} commit(s) — pulling"
      if GIT_TERMINAL_PROMPT=0 skill_git pull --ff-only -q 2>/dev/null; then
        echo "self-update: pulled      now carrying v$(carried_version)"
        exit 0
      fi
      echo "self-update: pull failed — resolve manually: git -C \"$SKILL_ROOT\" pull" >&2
      exit 1 ;;
    diverged)
      echo "self-update: source      diverged from upstream (local commits + remote commits) — resolve manually: git -C \"$SKILL_ROOT\" pull --rebase" >&2
      exit 1 ;;
    *)
      echo "self-update: source      cannot compare (${st#unknown:}) — reinstall via git clone to enable self-update" >&2
      exit 1 ;;
  esac
fi

# CHG-014 / REQ-073: --upgrade first self-updates the skill source (when it is
# a git clone with a clean tree), so "全面升级" = source latest + target sync.
# If the pull actually changed files, re-exec so the NEW installer code runs
# (bash must never execute a script file that changed underneath it).
if [[ "$upgrade" == true && "$dry_run" != true && "$rollback_mode" != true && "$manifest_mode" != true ]]; then
  if [[ -e "$SKILL_ROOT/.git" ]] && command -v git >/dev/null 2>&1; then
    if [[ -n "$(skill_git status --porcelain 2>/dev/null)" ]]; then
      echo "NOTE       skill repo has uncommitted changes — skipping self-update; run with a clean skill repo for a full upgrade" >&2
    else
      before=$(skill_git rev-parse HEAD 2>/dev/null || true)
      if GIT_TERMINAL_PROMPT=0 skill_git pull --ff-only -q 2>/dev/null; then
        after=$(skill_git rev-parse HEAD 2>/dev/null || true)
        if [[ -n "$before" && -n "$after" && "$before" != "$after" ]]; then
          echo "self-update skill repo: ${before:0:9} -> ${after:0:9} (re-executing with updated installer)"
          exec bash "$SCRIPT_DIR/bootstrap.sh" "$@"
        fi
      else
        echo "NOTE       skill repo self-update (git pull) failed — continuing with the local version; update the skill repo manually for a full upgrade" >&2
      fi
    fi
  else
    # D1 (v3.15.0): a non-git install (the common case for a copied Skill dir)
    # used to skip self-update in total silence while still reporting success —
    # the user believed the upgrade ran. Say it out loud instead.
    if [[ ! -e "$SKILL_ROOT/.git" ]]; then
      echo "NOTE       self-update unavailable: skill dir is not a git checkout ($SKILL_ROOT) — using the local copy as-is. Reinstall via git clone or scripts/install.sh for a full upgrade." >&2
    else
      echo "NOTE       self-update unavailable: git not found on PATH — using the local copy as-is." >&2
    fi
  fi
fi

[[ "$manifest_mode" == true || -d "$target" ]] || { echo "bootstrap: target is not a directory: $target" >&2; exit 2; }

# --- path roots (v3.15.0) ---------------------------------------------------
# Directory ROOTS are configurable. Each built-in default IS the historical
# hardcoded value, so "flag not passed" == "byte-identical behaviour to before".
# Precedence: CLI flag > AGENT_GUARD_<KEY>_DIR env > target .agent-governance.yml
#             > built-in default.
cfg_path() { # key default yml-file
  local k="$1" d="$2" f="${3:-}" v=""
  if [[ -n "$f" && -f "$f" ]] && command -v gov_path_yml >/dev/null 2>&1; then
    v=$(gov_path_yml "$f" "$k")
  fi
  [[ -n "$v" ]] || v="$d"
  printf '%s' "$v"
}
GOV_YML="$target/.agent-governance.yml"
DOCS_DIR="${opt_docs:-${AGENT_GUARD_DOCS_DIR:-$(cfg_path docs docs "$GOV_YML")}}"
SCRIPTS_DIR="${opt_scripts:-${AGENT_GUARD_SCRIPTS_DIR:-$(cfg_path scripts scripts "$GOV_YML")}}"
TESTS_DIR="${opt_tests:-${AGENT_GUARD_TESTS_DIR:-$(cfg_path tests tests "$GOV_YML")}}"
GITHOOKS_DIR="${opt_githooks:-${AGENT_GUARD_GITHOOKS_DIR:-$(cfg_path githooks .githooks "$GOV_YML")}}"

# --- --derived-report (v3.16.0) ---------------------------------------------
# Read-only inventory of the skills derived from this one. Purpose: make the
# self-evolution contract visible — "which of my assets are derived, on what
# basis, and has the source moved on?" — without ever writing to them.
if [[ "$derived_report" == true ]]; then
  skills_root=$(dirname "$SKILL_ROOT")
  echo "derived-report: skills root $skills_root"
  echo "derived-report: carried     v$(carried_version)"
  rep=$(derived_skills_in "$skills_root")
  if [[ -z "$rep" ]]; then
    echo "derived        (none declares derived_from under $skills_root)"
  else
    while IFS='|' read -r p df da dv; do
      [[ -n "$p" ]] || continue
      printf 'derived        %s\n' "$p"
      printf '               derived_from=%s  derived_at=%s  derived_from_version=%s\n' "$df" "$da" "$dv"
    done <<< "$rep"
  fi
  exit 0
fi

if [[ "$rollback_mode" == true ]]; then
  _rb_root="$target/.agent-state/upgrade-snapshots"
  _rb_id="$opt_snapshot"
  if [[ -z "$_rb_id" ]]; then
    _rb_id=$(LC_ALL=C ls -1 "$_rb_root" 2>/dev/null | sort | tail -n 1 || true)
  fi
  [[ -n "$_rb_id" && -s "$_rb_root/$_rb_id/manifest.tsv" ]] || {
    echo "bootstrap: --rollback failed — no upgrade snapshot found under $_rb_root" >&2
    exit 2
  }
  _rb_dir="$_rb_root/$_rb_id"
  _rb_res=0 _rb_rem=0
  while IFS=$'\t' read -r _rk _rrel; do
    [[ -n "$_rk" && -n "$_rrel" ]] || continue
    case "$_rk" in
      existed)
        if [[ -f "$_rb_dir/files/$_rrel" ]]; then
          if [[ "$dry_run" == true ]]; then echo "[dry-run] would restore $_rrel"
          else mkdir -p "$(dirname "$target/$_rrel")"; cp -p "$_rb_dir/files/$_rrel" "$target/$_rrel"; fi
          _rb_res=$(( _rb_res + 1 ))
        fi ;;
      added)
        if [[ -e "$target/$_rrel" ]]; then
          if [[ "$dry_run" == true ]]; then echo "[dry-run] would remove $_rrel"
          else rm -f "$target/$_rrel"; fi
          _rb_rem=$(( _rb_rem + 1 ))
        fi ;;
    esac
  done < "$_rb_dir/manifest.tsv"
  if [[ "$dry_run" != true && -d "$_rb_dir/manifest-base" ]]; then
    rm -rf "$target/.agent-state/manifest-base"
    cp -Rp "$_rb_dir/manifest-base" "$target/.agent-state/manifest-base" 2>/dev/null || true
  fi
  echo "bootstrap: rollback $([[ "$dry_run" == true ]] && echo "dry-run" || echo "complete") from .agent-state/upgrade-snapshots/$_rb_id (restored=$_rb_res removed=$_rb_rem)"
  exit 0
fi

# --- --recommend-profile / --profile auto (CHG-170) ---------------------------
detect_recommended_profile() { # <target> -> sets REC_SCENARIO REC_PROFILE REC_REASON REC_CODE_FILES REC_COMMITS
  local t="$1" existing_prof="" commits=0 code_files=0 wf_count=0
  if [[ -f "$t/$DOCS_DIR/DEVELOPMENT_STANDARDS.md" ]]; then
    REC_SCENARIO="upgrade"
    if [[ -f "$t/.agent-governance.yml" ]]; then
      existing_prof=$(sed -nE 's/^[[:space:]]*governance_profile:[[:space:]]*([^#]*).*$/\1/p' "$t/.agent-governance.yml" 2>/dev/null | head -n 1 | tr -d "[:space:]\"'" || true)
    fi
    REC_PROFILE="${existing_prof:-enterprise-audit}"
    REC_REASON="already governed — run --upgrade (live files and existing profile preserved)"
    REC_CODE_FILES=0
    REC_COMMITS=0
    return 0
  fi
  code_files=$(find "$t" -maxdepth 4 -type f \
    -not -path '*/.git/*' -not -path '*/.agent-state/*' -not -path '*/node_modules/*' \
    -not -path '*/target/*' -not -path '*/dist/*' -not -path '*/vendor/*' 2>/dev/null \
    | grep -cE '\.(c|cc|cpp|cs|go|java|js|jsx|kt|kts|php|py|rb|rs|scala|sh|sql|swift|ts|tsx|vue)$' || true)
  if [[ -e "$t/.git" ]] && command -v git >/dev/null 2>&1; then
    commits=$(cd "$t" && git rev-list --count HEAD 2>/dev/null || echo 0)
  fi
  if [[ -d "$t/.github/workflows" ]]; then
    wf_count=$(find "$t/.github/workflows" -maxdepth 1 -type f \( -name '*.yml' -o -name '*.yaml' \) 2>/dev/null | wc -l | tr -d '[:space:]')
  fi
  REC_CODE_FILES="${code_files:-0}"
  REC_COMMITS="${commits:-0}"
  if [[ ! -e "$t/.git" ]] || [[ "$REC_CODE_FILES" -le 15 && "$REC_COMMITS" -le 5 ]]; then
    REC_SCENARIO="fresh-repo"
    REC_PROFILE="solo-fast"
    REC_REASON="new or small repo (code_files=$REC_CODE_FILES, commits=$REC_COMMITS) — advisory mode for low friction"
  elif [[ "$REC_CODE_FILES" -ge 150 || -f "$t/.github/CODEOWNERS" || "${wf_count:-0}" -ge 3 ]]; then
    REC_SCENARIO="existing-project"
    REC_PROFILE="enterprise-audit"
    REC_REASON="large or governed codebase (code_files=$REC_CODE_FILES, workflows=${wf_count:-0}) — strict audit gates"
  else
    REC_SCENARIO="existing-project"
    REC_PROFILE="startup"
    REC_REASON="existing codebase (code_files=$REC_CODE_FILES, commits=$REC_COMMITS) — ratchet keeps legacy advisory and enforces strict on new changes"
  fi
}

if [[ "$recommend_profile" == true ]]; then
  detect_recommended_profile "$target"
  if [[ "$REC_SCENARIO" == "upgrade" ]]; then
    _rec_cmd="bash scripts/bootstrap.sh --upgrade \"$target\""
  else
    _rec_cmd="bash scripts/bootstrap.sh --all --profile $REC_PROFILE \"$target\""
  fi
  if [[ "$json_out" == true ]]; then
    _rj_tgt=$(json_escape "$target" 2>/dev/null || printf '%s' "$target")
    _rj_rsn=$(json_escape "$REC_REASON" 2>/dev/null || printf '%s' "$REC_REASON")
    _rj_cmd=$(json_escape "$_rec_cmd" 2>/dev/null || printf '%s' "$_rec_cmd")
    printf '{"scenario":"%s","recommended_profile":"%s","reason":"%s","code_files":%s,"commits":%s,"suggested_command":"%s"}\n' \
      "$REC_SCENARIO" "$REC_PROFILE" "$_rj_rsn" "$REC_CODE_FILES" "$REC_COMMITS" "$_rj_cmd"
  else
    echo "recommend: scenario=$REC_SCENARIO  recommended_profile=$REC_PROFILE"
    echo "reason:    $REC_REASON"
    echo "tiers:     solo-fast (advisory) | startup (ratchet) | enterprise-audit (strict)"
    echo "command:   $_rec_cmd"
  fi
  exit 0
fi

_profile_explicit=false
if [[ "$wizard_mode" == true ]]; then
  _w_tm="" _w_cp="" _w_mt="" _w_extra="" _w_tier="" _w_tmode="" _w_edoc="AGENTS.md" _w_adv_until=""
  if [[ -n "$opt_answers" ]]; then
    _w_oifs="$IFS"; IFS=','
    read -r _w_tm _w_cp _w_mt _w_extra <<< "$opt_answers" || true
    IFS="$_w_oifs"
    [[ -z "$_w_extra" && -n "$_w_tm" && -n "$_w_cp" && -n "$_w_mt" ]] || { echo "bootstrap: --answers must be <team>,<compliance>,<model_tier>" >&2; exit 2; }
  elif [[ -t 0 ]]; then
    printf 'Q1 Team size (solo|team|org) [team]: ' >&2; IFS= read -r _w_tm || true
    printf 'Q2 Compliance (low|standard|high) [standard]: ' >&2; IFS= read -r _w_cp || true
    printf 'Q3 Primary model tier (low|mid|high) [mid]: ' >&2; IFS= read -r _w_mt || true
  else
    IFS= read -r _w_tm || true; IFS= read -r _w_cp || true; IFS= read -r _w_mt || true
  fi
  _w_tm="${_w_tm:-team}"; _w_cp="${_w_cp:-standard}"; _w_mt="${_w_mt:-mid}"
  case "$_w_tm" in solo|team|org) ;; *) echo "bootstrap: invalid wizard team '$_w_tm'" >&2; exit 2 ;; esac
  case "$_w_cp" in low|standard|high) ;; *) echo "bootstrap: invalid wizard compliance '$_w_cp'" >&2; exit 2 ;; esac
  case "$_w_mt" in low|mid|high) ;; *) echo "bootstrap: invalid wizard model_tier '$_w_mt'" >&2; exit 2 ;; esac
  if [[ "$_w_cp" == "high" || "$_w_tm" == "org" ]]; then
    opt_profile="enterprise-audit"; _w_tier="enterprise"; _w_tmode="strict"
  elif [[ "$_w_tm" == "solo" && "$_w_cp" == "low" ]]; then
    opt_profile="solo-fast"; _w_tier="lite"; _w_tmode="advisory"
  else
    opt_profile="startup"; _w_tier="standard"; _w_tmode="ratchet"
  fi
  opt_model_tier="${opt_model_tier:-$_w_mt}"
  [[ "$opt_model_tier" == "low" ]] && _w_edoc="AGENTS.lite.md"
  opt_advisory_days=7
  _w_adv_until=$(date -u -v+7d +%Y-%m-%d 2>/dev/null || date -u -d '+7 days' +%Y-%m-%d 2>/dev/null || true)
  if [[ -z "$_w_adv_until" ]] && command -v python3 >/dev/null 2>&1; then
    _w_adv_until=$(python3 -c 'import datetime; print((datetime.datetime.utcnow()+datetime.timedelta(days=7)).strftime("%Y-%m-%d"))' 2>/dev/null || true)
  fi
  _w_adv_until="${_w_adv_until:-$(date -u +%Y-%m-%d 2>/dev/null || echo 2026-12-14)}"
  _profile_explicit=true
  if [[ "$dry_run" == true ]]; then
    if [[ "$json_out" == true ]]; then
      printf '{"wizard":true,"dry_run":true,"team_size":"%s","compliance":"%s","model_tier":"%s","tier":"%s","governance_profile":"%s","entry_doc":"%s","enforcement_mode":"advisory","advisory_until":"%s","target_mode":"%s"}\n' \
        "$_w_tm" "$_w_cp" "$opt_model_tier" "$_w_tier" "$opt_profile" "$_w_edoc" "$_w_adv_until" "$_w_tmode"
    else
      echo "[dry-run] wizard: tier=$_w_tier profile=$opt_profile model_tier=$opt_model_tier entry_doc=$_w_edoc mode=advisory (until $_w_adv_until -> $_w_tmode)"
    fi
    exit 0
  fi
elif [[ "$opt_profile" == "auto" ]]; then
  detect_recommended_profile "$target"
  if [[ "$REC_SCENARIO" == "upgrade" && -f "$GOV_YML" ]]; then
    opt_profile=""
  else
    opt_profile="$REC_PROFILE"
    echo "auto-profile: scenario=$REC_SCENARIO recommended_profile=$REC_PROFILE ($REC_REASON)"
  fi
elif [[ -n "$opt_profile" ]]; then
  _profile_explicit=true
fi

# --- --print-profile-contract / --verify-profile (v4.7.0, CHG-152, ITEM-15) --
if [[ "$print_profile_contract" == true ]]; then
  _pc_exts=$(find "$target" -maxdepth 4 -type f \
    -not -path '*/.git/*' -not -path '*/.agent-state/*' -not -path '*/node_modules/*' \
    -not -path '*/target/*' -not -path '*/dist/*' 2>/dev/null \
    | awk -F/ '{f=$NF; if (f ~ /\.[A-Za-z0-9_+]+$/) { sub(/^.*\./, "", f); c[f]++ }} END { for (k in c) printf "%d %s\n", c[k], k }' \
    | sort -rn -k1,1 -k2,2 | awk '{print $2}' | head -n 20 | paste -sd, - || true)
  _pc_target_esc=$(json_escape "$target" 2>/dev/null || printf '%s' "$target" | tr '\t\n\r' '   ' | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g')
  _pc_mono=""
  for _d in packages apps services modules libs; do
    [[ -d "$target/$_d" ]] && _pc_mono="${_pc_mono:+${_pc_mono},}\"${_d}\""
  done
  _pc_tests=""
  for _d in tests test spec __tests__; do
    [[ -d "$target/$_d" ]] && _pc_tests="${_pc_tests:+${_pc_tests},}\"${_d}\""
  done
  cat <<EOF
{
  "contract_version": "1",
  "target": "${_pc_target_esc}",
  "detected_extensions": "${_pc_exts}",
  "monorepo_roots": [${_pc_mono}],
  "test_dirs": [${_pc_tests}],
  "governance_yml_schema": {
    "code_extensions": "comma-separated extensions without leading dots (e.g. proto,tf,graphql)",
    "scopes": "list of workspace/monorepo module paths under repo root",
    "smoke_paths": "comma-separated ERE triggers for GATE-E111",
    "full_test_patterns": "comma-separated anchored EREs for session-gate full_suite telemetry",
    "test_weakening_patterns": "comma-separated EREs extending GATE-E160"
  }
}
EOF
  exit 0
fi

if [[ "$verify_profile" == true ]]; then
  [[ -f "$GOV_YML" ]] || { echo "bootstrap: --verify-profile failed — missing $GOV_YML" >&2; exit 2; }
  _vp_ext=$(sed -nE "s/^[[:space:]]*code_extensions:[[:space:]]*([^#]*).*$/\1/p" "$GOV_YML" 2>/dev/null | head -n 1 | tr -d "[:space:]\"'" || true)
  if [[ -n "$_vp_ext" ]] && [[ ! "$_vp_ext" =~ ^[A-Za-z0-9_+]+(,[A-Za-z0-9_+]+)*$ ]]; then
    echo "bootstrap: --verify-profile failed — invalid code_extensions '$_vp_ext' (expected comma-separated alphanumeric tokens without leading dots)" >&2
    exit 2
  fi
  if grep -qE '^scopes:[[:space:]]*$' "$GOV_YML" 2>/dev/null; then
    _vp_scopes=$(awk '
      /^scopes:[[:space:]]*$/ { in_s=1; next }
      in_s && /^[^[:space:]#]/ { exit }
      in_s && /^[[:space:]]+(-|[A-Za-z0-9_.-]+:)/ {
        s=$0
        sub(/#.*$/, "", s)
        sub(/^[[:space:]]*(-|[A-Za-z0-9_.-]+:)[[:space:]]*/, "", s)
        gsub(/["'\''[:space:]]/, "", s)
        if (s != "") print s
      }
    ' "$GOV_YML" 2>/dev/null || true)
    while IFS= read -r _vp_sd; do
      [[ -n "$_vp_sd" ]] || continue
      if [[ ! -d "$target/$_vp_sd" ]]; then
        echo "bootstrap: --verify-profile failed — scope directory not found: $target/$_vp_sd" >&2
        exit 2
      fi
    done <<< "$_vp_scopes"
  fi
  echo "bootstrap: profile verified ($GOV_YML)"
  exit 0
fi

# --- --check (v3.16.0, D3) --------------------------------------------------
# Read-only three-way version report. --upgrade only ever compared the TARGET
# repo against the carried version; it never asked whether the skill copy itself
# was stale. Answer both, exit non-zero on drift so this can gate CI.
if [[ "$check_mode" == true ]]; then
  carried=$(carried_version)
  installed=$(installed_version "$target" "$DOCS_DIR")
  st=$(skill_source_state)
  drift=0
  printf 'check: carried    v%s   (skill: %s)\n' "${carried:-unknown}" "$SKILL_ROOT"
  case "$st" in
    up-to-date)
      printf 'check: skill      up to date with upstream\n' ;;
    behind:*)
      printf 'check: skill      BEHIND upstream by %s commit(s) — run --self-update\n' "${st#behind:}"; drift=1 ;;
    diverged)
      printf 'check: skill      DIVERGED from upstream — resolve manually\n'; drift=1 ;;
    *)
      printf 'check: skill      cannot compare (%s)\n' "${st#unknown:}" ;;
  esac
  if [[ -z "$installed" ]]; then
    printf 'check: target     not installed (%s/%s/DEVELOPMENT_STANDARDS.md missing)\n' "$target" "$DOCS_DIR"
    drift=1
  elif [[ "$installed" == "$carried" ]]; then
    printf 'check: target     v%s   up to date\n' "$installed"
  elif ver_ge "$installed" "$carried"; then
    printf 'check: target     v%s   AHEAD of this skill (v%s) — skill copy is stale\n' "$installed" "$carried"
    drift=1
  else
    printf 'check: target     v%s -> v%s   UPGRADE AVAILABLE (run --upgrade)\n' "$installed" "$carried"
    drift=1
  fi
  if [[ "$drift" -eq 0 ]]; then
    echo "check: in sync"
    exit 0
  fi
  echo "check: drift detected" >&2
  exit 1
fi

# --- derived-asset write guard (v3.16.0) ------------------------------------
# The contract says the installer never writes INTO a derived skill: its own
# evolution would be overwritten and this repo cannot reconstruct it. Hard
# refusal — `--force` deliberately does NOT override it (--force means
# "overwrite files with different content", not "overwrite someone's asset").
TARGET_DERIVED=$(derived_of "$target")
if [[ -n "$TARGET_DERIVED" ]]; then
  echo "bootstrap: refusing to install into a derived skill directory" >&2
  echo "bootstrap:   target       $target" >&2
  echo "bootstrap:   derived_from $TARGET_DERIVED" >&2
  echo "bootstrap: derived skills evolve on their own and are never overwritten by their source (standards §1.1, v3.16.0). --force does not override this." >&2
  exit 2
fi

# --- in-template path substitution (v3.15.0) --------------------------------
# A non-default root changes paths *inside* the templates too: Git hooks and the
# client adapter invoke the gate by path, and the workflows / standards templates
# reference the docs tree. Substituting at install time keeps the runtime free of
# config parsing — and the comparison below runs against the SUBSTITUTED source,
# so idempotency still holds (comparing against the raw template would report
# "updated" on every single --upgrade).
PATHS_CUSTOM=0
if [[ "$DOCS_DIR" != "docs" || "$SCRIPTS_DIR" != "scripts" || "$TESTS_DIR" != "tests" || "$GITHOOKS_DIR" != ".githooks" ]]; then
  PATHS_CUSTOM=1
fi
# v4.5.1 (CHG-150, REQ-1406): detect target repo's default branch so GitHub
# workflows trigger on `master` / `develop` / etc. instead of hardcoding `main`.
detect_default_branch() { # <target> -> branch name (defaults to main)
  local t="$1" b=""
  if [[ -n "${AGENT_GUARD_DEFAULT_BRANCH:-}" ]]; then
    printf '%s' "$AGENT_GUARD_DEFAULT_BRANCH"
    return 0
  fi
  if command -v git >/dev/null 2>&1 && [[ -d "$t" ]]; then
    b=$(
      cd "$t" 2>/dev/null || exit 1
      git rev-parse --git-dir >/dev/null 2>&1 || exit 1
      _br=$(git symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null || true)
      _br="${_br#origin/}"
      if [[ -z "$_br" ]]; then
        if git show-ref --verify --quiet refs/heads/main 2>/dev/null; then
          _br="main"
        elif git show-ref --verify --quiet refs/heads/master 2>/dev/null; then
          _br="master"
        else
          _br=$(git symbolic-ref --short HEAD 2>/dev/null || true)
        fi
      fi
      printf '%s' "$_br"
    ) || b=""
  fi
  case "$b" in ''|*[!A-Za-z0-9._/-]*) b="main" ;; esac
  printf '%s' "$b"
}
TARGET_DEFAULT_BRANCH=$(detect_default_branch "$target")
# v3.93.0 (CHG-130, REQ-1300): sed replacement strings are not literals — a root
# containing & (whole match), \ or the | delimiter used to produce silently wrong
# paths. Escape the replacement, never the pattern.
sed_repl_escape() { printf '%s' "$1" | sed -e 's/[\\&|]/\\&/g'; }
needs_transform() { # <src>
  [[ "$PATHS_CUSTOM" == 1 ]] && return 0
  case "${1##*/}" in
    AGENTS.md|DEVELOPMENT_STANDARDS.md|STAGE_PLAYBOOK.md|METHODOLOGY.md|expert-capabilities.md|project-masters.md) return 0 ;;
  esac
  grep -qF 'resources/methodologies/' "$1" 2>/dev/null && return 0
  if [[ "$TARGET_DEFAULT_BRANCH" != "main" ]]; then
    case "${1##*/}" in
      github-agent-governance.yml|github-artifact-pipeline.yml) return 0 ;;
    esac
  fi
  return 1
}
transform_src() { # src -> stdout
  local e_docs e_scripts e_tests e_gh e_docs_q e_scripts_q e_tests_q e_gh_q e_branch
  e_docs=$(sed_repl_escape "$DOCS_DIR"); e_scripts=$(sed_repl_escape "$SCRIPTS_DIR")
  e_tests=$(sed_repl_escape "$TESTS_DIR"); e_gh=$(sed_repl_escape "$GITHOOKS_DIR")
  e_branch=$(sed_repl_escape "$TARGET_DEFAULT_BRANCH")
  # v3.93.0 (CHG-130, REQ-1300): `$(cfg_path <key> <default>)` takes its default
  # UNQUOTED in the templates, so a root containing `&`, spaces or glob chars
  # became shell syntax in the installed script (`docs&x` ran a background `x`).
  # Shell-quote those defaults with bash %q, then sed-escape the quoted form.
  e_docs_q=$(sed_repl_escape "$(printf '%q' "$DOCS_DIR")")
  e_scripts_q=$(sed_repl_escape "$(printf '%q' "$SCRIPTS_DIR")")
  e_tests_q=$(sed_repl_escape "$(printf '%q' "$TESTS_DIR")")
  e_gh_q=$(sed_repl_escape "$(printf '%q' "$GITHOOKS_DIR")")
  # `.agent-governance.yml` carries the roots *themselves* (the `paths:` block,
  # plus the derived change_root / bugs_root). The generic rules below all
  # require a trailing "/", so none of them can match `  docs: docs` — without
  # this branch the installed file would differ from transform_src(template),
  # and the NEXT run's same_as_src() would see "template vs pinned" and abort
  # with CONFLICT (bootstrap is contractually idempotent, so that is a bug, not
  # a warning). Pin the six keys here instead of patching the file afterwards.
  if [[ "${1##*/}" == "agent-governance.yml" ]]; then
    sed -E \
      -e "s|^([[:space:]]*docs:[[:space:]]*)[^#]*|\1${e_docs} |" \
      -e "s|^([[:space:]]*scripts:[[:space:]]*)[^#]*|\1${e_scripts} |" \
      -e "s|^([[:space:]]*tests:[[:space:]]*)[^#]*|\1${e_tests} |" \
      -e "s|^([[:space:]]*githooks:[[:space:]]*)[^#]*|\1${e_gh} |" \
      -e "s|^([[:space:]]*change_root:[[:space:]]*)[^#]*|\1${e_docs}/changes |" \
      -e "s|^([[:space:]]*bugs_root:[[:space:]]*)[^#]*|\1${e_docs}/bugs |" \
      "$1"
    return 0
  fi
  local _br_expr=""
  if [[ "$TARGET_DEFAULT_BRANCH" != "main" ]]; then
    case "${1##*/}" in
      github-agent-governance.yml|github-artifact-pipeline.yml)
        _br_expr="s|branches: \\[main\\]|branches: [${e_branch}]|g" ;;
    esac
  fi
  sed ${_br_expr:+-e "$_br_expr"} \
      -e "s|scripts/install-hook-adapter|$e_scripts/install-hook-adapter|g" \
      -e "s|scripts/install-ci-adapter|$e_scripts/install-ci-adapter|g" \
      -e "s|scripts/lib-gov-paths\.sh|$e_scripts/lib-gov-paths.sh|g" \
      -e "s|scripts/session-gate\.sh|$e_scripts/session-gate.sh|g" \
      -e "s|scripts/check-standards-compliance\.sh|$e_scripts/check-standards-compliance.sh|g" \
      -e "s|scripts/stamp-provenance\.sh|$e_scripts/stamp-provenance.sh|g" \
      -e "s|scripts/run-and-stamp\.sh|$e_scripts/run-and-stamp.sh|g" \
      -e "s|scripts/agent-gate|$e_scripts/agent-gate|g" \
      -e "s|scripts/bug-autointent|$e_scripts/bug-autointent|g" \
      -e "s|scripts/eval-cases|$e_scripts/eval-cases|g" \
      -e "s|scripts/eval-rescore|$e_scripts/eval-rescore|g" \
      -e "s|tests/run-tests\.sh|$e_tests/run-tests.sh|g" \
      -e "s|tests/fresh-clone-check\.sh|$e_tests/fresh-clone-check.sh|g" \
      -e "s|tests/audit-docs-consistency\.sh|$e_tests/audit-docs-consistency.sh|g" \
      -e "s|\.githooks/|$e_gh/|g" \
      -e "s|\$(cfg_path docs docs)|\$(cfg_path docs $e_docs_q)|g" \
      -e "s|\$(cfg_path scripts scripts)|\$(cfg_path scripts $e_scripts_q)|g" \
      -e "s|\$(cfg_path tests tests)|\$(cfg_path tests $e_tests_q)|g" \
      -e "s|\$(cfg_path githooks \.githooks)|\$(cfg_path githooks $e_gh_q)|g" \
      -e "s|\$(sg_cfg_path docs docs)|\$(sg_cfg_path docs $e_docs_q)|g" \
      -e "s|\$(sg_cfg_path scripts scripts)|\$(sg_cfg_path scripts $e_scripts_q)|g" \
      -e "s|\$(sg_cfg_path tests tests)|\$(sg_cfg_path tests $e_tests_q)|g" \
      -e "s|\$(sg_cfg_path githooks \.githooks)|\$(sg_cfg_path githooks $e_gh_q)|g" \
      -e "s|resources/methodologies/|$e_docs/methodologies/|g" \
      -e "s|\(https\{0,1\}://[^[:space:]\"')]*\)docs/|\1__DSB_URL_DOCS__|g" \
      -e "s|docs/CODEOWNERS|__DSB_GH_CODEOWNERS__|g" \
      -e "s|docs/|$e_docs/|g" \
      -e "s|__DSB_GH_CODEOWNERS__|docs/CODEOWNERS|g" \
      -e "s|__DSB_URL_DOCS__|docs/|g" \
      "$1"
}
# v3.91.6: the project-profile block appended to .agent-governance.yml is
# USER-OWNED (write_profile_section never rewrites it). Re-installing therefore
# compared "template" against "template + profile" and aborted as a CONFLICT
# (T14 idempotency red since P1-4). Compare the managed part only.
profile_stripped() { # <yml> — drop the profile block AND the blank line before it
  awk '/^# v3\.90\.2 \(CHG-124, P1-4\): project profile/{exit} {l[NR]=$0; if (NF) last=NR}
       END{for (i=1;i<=last;i++) print l[i]}' "$1"
}
same_as_src() { # src dest
  if [[ "$(basename "$1")" == "agent-governance.yml" && -f "$2" ]]; then
    cmp -s <(if [[ "$PATHS_CUSTOM" == 1 ]]; then transform_src "$1"; else cat "$1"; fi) \
           <(profile_stripped "$2")
  elif needs_transform "$1"; then
    cmp -s <(transform_src "$1") "$2"
  else
    cmp -s "$1" "$2"
  fi
}
copy_src() { # src dest
  if needs_transform "$1"; then transform_src "$1" > "$2"; else cp "$1" "$2"; fi
}

# v3.93.0 (CHG-130, REQ-1291): one fail-closed writer. install_file used to print
# "installed" and bump its counter BEFORE mkdir/copy/chmod/manifest — a failed
# copy still reported success (the script runs under set -u only). Every branch
# now writes first and reports only after all four steps succeed.
install_write() { # <dest_rel> <dest> <src> <chmod_mode>
  local dest_rel="$1" dest="$2" src="$3" chmod_mode="$4"
  mkdir -p "$(dirname "$dest")" || { echo "bootstrap: install failed $dest_rel: cannot create parent directory" >&2; return 1; }
  copy_src "$src" "$dest" || { echo "bootstrap: install failed $dest_rel: copy failed" >&2; return 1; }
  if [[ -n "$chmod_mode" ]] && ! chmod "$chmod_mode" "$dest"; then
    echo "bootstrap: install failed $dest_rel: chmod $chmod_mode failed" >&2
    return 1
  fi
  manifest_record "$dest_rel" "$dest" || { echo "bootstrap: install failed $dest_rel: manifest record failed" >&2; return 1; }
  _save_manifest_base "$dest_rel" "$dest"
  return 0
}

# install_file <logical-key> <dest_rel> <src_rel> [chmod_mode]
# CHG-013 / D6 (v3.15.0): live/user-owned files are NEVER touched by --upgrade
# (they hold accumulated data: FU ledger, bug index, CFG records, user config).
# The skip list matches on the LOGICAL KEY, not on a literal path — otherwise
# configuring a non-default docs root would silently defeat every skip.
LIVE_SKIP=(
  "bugfix-log"
  "delivery-summary"
  "deployment-config"
  "agent-governance-yml"
)

# CHG-062 (v3.50.0): AGENTS.md 托管块合并——用户在 end 标记后追加的内容升级/重装时
# 原样保留（用户指令 2026-09-24："安装文件含用户信息不要替换，保留原有内容"）。
# 无标记的差异文件视为用户改动版：一律保留原文，--force 不越（删除文件重装=唯一
# 强制刷新通道）。通用文件的 CONFLICT/--force 语义不受影响（仅 agents-md 键）。
M_BEGIN='<!-- dev-standards:managed begin'
M_END='<!-- dev-standards:managed end'
has_managed_markers() {
  awk -v B="$M_BEGIN" -v E="$M_END" '
    index($0,B)==1 && !b { b=NR }
    index($0,E)==1 && !e { e=NR }
    END { exit !(b>0 && e>b) }' "$1" 2>/dev/null
}
merge_managed() { # src dest -> stdout merged; rc 2 = dest lacks markers
  # 行首锚定（index==1）且 begin < end：防行内/乱序标记误删用户内容
  # CHG-182 (v5.2.2): 存量仓若把「## 本仓评审要点」填在旧托管区内且用户区尚无该节，升级时无损迁出至 M_END 之后（遇下一 ^## 或页脚 --- 截断）
  local src="$1" dest="$2" tail="" migrated=""
  has_managed_markers "$dest" || return 2
  tail=$(awk -v E="$M_END" 'seen{print;next} index($0,E)==1{seen=1}' "$dest")
  if ! grep -q '^## 本仓评审要点' <(printf '%s\n' "$tail"); then
    migrated=$(awk -v B="$M_BEGIN" -v E="$M_END" '
      index($0,B)==1{inm=1;next}
      index($0,E)==1{exit}
      inm && /^## 本仓评审要点/{cap=1}
      cap && ((/^## / && !/^## 本仓评审要点/) || /^---[[:space:]]*$/){exit}
      cap{print}
    ' "$dest")
  fi
  { awk -v B="$M_BEGIN" 'index($0,B)==1{exit} {print}' "$dest"
    awk -v B="$M_BEGIN" -v E="$M_END" 'index($0,B)==1{f=1} f{print} f&&index($0,E)==1{exit}' "$src"
    if [[ -n "$migrated" ]]; then printf '\n%s\n' "$migrated"; fi
    awk -v E="$M_END" 'seen{print;next} index($0,E)==1{seen=1}' "$dest"
  }
}

# CHG-063 (v3.51.0): 安装清单（dpkg conffile 同构）——被安装文件自安装基线。
# 任意文件升级时核对：hash 匹配=纯版本漂移（正常升级）；不匹配=用户改过（保留，
# --force 显式越）；无条目（legacy 仓）=保守保留+提示 --force 一次同步采纳清单。
# 用户指令 2026-09-24：安装/升级含用户信息的文件一律不替换、保留原有内容。
manifest_path() { printf '%s/.dev-standards-manifest' "$target"; }
gov_manifest_path() { printf '%s/governance.manifest.json' "$target"; }
file_cksum() { cksum "$1" | awk '{print $1}'; }
file_sha256() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | awk '{print $1}'
  elif command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$1" | awk '{print $1}'
  elif command -v openssl >/dev/null 2>&1; then
    openssl dgst -sha256 "$1" | awk '{print $NF}'
  else
    printf 'unknown'
  fi
}
_save_manifest_base() { # <dest_rel> <file>
  [[ "$dry_run" != true && "$manifest_mode" != true ]] || return 0
  [[ -f "$2" ]] || return 0
  local bdest="$target/.agent-state/manifest-base/$1"
  local bdir="${bdest%/*}"
  [[ -d "$bdir" ]] || mkdir -p "$bdir" 2>/dev/null || return 0
  cp "$2" "$bdest" 2>/dev/null || true
}
manifest_get() { awk -v k="$1" '$2==k{print $1; exit}' "$(manifest_path)" 2>/dev/null; }
_MANIFEST_BUF=""
_manifest_flush() {
  [[ -n "$_MANIFEST_BUF" ]] || return 0
  local mtmp qtmp
  mtmp="$(manifest_path)"
  [[ -d "$target" ]] || { _MANIFEST_BUF=""; return 0; }
  [[ -f "$mtmp" ]] || : > "$mtmp"
  qtmp=$(mktemp "${TMPDIR:-/tmp}/bs-mf.XXXXXX" 2>/dev/null || printf '%s.q.%s' "$mtmp" "$$")
  printf '%s' "$_MANIFEST_BUF" > "$qtmp"
  if awk 'NR==FNR{ if (!($2 in seen)) { ord[++n]=$2 } upd[$2]=$1; seen[$2]=1; next }
          { if ($2 in upd) { print upd[$2]" "$2; done[$2]=1 } else { print } }
          END { for (i=1; i<=n; i++) { k=ord[i]; if (!(k in done)) print upd[k]" "k } }' \
       "$qtmp" "$mtmp" > "$mtmp.tmp" && mv "$mtmp.tmp" "$mtmp"; then
    _MANIFEST_BUF=""
    rm -f "$qtmp"
    return 0
  fi
  rm -f "$qtmp" "$mtmp.tmp"
  echo "WARNING     manifest batch flush failed (baseline entries may be stale — next upgrade will treat as user-modified)" >&2
  return 1
}
trap '_manifest_flush || true' EXIT
manifest_record() { # dest_rel dest — buffer upsert; flushed once via _manifest_flush
  local c; c=$(file_cksum "$2")
  _MANIFEST_BUF="${_MANIFEST_BUF}${c} ${1}"$'\n'
}

# D5 (v3.16.0): the standards upgrade log belongs to the SKILL, not the target.
# It ships with the spec and is replaced wholesale on --upgrade — so a target
# repo that appended its own rows would lose them silently. Detect that specific
# case and refuse (fail-closed) instead of overwriting or trying to merge:
# a merge would destroy the only answer to "who maintains this line?".
divergence_guard() { # src dest -> 0 when dest has version rows src lacks
  local src="$1" dest="$2" arch="$SKILL_ROOT/archive/STANDARDS_CHANGELOG_ARCHIVE.md" extra
  [[ -f "$dest" ]] || return 1
  local -a known_files=("$src")
  [[ -f "$arch" ]] && known_files+=("$arch")
  extra=$(comm -23 \
    <(grep -oE '^\| v[0-9]+\.[0-9]+\.[0-9]+' "$dest" 2>/dev/null | sort -u) \
    <(grep -h -oE '^\| v[0-9]+\.[0-9]+\.[0-9]+' "${known_files[@]}" 2>/dev/null | sort -u) 2>/dev/null \
    | tr -d ' |' | tr '\n' ' ')
  [[ -n "$extra" ]] || return 1
  printf '%s' "$extra"
  return 0
}

_SNAP_DIR=""
_SNAP_REL=""
_snap_init() {
  [[ -n "$_SNAP_DIR" ]] && return 0
  local _sid
  _sid="$(date -u +%Y%m%dT%H%M%SZ 2>/dev/null || echo snap)-$$"
  _SNAP_REL=".agent-state/upgrade-snapshots/$_sid"
  _SNAP_DIR="$target/$_SNAP_REL"
  mkdir -p "$_SNAP_DIR/files" || return 1
  : > "$_SNAP_DIR/manifest.tsv" || return 1
  if [[ -f "$(manifest_path)" ]]; then
    mkdir -p "$_SNAP_DIR/files" || return 1
    cp -p "$(manifest_path)" "$_SNAP_DIR/files/.dev-standards-manifest" || return 1
    printf 'existed\t.dev-standards-manifest\n' >> "$_SNAP_DIR/manifest.tsv" || return 1
  else
    printf 'added\t.dev-standards-manifest\n' >> "$_SNAP_DIR/manifest.tsv" || return 1
  fi
  if [[ -f "$(gov_manifest_path)" ]]; then
    cp -p "$(gov_manifest_path)" "$_SNAP_DIR/files/governance.manifest.json" || return 1
    printf 'existed\tgovernance.manifest.json\n' >> "$_SNAP_DIR/manifest.tsv" || return 1
  else
    printf 'added\tgovernance.manifest.json\n' >> "$_SNAP_DIR/manifest.tsv" || return 1
  fi
  if [[ -d "$target/.agent-state/manifest-base" ]]; then
    cp -Rp "$target/.agent-state/manifest-base" "$_SNAP_DIR/manifest-base" 2>/dev/null || true
  fi
}

_snap_before_write() { # <dest_rel> <dest>
  [[ "$upgrade" == true && "$dry_run" != true ]] || return 0
  _snap_init || return 1
  awk -F'\t' -v p="$1" '$2==p{f=1;exit} END{exit !f}' "$_SNAP_DIR/manifest.tsv" 2>/dev/null && return 0
  if [[ -f "$2" ]]; then
    mkdir -p "$(dirname "$_SNAP_DIR/files/$1")" || return 1
    cp -p "$2" "$_SNAP_DIR/files/$1" || return 1
    printf 'existed\t%s\n' "$1" >> "$_SNAP_DIR/manifest.tsv" || return 1
  else
    printf 'added\t%s\n' "$1" >> "$_SNAP_DIR/manifest.tsv" || return 1
  fi
}

install_file() {
  local key="$1" dest_rel="$2" src_rel="$3" chmod_mode="${4:-}"
  local dest="$target/$dest_rel" src="$SKILL_ROOT/$src_rel"
  [[ -f "$src" ]] || { echo "bootstrap: MISSING SOURCE $src_rel (skill repo broken) — partial install: installed=$installed" >&2; exit 2; }
  if [[ "$upgrade" == true && "$key" != "-" ]]; then
    for skip in "${LIVE_SKIP[@]}"; do
      if [[ "$key" == "$skip" ]]; then
        echo "live (skip)  $dest_rel"
        skipped=$(( skipped + 1 ))
        up_kept=$(( up_kept + 1 ))
        return 0
      fi
    done
  fi
  # CHG-062 (v3.50.0): agents-md = merge-or-keep，永不覆盖用户内容。
  # 有标记 → 只换托管区（区外保留）；无标记差异 → kept（--force 不越）。
  if [[ "$key" == "agents-md" && -f "$dest" ]] && ! same_as_src "$src" "$dest"; then
    if [[ "$dry_run" == true ]]; then
      if has_managed_markers "$dest"; then
        echo "[dry-run] would merge $dest_rel (managed block updated; user sections preserved)"
        upgraded=$(( upgraded + 1 ))
      else
        echo "[dry-run] would keep  $dest_rel (user-modified AGENTS.md without managed markers)"
        skipped=$(( skipped + 1 ))
        up_kept=$(( up_kept + 1 ))
      fi
      return 0
    fi
    local msrc="$dest.merged.tmp"
    copy_src "$src" "$msrc"
    if merge_managed "$msrc" "$dest" > "$msrc.out" && [[ -s "$msrc.out" ]]; then
      _snap_before_write "$dest_rel" "$dest" || { echo "bootstrap: snapshot failed" >&2; exit 2; }
      mv "$msrc.out" "$dest" || { rm -f "$msrc" "$msrc.out"; echo "bootstrap: AGENTS.md merge write failed — kept original" >&2; skipped=$(( skipped + 1 )); up_kept=$(( up_kept + 1 )); return 0; }
      rm -f "$msrc"
      echo "merged       $dest_rel (managed block updated; user sections outside markers preserved)"
      upgraded=$(( upgraded + 1 ))
      manifest_record "$dest_rel" "$dest" || { echo "bootstrap: aborting — manifest record failed for $dest_rel" >&2; exit 2; }
      return 0
    fi
    rm -f "$msrc" "$msrc.out"
    echo "kept (user-modified AGENTS.md without managed markers — content preserved; delete it and re-run to adopt markers)  $dest_rel"
    skipped=$(( skipped + 1 ))
    up_kept=$(( up_kept + 1 ))
    return 0
  fi
  # Self-evolution contract: never write into a directory that declares
  # derived_from. Walk the ancestors strictly BETWEEN the destination and the
  # target (the target itself is checked once, up front) so a derived skill
  # nested anywhere under the target is protected — and stop at the target,
  # because walking past it would stat every ancestor up to "/".
  local anc="$dest"
  while :; do
    anc=$(dirname "$anc")
    [[ -z "$anc" || "$anc" == "$target" || "$anc" == "/" || "$anc" == "." ]] && break
    if [[ -n "$(derived_of "$anc")" ]]; then
      echo "derived (skip)  $dest_rel (inside derived skill $anc)"
      skipped=$(( skipped + 1 ))
      return 0
    fi
  done
  # D5: refuse to clobber local rows appended to the skill-owned upgrade log.
  if [[ "$upgrade" == true && "$key" == "standards-changelog" ]]; then
    local extra
    if extra=$(divergence_guard "$src" "$dest"); then
      if [[ "$force" != true ]]; then
        echo "bootstrap: $dest_rel has local rows this skill does not carry: $extra" >&2
        if [[ -f "$SKILL_ROOT/archive/STANDARDS_CHANGELOG_ARCHIVE.md" ]]; then
          echo "bootstrap: that file belongs to the skill (it ships with the spec) — move your rows to <docs>/changes/<CHG>/09-changelog.md, or pass --force to overwrite anyway" >&2
        else
          # CHG-161 (REQ-1615): archive/ 缺失时历史版本行会被误判为本地行；此时 --force 会覆盖真实本地行，不能建议。
          echo "bootstrap: skill copy is incomplete — archive/STANDARDS_CHANGELOG_ARCHIVE.md is missing, so archived history rows look like local rows; 请重装 skill（重新运行 install.sh，需携带 archive/）后再升级，切勿强制覆盖" >&2
        fi
        echo "bootstrap: aborting — partial install: installed=$installed up-to-date=$skipped" >&2
        exit 2
      fi
      echo "WARNING     $dest_rel has local rows ($extra) — overwriting them because --force was given" >&2
    fi
  fi
  if [[ -e "$dest" ]]; then
    if same_as_src "$src" "$dest"; then
      echo "up to date   $dest_rel"
      skipped=$(( skipped + 1 ))
      up_unchanged=$(( up_unchanged + 1 ))
      if [[ "$dry_run" != true ]]; then
        manifest_record "$dest_rel" "$dest" || { echo "bootstrap: aborting — manifest record failed for $dest_rel" >&2; exit 2; }
        [[ -f "$target/.agent-state/manifest-base/$dest_rel" ]] || _save_manifest_base "$dest_rel" "$dest"
      fi
      return 0
    fi
    if [[ "$upgrade" == true ]]; then
      local eck
      eck=$(manifest_get "$dest_rel")
      if [[ -n "$eck" && "$eck" == "$(file_cksum "$dest")" ]]; then
        if [[ "$dry_run" == true ]]; then
          echo "[dry-run] would update    $dest_rel (upgrade; unchanged since install)"
          upgraded=$(( upgraded + 1 ))
          return 0
        fi
        _snap_before_write "$dest_rel" "$dest" || { echo "bootstrap: snapshot failed" >&2; exit 2; }
        install_write "$dest_rel" "$dest" "$src" "$chmod_mode" || exit 2
        echo "updated      $dest_rel (upgrade; unchanged since install)"
        upgraded=$(( upgraded + 1 ))
        return 0
      fi
      if [[ "$force" == true ]]; then
        if [[ "$dry_run" == true ]]; then
          echo "[dry-run] would overwrite $dest_rel (--force)"
          overwritten=$(( overwritten + 1 ))
          return 0
        fi
        _snap_before_write "$dest_rel" "$dest" || { echo "bootstrap: snapshot failed" >&2; exit 2; }
        install_write "$dest_rel" "$dest" "$src" "$chmod_mode" || exit 2
        echo "overwrite    $dest_rel (user-modified since install — --force given; previous content in git history)"
        overwritten=$(( overwritten + 1 ))
        return 0
      fi
      if [[ "$merge_mode" == true ]]; then
        local base_f="$target/.agent-state/manifest-base/$dest_rel"
        if [[ -f "$base_f" ]] && command -v git >/dev/null 2>&1; then
          local tmp_ours tmp_theirs m_rc=0
          tmp_ours=$(mktemp "${TMPDIR:-/tmp}/bs-mours.XXXXXX")
          tmp_theirs=$(mktemp "${TMPDIR:-/tmp}/bs-mtheirs.XXXXXX")
          cp "$dest" "$tmp_ours"
          copy_src "$src" "$tmp_theirs"
          git merge-file -L "ours ($dest_rel)" -L "base ($dest_rel)" -L "theirs ($src_rel)" "$(_bs_git_path "$tmp_ours")" "$(_bs_git_path "$base_f")" "$(_bs_git_path "$tmp_theirs")" >/dev/null 2>&1 || m_rc=$?
          if [[ "$m_rc" -ge 128 ]]; then
            rm -f "$tmp_ours" "$tmp_theirs"
            echo "bootstrap: git merge-file failed (rc=$m_rc) for $dest_rel — kept original" >&2
            skipped=$(( skipped + 1 )); up_kept=$(( up_kept + 1 )); return 0
          fi
          if [[ "$dry_run" == true ]]; then
            rm -f "$tmp_ours" "$tmp_theirs"
            if [[ "$m_rc" -eq 0 ]]; then
              echo "[dry-run] would 3-way merge $dest_rel (clean)"
              upgraded=$(( upgraded + 1 ))
            else
              echo "[dry-run] would CONFLICT on 3-way merge $dest_rel"
              merge_conflicts=$(( merge_conflicts + 1 ))
            fi
            return 0
          fi
          _snap_before_write "$dest_rel" "$dest" || { echo "bootstrap: snapshot failed" >&2; exit 2; }
          if [[ "$m_rc" -eq 0 ]]; then
            mv -f "$tmp_ours" "$dest" || { rm -f "$tmp_ours" "$tmp_theirs"; exit 2; }
            chmod "${chmod_mode:-644}" "$dest" 2>/dev/null || true
            _save_manifest_base "$dest_rel" "$tmp_theirs"
            manifest_record "$dest_rel" "$tmp_theirs" || { rm -f "$tmp_theirs"; exit 2; }
            rm -f "$tmp_theirs"
            echo "merged       $dest_rel (3-way clean)"
            merged_cnt=$(( merged_cnt + 1 ))
            upgraded=$(( upgraded + 1 ))
          else
            mv -f "$tmp_ours" "$dest" || { rm -f "$tmp_ours" "$tmp_theirs"; exit 2; }
            chmod "${chmod_mode:-644}" "$dest" 2>/dev/null || true
            rm -f "$tmp_theirs"
            echo "CONFLICT     $dest_rel (3-way conflict markers written; resolve or run --rollback)" >&2
            merge_conflicts=$(( merge_conflicts + 1 ))
          fi
          return 0
        else
          echo "kept (no 3-way base snapshot for $dest_rel — preserved; run --force to adopt)  $dest_rel"
          skipped=$(( skipped + 1 ))
          up_kept=$(( up_kept + 1 ))
          return 0
        fi
      fi
      if [[ -n "$eck" ]]; then
        echo "kept (user-modified since install — preserved; --force overwrites, or merge manually)  $dest_rel"
      else
        echo "kept (no install manifest entry — legacy target preserved; run --force once to sync and adopt manifest)  $dest_rel"
      fi
      skipped=$(( skipped + 1 ))
      up_kept=$(( up_kept + 1 ))
      return 0
    fi
    if [[ "$force" != true ]]; then
      echo "CONFLICT     $dest_rel (different content; re-run with --force to overwrite)" >&2
      diff -u --label "$dest_rel (existing)" --label "$src_rel (template)" "$dest" "$src" >&2 || true
      echo "bootstrap: aborting — partial install: installed=$installed up-to-date=$skipped; re-run with --force to complete" >&2
      exit 2
    fi
    if [[ "$dry_run" == true ]]; then
      echo "[dry-run] would overwrite $dest_rel (--force)"
      overwritten=$(( overwritten + 1 ))
      return 0
    fi
    install_write "$dest_rel" "$dest" "$src" "$chmod_mode" || exit 2
    echo "overwrite    $dest_rel"
    overwritten=$(( overwritten + 1 ))
    return 0
  fi
  if [[ "$dry_run" == true ]]; then
    echo "[dry-run] would install   $dest_rel"
    installed=$(( installed + 1 ))
    return 0
  fi
  _snap_before_write "$dest_rel" "$dest" || { echo "bootstrap: snapshot failed" >&2; exit 2; }
  install_write "$dest_rel" "$dest" "$src" "$chmod_mode" || exit 2
  echo "installed    $dest_rel"
  installed=$(( installed + 1 ))
}

installed=0
overwritten=0
skipped=0
upgraded=0
up_kept=0
merged_cnt=0
merge_conflicts=0
up_unchanged=0

run_layer() {
  local layer="$1"
  case "$layer" in
    core)
      install_file agents-md AGENTS.md resources/AGENTS.md
      install_file - "$DOCS_DIR/DEVELOPMENT_STANDARDS.md" resources/DEVELOPMENT_STANDARDS.md
      # v3.46.0（REQ-968/969）：条款注册表 → 阅读包生成的结构化索引层（机器面权威，
      # DS 仍是叙事唯一权威；生成 fail-closed 防双权威源漂移）。
      install_file - "$DOCS_DIR/CLAUSE_REGISTRY.md" resources/CLAUSE_REGISTRY.md
      # v3.37.0（REQ-937）：一页文档地图 → <docs>/README.md（与 AGENTS.md 互补的人面地图；
      # 已存在同名文件且内容不同时 CONFLICT 拒绝，fail-closed 不静默覆盖）。
      install_file - "$DOCS_DIR/README.md" resources/templates/docs-readme.md
      install_file standards-changelog "$DOCS_DIR/STANDARDS_CHANGELOG.md" resources/STANDARDS_CHANGELOG.md
      install_file - "$DOCS_DIR/METHODOLOGY.md" resources/METHODOLOGY.md
      # v3.61.0（FU-911）：阶段执行手册（DS §2.5/§2.16.6 叙事细则载体，条款权威仍在 DS）。
      install_file - "$DOCS_DIR/STAGE_PLAYBOOK.md" resources/STAGE_PLAYBOOK.md
      for m in development.md data-structures.md state-trigger-audit.md expert-capabilities.md project-masters.md review-intelligence.md; do
        install_file - "$DOCS_DIR/methodologies/$m" "resources/methodologies/$m"
      done
      # v3.35.0（§1.3）：项目级总册 13 册 + 评审记录模板骨架 → <docs>/templates/project/，
      # 首次变更时由用户复制到 <docs>/project/ 并回填现状（begin 机校 13 册在位；P12 产品
      # 上下文册 v3.67.0，活文档回填）。
      # v3.91.9 (CHG-127): no standalone mkdir here — install_file already creates
      # every parent dir under $target. A bare "$DOCS_DIR/..." mkdir wrote docs/
      # into the CALLER'S cwd (relative DOCS_DIR), which made a source-repo audit
      # "see" a docs/ tree it did not have and hard-failed A6a/b/c in CI.
      for p in P02-architecture-master.md P10-change-ledger.md P11-decision-log.md reviews/_template.review.md; do
        install_file - "$DOCS_DIR/templates/project/$p" "resources/templates/project/$p"
      done
      install_file bugfix-log "$DOCS_DIR/bugfix-log.md" resources/templates/bugfix-log.md
      for b in bug-diagnosis.md bug-impact.md bug-test-plan.md bug-matrix.md bug-config.md bug-tasks.md; do
        install_file - "$DOCS_DIR/bugs/_templates/$b" "resources/templates/$b"
      done
      for e in 00-intent.md 00-governance.json 00.5-communication.md 01-spec.md spec-delta.md 02-code-impact-analysis.md 03-modification-plan.md 03.5-tasks.md 03.6-ui-spec.md 04-test-scripts.md 01.5-rtvm-matrix.md 05-test-results.md 07-review-report.md 09-changelog.md 01-brief.md 02-design.md 03-verify.md 04-review.md 05-delivery.md; do
        install_file - "$DOCS_DIR/templates/entry/$e" "resources/templates/entry/$e"
      done
      install_file - "$DOCS_DIR/templates/communication.md" resources/templates/communication.md
      install_file deployment-config "$DOCS_DIR/06.5-deployment-config.md" resources/templates/06.5-deployment-config.md
      install_file delivery-summary  "$DOCS_DIR/06-delivery-summary.md"     resources/templates/06-delivery-summary.md
      install_file review-models .agent-review-models.example.json resources/templates/review-models.json
      install_file - "$TESTS_DIR/audit-docs-consistency.sh" resources/templates/audit-docs-consistency.sh 755
      ;;
    claude)
      install_file - CLAUDE.md resources/templates/CLAUDE.md
      ;;
    ci)
      install_file - ".github/PULL_REQUEST_TEMPLATE.md" resources/templates/PULL_REQUEST_TEMPLATE.md
      install_file - "$SCRIPTS_DIR/check-standards-compliance.sh" resources/templates/check-standards-compliance.sh 755
      ;;
    guard)
      install_file - "$SCRIPTS_DIR/agent-gate" resources/templates/agent-gate.sh 755
      install_file - "$SCRIPTS_DIR/lib-json.sh" resources/templates/lib-json.sh 644
      install_file - "$SCRIPTS_DIR/lib-fastpath.py" resources/templates/lib-fastpath.py 644
      install_file - "$SCRIPTS_DIR/lib-gov-paths.sh" resources/templates/lib-gov-paths.sh 644
      install_file - "$SCRIPTS_DIR/lib-gate-staged.sh" resources/templates/lib-gate-staged.sh 644
      install_file - "$SCRIPTS_DIR/lib-gate-docs.sh" resources/templates/lib-gate-docs.sh 644
      install_file - "$SCRIPTS_DIR/lib-gate-evidence.sh" resources/templates/lib-gate-evidence.sh 644
      install_file - "$SCRIPTS_DIR/lib-gate-review.sh" resources/templates/lib-gate-review.sh 644
      install_file - "$SCRIPTS_DIR/lib-gate-ui.sh" resources/templates/lib-gate-ui.sh 644
      install_file - "$SCRIPTS_DIR/lib-gate-cold.sh" resources/templates/lib-gate-cold.sh 644
      install_file - "$SCRIPTS_DIR/gate-policy.tsv" resources/templates/gate-policy.tsv 644
      install_file - "$TESTS_DIR/governance-smoke.sh" resources/templates/governance-smoke.sh 755
      install_file - "$SCRIPTS_DIR/ui-probe.sh" resources/templates/ui-probe.sh 755
      install_file - "$SCRIPTS_DIR/stamp-provenance.sh" resources/templates/stamp-provenance.sh 755
      install_file - "$SCRIPTS_DIR/run-and-stamp.sh" resources/templates/run-and-stamp.sh 755
      install_file - "$SCRIPTS_DIR/new-change" resources/templates/new-change.sh 755
      install_file - "$GITHOOKS_DIR/pre-commit" resources/templates/pre-commit 755
      install_file - "$GITHOOKS_DIR/pre-push" resources/templates/pre-push 755
      install_file - "$GITHOOKS_DIR/commit-msg" resources/templates/commit-msg 755
      install_file - ".github/workflows/agent-governance.yml" resources/templates/github-agent-governance.yml
      install_file - "$SCRIPTS_DIR/install-hook-adapter" resources/templates/install-hook-adapter.sh 755
      install_file - "$SCRIPTS_DIR/install-ci-adapter" resources/templates/install-ci-adapter.sh 755
      install_file - "$SCRIPTS_DIR/session-gate.sh" resources/templates/session-gate.sh 755
      install_file - "$SCRIPTS_DIR/bug-autointent" resources/templates/bug-autointent.sh 755
      install_file - "$SCRIPTS_DIR/generate-reading-pack.sh" resources/templates/generate-reading-pack.sh 755
      install_file - "$SCRIPTS_DIR/uninstall-standards" resources/templates/uninstall-standards.sh 755
      install_file agent-governance-yml .agent-governance.yml resources/templates/agent-governance.yml
      # v5.2.8/v5.2.9 (CHG-188/CHG-189): source-only run-tests.sh, suite-01..08 & suite helpers are not shipped to target repos.
      if [[ "$upgrade" == true && "${manifest_mode:-false}" != true && "$(cd "$target" && pwd)" != "$SKILL_ROOT" ]]; then
        for _ret_f in "$TESTS_DIR/run-tests.sh" "$TESTS_DIR/lib/test-harness.sh" \
          "$TESTS_DIR/suites/suite-01-core.sh" "$TESTS_DIR/suites/suite-02-install.sh" \
          "$TESTS_DIR/suites/suite-03-session.sh" "$TESTS_DIR/suites/suite-04-gates.sh" \
          "$TESTS_DIR/suites/suite-05-adapter.sh" "$TESTS_DIR/suites/suite-06-runner.sh" \
          "$TESTS_DIR/suites/suite-07-adapt.sh" "$TESTS_DIR/suites/suite-08-infra.sh" \
          "$SCRIPTS_DIR/lib-suite-lock.sh" "$SCRIPTS_DIR/shard-sum.sh" "$SCRIPTS_DIR/evidence-round.sh"; do
          _ret_sum=$(manifest_get "$_ret_f")
          if [[ -f "$target/$_ret_f" && -n "$_ret_sum" ]]; then
            if [[ -L "$target/$_ret_f" || "$(file_cksum "$target/$_ret_f")" != "$_ret_sum" ]]; then
              echo "kept (locally modified retired file)  $_ret_f"
            elif [[ "$dry_run" == true ]]; then
              echo "[dry-run] would prune (retired source-only suite)  $_ret_f"
            else
              _snap_before_write "$_ret_f" "$target/$_ret_f" || { echo "bootstrap: cannot snapshot $_ret_f" >&2; exit 2; }
              rm "$target/$_ret_f" && echo "pruned (retired source-only suite)  $_ret_f"
            fi
          fi
          if [[ "$dry_run" != true && ! -f "$target/$_ret_f" && -f "$target/.dev-standards-manifest" ]] && awk -v p="$_ret_f" '$2==p{f=1} END{exit(f?0:1)}' "$target/.dev-standards-manifest" 2>/dev/null; then
            _snap_init || { echo "bootstrap: cannot snapshot manifest" >&2; exit 2; }
            awk -v p="$_ret_f" '$2!=p' "$target/.dev-standards-manifest" > "$target/.dev-standards-manifest.tmp" && mv "$target/.dev-standards-manifest.tmp" "$target/.dev-standards-manifest"
          fi
        done
        [[ "$dry_run" == true ]] || rmdir "$target/$TESTS_DIR/suites" "$target/$TESTS_DIR/lib" 2>/dev/null || true
      fi
      install_file - "$TESTS_DIR/fresh-clone-check.sh" tests/fresh-clone-check.sh 755
      install_file - "$SCRIPTS_DIR/lib-suite-tree-fingerprint.sh" scripts/lib-suite-tree-fingerprint.sh 755
      ;;
    extras)
      install_file - "$SCRIPTS_DIR/behavior-extract.sh" extras/behavior-extract.sh 755
      install_file - "$SCRIPTS_DIR/eval-cases" extras/eval-cases.sh 755
      install_file - "$SCRIPTS_DIR/eval-rescore" extras/eval-rescore.sh 755
      install_file - ".github/workflows/github-reviewer-rescore.yml" extras/github-reviewer-rescore.yml
      install_file - "$SCRIPTS_DIR/mcp-governance-server.sh" extras/mcp-governance-server.sh 755
      ;;
    pipeline)
      install_file - ".github/workflows/artifact-pipeline.yml" resources/templates/github-artifact-pipeline.yml
      install_file - ".github/workflows/incident-to-intent.yml" resources/templates/github-incident-to-intent.yml
      install_file - ".github/workflows/regression-to-bug.yml" resources/templates/github-regression-to-bug.yml
      ;;
  esac
}

install_pack_by_name() {
  local pk="$1" f rel
  if [[ "$pk" == "enterprise-masters" ]]; then
    for f in P00-project-charter.md P01-requirements-master.md P03-interface-registry.md P04-data-dictionary.md P05-task-plan.md P06-test-master.md P07-test-verdicts.md P08-deployment-master.md P09-risk-register.md P12-product-context.md; do
      install_file - "$DOCS_DIR/templates/project/$f" "packs/enterprise-masters/$f"
    done
    return 0
  fi
  [[ -d "$SKILL_ROOT/packs/$pk" ]] || return 0
  while IFS= read -r f; do
    rel="${f#"$SKILL_ROOT/packs/$pk/"}"
    install_file - "$DOCS_DIR/$pk/$rel" "packs/$pk/$rel"
  done < <(find "$SKILL_ROOT/packs/$pk" -type f ! -name '.DS_Store' | LC_ALL=C sort)
}

_collect_active_packs() {
  local seen="" p _list="$target/.agent-state/packs.list"
  _add_pk() {
    case " $seen " in *" $1 "*) return 0 ;; esac
    seen="${seen:+$seen }$1"
    printf '%s\n' "$1"
  }
  if [[ ${#resolved_packs[@]} -gt 0 ]]; then
    for p in "${resolved_packs[@]}"; do _add_pk "$p"; done
  fi
  [[ "$opt_profile" == "enterprise-audit" ]] && _add_pk "enterprise-masters"
  if [[ "$upgrade" == true ]]; then
    [[ -f "$target/$DOCS_DIR/templates/project/P00-project-charter.md" ]] && _add_pk "enterprise-masters"
    if [[ -f "$target/.agent-governance.yml" ]] && grep -qE '^[[:space:]]*governance_profile:[[:space:]]*enterprise-audit([[:space:]]|$)' "$target/.agent-governance.yml" 2>/dev/null; then
      _add_pk "enterprise-masters"
    fi
    if [[ -f "$_list" ]]; then
      while IFS= read -r p; do
        p="${p%$'\r'}"
        [[ -n "$p" && -d "$SKILL_ROOT/packs/$p" ]] && _add_pk "$p"
      done < "$_list"
    elif [[ -f "$(gov_manifest_path)" ]]; then
      for p in $(sed -nE 's/.*"packs":\[([^]]*)\].*/\1/p' "$(gov_manifest_path)" 2>/dev/null | tr ',' '\n' | tr -d '"[:space:]'); do
        [[ -n "$p" && -d "$SKILL_ROOT/packs/$p" ]] && _add_pk "$p"
      done
    fi
    while IFS= read -r p; do
      [[ -n "$p" && "$p" != "enterprise-masters" && -d "$target/$DOCS_DIR/$p" ]] && _add_pk "$p"
    done < <(_discover_packs)
  fi
}

install_selected_packs() {
  local p active_list=()
  while IFS= read -r p; do
    [[ -n "$p" ]] && active_list+=("$p")
  done < <(_collect_active_packs)
  [[ ${#active_list[@]} -gt 0 ]] || return 0
  for p in "${active_list[@]}"; do
    install_pack_by_name "$p"
    if [[ "$manifest_mode" != true && "$dry_run" != true ]]; then
      mkdir -p "$target/.agent-state"
      if [[ ! -f "$target/.agent-state/packs.list" ]] || ! grep -qxF "$p" "$target/.agent-state/packs.list" 2>/dev/null; then
        printf '%s\n' "$p" >> "$target/.agent-state/packs.list"
      fi
    fi
  done
}

install_lite_files() {
  install_file - AGENTS.lite.md resources/templates/AGENTS.lite.md
  install_file - "$DOCS_DIR/templates/entry/00-lite-change-card.md" resources/templates/entry/00-lite-change-card.md
  install_file - ".github/PULL_REQUEST_SUMMARY_LITE.md" resources/templates/PULL_REQUEST_SUMMARY_LITE.md
}

if [[ "$manifest_mode" == true ]]; then
  DOCS_DIR="${opt_docs:-docs}"; SCRIPTS_DIR="${opt_scripts:-scripts}"
  TESTS_DIR="${opt_tests:-tests}"; GITHOOKS_DIR="${opt_githooks:-.githooks}"
  if [[ "$layers_explicit" != true ]]; then
    if [[ "${extras_requested:-false}" == true && "$upgrade" != true ]]; then layers="extras"; else layers="core claude ci guard pipeline"; [[ "${extras_requested:-false}" == true ]] && layers="$layers extras"; fi
  fi
  install_file() { printf '%s\n' "$2"; }
  for _ml in $layers; do run_layer "$_ml"; done
  [[ "$opt_model_tier" == "low" ]] && install_lite_files
  install_selected_packs
  exit 0
fi

echo "bootstrap: applying layers [$(echo $layers | tr ' ' ',')] -> $target"
echo "bootstrap: roots docs=$DOCS_DIR scripts=$SCRIPTS_DIR tests=$TESTS_DIR githooks=$GITHOOKS_DIR" 
_GOV_MANIFEST_PRE=0
[[ -f "$target/governance.manifest.json" ]] && _GOV_MANIFEST_PRE=1
_LEGACY_MANIFEST_PRE=0
[[ -f "$target/.dev-standards-manifest" ]] && _LEGACY_MANIFEST_PRE=1
if [[ "$upgrade" == true ]]; then
  carried=$(grep -oE '规范版本：v[0-9.]+' "$SKILL_ROOT/resources/DEVELOPMENT_STANDARDS.md" 2>/dev/null | head -1 | grep -oE '[0-9.]+')
  installed_ver=$(grep -oE '规范版本：v[0-9.]+' "$target/$DOCS_DIR/DEVELOPMENT_STANDARDS.md" 2>/dev/null | head -1 | grep -oE '[0-9.]+' || true)
  echo "upgrade: v${installed_ver:-not-installed} -> v${carried:-unknown}"
  # CHG-015: uncommitted changes + upgrade = overwrite data-loss risk → block
  # unless explicitly forced. Non-git targets get a prominent warning instead
  # (nothing to roll back, but --upgrade is an explicit user action there).
  if [[ -d "$target/.git" || -f "$target/.git" ]] && command -v git >/dev/null 2>&1; then
    # v3.92.3: .agent-state/ is local runtime state (receipts, ledgers, progress)
    # and is never committed — counting it as "uncommitted work" made the next
    # --upgrade refuse after any gate/verification run.
    dirty=$( (cd "$target" && git status --porcelain) 2>/dev/null | grep -vE '(^|[[:space:]/])\.agent-state/' || true)
    if [[ -n "$dirty" ]]; then
      if [[ "$force" != true ]]; then
        echo "bootstrap: target has uncommitted changes — commit first, or pass --force to upgrade anyway (git history preserves customization)" >&2
        exit 2
      fi
      echo "WARNING     --force on a dirty target tree — uncommitted customizations may be overwritten" >&2
    fi
  elif [[ ! -d "$target/.git" ]]; then
    echo "WARNING     target is not a git repository — upgraded files cannot be rolled back" >&2
  fi
fi
# v3.76.0 (CHG-100, REQ-1120): 安装前快照 .agent-governance.yml 指纹——本轮若写入或
# 重写它，"验证通道是否生效"可能变化（新文件=未配置；重写=刚改值），auto_wire_guard
# 末尾据此提示（见 §5）。未触碰则不提示（零噪声）。
YML_PRE_STATE="absent"
if [[ -f "$target/.agent-governance.yml" ]]; then
  YML_PRE_STATE="$(file_cksum "$target/.agent-governance.yml" 2>/dev/null || echo unhashed)"
fi
_PRE_INSTALL_NFILES=$(find "$target" -type f -not -path '*/.git/*' -not -path '*/.agent-state/*' 2>/dev/null | wc -l | tr -d ' ')
for l in $layers; do
  run_layer "$l"
done
install_selected_packs

apply_profile_yml() {
  if [[ "$upgrade" == true && -z "$opt_model_tier" ]]; then
    if [[ -f "$target/AGENTS.lite.md" ]] || { [[ -f "$target/.agent-governance.yml" ]] && grep -qE '^[[:space:]]*model_tier:[[:space:]]*low' "$target/.agent-governance.yml" 2>/dev/null; }; then
      install_lite_files
    fi
  fi
  [[ -n "$opt_profile" || -n "$opt_model_tier" || -n "$opt_advisory_days" ]] || return 0
  if [[ "$upgrade" == true && "$_profile_explicit" != true && -z "$opt_model_tier" && -f "$target/.agent-governance.yml" ]]; then
    if grep -qE '^[[:space:]]*governance_profile:' "$target/.agent-governance.yml" 2>/dev/null; then
      return 0
    fi
  fi
  local yf="$target/.agent-governance.yml" utc_today
  utc_today=$(date -u +%Y-%m-%d 2>/dev/null || echo "")
  if [[ "$dry_run" == true ]]; then
    [[ -n "$opt_profile" ]] && echo "[dry-run] would set governance_profile: $opt_profile in .agent-governance.yml"
    [[ -n "$opt_model_tier" ]] && echo "[dry-run] would set model_tier: $opt_model_tier in .agent-governance.yml"
    [[ "$opt_model_tier" == "low" ]] && install_lite_files
    return 0
  fi
  if [[ -n "$opt_profile" || -n "$opt_model_tier" || -n "$opt_advisory_days" ]] && [[ ! -f "$yf" ]] && [[ -f "$SKILL_ROOT/resources/templates/agent-governance.yml" ]]; then
    cp "$SKILL_ROOT/resources/templates/agent-governance.yml" "$yf"
  fi
  if [[ -n "$opt_profile" ]]; then
    if [[ ! -f "$yf" ]]; then
      printf 'governance_profile: %s\n' "$opt_profile" > "$yf"
    else
      awk -v p="$opt_profile" '
        BEGIN { done=0 }
        /^[[:space:]]*governance_profile:/ {
          if (!done) { print "governance_profile: " p; done=1 }
          next
        }
        { print }
        END { if (!done) print "\ngovernance_profile: " p }
      ' "$yf" > "$yf.tmp.$$" && mv "$yf.tmp.$$" "$yf"
    fi
    echo "configured   governance_profile: $opt_profile in .agent-governance.yml"
  fi
  if [[ -n "$opt_model_tier" ]]; then
    [[ -f "$yf" ]] || : > "$yf"
    awk -v mt="$opt_model_tier" '
      BEGIN { done=0 }
      /^[[:space:]]*model_tier:/ { if (!done) { print "model_tier: " mt; done=1 }; next }
      { print }
      END { if (!done) print "model_tier: " mt }
    ' "$yf" > "$yf.tmp.$$" && mv "$yf.tmp.$$" "$yf"
    echo "configured   model_tier: $opt_model_tier in .agent-governance.yml"
    if [[ "$opt_model_tier" == "low" ]]; then
      install_lite_files
    fi
  fi
  if [[ -n "$opt_advisory_days" && -n "${_w_adv_until:-}" && -n "${_w_tmode:-}" ]]; then
    awk -v au="$_w_adv_until" -v tm="$_w_tmode" '
      BEGIN { in_e=0; has_e=0 }
      /^enforcement:[[:space:]]*$/ { has_e=1; in_e=1; print "enforcement:\n  mode: advisory\n  advisory_until: \"" au "\"\n  target_mode: " tm "\n  ratchet_since: \"" au "\""; next }
      in_e && (/^[[:space:]]+/ || /^[[:space:]]*$/ || /^[[:space:]]*#/) { next }
      { in_e=0; print }
      END { if (!has_e) printf "\nenforcement:\n  mode: advisory\n  advisory_until: \"%s\"\n  target_mode: %s\n  ratchet_since: \"%s\"\n", au, tm, au }
    ' "$yf" > "$yf.tmp.$$" && mv "$yf.tmp.$$" "$yf"
    echo "configured   7-day advisory window until $_w_adv_until (target_mode=$_w_tmode)"
  elif [[ "$opt_profile" == "startup" && -d "$target/$DOCS_DIR/changes" && -n "$utc_today" ]]; then
    if ! grep -qE '^enforcement:' "$yf" 2>/dev/null; then
      printf '\nenforcement:\n  mode: ratchet\n  ratchet_since: "%s"\n' "$utc_today" >> "$yf"
    fi
  fi
}
apply_profile_yml

sync_client_entry_bridges() {
  local cands=() seen="" rel dest marker="dev-standards-bootstrap:entry-bridge"
  local list_file="$target/.agent-state/entry-bridges.list"
  local c_ver
  c_ver=$(carried_version)
  c_ver="${c_ver:-unknown}"
  _add_bridge_cand() {
    local p="$1" src_kind="$2"
    p="${p#./}"
    [[ -n "$p" ]] || return 0
    if [[ "$p" == /* || "$p" == *".."* ]]; then
      if [[ "$src_kind" == "explicit" ]]; then
        echo "bootstrap: invalid --entry-file '$1' (must be a safe relative path)" >&2
        exit 2
      fi
      return 0
    fi
    [[ "$p" == "AGENTS.md" ]] && return 0
    [[ "$src_kind" != "explicit" && "$p" == "AGENTS.lite.md" ]] && return 0
    case " $seen " in
      *" $p "*) return 0 ;;
    esac
    seen="${seen:+$seen }$p"
    cands+=("$p")
  }
  if [[ ${#opt_entry_files[@]} -gt 0 ]]; then
    for rel in "${opt_entry_files[@]}"; do
      _add_bridge_cand "$rel" explicit
    done
  fi
  if [[ -n "${AGENT_GUARD_ENTRY_FILE:-}" ]]; then
    local _ef_ifs="$IFS"; IFS=','
    for rel in $AGENT_GUARD_ENTRY_FILE; do
      IFS="$_ef_ifs"
      [[ -n "$rel" ]] && _add_bridge_cand "$rel" explicit
    done
    IFS="$_ef_ifs"
  fi
  if [[ -f "$list_file" ]]; then
    while IFS= read -r rel; do
      rel="${rel%$'\r'}"
      [[ -n "$rel" ]] && _add_bridge_cand "$rel" saved
    done < "$list_file"
  fi
  if [[ -f "$target/.agent-state/runtime-profile.json" ]]; then
    local _rp_ef
    _rp_ef=$(sed -nE 's/.*"entry_bridge"[[:space:]]*:[[:space:]]*"([^"]+)".*/\1/p' "$target/.agent-state/runtime-profile.json" 2>/dev/null | head -n 1 || true)
    [[ -n "$_rp_ef" ]] && _add_bridge_cand "$_rp_ef" runtime
  fi
  if [[ -d "$target" ]]; then
    local _eb_found _eb_l1 _t_norm="${target%/}"
    while IFS= read -r _eb_found; do
      [[ -f "$_eb_found" ]] || continue
      IFS= read -r _eb_l1 < "$_eb_found" || true
      _eb_l1="${_eb_l1%$'\r'}"
      [[ "$_eb_l1" == "<!-- $marker -->" ]] || continue
      _eb_found="${_eb_found#"${_t_norm}/"}"
      [[ -n "$_eb_found" ]] && _add_bridge_cand "$_eb_found" saved
    done < <(find "${_t_norm:-/}" -maxdepth 2 \( -name .git -o -name .agent-state -o -name node_modules -o -name "$SCRIPTS_DIR" -o -name "$TESTS_DIR" -o -name "$DOCS_DIR" -o -name "$GITHOOKS_DIR" \) -prune -o -type f -exec grep -lF "<!-- $marker -->" {} + 2>/dev/null | LC_ALL=C sort || true)
  fi
  [[ ${#cands[@]} -gt 0 ]] || return 0

  for rel in "${cands[@]}"; do
    dest="$target/$rel"
    if [[ ! -e "$dest" ]] || grep -qF "$marker" "$dest" 2>/dev/null; then
      if [[ "$dry_run" == true ]]; then
        echo "[dry-run] would sync entry-bridge $rel -> AGENTS.md"
        continue
      fi
      mkdir -p "$(dirname "$dest")" "$target/.agent-state"
      cat > "$dest" <<EOF
<!-- $marker -->
@AGENTS.md

> Managed thin entry bridge (v${c_ver}) — \`AGENTS.md\` at the repository root is the single source of truth for all development standards and quality gates.
EOF
      if [[ ! -f "$list_file" ]] || ! grep -qxF "$rel" "$list_file" 2>/dev/null; then
        printf '%s\n' "$rel" >> "$list_file"
      fi
      echo "entry-bridge synced $rel -> AGENTS.md"
    else
      if grep -qF "AGENTS.md" "$dest" 2>/dev/null; then
        echo "kept (entry-bridge: already references AGENTS.md)  $rel"
      else
        echo "NOTE         entry-bridge $rel exists (user-authored, untouched) — add \"@AGENTS.md\" or reference AGENTS.md manually" >&2
      fi
    fi
  done
}
sync_client_entry_bridges

# P3-1: Agent-agnostic dynamic progressive-disclosure rule slices
sync_dynamic_rule_slices() {
  local list_file="$target/.agent-state/rule-slices.list"
  local marker="dev-standards-bootstrap:managed"
  local r_dir="${opt_rules_dir:-${AGENT_GUARD_RULES_DIR:-}}"
  local r_ext="${opt_rules_ext:-${AGENT_GUARD_RULES_EXT:-}}"
  local r_key="${opt_rules_glob_key:-${AGENT_GUARD_RULES_GLOB_KEY:-}}"
  local rp_file="$target/.agent-state/runtime-profile.json"
  local configs=() seen_dirs="" c_ver std_mod_ptr=""
  c_ver=$(carried_version); c_ver="${c_ver:-unknown}"
  [[ -d "$target/$DOCS_DIR/standards-modules" ]] && std_mod_ptr=" · modules: $DOCS_DIR/standards-modules/"

  _add_slice_cfg() {
    local d="$1" e="$2" k="$3"
    d="${d#./}"; d="${d%/}"
    [[ -n "$d" && "$d" != /* && "$d" != *".."* ]] || return 0
    case " $seen_dirs " in *" $d "*) return 0 ;; esac
    seen_dirs="${seen_dirs:+$seen_dirs }$d"
    if [[ -z "$e" ]]; then
      if [[ "$d" == *".cursor"* ]] || find "$target/$d" -maxdepth 1 -name '*.mdc' 2>/dev/null | grep -q .; then
        e=".mdc"
      else
        e=".md"
      fi
    fi
    [[ "$e" == .* ]] || e=".$e"
    if [[ -z "$k" ]]; then
      [[ "$e" == ".mdc" ]] && k="globs" || k="paths"
    fi
    configs+=("${d}|${e}|${k}")
  }

  if [[ -n "$r_dir" ]]; then
    if [[ "$r_dir" == /* || "$r_dir" == *".."* ]]; then
      echo "bootstrap: invalid rules dir '$r_dir' (must be relative)" >&2; exit 2
    fi
    _add_slice_cfg "$r_dir" "$r_ext" "$r_key"
  fi
  if [[ -f "$list_file" ]]; then
    local _l_rel _l_d _l_e _l_k
    while IFS=$'\t' read -r _l_rel _l_d _l_e _l_k; do
      _l_k="${_l_k%$'\r'}"
      [[ -n "$_l_d" ]] && _add_slice_cfg "$_l_d" "$_l_e" "$_l_k"
    done < "$list_file"
  fi
  if [[ ${#configs[@]} -eq 0 && -f "$rp_file" ]]; then
    local _rp_d _rp_e _rp_k
    _rp_d=$(sed -nE 's/.*"rules_dir"[[:space:]]*:[[:space:]]*"([^"]+)".*/\1/p' "$rp_file" | head -n 1)
    _rp_e=$(sed -nE 's/.*"rules_ext"[[:space:]]*:[[:space:]]*"([^"]+)".*/\1/p' "$rp_file" | head -n 1)
    _rp_k=$(sed -nE 's/.*"rules_glob_key"[[:space:]]*:[[:space:]]*"([^"]+)".*/\1/p' "$rp_file" | head -n 1)
    [[ -n "$_rp_d" ]] && _add_slice_cfg "$_rp_d" "${r_ext:-$_rp_e}" "${r_key:-$_rp_k}"
  fi
  if [[ ${#configs[@]} -eq 0 && "$adapt_agent" == true ]]; then
    local _probe="" _hd="" _cand="" _pbase="" _hd_fallback=""
    if [[ -n "${CURSOR_TRACE_ID:-}${CURSOR_SESSION_ID:-}" ]]; then
      _add_slice_cfg ".cursor/rules" "$r_ext" "$r_key"
    elif [[ -n "${CLAUDECODE:-}${CLAUDE_CODE_ENTRYPOINT:-}" ]]; then
      _add_slice_cfg ".claude/rules" "$r_ext" "$r_key"
    elif [[ -n "${AGENT_RUNTIME:-}" ]]; then
      local _rt_clean
      _rt_clean=$(printf '%s' "$AGENT_RUNTIME" | tr -cd 'A-Za-z0-9_-')
      _add_slice_cfg ".${_rt_clean:-agents}/rules" "$r_ext" "$r_key"
    else
      while IFS= read -r _cand; do
        _pbase="${_cand%/*}"; _pbase="${_pbase##*/}"
        case "$_pbase" in
          .git|.github|.githooks|.agent-state) continue ;;
          .*) _probe="$_cand"; break ;;
        esac
      done < <(find "$target" -maxdepth 2 -mindepth 2 -type d -name rules 2>/dev/null | LC_ALL=C sort || true)
      if [[ -n "$_probe" ]]; then
        _add_slice_cfg "${_pbase}/rules" "$r_ext" "$r_key"
      else
        while IFS= read -r _cand; do
          _pbase="${_cand##*/}"
          case "$_pbase" in
            .|..|.git|.github|.githooks|.agent-state|.vscode|.idea|.husky|.circleci|.gitlab|.devcontainer|.venv|.tox|.pytest_cache|.mypy_cache|.next|.nuxt|.turbo|.cache|.cargo|.gradle|.mvn|.DS_Store) continue ;;
          esac
          if [[ -e "$_cand/skills" || -f "$_cand/hooks.json" || -f "$_cand/settings.json" || -f "$_cand/mcp.json" || -d "$_cand/agents" ]]; then
            _hd="$_cand"; break
          fi
          [[ -z "$_hd_fallback" ]] && _hd_fallback="$_cand"
        done < <(find "$target" -maxdepth 1 -mindepth 1 -type d -name '.*' 2>/dev/null | LC_ALL=C sort || true)
        _hd="${_hd:-$_hd_fallback}"
        if [[ -n "$_hd" ]]; then
          _add_slice_cfg "${_hd##*/}/rules" "$r_ext" "$r_key"
        else
          _add_slice_cfg ".agents/rules" "$r_ext" "$r_key"
        fi
      fi
    fi
  fi
  [[ ${#configs[@]} -gt 0 ]] || return 0

  local _cfg _sd _se _sk _sn _scope_yaml _body _rel _dest _line
  for _cfg in "${configs[@]}"; do
    IFS='|' read -r _sd _se _sk <<< "$_cfg"
    for _sn in core ui release; do
      _rel="$_sd/dev-standards-${_sn}${_se}"
      _dest="$target/$_rel"
      case "$_sn" in
        core)
          _scope_yaml="${_sk}: [\"**/*\"]"
          _body="# Dev Standards Core (v${c_ver})
- Read \`AGENTS.md\` and \`${DOCS_DIR}/DEVELOPMENT_STANDARDS.md\` (constitutional microkernel${std_mod_ptr}).
- Five gates: Doc-First (\`01-spec\`, \`03-plan\`) -> Test-First (\`04-test-scripts\`) -> Evidence (\`05-test-results\`) -> RTVM (\`01.5\`/\`rtvm.json\`) -> Independent Review (\`07\`)."
          ;;
        ui)
          _scope_yaml="${_sk}: [\"**/*.tsx\", \"**/*.jsx\", \"**/*.vue\", \"**/*.css\", \"**/*.html\"]"
          _body="# Dev Standards UI Scope (v${c_ver})
- On UI changes set \`ui_change: true\` in \`01-spec.md\` and author \`03.6-ui-spec.md\` (UJ journeys, no bare DB PK inputs, UAT sign-off).${std_mod_ptr:+
- Reference \`${DOCS_DIR}/standards-modules/ux-ui.md\` for full UX/UI gate rules.}"
          ;;
        release)
          _scope_yaml="${_sk}: [\".github/**\", \"**/deploy/**\", \"**/migrations/**\"]"
          _body="# Dev Standards Ops & Release Scope (v${c_ver})
- Config/DB/release changes require \`06.5-deployment-config.md\`, post-deploy smoke verification, rollback plan, and signed evidence.${std_mod_ptr:+
- Reference \`${DOCS_DIR}/standards-modules/ops-release.md\` for full release/DB/monitoring rules.}"
          ;;
      esac
      if [[ ! -e "$_dest" ]] || grep -qF "$marker" "$_dest" 2>/dev/null || [[ "$force" == true ]]; then
        if [[ "$dry_run" == true ]]; then
          echo "[dry-run] would sync rule slice $_rel ($_sk)"
          continue
        fi
        mkdir -p "$(dirname "$_dest")" "$target/.agent-state"
        printf '%s\n%s\n%s\n<!-- %s -->\n%s\n' "---" "$_scope_yaml" "---" "$marker" "$_body" > "$_dest"
        _line=$(printf '%s\t%s\t%s\t%s' "$_rel" "$_sd" "$_se" "$_sk")
        if [[ ! -f "$list_file" ]] || ! grep -qF "$_rel"$'\t' "$list_file" 2>/dev/null; then
          printf '%s\n' "$_line" >> "$list_file"
        fi
        echo "rule-slice synced $_rel ($_sk)"
      else
        echo "NOTE         rule-slice $_rel exists (user-authored, untouched)" >&2
      fi
    done
  done
}
sync_dynamic_rule_slices

# v3.92.3: .agent-state/ holds receipts, ledgers and progress files. They are
# local runtime state, never a deliverable. Without an ignore rule a target repo
# that runs `git add -A` tracks them, and the next receipt generation changes
# the tracked tree hash — making every fresh-clone receipt self-invalidating.
# Append-only and idempotent: existing .gitignore content is never rewritten.
ensure_agent_state_ignored() {
  local gi="$target/.gitignore" tracked
  if [[ "$dry_run" == true ]]; then
    if ! { [[ -f "$gi" ]] && grep -qE '^[[:space:]]*([*]{1,2}/)?\.agent-state/?[[:space:]]*$' "$gi" 2>/dev/null; }; then
      echo "[dry-run] would add .agent-state/ to .gitignore"
    fi
    return 0
  fi
  if ! { [[ -f "$gi" ]] && grep -qE '^[[:space:]]*([*]{1,2}/)?\.agent-state/?[[:space:]]*$' "$gi" 2>/dev/null; }; then
    if [[ -f "$gi" ]]; then
      printf '\n# dev-standards runtime state (local only — never commit)\n.agent-state/\n' >> "$gi"
    else
      printf '# dev-standards runtime state (local only — never commit)\n.agent-state/\n' > "$gi"
    fi
    echo "auto-wired   .agent-state/ ignored (local runtime state)"
  fi
  # Historic installs sometimes used `git add -f` on runtime files. They remain
  # tracked even after .gitignore, so every session dirties the worktree. Keep
  # the files on disk, drop only the index entries; the user commits the removal.
  if [[ -d "$target/.git" || -f "$target/.git" ]] && command -v git >/dev/null 2>&1; then
    tracked=$( (cd "$target" && git ls-files -- .agent-state) 2>/dev/null | head -20)
    if [[ -n "$tracked" ]]; then
      if (cd "$target" && git rm --cached -r --quiet --ignore-unmatch -- .agent-state) >/dev/null 2>&1; then
        echo "auto-wired   untracked .agent-state/ from the git index (files kept on disk; commit the removal)"
      else
        echo "NOTE         .agent-state/ is tracked but should be local-only — run: git rm --cached -r .agent-state (files stay on disk), then commit" >&2
      fi
    fi
  fi
}
ensure_agent_state_ignored

# v3.92.3 fix: a legacy config without paths: is ambiguous — flat readers (and
# older skill copies) can latch onto profile.tests. Pin the resolved roots in an
# explicit paths: block before profile:, so the ambiguity disappears on upgrade.
ensure_paths_block() {
  local tmpf
  if [[ "$dry_run" == true ]]; then
    if [[ -f "$GOV_YML" ]] && ! grep -qE '^paths:[[:space:]]*$' "$GOV_YML" 2>/dev/null; then
      echo "[dry-run] would pin paths: block in .agent-governance.yml"
    fi
    return 0
  fi
  [[ -f "$GOV_YML" ]] || return 0
  grep -qE '^paths:[[:space:]]*$' "$GOV_YML" 2>/dev/null && return 0
  tmpf=$(mktemp 2>/dev/null) || return 0
  awk -v d="$DOCS_DIR" -v s="$SCRIPTS_DIR" -v t="$TESTS_DIR" -v g="$GITHOOKS_DIR" '
    /^profile:[[:space:]]*$/ && !done {
      print "paths:"; print "  docs: " d; print "  scripts: " s; print "  tests: " t; print "  githooks: " g; print ""; done=1
    }
    {print}
    END { if (!done) { print ""; print "paths:"; print "  docs: " d; print "  scripts: " s; print "  tests: " t; print "  githooks: " g } }
  ' "$GOV_YML" > "$tmpf" 2>/dev/null
  if [[ -s "$tmpf" ]]; then
    cat "$tmpf" > "$GOV_YML"
    echo "auto-wired   paths: pinned (legacy config had no paths: block)"
  fi
  rm -f "$tmpf"
  return 0
}
ensure_paths_block

# --- persist non-default roots into the installed config (v3.15.0) ----------
# The gates read .agent-governance.yml. If the installer wrote to non-default
# roots and left the config at its defaults, the gates would look in docs/ while
# the files sit in doc/ — a silent split. So: rewrite only the keys whose value
# actually differs, and materialise the config if a non-default root was asked
# for but no layer shipped it.
rewrite_yml_key() { # file key value
  local f="$1" k="$2" v="$3" cur tmpf e_v
  [[ -f "$f" ]] || return 0
  cur=$(yml_key_value "$f" "$k")
  [[ -n "$cur" && "$cur" != "$v" ]] || return 0
  tmpf=$(mktemp 2>/dev/null) || return 0
  e_v=$(sed_repl_escape "$v")
  # cat (not mv) keeps the target inode's permissions/ownership
  if sed -E "s|^([[:space:]]*${k}:[[:space:]]*)[^#]*|\1${e_v} |" "$f" > "$tmpf" 2>/dev/null; then
    cat "$tmpf" > "$f"
    echo "auto-wired   $k = $v (in .agent-governance.yml)"
  fi
  rm -f "$tmpf"
  return 0
}

# Read one flat key's current value out of the installed config (same parse as
# rewrite_yml_key — kept in ONE place so the guard below cannot drift from the
# writer it guards).
# v3.90.2 (CHG-124, P1-4): project profile section. Written only when the target
# yml has no `profile:` block at all — an existing block is never edited (key-wise
# merge in the user's favour), and detection reuses facts already on disk.
write_profile_section() { # <yml> <target>
  local y="$1" t="$2" lang="unknown" size="unknown" tests="none" ci="none" nfiles
  [[ -f "$y" ]] || return 0
  # v3.90.5 (CHG-126, P0-9/U-6): existing profile blocks are user-owned — never
  # rewrite a value. Only *add* keys the install knows are missing (files/budgets),
  # so an older install upgrades in place instead of duplicating the block.
  # A user-declared `schema: 2` means "I manage this block myself" → untouched.
  if grep -qE '^profile:' "$y" 2>/dev/null; then
    grep -qE '^[[:space:]]+schema:[[:space:]]*2' "$y" 2>/dev/null && return 0
    nfiles="${_PRE_INSTALL_NFILES:-$(find "$t" -type f -not -path '*/.git/*' -not -path '*/.agent-state/*' 2>/dev/null | wc -l | tr -d ' ')}"
    case "$nfiles" in ''|*[!0-9]*) nfiles=0 ;; esac
    local _pf_add=0 _pf_addb=0 _pf_adds=0 _pf_tmp _pf_added=""
    grep -qE '^[[:space:]]+schema_version:' "$y" 2>/dev/null || { _pf_adds=1; _pf_added="schema_version"; }
    grep -qE '^[[:space:]]+files:' "$y" 2>/dev/null || { _pf_add=1; _pf_added="${_pf_added}${_pf_added:+,}files"; }
    grep -qE '^[[:space:]]+budgets:' "$y" 2>/dev/null || { _pf_addb=1; _pf_added="${_pf_added}${_pf_added:+,}budgets"; }
    if [[ "$_pf_adds" == "1" || "$_pf_add" == "1" || "$_pf_addb" == "1" ]]; then
      _pf_tmp=$(mktemp 2>/dev/null) || return 0
      awk -v nf="$nfiles" -v addf="$_pf_add" -v addb="$_pf_addb" -v adds="$_pf_adds" '
        { line[NR]=$0 }
        END {
          p=0
          for (i=1; i<=NR; i++) if (line[i] ~ /^profile:[[:space:]]*$/) { p=i; break }
          if (p==0) { for (i=1; i<=NR; i++) print line[i]; exit }
          e=p
          for (i=p+1; i<=NR; i++) {
            if (line[i] ~ /^[[:space:]]+/) e=i
            else if (line[i] ~ /^[[:space:]]*$/) continue
            else break
          }
          for (i=1; i<=e; i++) print line[i]
          if (adds==1) print "  schema_version: 1"
          if (addf==1) print "  files: " nf
          if (addb==1) print "  budgets: {inner_s: 10, close_s: 120, ci_s: 1800}"
          for (i=e+1; i<=NR; i++) print line[i]
        }' "$y" > "$_pf_tmp" 2>/dev/null \
        && cat "$_pf_tmp" > "$y" 2>/dev/null
      rm -f "$_pf_tmp"
      echo "auto-wired   profile: added missing keys ($_pf_added) to existing block — user values kept"
    fi
    return 0
  fi
  if [[ -f "$t/package.json" ]]; then lang="node"
  elif [[ -f "$t/go.mod" ]]; then lang="go"
  elif [[ -f "$t/pom.xml" || -f "$t/build.gradle" ]]; then lang="java"
  elif [[ -f "$t/pyproject.toml" || -f "$t/requirements.txt" ]]; then lang="python"
  elif [[ -f "$t/Cargo.toml" ]]; then lang="rust"
  elif [[ -f "$t/composer.json" ]]; then lang="php"
  elif [[ -f "$t/Gemfile" ]]; then lang="ruby"
  elif find "$t" -maxdepth 3 -name '*.asp' -print -quit 2>/dev/null | grep -q .; then lang="asp"
  elif find "$t" -maxdepth 3 -name '*.aspx' -print -quit 2>/dev/null | grep -q .; then lang="aspnet"
  fi
  nfiles="${_PRE_INSTALL_NFILES:-$(find "$t" -type f -not -path '*/.git/*' -not -path '*/.agent-state/*' 2>/dev/null | wc -l | tr -d ' ')}"
  case "$nfiles" in ''|*[!0-9]*) nfiles=0 ;; esac
  if [[ "$nfiles" -lt 200 ]]; then size="small"; elif [[ "$nfiles" -lt 2000 ]]; then size="medium"; else size="large"; fi
  if [[ -n "${detected:-}" ]]; then tests="detected"; elif [[ -d "$t/tests" || -d "$t/test" ]]; then tests="present-no-command"; fi
  [[ -d "$t/.github/workflows" ]] && ci="github-actions"
  # v3.91.0 (CHG-127, G7/G8): the nine scenario dimensions. Technical facts are
  # detected (printed once, user may override); business/compliance facts stay
  # declared and default to `unknown` + WARN — never guessed.
  local ai="false" arch="unknown" ui="none" renv="unknown" topo="single" assets="none"
  if { grep -rqE 'openai|anthropic|langchain|llama_index|llama-cpp' \
        "$t/package.json" "$t/requirements.txt" "$t/pyproject.toml" "$t/go.mod" 2>/dev/null; } \
      || [[ -d "$t/prompt" || -d "$t/prompts" ]] \
      || { [[ -f "$t/.env.example" ]] && grep -qE 'OPENAI|ANTHROPIC|MODEL_API|LLM_' "$t/.env.example" 2>/dev/null; }; then ai="true"; fi
  [[ -d "$t/packages" || -f "$t/pnpm-workspace.yaml" || -f "$t/lerna.json" || -f "$t/turbo.json" ]] && topo="monorepo"
  [[ -f "$t/.gitmodules" ]] && topo="multi-repo"
  [[ -d "$t/services" || -d "$t/apps" ]] && arch="services"
  [[ -f "$t/serverless.yml" || -f "$t/serverless.yaml" ]] && arch="serverless"
  [[ -d "$t/src/components" || -d "$t/frontend" || -d "$t/web" ]] && ui="spa"
  { grep -qE '"(react|vue|svelte|next|nuxt)"' "$t/package.json" 2>/dev/null; } && ui="spa"
  if [[ "$ui" == "none" ]]; then
    if find "$t" -maxdepth 3 \( -name '*.asp' -o -name '*.aspx' -o -name '*.html' \) -print -quit 2>/dev/null | grep -q .; then
      ui="server-web"
    fi
  fi
  [[ -f "$t/Dockerfile" || -f "$t/docker-compose.yml" ]] && renv="container"
  [[ -d "$t/k8s" || -d "$t/deploy/k8s" ]] && renv="kubernetes"
  [[ -d "$t/tests" || -d "$t/test" ]] && assets="tests"
  {
    printf '\n# v3.90.2 (CHG-124, P1-4): project profile — detected once, edit freely.\n'
    printf 'profile:\n'
    printf '  schema_version: 1\n'
    printf '  language: %s\n' "$lang"
    printf '  size: %s\n' "$size"
    printf '  files: %s\n' "$nfiles"
    printf '  tests: %s\n' "$tests"
    printf '  ci: %s\n' "$ci"
    printf '  ai_project: %s\n' "$ai"
    printf '  architecture: %s\n' "$arch"
    printf '  ui: %s\n' "$ui"
    printf '  runtime_env: %s\n' "$renv"
    printf '  repo_topology: %s\n' "$topo"
    printf '  assets: %s\n' "$assets"
    printf '  business_complexity: unknown\n'
    printf '  delivery: unknown\n'
    printf '  org: unknown\n'
    printf '  budgets: {inner_s: 10, close_s: 120, ci_s: 1800}\n'
  } >> "$y" 2>/dev/null || { echo "WARN         could not append profile: to $y (P1-4)" >&2; return 0; }
  echo "auto-wired   profile: written to .agent-governance.yml (language=$lang size=$size tests=$tests ci=$ci ai=$ai arch=$arch ui=$ui topo=$topo) — edit freely; existing blocks are never rewritten"
  if [[ "$ai" == "true" ]]; then
    echo "NOTE         LLM link detected → §2.9 prompt/幻觉/成本专项 applies; business_complexity/delivery/org are DECLARED fields (currently unknown) — fill them in profile:" >&2
  fi
}

yml_key_value() { # file key
  local f="$1" k="$2"
  [[ -f "$f" ]] || return 0
  if command -v yml_flat_scalar >/dev/null 2>&1; then
    yml_flat_scalar "$f" "$k"
    return 0
  fi
  sed -nE "s/^[[:space:]]*${k}:[[:space:]]*([^#]*).*$/\1/p" "$f" 2>/dev/null \
    | head -n 1 | tr -d "[:space:]\"'" || true
  return 0
}

# v3.92.3 fix: the four path roots are read ONLY from the paths: block. A flat
# key scan also matches profile.tests (scenario metadata such as
# present-no-command) and silently retargets installs into a directory named
# after that value. Readers in every shipped tool use the same rule.
yml_paths_value() { # file key
  local f="$1" k="$2"
  [[ -f "$f" ]] || return 0
  command -v gov_path_yml >/dev/null 2>&1 && gov_path_yml "$f" "$k" || true
  return 0
}

rewrite_paths_key() { # file key value
  local f="$1" k="$2" v="$3" cur tmpf e_v
  [[ -f "$f" ]] || return 0
  cur=$(yml_paths_value "$f" "$k")
  [[ "$cur" == "$v" ]] && return 0
  tmpf=$(mktemp 2>/dev/null) || return 0
  e_v=$(sed_repl_escape "$v")
  if grep -qE '^paths:[[:space:]]*$' "$f" 2>/dev/null; then
    if [[ -n "$cur" ]]; then
      sed -E "/^paths:[[:space:]]*$/,/^[^[:space:]#]/s|^([[:space:]]+${k}:[[:space:]]*)[^#]*|\1${e_v} |" "$f" > "$tmpf" 2>/dev/null
    else
      awk -v k="$k" -v v="$v" '{print} /^paths:[[:space:]]*$/{print "  " k ": " v}' "$f" > "$tmpf" 2>/dev/null
    fi
  else
    awk -v d="$DOCS_DIR" -v s="$SCRIPTS_DIR" -v t="$TESTS_DIR" -v g="$GITHOOKS_DIR" '
      /^profile:[[:space:]]*$/ && !done {
        print "paths:"; print "  docs: " d; print "  scripts: " s; print "  tests: " t; print "  githooks: " g; print ""; done=1
      }
      {print}
      END { if (!done) { print ""; print "paths:"; print "  docs: " d; print "  scripts: " s; print "  tests: " t; print "  githooks: " g } }
    ' "$f" > "$tmpf" 2>/dev/null
  fi
  if [[ -s "$tmpf" ]]; then
    cat "$tmpf" > "$f"
    echo "auto-wired   paths.$k = $v (in .agent-governance.yml)"
  fi
  rm -f "$tmpf"
  return 0
}

apply_path_overrides() {
  if [[ "$PATHS_CUSTOM" != 1 ]]; then
    return 0
  fi
  if [[ "$dry_run" == true ]]; then
    echo "[dry-run] would update path overrides in .agent-governance.yml (docs=$DOCS_DIR scripts=$SCRIPTS_DIR tests=$TESTS_DIR githooks=$GITHOOKS_DIR)"
    return 0
  fi
  if [[ ! -f "$GOV_YML" ]]; then
    mkdir -p "$(dirname "$GOV_YML")"
    cp "$SKILL_ROOT/resources/templates/agent-governance.yml" "$GOV_YML"
    echo "installed    .agent-governance.yml (required to pin non-default path roots)"
  fi
  rewrite_paths_key "$GOV_YML" docs     "$DOCS_DIR"
  rewrite_paths_key "$GOV_YML" scripts  "$SCRIPTS_DIR"
  rewrite_paths_key "$GOV_YML" tests    "$TESTS_DIR"
  rewrite_paths_key "$GOV_YML" githooks "$GITHOOKS_DIR"
  # change_root / bugs_root derive from the docs root, in three states
  # (CHG-017: v3.21.1 ⑫ — first guard; v3.21.2 ⑤ — three-state form):
  #   ① still the built-in default (`docs/changes` / `docs/bugs`) → derive;
  #   ② ALREADY the value this docs root derives (`<docs>/changes` / `<docs>/bugs`)
  #      → nothing to do and NOT a pin: the template copy already carries the
  #      derived value because `transform_src` rewrote it at install time, so
  #      saying "an explicit pin wins" here would be a false statement (v3.21.2 —
  #      a fresh `--all --docs-dir doc` install used to print that NOTE);
  #   ③ anything else → a deliberate pin (`specs/changes`): leave it and say so.
  if [[ "$DOCS_DIR" != "docs" ]]; then
    for pair in "change_root:changes" "bugs_root:bugs"; do
      key="${pair%%:*}"; sub="${pair#*:}"
      cur=$(yml_key_value "$GOV_YML" "$key")
      derived="$DOCS_DIR/$sub"
      if [[ "$cur" == "$derived" ]]; then
        continue
      elif [[ "$cur" == "docs/$sub" ]]; then
        rewrite_yml_key "$GOV_YML" "$key" "$derived"
      else
        echo "NOTE         $key is not the built-in default — left untouched (an explicit pin wins over --docs-dir derivation)" >&2
      fi
    done
  fi
  return 0
}
apply_path_overrides

# REQ-1792：v5 五核布局是默认布局。`.agent-governance.yml` 属 LIVE_SKIP（--upgrade
# 永不覆盖），所以老目标仓里的 layout 行可能仍是注释态或根本不存在——这里就地把它
# 变成生效行；用户显式 `layout: legacy`（回退声明）一律不覆盖。
ensure_layout_v5() {
  local f="$GOV_YML" tmpf add
  [[ -f "$f" ]] || return 0
  if grep -qE '^[[:space:]]*layout:[[:space:]]*' "$f" 2>/dev/null; then
    grep -qE '^[[:space:]]*layout:[[:space:]]*legacy([[:space:]#]|$)' "$f" 2>/dev/null \
      && echo "kept         layout: legacy in .agent-governance.yml (explicit opt-out; 14-file layout)"
    return 0
  fi
  add=$(grep -m1 -E '^[[:space:]]*layout:[[:space:]]*v5([[:space:]#]|$)' "$SKILL_ROOT/resources/templates/agent-governance.yml" 2>/dev/null || true)
  [[ -n "$add" ]] || add="layout: v5"
  if [[ "$dry_run" == true ]]; then
    echo "[dry-run] would activate layout: v5 in .agent-governance.yml"
    return 0
  fi
  tmpf=$(mktemp 2>/dev/null) || return 0
  grep -vE '^[[:space:]]*#[[:space:]]*layout:[[:space:]]*v5([[:space:]#]|$)' "$f" > "$tmpf" 2>/dev/null || true
  if [[ -s "$tmpf" ]]; then
    # 原文件末行可能没有换行：先补一个，保证追加行落在行首。
    [[ -n "$(tail -c 1 "$tmpf")" ]] && printf '\n' >> "$tmpf"
    printf '%s\n' "$add" >> "$tmpf"
    _snap_before_write ".agent-governance.yml" "$f" || { echo "bootstrap: snapshot failed" >&2; exit 2; }
    cat "$tmpf" > "$f" 2>/dev/null || { rm -f "$tmpf"; return 0; }
    echo "auto-wired   layout: v5 (default 5-core layout) in .agent-governance.yml"
    # 仅补 layout 行不算"验证通道被改写"——同步快照指纹，避免 auto_wire_guard §5 误报。
    YML_PRE_STATE="$(file_cksum "$f" 2>/dev/null || echo unhashed)"
  fi
  rm -f "$tmpf"
  return 0
}
ensure_layout_v5

# CHG-012: guard auto-wiring — after install, wire everything that can be
# wired without asking. Respect existing user config; never overwrite.
auto_wire_guard() {
  if [[ "$dry_run" == true ]]; then
    echo "[dry-run] would run auto_wire_guard (hooksPath=$GITHOOKS_DIR / client adapter / verification_command / profile)"
    return 0
  fi
  # v3.90.2 (CHG-124, P1-4): profile detection runs for every guard install,
  # independent of path overrides (it used to hang off the PATHS_CUSTOM branch).
  if [[ ! -f "$GOV_YML" ]]; then
    mkdir -p "$(dirname "$GOV_YML")"
    cp "$SKILL_ROOT/resources/templates/agent-governance.yml" "$GOV_YML" 2>/dev/null || true
  fi
  write_profile_section "$GOV_YML" "$target"
  # 1) hooksPath: three states — unset -> set; already <githooks> -> skip;
  #    something else -> DO NOT touch, print manual hint (OQ-1).
  if [[ -d "$target/.git" || -f "$target/.git" ]] && command -v git >/dev/null 2>&1; then
    cur=$(cd "$target" && git config --get core.hooksPath || true)
    if [[ -z "$cur" ]]; then
      (cd "$target" && git config core.hooksPath "$GITHOOKS_DIR")
      echo "auto-wired   git config core.hooksPath $GITHOOKS_DIR"
    elif [[ "$cur" == "$GITHOOKS_DIR" ]]; then
      echo "auto-wired   core.hooksPath already $GITHOOKS_DIR (skipped)"
    else
      echo "NOTE         core.hooksPath is '$cur' (custom) — left untouched; wire $GITHOOKS_DIR manually if intended" >&2
    fi
  fi
  # 2) client hook adapter (FU-1733: dynamic repo-scoped probing, no closed client array)
  if [[ -f "$target/$SCRIPTS_DIR/install-hook-adapter" ]]; then
    wired_any=0
    local _aw_seen=" " _aw_dir _aw_name _aw_base _aw_hf _aw_wired
    local _aw_rt="${AGENT_RUNTIME:-}" _aw_cfg=""
    if [[ -z "$_aw_rt" ]]; then
      if [[ "${CLAUDECODE:-}" == 1 ]]; then _aw_rt=claude
      elif [[ -n "${OPENCODE:-}${OPENCODE_SESSION_ID:-}" ]]; then _aw_rt=opencode
      elif [[ -n "${CURSOR_AGENT:-}${CURSOR_TRACE_ID:-}" ]]; then _aw_rt=cursor
      elif [[ -n "${CODEX_HOME:-}" ]]; then _aw_rt=codex
      fi
    fi
    case "$_aw_rt" in
      claude) _aw_cfg=.claude/settings.json ;;
      cursor) _aw_cfg=.cursor/hooks.json ;;
      codex) _aw_cfg=.codex/hooks.json ;;
      opencode) _aw_cfg=.opencode/plugins/dev-standards-gate.js ;;
    esac
    if [[ -n "$_aw_cfg" && ! -f "$target/$_aw_cfg" ]]; then
      if (cd "$target" && bash "$SCRIPTS_DIR/install-hook-adapter" --client "$_aw_rt" >/dev/null 2>&1) &&
         [[ -f "$target/$_aw_cfg" ]] &&
         { [[ "$_aw_rt" == opencode ]] || (cd "$target" && bash "$SCRIPTS_DIR/install-hook-adapter" --verify-wiring "$_aw_cfg" >/dev/null 2>&1); }; then
        echo "auto-wired   current client adapter $_aw_rt ($_aw_cfg); verify activation in a new session"
        wired_any=1; _aw_seen="${_aw_seen}${_aw_rt} "
      else
        echo "NOTE         current client $_aw_rt could not be wired; run $SCRIPTS_DIR/install-hook-adapter --client $_aw_rt for details" >&2
      fi
    fi
    if [[ -f "$target/.agents/hooks.json" ]]; then
      if (cd "$target" && bash "$SCRIPTS_DIR/install-hook-adapter" --verify-wiring .agents/hooks.json >/dev/null 2>&1); then
        echo "auto-wired   client adapter verified (.agents/hooks.json)"
        wired_any=1
      else
        echo "NOTE         .agents/hooks.json present but incomplete — run $SCRIPTS_DIR/install-hook-adapter --print-contract" >&2
      fi
    fi
    if [[ ! -d "$target/.opencode" && ( -f "$target/opencode.json" || -f "$target/opencode.jsonc" ) ]]; then
      _aw_seen="${_aw_seen}opencode "
      if (cd "$target" && bash "$SCRIPTS_DIR/install-hook-adapter" --client opencode >/dev/null 2>&1); then
        echo "auto-wired   client adapter for opencode (evidence: opencode.json)"
        wired_any=1
      else
        echo "NOTE         client marker opencode.json detected — run $SCRIPTS_DIR/install-hook-adapter --client opencode inside the repo for details" >&2
      fi
    fi
    while IFS= read -r _aw_dir; do
      _aw_base="${_aw_dir##*/}"
      case "$_aw_base" in
        .|..|.git|.github|.githooks|.agent-state|.agents|.vscode|.idea|.husky|.circleci|.gitlab|.devcontainer|.venv|.tox|.pytest_cache|.mypy_cache|.next|.nuxt|.turbo|.cache|.cargo|.gradle|.mvn|.DS_Store|"$GITHOOKS_DIR") continue ;;
      esac
      _aw_name="${_aw_base#.}"
      [[ -n "$_aw_name" ]] || continue
      case "$_aw_seen" in *" $_aw_name "*) continue ;; esac
      _aw_seen="${_aw_seen}${_aw_name} "
      _aw_wired=0
      if (cd "$target" && bash "$SCRIPTS_DIR/install-hook-adapter" --client "$_aw_name" >/dev/null 2>&1) && [[ "$_aw_name" == opencode ]]; then
        echo "auto-wired   opencode runtime adapter checked"
        wired_any=1; _aw_wired=1
      else
        for _aw_hf in hooks.json settings.json; do
          [[ -f "$target/${_aw_base}/${_aw_hf}" ]] || continue
          if (cd "$target" && bash "$SCRIPTS_DIR/install-hook-adapter" --verify-wiring "${_aw_base}/${_aw_hf}" >/dev/null 2>&1); then
            echo "auto-wired   client adapter for $_aw_name (evidence: ${_aw_base}/${_aw_hf})"
            wired_any=1; _aw_wired=1; break
          fi
        done
      fi
      if [[ "$_aw_wired" -eq 0 ]]; then
        echo "NOTE         client marker ${_aw_base}/ detected — no built-in repo-scoped hook wired; Git hooks + CI + AGENTS.md enforce (run $SCRIPTS_DIR/install-hook-adapter --print-contract to wire dynamically)" >&2
      fi
    done < <(find "$target" -maxdepth 1 -mindepth 1 -type d -name '.*' 2>/dev/null | LC_ALL=C sort || true)
    if [[ "$wired_any" == 1 ]]; then
      echo "auto-wired   client session-enforcement installed — commit the generated adapter files so teammates inherit the wiring"
    else
      echo "ACTION REQUIRED: no repo-scoped coding client hook wired — run $SCRIPTS_DIR/install-hook-adapter --print-contract, dynamically generate repo pre-write + pre-cmd hooks per your client docs, verify via --verify-wiring <path>, and start a new session to activate" >&2
    fi
  fi
  # 3) verification command autodetect: replace the placeholder only; user
  #    customizations are never touched. Env var keeps highest priority at runtime.
  local yml="$target/.agent-governance.yml" detected="" detect_kind="" detect_warn=""
  # B0-1 (2026-10-25): a detected command is only written when the repo actually
  # HAS tests. Two real cases made this necessary:
  #   · `mvn test` on a 22-module repo with zero src/test/java files compiles for
  #     minutes and proves nothing (observed in a real target repo);
  #   · `npm test` is very often the `npm init` placeholder that exits 1.
  # Writing either is worse than writing nothing: "looks configured, runs nothing"
  # is exactly the false-green the four-state channel was built to prevent.
  _has_real_tests() { # <kind> -> 0 yes / 1 no
    case "$1" in
      mvn)  [ -n "$(find "$target" -maxdepth 6 -path '*/src/test/*' -name '*.java' -print -quit 2>/dev/null)" ] ;;
      npm)  if grep -qE '"test"[[:space:]]*:[[:space:]]*"echo [^"]*no test specified' "$target/package.json" 2>/dev/null; then
              return 1
            fi
            [ -n "$(find "$target" -maxdepth 5 \( -name '*.test.js' -o -name '*.spec.js' -o -name '*.test.ts' -o -name '*.spec.ts' -o -name '*.test.jsx' -o -name '*.test.tsx' \) -print -quit 2>/dev/null)" ] ;;
      make) ! grep -qE 'run-tests\.sh|audit-docs-consistency' "$target/Makefile" 2>/dev/null ;;
      go)   [ -n "$(find "$target" -maxdepth 6 -name '*_test.go' -print -quit 2>/dev/null)" ] ;;
      py)   [ -n "$(find "$target" -maxdepth 5 \( -name 'test_*.py' -o -name '*_test.py' \) -print -quit 2>/dev/null)" ] ;;
      *)    return 0 ;;
    esac
  }
  if [[ -f "$yml" ]] && grep -q '<replace-with-project-test-command>' "$yml"; then
    if [[ -f "$target/package.json" ]] && grep -q '"test"[[:space:]]*:' "$target/package.json"; then detected="npm test"; detect_kind=npm
    elif [[ -f "$target/Makefile" ]] && grep -qE '^test[[:space:]]*:' "$target/Makefile"; then detected="make test"; detect_kind=make
    elif [[ -f "$target/pom.xml" ]]; then detected="mvn test"; detect_kind=mvn
    elif [[ -f "$target/go.mod" ]]; then detected="go test ./..."; detect_kind=go
    elif [[ -f "$target/pyproject.toml" || -f "$target/pytest.ini" ]]; then detected="pytest -q"; detect_kind=py
    elif [[ -f "$target/Cargo.toml" ]]; then detected="cargo test"; detect_kind=cargo
    fi
    if [[ -n "$detected" ]] && ! _has_real_tests "$detect_kind"; then
      detect_warn="detected '$detected' but found no real test files — placeholder kept (a command that runs nothing is worse than none)"
      detected=""
    fi
    # Defence in depth: a governance self-test is never a verification command.
    # It proves the gate works, not the product — and it is 25 minutes of noise.
    case "$detected" in
      *run-tests.sh*|*audit-docs-consistency*|*agent-gate*)
        detect_warn="detected '$detected' points at a GOVERNANCE self-test, not project tests — placeholder kept"
        detected="" ;;
    esac
    if [[ -n "$detected" ]]; then
      tmpf=$(mktemp 2>/dev/null) || tmpf=""
      if [[ -n "$tmpf" ]]; then
        # single-quoted sed program; the detected command is appended as a
        # separate argv piece to avoid any quote-escaping in the pattern
        sed 's|verification_command: "<replace-with-project-test-command>"|verification_command: "__DETECTED__"|' "$yml" > "$tmpf" \
          && sed "s|__DETECTED__|$(sed_repl_escape "$detected")|" "$tmpf" > "$tmpf.2" \
          && cat "$tmpf.2" > "$yml" \
          && echo "auto-wired   verification command detected -> $detected (edit .agent-governance.yml to change; AGENT_GUARD_VERIFY_COMMAND env overrides)"
        rm -f "$tmpf" "$tmpf.2"
        grep -q '<replace-with-project-test-command>' "$yml" && echo "NOTE         placeholder replacement FAILED — set ci.verification_command manually" >&2
      fi
    else
      if [[ -n "$detect_warn" ]]; then
        echo "WARN         $detect_warn" >&2
        echo "NOTE         set ci.verification_command only to a command that runs REAL project tests; a governance self-test (tests/run-tests.sh, tests/audit-*.sh) proves the gate works, not the product" >&2
      else
        echo "NOTE         could not detect a test command — set ci.verification_command in .agent-governance.yml (or AGENT_GUARD_VERIFY_COMMAND)" >&2
      fi
    fi
  fi
  # 5) v3.76.0 (CHG-100, REQ-1120): 验证通道提示——本轮写入/重写了
  #    .agent-governance.yml 时显式告知，避免维护者"以为还在验证"（另一仓事故的
  #    认知侧缺口）。**口径按实际结果分叉**（独立评审 F9）：本轮刚自动探测写入命令
  #    时不能说"paused，请声明"（与事实相反）；只有仍是占位符/无值才是"未配置"。
  local ymlf="$target/.agent-governance.yml" yml_post="absent" yml_ph=0
  if [[ -f "$ymlf" ]]; then
    yml_post="$(file_cksum "$ymlf" 2>/dev/null || echo unhashed)"
    grep -q '<replace-with-project-test-command>' "$ymlf" 2>/dev/null && yml_ph=1
  fi
  if [[ "${YML_PRE_STATE:-absent}" != "$yml_post" ]]; then
    if [[ -n "${detected:-}" ]]; then
      echo "NOTE         verification channel updated by this run: ci.verification_command = $detected — commit .agent-governance.yml and re-confirm with $SCRIPTS_DIR/agent-gate verify-channel (an uncommitted yml is skipped by anti-tamper)"
    elif [[ "$yml_ph" == 1 ]]; then
      echo "NOTE         verification channel paused: .agent-governance.yml still carries the install placeholder — declare ci.verification_command (or set AGENT_GUARD_VERIFY_COMMAND) and confirm with $SCRIPTS_DIR/agent-gate verify-channel"
    else
      echo "NOTE         verification channel: .agent-governance.yml was written by this run — re-confirm the effective command with $SCRIPTS_DIR/agent-gate verify-channel"
    fi
  fi
  # 6) platform-side step cannot be automated via files — print exact hint.
  echo "manual       GitHub: mark 'agent-governance' workflow as a required check (repo Settings -> Branches -> Branch protection, or via gh api)"
  # v3.90.3 (CHG-125, FU-958): engine self-check + runtime re-probe. Both are
  # read-only and never block the install (a broken engine is a WARN here and a
  # hard failure at the first gate run anyway).
  if [[ -x "$target/$SCRIPTS_DIR/agent-gate" ]]; then
    if ( cd "$target" && "$SCRIPTS_DIR/agent-gate" metrics >/dev/null 2>&1 ); then
      echo "engine self-check: agent-gate metrics ok ($SCRIPTS_DIR/agent-gate)"
    else
      echo "NOTE         engine self-check failed: $SCRIPTS_DIR/agent-gate metrics did not run from $target — reinstall or inspect it before relying on the gate" >&2
    fi
  fi
  _adapter=""
  for _c in "$target/$SCRIPTS_DIR/install-hook-adapter" "$target/$SCRIPTS_DIR/install-hook-adapter.sh"; do
    [[ -x "$_c" ]] && _adapter="$SCRIPTS_DIR/$(basename "$_c")" && break
  done
  if [[ -n "$_adapter" ]]; then
    _rt_line=$( cd "$target" && "$_adapter" --detect 2>/dev/null | sed -n 's/^  runtime: //p' | head -1 )
    echo "runtime re-probe: ${_rt_line:-unknown — declare AGENT_RUNTIME if detection cannot see the client}"
  fi
  if [[ -x "$target/$SCRIPTS_DIR/agent-gate" ]]; then
    if ( cd "$target" && "$SCRIPTS_DIR/agent-gate" runtime-profile >/dev/null 2>&1 ); then
      echo "auto-wired   runtime profile generated (.agent-state/runtime-profile.json)"
    fi
  fi
}
_synthesize_governance_manifest() {
  [[ "$dry_run" != true && "$manifest_mode" != true && -d "$target" ]] || return 0
  local mp gm_out gm_tmp c_ver eff_prof="" pk_json="" ad_json="" f_json=""
  mp=$(manifest_path)
  [[ -f "$mp" ]] || return 0
  gm_out=$(gov_manifest_path)
  gm_tmp="${gm_out}.tmp.$$"
  c_ver=$(carried_version); c_ver="${c_ver:-unknown}"
  eff_prof="${opt_profile:-}"
  if [[ -z "$eff_prof" && -f "$target/.agent-governance.yml" ]]; then
    eff_prof=$(sed -nE 's/^[[:space:]]*governance_profile:[[:space:]]*([^#]*).*$/\1/p' "$target/.agent-governance.yml" 2>/dev/null | head -n 1 | tr -d "[:space:]\"'" || true)
  fi
  eff_prof="${eff_prof:-default}"
  if [[ -f "$target/.agent-state/packs.list" ]]; then
    local _p
    while IFS= read -r _p; do
      _p="${_p%$'\r'}"; [[ -n "$_p" ]] || continue
      pk_json="${pk_json}${pk_json:+,}\"$(json_escape "$_p")\""
    done < "$target/.agent-state/packs.list"
  fi
  local _seen_ad="" _r_rel _r_d _r_e _r_k
  if [[ -f "$target/.agent-state/rule-slices.list" ]]; then
    while IFS=$'\t' read -r _r_rel _r_d _r_e _r_k; do
      _r_k="${_r_k%$'\r'}"; [[ -n "$_r_d" ]] || continue
      case " $_seen_ad " in *" $_r_d "*) continue ;; esac
      _seen_ad="${_seen_ad:+$_seen_ad }$_r_d"
      ad_json="${ad_json}${ad_json:+,}{\"rules_dir\":\"$(json_escape "$_r_d")\",\"ext\":\"$(json_escape "$_r_e")\",\"glob_key\":\"$(json_escape "$_r_k")\"}"
    done < "$target/.agent-state/rule-slices.list"
  fi
  local _ck _rel _sha
  local _sha_cmd=""
  if command -v sha256sum >/dev/null 2>&1; then
    _sha_cmd="sha256sum"
  elif command -v shasum >/dev/null 2>&1; then
    _sha_cmd="shasum"
  fi
  if [[ -n "$_sha_cmd" ]]; then
    local -a _existing=()
    while IFS=' ' read -r _ck _rel; do
      _rel="${_rel%$'\r'}"; [[ -n "$_ck" && -n "$_rel" ]] || continue
      [[ -f "$target/$_rel" ]] && _existing+=("$_rel")
    done < "$mp"
    local _sha_tmp="${gm_out}.sha.$$"
    : > "$_sha_tmp"
    if [[ ${#_existing[@]} -gt 0 ]]; then
      if [[ "$_sha_cmd" == "sha256sum" ]]; then
        (cd "$target" && sha256sum -- "${_existing[@]}") > "$_sha_tmp" 2>/dev/null || true
      else
        (cd "$target" && shasum -a 256 -- "${_existing[@]}") > "$_sha_tmp" 2>/dev/null || true
      fi
    fi
    f_json=$(awk -v shafile="$_sha_tmp" '
      function jesc(s, r, i, c) {
        r=""
        for (i=1; i<=length(s); i++) {
          c=substr(s,i,1)
          if (c=="\\") r=r "\\\\"
          else if (c=="\"") r=r "\\\""
          else if (c=="\t" || c=="\r") r=r " "
          else r=r c
        }
        return r
      }
      FILENAME == shafile {
        sub(/\r$/, "")
        h=$1; sub(/^\\/, "", h)
        p=$0; sub(/^[^ \t]+[ \t]+\*?/, "", p)
        if (p != "" && h != "") sha[p]=h
        next
      }
      {
        sub(/\r$/, "")
        ck=$1; rel=$0; sub(/^[^ ]+ /, "", rel)
        if (ck=="" || rel=="") next
        if (!(rel in sha)) next
        s=sha[rel]
        if (out != "") out=out ","
        out=out "{\"path\":\"" jesc(rel) "\",\"cksum\":\"" jesc(ck) "\",\"sha256\":\"" s "\"}"
      }
      END { printf "%s", out }
    ' "$_sha_tmp" "$mp")
    rm -f "$_sha_tmp"
  else
    while IFS=' ' read -r _ck _rel; do
      _rel="${_rel%$'\r'}"; [[ -n "$_ck" && -n "$_rel" ]] || continue
      if [[ -f "$target/$_rel" ]]; then
        _sha=$(file_sha256 "$target/$_rel")
      else continue; fi
      f_json="${f_json}${f_json:+,}{\"path\":\"$(json_escape "$_rel")\",\"cksum\":\"$(json_escape "$_ck")\",\"sha256\":\"$_sha\"}"
    done < "$mp"
  fi
  cat > "$gm_tmp" <<EOF
{"schema_version":1,"skill_version":"$(json_escape "$c_ver")","profile":"$(json_escape "$eff_prof")","roots":{"docs":"$(json_escape "$DOCS_DIR")","scripts":"$(json_escape "$SCRIPTS_DIR")","tests":"$(json_escape "$TESTS_DIR")","githooks":"$(json_escape "$GITHOOKS_DIR")"},"packs":[${pk_json}],"agent_adapters":[${ad_json}],"zones":{"managed_readonly":[".dev-standards-manifest","governance.manifest.json"],"user_override":["governance.local.yml",".agent-governance.yml","$(json_escape "$DOCS_DIR")/changes/**","$(json_escape "$DOCS_DIR")/bugs/**"]},"files":[${f_json}]}
EOF
  mv -f "$gm_tmp" "$gm_out"
  if [[ "$upgrade" == true && "$_GOV_MANIFEST_PRE" == "0" && "$_LEGACY_MANIFEST_PRE" == "1" ]]; then
    echo "manifest: migrated legacy .dev-standards-manifest -> governance.manifest.json"
  fi
}
case " $layers " in
  *" guard "*) auto_wire_guard ;;
esac
_manifest_flush || true
_synthesize_governance_manifest || true
[[ "$upgrade" == true ]] && echo "upgrade: governance files synced to carried version; live/user files untouched"
# v3.90.2 (CHG-124, P1-5): behaviour-change report — what this upgrade changes in
# decision defaults, and the single switch back to the old behaviour. Print only;
# never edits the target.
if [[ "$upgrade" == true ]]; then
  echo "upgrade-behavior: decision engine on (read-only) — begin now prints a plan line and stop prints a suggestion"
  echo "upgrade-behavior: AGENT_GUARD_ADAPT=0 keeps the pre-v3.90.2 behaviour (no plan, no suggestion, no E131 warn)"
  echo "upgrade-behavior: full_suite counts business regressions only; unknown runtime --detect exits 3 (v3.90.1)"
  echo "upgrade-behavior: stop appends one cost line + one suite-mode block to 05/09 (append-only; no artifact added)"
  # v3.90.5 (CHG-126): what this upgrade changes in decision consumption.
  echo "upgrade-behavior: stop/preflight now consume plan.decision (E142-E146); missing decision is WARN-only unless AGENT_GUARD_PLAN_STRICT=1"
  echo "upgrade-behavior: --stage close <N> records stage history + filled-at ordering (AGENT_GUARD_STAGE_CLOSE=0 opts out); baseline/tc-index are on-demand"
  # v3.91.0/.1 (CHG-127): nested decision consumption + profile schema.
  echo "upgrade-behavior: decision gains nested artifacts/stages/masters + CAB deferred/wasted + must rules; stale diff (E147) or uncovered must (E148) is WARN-only unless AGENT_GUARD_PLAN_STRICT=1"
  echo "upgrade-behavior: profile gains schema_version + nine scenario keys; an existing profile block only receives missing keys (user values never rewritten)"
fi

if [[ "$upgrade" == true ]]; then
  echo "upgrade summary: added=$installed changed=$((upgraded + overwritten)) kept=$up_kept unchanged=$up_unchanged (snapshot: ${_SNAP_REL:-none}; rollback: bash scripts/bootstrap.sh --rollback $target)"
fi
if [[ "$dry_run" == true ]]; then
  echo "bootstrap: dry-run complete (no files modified)."
fi
cat <<EOF

bootstrap: done. Summary for $target$([[ "$dry_run" == true ]] && echo " [DRY-RUN]"):
  installed: $installed   overwritten: $overwritten   upgraded: $upgraded   merged: $merged_cnt   up-to-date: $skipped   conflicts: $merge_conflicts
  roots: docs=$DOCS_DIR scripts=$SCRIPTS_DIR tests=$TESTS_DIR githooks=$GITHOOKS_DIR
Next (per SKILL.md):
  - 变更起编时执行 $SCRIPTS_DIR/new-change <CHG> --risk Lx（默认 v5 五核：01-brief.md / 00-governance.json / 03-verify.md）
  - --guard 接线状态见上方 auto-wired / ACTION REQUIRED；配置后开新对话验证宿主事件
  - 在托管平台将 agent-governance 与项目测试设为 Required Check
EOF
[[ "$merge_conflicts" -eq 0 ]] || exit 1
exit 0
