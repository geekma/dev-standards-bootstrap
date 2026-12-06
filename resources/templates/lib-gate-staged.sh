#!/usr/bin/env bash
# lib-gate-staged.sh — warm-path subcommands & heavy validators lazy-loaded by agent-gate (v4.13.0, CHG-158)
if [[ "${_LIB_GATE_STAGED_LOADED:-0}" != "1" ]]; then
_LIB_GATE_STAGED_LOADED=1
_ag_sdir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
for _ag_sub in lib-gate-docs.sh lib-gate-evidence.sh lib-gate-review.sh lib-gate-ui.sh; do
  _ag_found=0
  for _ag_c in "$_ag_sdir/$_ag_sub" "${_AG_SELF_DIR:-}/$_ag_sub" "${repo_root:-.}/${scripts_dir:-scripts}/$_ag_sub" "${repo_root:-.}/resources/templates/$_ag_sub"; do
    [[ -f "$_ag_c" ]] && { . "$_ag_c"; _ag_found=1; break; }
  done
  [[ "$_ag_found" -eq 1 ]] || { echo "agent-gate: cannot locate $_ag_sub" >&2; exit 2; }
done
_gate_policy_file() { # locate gate-policy.tsv alongside caller or repo root
  local sd="" p=""
  [[ "${BASH_SOURCE[0]:-}" == */* ]] && sd="${BASH_SOURCE[0]%/*}" || sd="."
  for p in "${_AG_SELF_DIR:-}/gate-policy.tsv" "$sd/gate-policy.tsv" "$sd/../resources/templates/gate-policy.tsv" "${repo_root:-.}/${scripts_dir:-scripts}/gate-policy.tsv" "${repo_root:-.}/resources/templates/gate-policy.tsv"; do
    [[ -n "$p" && -f "$p" ]] && { printf '%s' "$p"; return 0; }
  done
  return 1
}
gate_hint() { # <GATE-Exxx> -> four-element hint block from gate-policy.tsv
  local pf="" out=""
  pf=$(_gate_policy_file 2>/dev/null) || true
  if [[ -n "$pf" ]]; then
    out=$(awk -F'\t' -v c="$1" 'NR>1 && $1==c {gsub(/\r/,"",$10); printf "expected: %s\nallowed: %s\nfix: %s\nref: %s", $7,$8,$9,$10; ok=1; exit} END{exit (ok?0:1)}' "$pf" 2>/dev/null) && { printf '%s' "$out"; return 0; }
  fi
  printf 'expected: the condition named on the line above holds\nallowed: see the clause in ref; the command is idempotent and safe to re-run\nfix: address the named condition, then run the same command again\nref: standards §2.17 / this change 09-changelog'
}
gate_epoch() { # <iso8601Z> — GNU then BSD, 0 on failure (v3.63.0 GATE-E89 helper)
  date -u -d "$1" +%s 2>/dev/null || date -j -u -f '%Y-%m-%dT%H:%M:%SZ' "$1" +%s 2>/dev/null || echo 0
}
gate_mtime() { # <file> — GNU then BSD stat, 0 on failure (v3.67.0 erratum CHG-092:
  # BSD-first ordering is unreachable on Linux: GNU stat accepts -f as
  # filesystem-status mode where %m is an unknown directive — it prints '?m'
  # and exits 0 (coreutils stat.c print_statfs default branch), so the GNU
  # fallback never fires. GNU-first works on both: BSD stat has no -c.)
  stat -c %Y "$1" 2>/dev/null || stat -f %m "$1" 2>/dev/null || echo 0
}
_gate_opt() { # <yaml_key> <env_var> <default> -> env > overrides:<key> > default
  if command -v gov_override_get >/dev/null 2>&1; then gov_override_get "$1" "$2" "$3" "${repo_root:-.}/.agent-governance.yml"
  else local ev="$2"; [[ "$ev" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] && ev="${!ev:-}" || ev=""; printf '%s' "${ev:-$3}"; fi
}
record_delivery() { # <stage> — v3.63.0 (REQ-1033, DES-1822): delivery marker for begin GATE-E89
  local ac cid
  ac=$(git rev-parse --git-path agent-governance/active-change 2>/dev/null || true)
  [[ -s "$ac" ]] || return 0
  cid=$(tr -d '[:space:]' < "$ac" 2>/dev/null)
  [[ -n "$cid" ]] || return 0
  mkdir -p "$repo_root/.agent-state" 2>/dev/null || return 0
  printf '{"delivered_at":"%s","change":"%s","stage":"%s","session":""}\n' \
    "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$cid" "$1" > "$repo_root/.agent-state/last-delivery.json" 2>/dev/null \
    || echo "agent-gate: note — could not write .agent-state/last-delivery.json (shift gate degrades fail-open)" >&2
  return 0
}
# --- v3.71.0 (CHG-046, REQ-1088) + v3.71.0 erratum (CHG-093, REQ-1093/1094): -
# infra/config smoke gate (fail-closed). Trigger face: a changed path matching
# SMOKE_INFRA_RE (overridable via the .agent-governance.yml flat key
# `smoke_paths:` — comma-separated EREs; add startup-script faces like
# `\.sh$` per project). An INVALID ERE dies GATE-E111 immediately with a
# repair hint (fail-closed: a silently-skipped trigger face is worse than a
# block); a legal pattern behaves exactly as before (CHG-093). When the diff
# touches the face the repo MUST declare `smoke_command:` (the project's
# pre-commit smoke script) — undeclared blocks, per the 2026-10-14 ruling:
# fail-closed forces the project to configure. With a command declared, 05
# evidence (a 「冒烟证据」 line) is scanned in THE ACTIVE CHANGE's
# docs/changes/<id>/05-test-results.md ONLY — id read from the git-path
# agent-governance/active-change pointer (same mechanism as record_delivery);
# a line in any historical (non-active) change's 05 never satisfies the gate
# (CHG-093). Window semantics unchanged: file mtime within
# AGENT_GUARD_SMOKE_EVIDENCE_MAX_AGE_H hours, default 24; 0 disables the
# window (presence-level, still limited to the active change). Waiver: a
# 「基建冒烟」：未命中，不适用（理由） line in THAT SAME active-change 05 passes
# with a stderr warning naming the 05 path (the discipline layer records the
# justification in that change's 09). If the pointer is missing/unresolvable
# or its 05 file is absent (non-governed commit), the waiver/evidence scan
# FAILS OPEN with a stderr note (E89 evidence-precedent; the smoke_command
# configuration gate stays fail-closed) and never rescans the history (CHG-093).
SMOKE_INFRA_RE='(^|/)(pom\.xml|build\.gradle[^/]*|settings\.gradle[^/]*|application[^/]*\.(yml|yaml|properties)|\.env[^/]*|Dockerfile[^/]*|docker-compose[^/]*|Makefile)$'
smoke_abort() { # <text> — the only smoke-gate abort call site (T41 code-uniqueness)
  die "GATE-E111: $1 (v3.71.0)"
}
check_smoke_gate() { # <files...> -> dies GATE-E111 on violation; empty input = no-op
  local files="$1" re hit="" f cmd win ev ok=0 waiver now mt rc=0 acid="" target
  [[ -n "$files" ]] || return 0
  re=$(cfg_path smoke_paths "")
  [[ -n "$re" ]] || re="$SMOKE_INFRA_RE"
  local e111=""
  while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    # v3.71.0 erratum (CHG-093): three-way rc — 0 hit, 1 keep scanning, >=2 an
    # invalid ERE (fail-closed die; a silently-skipped trigger face would
    # defeat the whole gate). The default SMOKE_INFRA_RE is a constant and
    # cannot be invalid; only user-supplied smoke_paths can reach here.
    rc=0
    grep -qE "$re" <<< "$f" || rc=$?
    if [[ $rc -eq 0 ]]; then hit="$f"; break; fi
    if [[ $rc -ge 2 ]]; then
      # T41 die-literal uniqueness: route through the aggregate die below
      # (same GATE-E111 text, single die call site).
      e111="smoke_paths regex invalid — fix the comma-separated EREs in .agent-governance.yml (smoke_paths: ...); invalid pattern: $re (v3.71.0 erratum, CHG-093)"
      break
    fi
  done <<< "$files"
  [[ -z "$e111" ]] || smoke_abort "$e111"
  [[ -n "$hit" ]] || return 0
  # v3.71.0 erratum (CHG-093, REQ-1093/1094): the waiver/evidence scan face is
  # the ACTIVE change's 05 single file (pointer = git-path
  # agent-governance/active-change, record_delivery :33 same mechanism).
  # Pointer missing or its 05 absent -> the SCAN fails open with a stderr note
  # (E89 evidence-precedent) and historical changes never bless new diffs;
  # the smoke_command configuration gate below stays fail-closed regardless.
  local af scan_open=1
  af=$(git rev-parse --git-path agent-governance/active-change 2>/dev/null || true)
  if [[ -s "$af" ]]; then acid=$(tr -d '[:space:]' < "$af" 2>/dev/null || true); fi
  target="$change_root/$acid/05-test-results.md"
  if [[ -z "$acid" || ! -s "$target" ]]; then
    scan_open=0
    echo "agent-gate: smoke gate fail-open — no active change (or its 05-test-results.md is absent): waiver/evidence scan skipped (infra path: $hit) (v3.71.0 erratum, CHG-093)" >&2
  fi
  if [[ "$scan_open" == 1 ]]; then
    waiver=$(grep -lE '^[[:space:]]*-[[:space:]]*\*\*基建冒烟\*\*(：|:)[[:space:]]*未命中，不适用（.+）' \
      "$target" 2>/dev/null | head -1 || true)
    if [[ -n "$waiver" ]]; then
      echo "agent-gate: smoke gate waived via a 「基建冒烟」 declaration in $target (infra path: $hit) — record the justification in that change's 09 (v3.71.0)" >&2
      return 0
    fi
  fi
  cmd=$(cfg_path smoke_command "")
  if [[ -z "$cmd" ]]; then
    e111="diff touches the infra/config face (e.g. $hit) but no smoke command is declared — add smoke_command: to .agent-governance.yml (fail-closed, standards §2.5 stage 7; waiver: 「基建冒烟」：未命中，不适用（理由） in the active change's 05)"
  elif [[ "$scan_open" == 1 ]]; then
    win=$(cfg_path smoke_evidence_max_age_h 24)
    [[ "$win" =~ ^[0-9]+$ ]] || win=24
    # REQ-1088: the evidence LINE is always required once a command is declared;
    # the window only governs freshness (win=0 = presence-level, yml 注释同义).
    local ev_found=0
    now=$(date -u +%s)
    for ev in "$target"; do
      [[ -s "$ev" ]] || continue
      grep -qE '^[[:space:]]*-[[:space:]]*\*\*冒烟证据\*\*(：|:).+' "$ev" || continue
      ev_found=1
      [[ "$win" == "0" ]] && { ok=1; break; }
      mt=$(gate_mtime "$ev")
      [[ "$mt" -gt 0 ]] || continue
      (( now - mt <= win * 3600 )) && { ok=1; break; }
    done
    [[ "$ev_found" == 1 || -n "$e111" ]] || e111="infra diff (e.g. $hit) without a 「冒烟证据」 line in the active change's 05 ($target) — run the declared smoke command and record a 「冒烟证据」：<命令>：<结果> line in 05"
    [[ "$ev_found" != 1 || "$ok" == 1 || -n "$e111" ]] || e111="infra diff (e.g. $hit): the 「冒烟证据」 line in the active change's 05 ($target) is stale (beyond window ${win}h) — re-run the declared smoke command and refresh the evidence line"
  fi
  [[ -z "$e111" ]] \
    || smoke_abort "$e111"
}
ratchet_is_legacy() {
  local since="${AGENT_GUARD_RATCHET_SINCE:-}" cid d c_ts c_date="" uid
  if [[ -z "$since" && -f "$repo_root/.agent-governance.yml" ]]; then
    since=$(sed -nE '/^enforcement:[[:space:]]*$/,/^[^[:space:]#]/s/^[[:space:]]+ratchet_since:[[:space:]]*([^#]*).*$/\1/p' "$repo_root/.agent-governance.yml" 2>/dev/null \
      | head -n 1 | tr -d "[:space:]\"'" || true)
  fi
  [[ "$since" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || return 1
  cid=$(active_change_quiet)
  [[ -n "$cid" ]] || return 1
  d=$(change_dir "$cid" 2>/dev/null || true)
  if [[ -n "$d" && -f "$d/00-intent.md" ]]; then
    c_ts=$(git -C "$repo_root" log --format=%ct --diff-filter=A -- "$d/00-intent.md" 2>/dev/null | tail -n 1 || true)
    if [[ "$c_ts" =~ ^[0-9]+$ && "$c_ts" -gt 0 ]]; then
      c_date=$(date -u -d "@$c_ts" +%Y-%m-%d 2>/dev/null || date -u -r "$c_ts" +%Y-%m-%d 2>/dev/null || true)
    fi
  fi
  if [[ -z "$c_date" && -n "$d" && -f "$d/00-governance.json" ]]; then
    uid=$(json_field "$(gov_record "$d/00-governance.json" "$cid")" change_uid)
    if [[ "$uid" =~ ^CHG-([0-9]{4})([0-9]{2})([0-9]{2})- ]]; then
      c_date="${BASH_REMATCH[1]}-${BASH_REMATCH[2]}-${BASH_REMATCH[3]}"
    fi
  fi
  [[ "$c_date" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || return 1
  [[ "$c_date" < "$since" ]]
}
change_dir() { # <change-id> -> directory
  # NOTE (bash 3.2): `local` expands every word BEFORE assigning any of them, so
  # a second assignment may not reference the first. Keep declarations split.
  local id="$1"
  local d="$change_root/$id" b
  [[ -d "$d" ]] && { printf '%s' "$d"; return 0; }
  if [[ -n "${AGENT_GUARD_CHANGE_DIR:-}" && -d "${AGENT_GUARD_CHANGE_DIR:-}" ]]; then
    printf '%s' "$AGENT_GUARD_CHANGE_DIR"; return 0
  fi
  for b in "$change_root"/BATCH-*/; do
    [[ -d "$b" ]] || continue
    if grep -qE "$(anchor_re "$id")" "$b"/*.md 2>/dev/null; then
      printf '%s' "${b%/}"; return 0
    fi
  done
  printf '%s' "$d"
}
is_batch_dir() { # <dir> -> 0 if it is a BATCH-YYYYMMDD directory
  [[ "$(basename "$1")" =~ ^BATCH-[0-9]{8}$ ]]
}
# Section anchor pattern: `## <change-id>` (optionally followed by more words).
# Requires a separator after the id so a heading like `## 00-intent.md` is not
# mistaken for a change. Shared by change_dir() and anchors_in_file() so the
# resolver and the scanners can never disagree about what an anchor is.
anchor_re() { printf '^##[[:space:]]+%s([[:space:]]|$)' "$1"; }
# v3.80.0 (CHG-107, REQ-1152, DES-1917): scaffold — batch-artifact skeleton
# generator. One command emits the eight begin-stage artifacts with every gate
# shape contract baked in (placement declaration, five-element 00.5, expected-
# outcome/open-questions sections, DES/TC/SC/coverage-column hints, fail-closed
# confirmation placeholder). The shape contracts previously lived only in gate
# source + tribal experience; the end-to-end pin (scaffold output passes begin)
# couples generator and gate so they cannot drift apart. Idempotent fail-closed:
# an artifact that already exists is appended to as a batch-member section (or
# refused when it already carries this change's anchor) — existing content is
# never rewritten.
# v3.80.0 (CHG-107, REQ-1152): global next-id cursor computed once per scaffold
# run — REQ/DES/TC/SC continue the ledger max (change dir + STANDARDS_CHANGELOG),
# so scaffolded specs carry REAL numbers and the E06/E07/E08/E09 numbering gates
# pass without hand-grep. Empty ledger → e.g. REQ-1 (never empty string). NOTE:
# next_id must stay invoked inside $() — a bare top-level call under set -e would
# kill the gate on empty ledgers (grep no-match rc=1 absorbed by command subst).
next_id() { # <prefix> -> <prefix>-<max+1>
  local p="$1" m
  m=$( { grep -rhoE "${p}-[0-9]+" "$change_root" "$repo_root/resources/STANDARDS_CHANGELOG.md" 2>/dev/null || true; } \
    | grep -oE '[0-9]+' | sort -n | tail -1)
  printf '%s-%d' "$p" "$(( ${m:-0} + 1 ))"
}
scaffold_body() { # <doc> <id> <risk> <placement>
  local doc="$1" id="$2" risk="$3" placement="$4" cuid
  case "$id" in
    CHG-[0-9]*) cuid="CHG-$(date -u +%Y%m%d)-${id#CHG-}" ;;
    *) cuid="$id-$(date -u +%Y%m%d)" ;;
  esac
  case "$doc" in
    00-intent.md)
      printf '# %s Intent\n\n> 交付触发点：变更立项时（00.5 确认前）；下游输入：00.5 沟通稿与 01-spec\n> 背景输入：待填（已读 P12 产品上下文 / P01 需求册 / 相关历史 09 教训）\n\n- **目录落位**：%s\n- **来源**：<!-- FILL: 一句话来源（用户裁定/事故/评审发现） -->\n- **范围**：① <!-- FILL: 改动面 1 --> ② <!-- FILL: 改动面 2 -->\n- **不做**：<!-- FILL: 显式排除项 -->\n\n### 预期结果\n\n- <!-- FILL: 可验收结果（与 04 的 TC 对应） -->\n\n### 开放问题\n\n- <!-- FILL: 无 或 开放问题清单 -->\n' "$id" "$placement" ;;
    00.5-communication.md)
      printf '# %s Communication（00.5）\n\n> 交付触发点：Round-1 沟通完成、用户整体确认前；下游输入：01-spec 起的全部产物正文\n> 背景输入：待填（00-intent + 目标功能目录既有文档 + P01/P12）\n\n### 影响范围\n\n<!-- FILL: 文件 × 层 × 影响 -->\n\n### 风险\n\n<!-- FILL: 行为/回归风险 + 回滚一句话 -->\n\n### 候选方案与取舍\n\n- 方案 A（采纳）：<!-- FILL: 方案与代价 -->\n- 方案 B（否）：<!-- FILL: 为何否 -->\n\n### 测试思路\n\n- <!-- FILL: TC 清单与期望 -->\n\n### 用户整体确认记录\n\n- <!-- FILL: 日期 + 用户整体确认原文/方式 -->\n- 确认状态：待确认\n' "$id" ;;
    00-governance.json)
      local _sv=""
      [[ -s "$docs_dir/DEVELOPMENT_STANDARDS.md" ]] && _sv=$(sed -nE 's/.*规范版本：v([0-9]+\.[0-9]+\.[0-9]+).*/\1/p' "$docs_dir/DEVELOPMENT_STANDARDS.md" 2>/dev/null | head -1)
      [[ -n "$_sv" ]] || _sv="4.18.1"
      printf '{"change_id": "%s", "change_uid": "%s", "risk_level": "%s", "standards_version_at_begin": "%s", "change_type": "feature", "spec_author": "FILL-spec-author（人/代理，须≠review_owner）", "implementation_owner": "FILL-implementation-owner", "test_owner": "FILL-test-owner", "review_owner": "FILL-review-owner（须独立，≠spec_author）", "bug_ref": "", "release_authorized_by": "", "release_authorized_at": "", "release_authorization_evidence": "", "dispatch_contract": "v2"}\n' "$id" "$cuid" "$risk" "$_sv" ;;
    01-spec.md)
      printf '# %s Spec\n\n> 交付触发点：spec 阶段交付；下游输入：design（02/03）与 testplan（04）\n> 背景输入：待填（已读 P01 需求册 / P12 业务上下文，写结论与依据）\n\n## %s <标题：一句话>\n\n- **DES**：%s\n- **规则**：<!-- FILL -->\n- **理由**：<!-- FILL -->\n- **验收**：<!-- FILL: TC 绑定，编号顺延 -->\n' "$id" "$nxt_req" "$nxt_des" ;;
    02-code-impact-analysis.md)
      printf '# %s Code Impact Analysis\n\n> 交付触发点：design 阶段交付；下游输入：03（选型）与 04（测试计划）\n> 背景输入：待填（01-spec 的 REQ-xxx + P12 业务上下文）\n\n### 改动面\n\n| 文件 | 层 | 影响 |\n|---|---|---|\n| <!-- FILL --> | <!-- FILL: payload/源层 --> | <!-- FILL --> |\n\n### 业务影响\n\n<!-- FILL: 目标仓/源仓/治理链 -->\n\n### 历史相似检索\n\n- 检索词：<!-- FILL -->——命中：<!-- FILL -->\n\n### 风险
<!-- FILL: 行为风险/回归风险/等级（L0~L3） -->
### 延伸发现\n\n- <!-- FILL: 无 或 发现 -->\n\n### 回滚策略\n\n- <!-- FILL: revert 面/触发条件/版本链回退 -->\n' "$id" ;;
    03-modification-plan.md)
      printf '# %s Modification Plan\n\n> 交付触发点：design 阶段交付；下游输入：03.5（任务拆解）与 04（测试计划）\n> 背景输入：待填（01-spec 的 REQ-xxx + 02 的业务影响/风险/回滚）\n\n### 改动清单\n\n| # | 文件 | 改动 | REQ |\n|---|---|---|---|\n| 1 | <!-- FILL --> | <!-- FILL --> | %s |\n\n### 设计决策\n\n- **%s <名>**：<!-- FILL -->；备选 <!-- FILL --> 被否——<!-- FILL: 为何 -->\n\n### 既有范式关系（v3.84.0，gate E122）\n\n- <!-- FILL: 复用的既有实现/范式 + 落点（文件:行）或差异化理由；纯新增无同族写：未命中（纯新增无同族实现） -->\n\n### 顺序\n\n1. <!-- FILL -->\n' "$id" "$nxt_req" "$nxt_des" ;;
    03.5-tasks.md)
      printf '# %s Tasks\n\n> 交付触发点：design 阶段交付；下游输入：开发实施顺序与 04（测试计划）\n> 背景输入：待填（01-spec + 02 + 03 的 DES-xxx）\n\n依赖：<!-- FILL: 串/并行链 -->。无外部阻塞。\n\n里程碑：M1=<!-- FILL -->。\n\n派发输入（§2.2 契约 v2）：\n\n- 项目背景：<!-- FILL: P12/P01–P04 装载来源 -->\n- 变更上下文：<!-- FILL: 变更号/风险/ui_change/diff 面/受影响 REQ-DES-TC -->\n- 证据包：<!-- FILL: 文件清单 + 产物路径 + 行号锚点 -->\n- 专业与历史：<!-- FILL: 本环节能力 + bugfix-log/FU -->\n- 独立与成本：<!-- FILL: 生产 vs 评审主体 + 成本档 -->\n' "$id" ;;
    01.5-rtvm-matrix.md)
      # v3.91.5: the RTVM is scaffolded (the matrix is a contract artifact), but
      # placeholders do NOT satisfy the stage gates — each stage must fill its row.
      printf '# %s RTVM 矩阵（四维闭环总表）\n\n> 交付触发点：随阶段交付逐维回填（spec=REQ/design=DES+tasks=T/testplan=TC）；下游输入：阶段门与收口审计\n> 背景输入：待填（01-spec 的 REQ 行 + P01 需求册）\n\n| REQ | 需求简述 | DES | 核心设计方案 | TASK | CHG/位置 | TC | 测试方法 / 脚本 | 验证状态 |\n|---|---|---|---|---|---|---|---|---|\n| <REQ-xxx> | <!-- FILL: 需求简述 --> | <DES-xxx> | <!-- FILL: 设计方案 --> | <T-xxx> | <CHG-xxx> / <!-- FILL: 文件:行号 --> | <TC-xxx> | <!-- FILL: 命令 --> | <!-- FILL: PASS/FAIL --> |\n\n> 回填时机（v3.91.5 机检）：spec 交付填 REQ；design 交付填 DES；tasks 交付填 TASK；testplan 交付填 TC。后补即被阶段门拒绝。\n' "$id" ;;
    04-test-scripts.md)
      printf '# %s Test Scripts\n\n> 交付触发点：testplan 阶段交付；下游输入：开发（TDD）与 05/07\n> 背景输入：待填（02 业务影响 + 03 的 DES-xxx + 01.5 的 DES/T 行）\n\n场景：%s <!-- FILL: 场景名 -->。\n\n| 编号 | TC | SC | 覆盖维度 | 命令 | 期望 | REQ | 来源 |\n|---|---|---|---|---|---|---|---|\n| T1 | %s | %s | <!-- FILL --> | <!-- FILL --> | <!-- FILL --> | %s | 本次引入 |\n\n## TC 落点清单（REQ-1091，v3.71.0）\n\n- %s → <!-- FILL: 文件/节 -->\n' "$id" "$nxt_sc" "$nxt_tc" "$nxt_sc" "$nxt_req" "$nxt_tc" ;;
  esac
}
scaffold_change() { # <id> <risk> — generate the eight begin-stage artifacts
  local id="$1" risk="$2" d doc body target anchor
  local nxt_req nxt_des nxt_tc nxt_sc
  nxt_req=$(next_id REQ); nxt_des=$(next_id DES); nxt_tc=$(next_id TC); nxt_sc=$(next_id SC)
  case "$risk" in
    L0|L1) local dd; dd=$(date -u +%Y%m%d); d="$change_root/BATCH-${dd}"; local placement="BATCH-${dd}（L0/L1 首批触发首-of-日日批规则，§1.1）" ;;
    *)     d="$change_root/$id";                local placement="独立目录（$risk 风险档，§1.1 专用目录形态）" ;;
  esac
  if [[ -d "$d" && -n "$(ls -A "$d" 2>/dev/null | head -1)" ]] \
     && ! is_batch_dir "$d"; then
    die "GATE-E120: scaffold refuses non-empty dedicated dir $d — use a fresh change id"
  fi
  mkdir -p "$d"
  local created=0 appended=0
  for doc in 00-intent.md 00-governance.json 00.5-communication.md 01-spec.md 01.5-rtvm-matrix.md 02-code-impact-analysis.md 03-modification-plan.md 03.5-tasks.md 04-test-scripts.md; do
    target="$d/$doc"
    body=$(scaffold_body "$doc" "$id" "$risk" "$placement")
    t121=""
    if [[ ! -e "$target" ]]; then
      if [[ "$doc" == "00-governance.json" ]]; then
        printf '%s\n' "$body" > "$target"   # JSON 不插锚不盖戳（gov_record 扁平解析 + stamper 豁免）
      else
        { printf '%s\n\n## %s\n\n' "${body%%$'\n'*}" "$id"; printf '%s\n' "${body#*$'\n'}"; } > "$target"
      fi
      created=$(( created + 1 ))
    else
      # E121 防重入（评审 F1）：gov.json 按 change_id 判重（裸对象无锚），md 按成员锚判重；
      # die 站点全 gate 唯一（T41 唯一性钉），消息变量化。
      if [[ "$doc" == "00-governance.json" ]] && grep -qs "\"change_id\": \"$id\"" "$target"; then
        t121="$target already carries change_id $id (id already materialized)"
      elif grep -qsE "$(anchor_re "$id")" "$target" && [[ "$doc" != "00-governance.json" ]]; then
        t121="$target already carries this change's anchor (id already materialized)"
      fi
      [[ -z "$t121" ]] || die "GATE-E121: $t121"
      if [[ "$doc" == "00-governance.json" ]]; then
        printf '%s\n' "$body" >> "$target"   # 裸追对象行：gov_record 扁平解析禁止夹注 markdown 行（new-change batch_put 同款不变量，评审 F1）
      else
        { printf '\n\n## %s\n\n' "$id"; printf '%s\n' "$body"; } >> "$target"
      fi
      appended=$(( appended + 1 ))
    fi
  done
  printf 'agent-gate: scaffolded %s → %s (created %s, member-appended %s); fill every <!-- FILL --> then re-run begin\n' \
    "$id" "$d" "$created" "$appended" >&2
}
# §2.1.7 signature regex head, shared by GATE-E85 (07-review-report) and
# GATE-E82 (专家评审记录): `platform / model / <trailing id>` with spaced
# slashes. Second real use case extracted (CHG-071, CHG-068 single-source
# precedent); the trailing id pattern and the die strings stay per-gate.
sig_head='[A-Za-z0-9][A-Za-z0-9 ._()-]* / [A-Za-z0-9._-]+ / '
# v3.69.0 (CHG-044): 证据行格式（唯一权威）——E103/E104 机校 grep 形态的唯一叙事源；
# STAGE_PLAYBOOK 阶段 7 只留指针（A43 单源纪律：格式细节不入叙事层）。
#   E104 逐 UJ 运行痕迹行（落 05「运行时证据」节，ui_change: true 时强制）：
#     - UJ-001：POST /api/xxx 响应体片段 {…关键字段…} + DB 行 <表>(id=…) + <UTC 时间戳>
#     机校条件：同一行含 UJ-xxx 且含证据词 HTTP|DB|响应体|快照 之一。
#     v3.99.1 扩两类（DS 阶段 7 证据分层；无歧义标记词，禁裸动词——DES-2326）：
#     - UJ-002：点击链路：<入口页>→点击 <控件>→提交→跳转 <完成态 URL> + <UTC 时间戳>
#     - UJ-003：截图：<路径>.png + 几何断言（堆叠/尺寸/间距）+ <UTC 时间戳>
#     机校条件扩：证据词再含 点击链路|截图|几何断言 之一（旧词全保留，历史合法形态兼容）。
#   E103 剧本回放行（落 05，01-spec demo_script: <N> 时强制）：
#     REPLAY: 句N → <结果> → <证据片段>
#     裁判=原始工件（批准者已把正确答案写进工件）。
# The one place that parses anchors out of a file (see anchor_re for the shape).
anchors_in_file() { # <file> -> ids, one per line
  [[ -f "$1" ]] || return 0
  sed -nE 's/^##[[:space:]]+([A-Za-z0-9][A-Za-z0-9_-]*)([[:space:]].*)?$/\1/p' "$1" 2>/dev/null | sort -u
}
# The AUTHORITATIVE roster of a batch: the change ids declared in its
# 00-governance.json — never the `## <heading>` scan (v3.19.0: structural
# headings like `## Observation` would phantom-change ids and reject valid
# batches; details in SLOG v3.19.0 row).
gov_ids() { # <governance-file> -> declared change ids, one per line
  [[ -s "$1" ]] || return 0
  grep -oE '"change_id"[[:space:]]*:[[:space:]]*"[A-Za-z0-9._-]+"' "$1" 2>/dev/null \
    | sed -E 's/.*"([A-Za-z0-9._-]+)"$/\1/' | sort -u || true
}
# Which change ids does a directory address? A dedicated <CHG>/ directory names
# exactly one (its basename); a batch names every change its roster declares.
# The diff and metrics scans walk DIRECTORIES rather than starting from an id,
# so they need this direction of the mapping.
# Fallback: with no readable roster there is nothing authoritative to report, so
# the anchors are used as a best effort — that keeps a missing/empty
# 00-governance.json surfacing as a concrete error instead of a silent no-op.
change_ids_in_dir() { # <dir> -> ids, one per line
  local d="$1" f roster
  if is_batch_dir "$d"; then
    roster=$(gov_ids "$d/00-governance.json")
    if [[ -n "$roster" ]]; then
      printf '%s\n' "$roster"
      return 0
    fi
    for f in "$d"/*.md; do
      [[ -f "$f" ]] || continue
      anchors_in_file "$f"
    done | sort -u
  else
    basename "$d"
  fi
}
# Format-agnostic record reader (v3.20.0): any valid JSON layout reads
# identically — flatten, split on top-level object boundaries, select by
# change_id. One-object-per-line stays the recommended batch style (reviewable
# diffs) but is no longer a PARSER requirement — a
# style rule, not a load-bearing one. Records stay FLAT (no nesting): `json_field` is a
# single-line sed and the L3 release-authorization fields are deliberately flat
# strings. Case study: SLOG v3.20.0 row.
gov_record() { # <governance-file> <change-id> -> that change's JSON object, one line
  local file="$1" id="$2"
  local flat
  [[ -s "$file" ]] || return 0
  # `|| true` is load-bearing: the gate runs under `set -euo pipefail`, so a
  # no-match grep would abort the whole script (exit 1, no message) instead of
  # returning an empty record the caller can turn into a precise diagnostic.
  flat=$(tr -d '\n\r' < "$file" 2>/dev/null) || return 0
  # Split between sibling objects. Both separators must be handled: batches are
  # written as bare consecutive objects (newline-separated, no comma) while a
  # JSON array or a `jq`-formatted file puts a comma between them. The optional
  # `,?` covers both. A `}{` sequence INSIDE a string value would split there
  # too — accepted: records are flat strings and `change_id` is never last, so
  # the worst case is a truncated record, never a sibling's fields.
  printf '%s' "$flat" \
    | sed -E 's/\}[[:space:]]*,?[[:space:]]*\{/}\n{/g' 2>/dev/null \
    | grep -E "\"change_id\"[[:space:]]*:[[:space:]]*\"${id}\"" 2>/dev/null \
    | head -n 1 || true
}
if ! command -v json_field >/dev/null 2>&1; then
json_field() { # <json-line> <key> -> value
  local line="$1" key="$2"
  printf '%s' "$line" | sed -nE "s/.*\"${key}\"[[:space:]]*:[[:space:]]*\"([^\"]*)\".*/\1/p" 2>/dev/null | head -n 1 || true
}
fi
# v3.28.0 (CHG-071 复盘): bug_ref may be a flat string OR a flat string array —
# the old check extracted only flat strings, so every change declaring an array
# silently skipped the six-piece validation (fail-open). Returns one value per
# line; empty output for a key that is absent. Callers MUST distinguish
# "absent" from "present but unparseable" via a grep on the raw record.
json_field_values() { # <json-line> <key> -> one value per line
  local line="$1" key="$2" flat arr
  flat=$(printf '%s' "$line" | sed -nE "s/.*\"${key}\"[[:space:]]*:[[:space:]]*\"([^\"]*)\".*/\1/p" 2>/dev/null | head -n 1 || true)
  if [[ -n "$flat" ]]; then printf '%s\n' "$flat"; return 0; fi
  # NOTE: the bracket is [^]] (no backslash) ON PURPOSE — BSD sed (macOS) does
  # not match [^]] inside an ERE bracket expression; [^]] is POSIX-portable.
  arr=$(printf '%s' "$line" | sed -nE "s/.*\"${key}\"[[:space:]]*:[[:space:]]*\[([^]]*)\].*/\1/p" 2>/dev/null | head -n 1 || true)
  [[ -n "$arr" ]] || return 0
  printf '%s\n' "$arr" | tr ',' '\n' \
    | sed -E 's/^[[:space:]]*"?([^"]*)"?[[:space:]]*$/\1/' \
    | grep -v '^[[:space:]]*$' || true
}
# v4.7.0 (CHG-152, ITEM-30): extract value of a structured key-value line from
# markdown text (`key: value`, `- key: value`, `**key**: value`, or fullwidth `：`).
kv_field() { # <text> <key> -> trimmed value (first match)
  local txt="$1" key="$2"
  printf '%s\n' "$txt" | sed -nE "s/^[[:space:]]*([-*][[:space:]]*)?\*?\*?${key}\*?\*?[[:space:]]*(:|：)[[:space:]]*(.*)$/\3/p" 2>/dev/null \
    | head -n 1 | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//' || true
}
# ── v4.8.0 (CHG-153, ITEM-19~ITEM-29): 过程因果/回执/心跳/原子流/变更卡 ─────
change_card_enabled() {
  [[ "${AGENT_GUARD_CHANGE_CARD:-0}" == "1" ]] && return 0
  local _cc_m
  _cc_m=$(cfg_path change_card_mode "false" 2>/dev/null | tr -d '[:space:]"'"'" || true)
  [[ "$_cc_m" == "true" ]]
}
is_change_card() { # <id>
  local id="${1:-}"
  [[ -n "$id" ]] || return 1
  change_card_enabled || return 1
  [[ ! -d "$change_root/$id" && -f "$change_root/$id.md" ]]
}
validate_change_card() { # <id> [stop]
  local id="$1" st="${2:-}" f="$change_root/$1.md" lc rk int scp ver sst own rev _ctxt
  if [[ ! -s "$f" ]]; then
    echo "agent-gate: change card missing or empty: $f" >&2; exit 2
  fi
  lc=$(wc -l < "$f" 2>/dev/null | tr -d ' ')
  if [[ "${lc:-0}" -gt 50 ]]; then
    echo "agent-gate: change card $f exceeds 50-line limit (got ${lc}; upgrade to full directory $change_root/$id/)" >&2; exit 2
  fi
  _ctxt=$(cat "$f" 2>/dev/null || true)
  rk=$(kv_field "$_ctxt" "risk")
  case "$rk" in
    L0|L1) ;;
    *) echo "agent-gate: change card $f risk='${rk:-<empty>}' must be L0 or L1 (L2/L3 require full directory)" >&2; exit 2 ;;
  esac
  int=$(kv_field "$_ctxt" "intent")
  scp=$(kv_field "$_ctxt" "scope")
  ver=$(kv_field "$_ctxt" "verification")
  sst=$(kv_field "$_ctxt" "status")
  if [[ -z "$int" || -z "$scp" || -z "$ver" || -z "$sst" ]]; then
    echo "agent-gate: change card $f missing required KV fields (intent/scope/verification/status)" >&2; exit 2
  fi
  own=$(kv_field "$_ctxt" "owner"); rev=$(kv_field "$_ctxt" "review")
  if [[ -n "$own" && -n "$rev" && "$own" == "$rev" ]]; then
    echo "agent-gate: change card $f owner '$own' cannot equal review '$rev'" >&2; exit 2
  fi
  if [[ "$st" == "stop" ]]; then
    case "$sst" in
      done|verified|closed|已交付|完成|已完成) ;;
      *) echo "agent-gate: change card $f status='$sst' must be done|verified|已交付 before stop" >&2; exit 2 ;;
    esac
  fi
}
stage_receipt_file() { # <id>
  local d
  d=$(git -C "$repo_root" rev-parse --git-path "agent-governance/stage-receipts" 2>/dev/null || true)
  [[ -n "$d" ]] || d="$repo_root/.git/agent-governance/stage-receipts"
  case "$d" in /*) ;; *) d="$repo_root/$d" ;; esac
  printf '%s/%s.tsv' "$d" "$1"
}
record_stage_receipt() { # <id> <stage>
  local id="${1:-}" st="${2:-}" rf dir sha ts
  [[ -n "$id" && -n "$st" ]] || return 0
  rf=$(stage_receipt_file "$id")
  dir=$(change_dir "$id" 2>/dev/null || true)
  mkdir -p "$(dirname "$rf")" 2>/dev/null || return 0
  ts=$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || echo unknown)
  sha="none"
  local sha_tool=""
  if command -v shasum >/dev/null 2>&1; then
    sha_tool="shasum -a 256"
  elif command -v sha256sum >/dev/null 2>&1; then
    sha_tool="sha256sum"
  fi
  if [[ -n "$sha_tool" ]]; then
    if [[ -d "$dir" ]]; then
      sha=$({ cat "$dir"/*.md "$dir"/00-governance.json 2>/dev/null || true; } | $sha_tool 2>/dev/null | awk '{print $1}' || echo none)
    elif is_change_card "$id"; then
      sha=$($sha_tool "$change_root/$id.md" 2>/dev/null | awk '{print $1}' || echo none)
    fi
  fi
  printf '%s\t%s\t%s\n' "$ts" "$st" "${sha:-none}" >> "$rf" 2>/dev/null || true
}
check_stage_mtime() { # <id> — non-blocking WARN [MTIME]
  local id="${1:-}" d cf min_code=0 max_doc=0 m cfiles df
  [[ -n "$id" ]] || return 0
  d=$(change_dir "$id" 2>/dev/null || true)
  [[ -d "$d" ]] || return 0
  cfiles=$(git -C "$repo_root" -c core.quotepath=false diff --name-only HEAD 2>/dev/null || true)
  [[ -n "$cfiles" ]] || return 0
  while IFS= read -r cf; do
    [[ -n "$cf" && -f "$repo_root/$cf" ]] || continue
    is_code_path "$cf" || continue
    m=$(gate_mtime "$repo_root/$cf")
    if [[ "$m" =~ ^[0-9]+$ && "$m" -gt 0 ]] && { [[ "$min_code" -eq 0 ]] || [[ "$m" -lt "$min_code" ]]; }; then
      min_code="$m"
    fi
  done <<< "$cfiles"
  [[ "$min_code" -gt 0 ]] || return 0
  for df in "$d/00-intent.md" "$d/01-spec.md" "$d/03-modification-plan.md"; do
    [[ -f "$df" ]] || continue
    m=$(gate_mtime "$df")
    if [[ "$m" =~ ^[0-9]+$ && "$m" -gt "$max_doc" ]]; then max_doc="$m"; fi
  done
  if [[ "$max_doc" -gt "$min_code" ]]; then
    echo "agent-gate: WARN [MTIME] $id stage docs modified AFTER code files (max_doc=$max_doc > min_code=$min_code) — verify doc-first discipline" >&2
  fi
}
day_bug_batch_present() { # -> 0 when <bugs_root>/BATCH-<UTCday>/01-diagnosis.md carries a BUG anchor
  local d
  d="$bugs_root/BATCH-$(date -u +%Y%m%d)/01-diagnosis.md"
  [[ -s "$d" ]] && grep -qE '^##[[:space:]]+BUG-[0-9A-Za-z_-]+' "$d" 2>/dev/null
}
unaccounted_exempt() { # -> 0 when the diff face is accounted for
  local af
  af=$(git rev-parse --git-path agent-governance/active-change 2>/dev/null || true)
  [[ -n "$af" && -s "$af" ]] && return 0
  day_bug_batch_present
}
validate_unaccounted_changes() { # <staged|worktree>
  local mode="$1" files f hits=""
  case "$mode" in
    staged) files=$(git -c core.quotepath=false diff --cached --name-only --diff-filter=ACMRD 2>/dev/null || true) ;;
    # deletions included: removing source with no account is still 修完不留痕
    worktree)
      # stop-lane merged face: porcelain covers staged + unstaged + untracked
      # (-uall lists untracked DIRECTORY CONTENTS individually — the collapsed
      # `?? dir/` form would hide a fresh source file inside a new directory).
      # Cut the XY status pair, keep the rename's NEW path; quoted paths are
      # unquoted best-effort (core.quotePath names stay an accepted gap — the
      # same gap changed_files has always had).
      files=$(git status --porcelain -uall 2>/dev/null | cut -c4- | sed -E 's/.* -> //; s/^"//; s/"$//' || true) ;;
    *) return 0 ;;
  esac
  while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    is_code_path "$f" && hits+="$f"$'\n'
  done <<< "$files"
  [[ -n "$hits" ]] || return 0
  unaccounted_exempt && return 0
  if [[ "${AGENT_GUARD_ALLOW_UNACCOUNTED:-}" == "1" ]]; then
    echo "agent-gate: WARN — AGENT_GUARD_ALLOW_UNACCOUNTED=1 bypassed the unaccounted source-change check; the justification is owed to 09「重要上下文」(standards §2.17.2b, v3.89.0 CHG-117)" >&2
    friction_append "GATE-E125BYPASS" BYPASS "AGENT_GUARD_ALLOW_UNACCOUNTED=1"
    return 0
  fi
  die "GATE-E125: source-path changes with no active change and no same-day defect batch ($mode face: $(printf '%s' "$hits" | head -3 | tr '\n' ' ')...) — standards §2.17.2b signal ③, three options: ① open the change (scripts/agent-gate begin <change-id> / new-change scaffold), ② bind the defect batch (bug-autointent / same-day <bugs_root>/BATCH-<UTCday>/ anchors), ③ skip only with AGENT_GUARD_ALLOW_UNACCOUNTED=1 recorded in 09「重要上下文」 (v3.89.0 CHG-117)"
}
# v3.90.3 (CHG-125, P2-3): L2/L3 may not accumulate code evidence before the
# user's overall confirmation is on disk (the §2.17.2d gate extended to staged).
validate_confirmed_work() { # <staged|preflight>
  local cid
  cid=$(active_change_quiet)
  [[ -n "$cid" ]] || return 0
  case "$1" in
    staged)    confirm_required_check "$cid" E129 ;;
    preflight) confirm_required_check "$cid" E130 ;;
  esac
}
# v3.67.0 (CHG-090, REQ-1056): single source for the 延伸发现/历史相似检索 check family —
# a section heading (bare substring; declaration lines self-carry it) OR an
# explicit 未命中（…检索…） declaration line. Callers own their die messages.
require_section_or_decl() { # <file> <keyword> [decl_regex]
  local f="$1" kw="$2" decl="${3:-}"
  grep -q "$kw" "$f" 2>/dev/null && return 0
  if [[ -n "$decl" ]]; then grep -qE "$decl" "$f" 2>/dev/null && return 0; fi
  return 1
}

sha256_file() { # <file> -> hex digest or "" (v3.68.0 CHG-043; macOS/Linux portable)
  if command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$1" 2>/dev/null | awk '{print $1}' || true
  elif command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" 2>/dev/null | awk '{print $1}' || true
  else
    printf ''
  fi
}

# v3.68.0 (CHG-043): G13/G14 begin lane — source-dimension gates that must fire
# v3.89.0 (CHG-117, REQ-1202, DES-1960): stateless stage gates. `--stage
# spec|design|testplan` re-derives stage completion from disk anchors only —
# no stage-state file, idempotent and re-entrant, so the legacy "all eight
# artifacts before begin" habit passes every gate for free. begin narrows to
# the ENTRY gate (00-intent + 00-governance.json + 00.5 confirmation); the
# 01-04 checks this used to duplicate at begin live here, and the delivery
# face (staged/stop/ci) keeps its full artifact checks unchanged — 收窄≠弱化.
# AGENT_GUARD_STAGE_GATES=0: begin restores the legacy full eight-artifact
# check and the session-gate check-mode stage predicates skip; an explicit
# `--stage <gate>` invocation still validates (opt-in action).
stage_gates_enabled() { [[ "$(_gate_opt stage_gates AGENT_GUARD_STAGE_GATES 1)" != "0" ]]; }

stage_gate_fail() { # <gate-name> <missing-what> <backfill-what> — single E126 die site (T41)
  die "GATE-E126: stage gate $1 not satisfied: $2 — backfill $3, then re-run (stateless/idempotent; standards §2.16.2, §2.17; v3.89.0 CHG-117; AGENT_GUARD_STAGE_GATES=0 restores the legacy full begin check)"
}
die_e85() { die "GATE-E85: $1"; }    # single E85 die site (T41); CHG-167 reuses it for G-6/G-9
die_e137() { die "GATE-E137: $1"; }  # single E137 die site (T41); CHG-167 reuses it for G-13
die_e152() { die "GATE-E152: $1"; }  # single E152 die site (T41); CHG-167 reuses it for G-3

unknown_stage() { # <stage> — single E78 die site (T41)
  local s="${1:-}" extra=""
  [[ -n "$s" ]] || { s="<none>"; extra=" (expected pre-write/staged/stop/core/scope/rtvm/commit-msg/shift)"; }
  die "GATE-E78: unknown stage '$s'$extra"
}

die_e104() { # <message> — single GATE-E104 die literal for T41/A39 uniqueness
  die "GATE-E104: $1"
}

die_e03() { die "GATE-E03: $*"; }
die_e04() { die "GATE-E04: $*"; }
die_e05() { die "GATE-E05: $*"; }
die_e06() { die "GATE-E06: $*"; }

working_code_changed() {
  local files f
  files=$( {
    git diff --name-only --diff-filter=ACMR
    git diff --cached --name-only --diff-filter=ACMR
    git ls-files --others --exclude-standard
  } | sort -u)
  while IFS= read -r f; do
    is_code_path "$f" && return 0
  done <<< "$files"
  return 1
}

# CHG-004 / REQ-022: the eight-category minimum doc set (standards §1.1) includes
# 06.5-deployment-config.md and 06-delivery-summary.md. Neither had a template nor
# any machine check, so "no config change" / "no follow-ups" were expressed by
# *omitting the file* — the exact gap that let CHG-003 nearly ship without 06.5.
# Both are delivery-bar items now. "Not hit" must be *declared*, and an unfilled
# template must not pass: templates ship a TEMPLATE-MARKER sentinel line that must
changed_files() {
  local mode="$1" base="${2:-}"
  case "$mode" in
    staged) git diff --cached --name-only --diff-filter=ACMR ;; 
    branch)
      if [[ -n "$base" ]]; then git diff --name-only --diff-filter=ACMR "$base"...HEAD
      else git diff --name-only --diff-filter=ACMR HEAD~1...HEAD; fi ;;
    *) die "GATE-E65: unknown diff mode '$mode'" ;;
  esac
}

complete_valid_change_exists() {
  # True when at least one change directory carries the full required artifact
  # set with a valid governance state. Local staged commits rely on this when
  # code is committed after the artifacts landed in an earlier commit of the
  # same change (the documented workflow: artifacts first, implementation later).
  # KNOWN LIMITATION (narrowed in v3.5.0): staged mode still cannot attribute
  # code to a specific change id — a complete set of ANY change satisfies it.
  # --stage commit-msg now pins per-commit attribution and branch-mode CI
  # (pre-push) enforces delivery evidence per touched change; residual
  # cross-change drift stays a B-layer (review) responsibility.
  local dir id doc complete _ac_cc
  [[ -d "$change_root" ]] || return 1
  _ac_cc=$(active_change_quiet)
  if [[ -n "$_ac_cc" ]] && is_change_card "$_ac_cc"; then
    ( validate_change_card "$_ac_cc" ) >/dev/null 2>&1 && return 0
  fi
  for dir in "$change_root"/*/; do
    [[ -d "$dir" ]] || continue
    complete=true
    if [[ -s "$dir/spec-delta.md" && ! -f "$dir/01-spec.md" ]]; then
      for id in $(change_ids_in_dir "${dir%/}"); do
        [[ "$id" =~ ^[A-Za-z0-9_-]+$ ]] || continue
        if is_l1_spec_delta "${dir%/}" "$id" && ( validate_governance_state "$id" ) >/dev/null 2>&1 && ( validate_l1_spec_delta "$dir/spec-delta.md" ) >/dev/null 2>&1; then
          return 0
        fi
      done
    fi
    for doc in "${required_docs[@]}"; do
      [[ "$doc" == "00.5-communication.md" && "${AGENT_GUARD_ALLOW_UNCONFIRMED:-}" == "1" ]] && continue
      [[ -s "$dir/$doc" ]] || { complete=false; break; }
    done
    [[ "$complete" == true ]] || continue
    for id in $(change_ids_in_dir "${dir%/}"); do
      [[ "$id" =~ ^[A-Za-z0-9_-]+$ ]] || continue
      if ( validate_governance_state "$id" ) >/dev/null 2>&1 \
         && ( AGENT_GUARD_DIM_PROBE=1 validate_artifact_content "$id" ) >/dev/null 2>&1; then
        return 0
      fi
    done
  done
  return 1
}

# v4.1.0 (CHG-145, FU-1011): E160 测试弱化五类 diff-watch —— review-intelligence
# §8 守护行的 A 层执法。确定性纯文本启发式（无 LLM/无网络），仅作用于测试 path
# 面；命中即拒（①断言删除/弱化 ②skip/only 跳测 ③阈值下调 ④检查器静默
# ⑤例外无 owner+期限），唯一逃生口=同文件 hunk ±2 行含 owner/负责人 与 期限
# （ISO 日期或期限/到期/deadline/expires）成对标注 → WARN 放行。全文件删除按 ①。
validate_test_weakening() {
  local f dfl del add num_d num_a hit cls esc st _dw_cfg_pat _dw_custom_re=""
  local files
  files=$(git -c core.quotepath=false diff --cached --name-only --diff-filter=ACMRD 2>/dev/null || true)
  [[ -n "$files" ]] || return 0
  _dw_cfg_pat=$(cfg_path test_weakening_patterns "" 2>/dev/null | sed 's/[[:space:]]//g' || true)
  if [[ -n "$_dw_cfg_pat" ]]; then
    # Review F2: drop empty items (an empty ERE branch matches everything) and
    # skip items that are not valid ERE (grep rc 2 would otherwise fail open).
    local _dw_item _dw_old_ifs="$IFS"
    IFS=','
    for _dw_item in $_dw_cfg_pat; do
      [[ -n "$_dw_item" ]] || continue
      local _dw_prc=0
      grep -qE -- "$_dw_item" <<< "" 2>/dev/null || _dw_prc=$?
      if [[ "$_dw_prc" -ge 2 ]]; then
        echo "agent-gate: WARN — test_weakening_patterns item skipped (invalid ERE): $_dw_item" >&2
        continue
      fi
      _dw_custom_re="${_dw_custom_re}${_dw_custom_re:+|}${_dw_item}"
    done
    IFS="$_dw_old_ifs"
  fi
  while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    case "$f" in
      tests/*|*/tests/*|*test_*|*_test.*|*.test.js|*.test.ts|*.spec.js|*.spec.ts|*.test.js|*test.go|*_spec.rb|*/spec/*|*/e2e/*) ;;
      *) continue ;;
    esac
    hit=0; cls=""
    if [[ -f "$f" ]]; then
      st=$(git diff --cached --name-status -- "$f" 2>/dev/null | head -1 | cut -f1)
      dfl=$(git diff --cached -U2 -- "$f" 2>/dev/null || true)
      [[ -n "$dfl" ]] || continue
      # ①断言删除/弱化：删了断言行且本 diff 未新增断言行（前缀过滤法防吃首字母；
      # 断言词表拼片防安装 add 自伤）
      local _dw_assert_re='ass''ert|exp''ect|sho''uld|req''uire'
      del=$(printf '%s\n' "$dfl" | grep -E '^-' | grep -vE '^---' | grep -cE "$_dw_assert_re" || true)
      add=$(printf '%s\n' "$dfl" | grep -E '^\+' | grep -vE '^\+\+\+' | grep -cE "$_dw_assert_re" || true)
      if [[ "$del" -gt 0 && "$add" -eq 0 ]]; then hit=1; cls="①断言删除/弱化"; fi
      # ②④⑤ 词表正则拼片构造（.sk''ip 形态）：门模板被整文件 add 时正则文本
      # 不得含活性 token，否则 fresh-install 死锁（T15 D5 教训，同 T87 _t87_pat 手法）。
      local _dw_skip_re='\.sk''ip\(|\.on''ly\(|mark\.sk''ip|@pytest\.mark\.sk''ip|describe\.sk''ip|it\.sk''ip|test\.sk''ip|context\.sk''ip|xit\('
      local _dw_silent_re='# n''oqa|eslint-dis''able|@ts-ign''ore|@ts-expect-err''or|pragma: n''o cover|n''olint|pylint: *dis''able'
      # ②skip/only 跳测
      if grep -qE "^\+.*($_dw_skip_re)" <<< "$dfl"; then
        hit=1; cls="${cls:+$cls、}②skip/only 跳测"
      fi
      # ③阈值下调：同关键词 -/+ 首数值，加 < 删
      local kw
      for kw in coverage threshold timeout budget 覆盖率 阈值 超时; do
        # CHG-159 REQ-1474: strip assertion ids (A39 / T87 / E160 / A10b) before taking the first
        # number, otherwise the id is compared as if it were the threshold. Two sed passes because
        # adjacent ids share one delimiter and a single global pass skips the second.
        num_d=$(printf '%s\n' "$dfl" | grep -E '^-' | grep -vE '^---' | grep -E "$kw" \
          | sed -E 's/(^|[^A-Za-z0-9_])[A-Z][0-9]+[a-z]?([^A-Za-z0-9_]|$)/\1\2/g; s/(^|[^A-Za-z0-9_])[A-Z][0-9]+[a-z]?([^A-Za-z0-9_]|$)/\1\2/g' \
          | grep -oE '[0-9]+(\.[0-9]+)?' | head -1 || true)
        num_a=$(printf '%s\n' "$dfl" | grep -E '^\+' | grep -vE '^\+\+\+' | grep -E "$kw" \
          | sed -E 's/(^|[^A-Za-z0-9_])[A-Z][0-9]+[a-z]?([^A-Za-z0-9_]|$)/\1\2/g; s/(^|[^A-Za-z0-9_])[A-Z][0-9]+[a-z]?([^A-Za-z0-9_]|$)/\1\2/g' \
          | grep -oE '[0-9]+(\.[0-9]+)?' | head -1 || true)
        if [[ -n "$num_d" && -n "$num_a" ]] && awk "BEGIN{exit !($num_a < $num_d)}"; then
          hit=1; cls="${cls:+$cls、}③阈值下调($kw)"; break
        fi
      done
      # ④检查器静默
      if grep -qE "^\+.*($_dw_silent_re)" <<< "$dfl"; then
        hit=1; cls="${cls:+$cls、}④检查器静默"
      fi
      # ⑤例外无 owner+期限——只对既有文件（M*）执法：全新安装整文件 add 携带
      # 环境默认值（如治理工具自举行）不构成"例外出现"（§8 ⑤ 语义=既有豁免面
      # 新增豁免）；新文件里的 skip/静默仍由 ②④ 执法。
      if [[ "$st" == M* ]] && grep -qE '^\+.*(AGENT_GUARD_[A-Z_]+=(1|0)|ALLOW_[A-Z_]+=1)' <<< "$dfl"; then
        hit=1; cls="${cls:+$cls、}⑤例外无 owner+期限"
      fi
      # ⑥项目自定义多语言弱化模式（ITEM-18，读 .agent-governance.yml test_weakening_patterns）
      if [[ -n "$_dw_custom_re" ]] && grep -qE "^\+.*($_dw_custom_re)" <<< "$dfl" 2>/dev/null; then
        hit=1; cls="${cls:+$cls、}⑥自定义弱化模式"
      fi
    else
      hit=1; cls="①断言删除/弱化（全文件删除）"
    fi
    [[ "$hit" -eq 1 ]] || continue
    esc=$(printf '%s\n' "$dfl" | awk '
      /owner[=: ]|负责人(：|:)/ {o=NR}
      /[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]|期限|到期|deadline|expires/ {d=NR}
      END { if (o && d && o-d<=2 && d-o<=2) print "yes"; else print "no" }')
    if [[ "$esc" == "yes" ]]; then
      echo "agent-gate: WARN — E160 测试弱化命中但 owner+期限标注在位，放行：$f" >&2
    else
      die "GATE-E160: 测试弱化命中（$cls）$f — 修复弱化或附 owner+期限标注（枚举权威=review-intelligence §8 守护行）"
    fi
  done <<< "$files"
}

# v4.7.0 (CHG-152, ITEM-31, REQ-1424): GATE-E164 zero-dep staged Secret / PII scan.
validate_secret_scan() {
  local files f added sec_hits=""
  files=$(git -c core.quotepath=false diff --cached --name-only --diff-filter=ACMR 2>/dev/null || true)
  [[ -n "$files" ]] || return 0
  local _sec_re1='(^|[^A-Za-z0-9_])(AK''IA|AS''IA)[0-9A-Z]{16}'
  local _sec_re2='(^|[^A-Za-z0-9_])(gh''[pousr]_[A-Za-z0-9]{36}|github_p''at_[A-Za-z0-9_]{20,})'
  local _sec_re3='(^|[^A-Za-z0-9_-])(sk''-((proj|live|test|ant)-[A-Za-z0-9_-]{20,}|[A-Za-z0-9]{20,})|sk''_(live|test)_[A-Za-z0-9]{20,})'
  local _sec_re4='-----BEGIN ((RSA |EC |DSA |OPENSSH |ENCRYPTED )?PRI''VATE KEY|PGP PRI''VATE KEY BLOCK)-----'
  local _sec_re5='(^|[^A-Za-z0-9_])AI''za[0-9A-Za-z_-]{35}'
  local _sec_re6='(^|[^A-Za-z0-9_])xox''[baprs]-[0-9A-Za-z-]{10,}'
  local _sec_re="${_sec_re1}|${_sec_re2}|${_sec_re3}|${_sec_re4}|${_sec_re5}|${_sec_re6}"
  while IFS= read -r f; do
    [[ -n "$f" && -f "$f" ]] || continue
    added=$(git diff --cached -U0 -- "$f" 2>/dev/null | grep -E '^\+' | grep -vE '^\+\+\+' | grep -vF 'agent-guard: allow-secret' || true)
    [[ -n "$added" ]] || continue
    if grep -qE "$_sec_re" <<< "$added" 2>/dev/null; then
      sec_hits="${sec_hits}${sec_hits:+, }$f"
    fi
  done <<< "$files"
  [[ -z "$sec_hits" ]] || die "GATE-E164: staged diff contains unexempted secret/token/private-key pattern in: $sec_hits (standards §2.5 / v4.7.0)"
}

# v4.7.0 (CHG-152, ITEM-32, REQ-1425): non-blocking WARN for AI-laziness smells in staged source diffs.
warn_ai_laziness() {
  local files f added
  files=$(git -c core.quotepath=false diff --cached --name-only --diff-filter=ACMR 2>/dev/null || true)
  [[ -n "$files" ]] || return 0
  local _lz_catch='catch[[:space:]]*(\([^)]*\))?[[:space:]]*\{[[:space:]]*\}|except([[:space:]][^:]*)?:[[:space:]]*pass([[:space:]]|$)'
  local _lz_todo='(^|[^A-Za-z0-9_])(TO''DO|FIX''ME|PLACE''HOLDER)([^A-Za-z0-9_]|$)'
  local _lz_stub='return[[:space:]]+(true|null|None|undefined)[[:space:]]*;?[[:space:]]*(//|#)[[:space:]]*(stub|fake|dummy)'
  while IFS= read -r f; do
    [[ -n "$f" && -f "$f" ]] || continue
    is_code_path "$f" || continue
    added=$(git diff --cached -U0 -- "$f" 2>/dev/null | grep -E '^\+' | grep -vE '^\+\+\+' | grep -vF 'agent-guard: allow-lazy' || true)
    [[ -n "$added" ]] || continue
    if grep -qE "${_lz_catch}|${_lz_todo}|${_lz_stub}" <<< "$added" 2>/dev/null; then
      echo "agent-gate: WARN [AI-LAZY] suspicious empty-catch / TO""DO / stub pattern in staged source '$f' — verify completeness before stop" >&2
    fi
  done <<< "$files"
  return 0
}

validate_diff() {
  local mode="$1" base="${2:-}" files code_changed docs_changed f id dir_id seen_ids
  files=$(changed_files "$mode" "$base")
  [[ -n "$files" ]] || exit 0
  code_changed=false
  docs_changed=false
  seen_ids=""
  while IFS= read -r f; do
    is_code_path "$f" && code_changed=true
    if [[ "$f" =~ ^${change_root_re}/([A-Za-z0-9_-]+)\.md$ ]] && is_change_card "${BASH_REMATCH[1]}"; then
      docs_changed=true
      validate_change_card "${BASH_REMATCH[1]}"
      continue
    fi
    if [[ "$f" =~ ^${change_root_re}/([A-Za-z0-9._-]+)/[A-Za-z0-9._-]+$ ]]; then
      docs_changed=true
      dir_id="${BASH_REMATCH[1]}"
      # A batch artifact is SHARED by every bundled change, so a diff to it is
      # attributable to the whole roster. v3.19.0: read the roster from
      # 00-governance.json rather than off the `## <heading>` lines — the latter
      # picks up structural headings the standards require (§2.16.2
      # `## Observation`) and fails the batch over a heading it mandates.
      # `|| true` semantics preserved: an unreadable roster falls back to the
      # anchors, and an empty list must not abort the scan.
      local id_list
      if [[ "$dir_id" == BATCH-* ]]; then
        id_list=$(gov_ids "$(dirname "$f")/00-governance.json")
        [[ -n "$id_list" ]] || id_list=$(anchors_in_file "$f")
      else
        id_list="$dir_id"
      fi
      for id in $id_list; do
        case " $seen_ids " in
          *" $id "*) ;;
          *) seen_ids="$seen_ids $id" ;;
        esac
        # Staged/CI diffs are the only enforcement line for clients without
        # pre-write hooks, so the governance state must be validated here too.
        validate_governance_state "$id"
      done
    fi
  done <<< "$files"

  # v3.28.0: defect doc groups are repo-level evidence — sweep them on every
  # diff-anchored stage (staged commits / branch CI), not only at stop.
  validate_bug_groups

  # v3.71.0 (CHG-046, REQ-1088): infra smoke gate on the commit lane
  # (staged = pre-commit; branch CI keeps a presence-level check).
  check_smoke_gate "$files"

  # v3.5.0: branch-mode CI additionally requires delivery evidence (test
  # results + changelog with ReAct Observation) for every change touched by
  # the diff — the same bar --stage stop holds. Staged stays lenient: it is a
  # local fast signal over repo state; stop/ci close the evidence loop.
  if [[ "$mode" == branch ]]; then
    for id in $seen_ids; do
      validate_delivery "$id"
      bug_fingerprint_check "$id"
      f2p_replay_check "$id" "$base"
    done
  fi

  if [[ "$code_changed" == true && "$docs_changed" != true ]]; then
    # Staged is a local hook: repo state is authoritative, so code may follow an
    # earlier artifacts-only commit of the same change. CI keeps the stricter
    # rule: the branch diff itself must carry the artifact changes.
    if [[ "$mode" == staged ]] && complete_valid_change_exists; then
      return 0
    fi
    die "GATE-E66: source changes require change artifacts under $change_root/<change-id>/ (spec, plan, test plan, evidence)"
  fi
}

# Attribution gate (v3.5.0): a code-bearing commit must reference its change
# id so the gate and the pipeline metrics share one definition of ownership.
# Exemption ladder: merge commits (MERGE_HEAD present), reverts, and commits
# touching no code path pass without an id. An id-bearing code commit must
# point at a change that exists with a valid governance state.
validate_commit_msg() { # message-file
  local msgfile="$1" msg f id files code_found=false
  [[ -s "$msgfile" ]] || die "GATE-E67: commit message file is empty"
  msg=$(cat "$msgfile")
  # Ladder written in if-form: a bare `[[ x ]] && return` leaves the whole
  # statement returning 1 on the fall-through path, which a commit-msg hook
  # would read as rejection.
  if [[ -f "$(git rev-parse --git-path MERGE_HEAD)" ]]; then return 0; fi
  if [[ "$msg" =~ ^Revert ]]; then return 0; fi
  files=$(git diff --cached --name-only --diff-filter=ACMR)
  while IFS= read -r f; do
    if is_code_path "$f"; then code_found=true; fi
  done <<< "$files"
  if [[ "$code_found" != true ]]; then return 0; fi
  # `|| true` guards the pipefail case: grep exits 1 when the message carries
  # no id, and the assignment must not abort the gate before the die below.
  id=$(printf '%s\n' "$msg" | grep -Eo '[A-Z][A-Z0-9_]*-[0-9]+' | head -n 1 || true)
  if [[ -z "$id" ]]; then
    die "GATE-E68: code commit must reference its change id (e.g. 'feat: CHG-123 implement ...')"
  fi
  if is_change_card "$id"; then
    validate_change_card "$id"
    return 0
  fi
  required_docs_present "$id"
  validate_governance_state "$id"
}

# --- metrics ---------------------------------------------------------------
# Pipeline metrics derived purely from git history (JSON Lines, one object per
# change). Zero third-party dependencies: timestamps come from git, values are
# either numbers or null. Semantics:
#   *_ts           epoch seconds of the commit that first added the artifact
#   first_code_commit_ts  earliest commit whose message references the change id
#   *_s            stage interval in seconds (null when either endpoint is missing)
first_commit_ts() {
  local out
  out=$(git log --format=%ct --diff-filter=A -- "$1" 2>/dev/null | tail -n 1)
  printf '%s' "$out"
}

first_commit_referencing() {
  local line esc
  # v3.5.0: word-boundary match so id "CUSTOM-1" cannot match a subject
  # mentioning "CUSTOM-10" (prefix collision); the id is regex-escaped first.
  esc=$(printf '%s' "$1" | sed 's/[][\.*^$]/\\&/g')
  line=$(git log --reverse --format='%ct|%s' | grep -E -m1 -- "(^|[^A-Za-z0-9])${esc}([^A-Za-z0-9]|$)" || true)
  [[ -n "$line" ]] && printf '%s' "${line%%|*}"
  # 空匹配时上面 [[ ]] 返回 1；显式 return 0，防止调用方 $( ) 赋值在 set -e 下中断
  # （真实场景：变更产物尚未提交时跑 metrics，T7 golden case 覆盖）。
  return 0
}

ts_or_null() {
  [[ -n "${1:-}" ]] && printf '%s' "$1" || printf 'null'
}

delta_or_null() {
  local newer="${1:-}" older="${2:-}"
  if [[ -n "$newer" && -n "$older" && "$newer" =~ ^[0-9]+$ && "$older" =~ ^[0-9]+$ && "$newer" -ge "$older" ]]; then
    printf '%s' "$(( newer - older ))"
  else
    printf 'null'
  fi
}

delivery_ready() {
  local d="$1"
  if [[ -s "$d/05-test-results.md" && -s "$d/07-review-report.md" && -s "$d/09-changelog.md" ]]; then
    printf 'true'
  else
    printf 'false'
  fi
}

resume_change() { # <CHG> — G17: handoff + decision + next steps, read-only
  local id="$1" d h
  d=$(change_dir "$id") || return 1
  h="$d/handoff.md"
  echo "resume: change=$id"
  if [[ -s "$h" ]]; then
    echo "resume: handoff=$h"
    sed -n '1,40p' "$h"
  else
    echo "resume: handoff missing (write docs/changes/$id/handoff.md before shifting) — WARN"
  fi
  echo "resume: decision=$(plan_decision_value "$d" chosen) predicted=$(plan_decision_value "$d" predicted_s)s"
  echo "resume: next: 1) read 05 evidence 2) run the chosen sections 3) stop/ci"
}

profile_refresh_check() {
  local y="$repo_root/.agent-governance.yml" k missing=""
  [[ -f "$y" ]] || { echo "profile-refresh: .agent-governance.yml absent (nothing to check)"; return 0; }
  for k in schema_version language size files tests ci budgets ai_project architecture ui runtime_env repo_topology; do
    grep -qE "^[[:space:]]+${k}:" "$y" 2>/dev/null || missing="$missing $k"
  done
  if [[ -n "$missing" ]]; then
    echo "profile-refresh: WARN missing keys:$missing — re-run bootstrap --upgrade (P0-9/U-6)"
    return 1
  fi
  echo "profile-refresh: all profile keys present"
}

gate_staged_dispatch() {
  local command="${1:-help}"
  case "$command" in
  begin)
    id=""
    scaffold=0; srisk=""; srisk_pending=0; e69msg=""
    if [[ -n "${2:-}" ]]; then
      for arg in "${@:2}"; do
        case "$arg" in
          --scaffold) scaffold=1 ;;
          --risk) [[ "$srisk_pending" = 0 ]] || { e69msg="--risk needs a value (L0|L1|L2|L3)"; break; }; srisk_pending=1 ;;
          L0|L1|L2|L3) if [[ "$srisk_pending" = 1 ]]; then srisk="$arg"; srisk_pending=0; else [[ -z "$id" ]] || { e69msg="multiple change ids given"; break; }; id="$arg"; fi ;;
          *) [[ -z "$id" ]] || { e69msg="multiple change ids given"; break; }; id="$arg" ;;
        esac
      done
    fi
    # 评审 F2（CHG-107）：悬空/非法/越位 --risk 与多 id fail-closed（不静默回落默认，
    # 用户想 L2 却落日批 = 静默错落位）。E69 die 站点全 gate 唯一（T41 唯一性钉）。
    if [[ -z "$e69msg" && "$srisk_pending" = 1 ]]; then e69msg="--risk needs a value (L0|L1|L2|L3)"; fi
    if [[ -z "$e69msg" && -n "${srisk:-}" && "$scaffold" != 1 ]]; then e69msg="--risk only takes effect with --scaffold"; fi
    if [[ -z "$e69msg" && -z "$id" ]]; then
      if [[ "$scaffold" = 1 ]]; then e69msg="usage: scripts/agent-gate begin <change-id> --scaffold [--risk L0|L1|L2|L3]"
      else e69msg="usage: scripts/agent-gate begin <change-id> [--risk L0|L1|L2|L3] [--scaffold]"; fi
    fi
    [[ -z "$e69msg" ]] || die "GATE-E69: $e69msg"
    if [[ "$scaffold" = 1 ]]; then
      : "${srisk:=L1}"
      scaffold_change "$id" "$srisk"
      # v3.91.1 (CHG-127 self-audit): `--scaffold` deliberately does not activate
      # the change. It used to leave a STALE pointer silently in place, so a later
      # `stop`/`preflight` consumed the wrong change (observed: CHG-125 was still
      # active while CHG-127 was being tested). Visible, not silent.
      _sc_cur=$(tr -d '[:space:]' < "$active_file" 2>/dev/null || true)
      if [[ -n "$_sc_cur" && "$_sc_cur" != "$id" ]]; then
        echo "agent-gate: WARN — active change is still $_sc_cur; stop/preflight will consume THAT change until you run 'scripts/agent-gate begin $id' (or 'scripts/agent-gate end')" >&2
      fi
      exit 0
    fi
    # FU-015 (BUG-003): a change dir carrying a changelog is a CLOSED change —
    # re-opening it would let a new change write into a read-only artifact set
    # (standards §2.15 rule 4, one change one document set).
    # S1/S2 (independent review): -s misses zero-size and symlinked markers;
    # '.'/'..' would escape the change dir. Both are closed here.
    if [[ "$id" == "." || "$id" == ".." ]]; then
      die "GATE-E70: invalid change id '$id'"
    fi
    # In a BATCH the changelog file is SHARED by every bundled change, so "the
    # file exists" cannot mean "this change is closed" — a sibling's changelog
    # would close every change that joins the batch later (false positive).
    # Closure for a batch member is therefore its OWN `## <id>` section in the
    # changelog, which is the same FU-015 semantics read one level finer.
    if is_change_card "$id"; then
      validate_change_card "$id"
      mkdir -p "$(dirname "$active_file")"
      printf '%s\n' "$id" > "$active_file"
      record_stage_receipt "$id" begin
      echo "agent-gate: active change is $id (change-card)"
      exit 0
    fi
    d=$(change_dir "$id")
    if is_batch_dir "$d"; then
      if [[ -e "$d/09-changelog.md" || -L "$d/09-changelog.md" ]] \
         && grep -qE "$(anchor_re "$id")" "$d/09-changelog.md" 2>/dev/null; then
        die "GATE-E71: change $id is already closed ($d/09-changelog.md carries a '## $id' section) — open a new change id (standards §2.15 rule 4, FU-015)"
      fi
    elif [[ -e "$d/09-changelog.md" || -L "$d/09-changelog.md" ]]; then
      die "GATE-E72: change $id is already closed ($d/09-changelog.md exists) — open a new change id (standards §2.15 rule 4, FU-015)"
    fi
    # v3.89.0 (CHG-117, REQ-1202, DES-1960): begin narrows to the ENTRY gate —
    # 00-intent (预期结果/开放问题/目录落位 via E86 below) + 00-governance.json
    # + 00.5 confirmation. The 01-04 artifact checks moved to the stage gates
    # (`--stage spec|design|testplan`, stateless). AGENT_GUARD_STAGE_GATES=0
    # restores the legacy full check; staged/stop/ci keep the full bar either
    # way, so coverage does not shrink — 收窄≠弱化.
    if stage_gates_enabled; then
      entry_gate_docs_present "$id"
    else
      required_docs_present "$id"
    fi
    validate_governance_state "$id"
    # v3.27.0 (CHG-027): the same-day batch default is ENFORCED, not advisory —
    # once a BATCH-<today> exists, a new L0/L1 change must join it (standards
    # §1.1, v3.24.0 defaulting). Independent dirs stay valid for L2/L3 and for
    # single-change days (no batch yet). Escape hatch is explicit on purpose:
    # AGENT_GUARD_ALLOW_INDEPENDENT=1 with the justification recorded in the
    # changelog — silent bypasses are the failure mode this closes (the
    # same family as "the standard shipped a speed bump nobody stepped on").
    b_risk=$(json_field "$(gov_record "$d/00-governance.json" "$id")" risk_level)
    if [[ "$b_risk" == L0 || "$b_risk" == L1 ]] && ! is_batch_dir "$d" \
       && [[ -d "$change_root/BATCH-$(date -u +%Y%m%d)" ]] \
       && [[ "${AGENT_GUARD_ALLOW_INDEPENDENT:-}" != "1" ]]; then
      die "GATE-E73: same-day batch exists ($change_root/BATCH-$(date -u +%Y%m%d)) — L0/L1 changes must join it (standards §1.1); set AGENT_GUARD_ALLOW_INDEPENDENT=1 only with a recorded justification"
    fi
    # v3.35.0 (standards §1.3): project masters must be initialized before any
    # change starts — first change initializes them (docs edits precede begin).
    [[ "${AGENT_GUARD_ALLOW_NO_PROJECT_MASTERS:-}" == "1" ]] || validate_project_masters
    # v3.38.0 (CHG-039): session water level (standards §2.9.6). The OpenCode
    # adapter counts user turns into .agent-state/session-water.json; the gate
    # still reads only DISK (never the client runtime), so clients without the
    # hook have no water file and degrade fail-open (§2.17.3.2: semantics
    # unchanged, defense line moves back). Threshold is env-tunable until the
    # metrics cost data (v3.38.0) justifies hardening it.
    # v3.63.0 (REQ-1035, D): threshold comparison unified to `-ge` to match
    # session-gate.sh check (turn == limit blocks on BOTH sides; the old
    # begin-side `-gt` let turn==limit open new changes — 口径不一致修复).
    water_file="$repo_root/.agent-state/session-water.json"
    if [[ -s "$water_file" && "${AGENT_GUARD_ALLOW_OVER_WATER:-}" != "1" ]]; then
      w_turns=$(sed -n 's/.*"turns":[[:space:]]*\([0-9][0-9]*\).*/\1/p' "$water_file" | head -1)
      w_limit="${AGENT_GUARD_SESSION_TURN_LIMIT:-50}"
      if [[ "$w_turns" =~ ^[0-9]+$ ]] && [[ "$w_turns" -ge "$w_limit" ]]; then
        die "GATE-E74: session water level ${w_turns} turns reaches the ${w_limit}-turn limit (standards §2.9.6) — handoff to a fresh session (state rebuilds from disk, §2.16.1) and re-begin there, or set AGENT_GUARD_ALLOW_OVER_WATER=1 with the justification recorded in 09「重要上下文」"
      fi
    fi
    # v3.82.0 (CHG-109, REQ-1160): telemetry-liveness backstop (soft YELLOW,
    # never blocks) — a fresh water file proves an active session, but tool
    # stats that never move prove the hook adapter was not loaded client-side
    # (live incident: stats all-zero for a whole session while the v3.63.0
    # liveness rule sat unrun in session-gate status). begin is the mandatory
    # waypoint, so the warning reaches the model even when the adapter is dead.
    vstats_file="$repo_root/.agent-state/session-tool-stats.json"
    if [[ -s "$water_file" ]]; then
      if [[ ! -s "$vstats_file" ]]; then
        echo "agent-gate: YELLOW liveness: session is active (water file present) but $vstats_file is missing/empty — hook adapter likely not loaded; check client logs and run scripts/session-gate status (v3.82.0, REQ-1160)"
      else
        # v3.92.2 (CHG-127): GNU stat first — BSD-first silently degraded on Linux
        # (GNU `stat -f %m` is filesystem mode, prints a non-numeric token → no warn).
        vstats_mtime=$(gate_mtime "$vstats_file")
        if [[ -n "$vstats_mtime" ]] && [[ $(( $(date +%s) - vstats_mtime )) -gt 600 ]]; then
          echo "agent-gate: YELLOW liveness: session active but tool stats not updated for >10min — hook adapter likely not loaded; check client logs and run scripts/session-gate status (v3.82.0, REQ-1160)"
        fi
      fi
    fi
    # v3.63.0 (REQ-1033, DES-1822): GATE-E89 — post-delivery shift gate (hook-
    # independent; begin is the discipline session's mandatory waypoint). A
    # delivery recorded DURING this session's lifetime (started_at < delivered_at)
    # requires handoff evidence (a handoff*.md newer than the delivery) before
    # opening the next change in the SAME session; sessions started after the
    # delivery pass (fresh-session semantics). Missing/stale markers degrade
    # fail-open. Escape: AGENT_GUARD_ALLOW_NO_SHIFT=1 with justification in 09
    # (GATE-E75 同型豁免先例).
    last_delivery="$repo_root/.agent-state/last-delivery.json"
    if [[ -s "$last_delivery" && "${AGENT_GUARD_ALLOW_NO_SHIFT:-}" != "1" ]]; then
      l_delivered=$(sed -n 's/.*"delivered_at":"\([^"]*\)".*/\1/p' "$last_delivery" | head -1)
      # R07-1 (07-review, BLOCKER): `x=$(sed missing-file 2>/dev/null | head -1)`
      # under `set -euo pipefail` aborts begin SILENTLY (rc 1, no die code) —
      # exactly the hook-only/mid-upgrade repos REQ-1033 targets. Guard the
      # read; a missing marker degrades fail-open per §2.17.3.2.
      l_started=""
      if [[ -s "$repo_root/.agent-state/session-started.json" ]]; then
        l_started=$(sed -n 's/.*"started_at":"\([^"]*\)".*/\1/p' "$repo_root/.agent-state/session-started.json" | head -1)
      fi
      if [[ -n "$l_delivered" && -n "$l_started" ]]; then
        ep_del=$(gate_epoch "$l_delivered"); ep_start=$(gate_epoch "$l_started")
        # R07 closeout: ep_start==0 means the started marker exists but is
        # unparseable (corrupt) — treat like missing (fail-open), not like
        # "session started at epoch 0" (which would arm the gate on garbage).
        if [[ "$ep_del" =~ ^[0-9]+$ && "$ep_start" =~ ^[0-9]+$ && "$ep_start" -gt 0 && "$ep_del" -gt "$ep_start" ]]; then
          l_change=$(sed -n 's/.*"change":"\([^"]*\)".*/\1/p' "$last_delivery" | head -1)
          handoff_ok=0
          # R07-2/R07-10 (07-review, MAJOR/NIT): the glob concatenates onto the
          # dir element — the own-change path needs its trailing slash (it is
          # the PRIMARY remediation path the die message names), and an empty
          # change id must not degrade to scanning docs/changes/ itself.
          e89_dirs=()
          e89_root="$change_root"
          case "$e89_root" in /*) ;; *) e89_root="$repo_root/$e89_root" ;; esac
          e89_rel="${e89_root#"$repo_root"/}"
          [[ -n "$l_change" ]] && e89_dirs+=("$e89_root/$l_change/")
          e89_dirs+=("$e89_root"/BATCH-*/)
          for hd in "${e89_dirs[@]}"; do
            [[ -d "$hd" ]] || continue
            for hf in "$hd"handoff*.md; do
              [[ -f "$hf" ]] || continue
              hm=$(gate_mtime "$hf")
              if [[ "$hm" =~ ^[0-9]+$ && "$hm" -ge "$ep_del" ]]; then handoff_ok=1; break 2; fi
            done
          done
          if [[ "$handoff_ok" != 1 ]]; then
            die "GATE-E89: last delivery (${l_change:-<change>} @ ${l_delivered}) happened in THIS session without a handoff doc — write the handoff record under ${e89_rel}/${l_change:-<change>}/ (or the active BATCH dir), run /handoff and continue in a fresh session, or set AGENT_GUARD_ALLOW_NO_SHIFT=1 with the justification recorded in 09「重要上下文」 (standards §2.9.6)"
          fi
        fi
      fi
    fi
    # v3.90.2 (CHG-123, P0-1): handshake visibility — a session with no
    # handshake runs on the L0 baseline only. Soft WARN in R1 (never blocks);
    # the hard requirement belongs to the R2/R3 trains.
    if ! ls "$repo_root"/.agent-state/runtime/*.json >/dev/null 2>&1; then
      echo "agent-gate: YELLOW handshake: no .agent-state/runtime/<session>.json — run scripts/agent-gate session-start so this session's runtime/model/window are on record (P0-1)"
    fi
    # v3.40.0 (CHG-046, FU-106⑤): unresolved session RED blocks new changes.
    # .agent-state/session-gate-last.md is the last start/idle audit report; a
    # `GATE RED` report FRESHER than the newest delivered 09-changelog means the
    # red arose after the last delivery and was never cleared (带病开工). A
    # missing report, or a changelog newer than the report, degrades fail-open —
    # same ladder as the water gate above. No changelog baseline at all → the
    # comparison is meaningless → fail-open. Escape: AGENT_GUARD_ALLOW_OVER_RED=1
    # with the justification recorded in 09「重要上下文」.
    red_report="$repo_root/.agent-state/session-gate-last.md"
    if [[ -s "$red_report" && "${AGENT_GUARD_ALLOW_OVER_RED:-}" != "1" ]] \
       && grep -q "GATE RED" "$red_report" \
       && [[ -n "$(find "$change_root" -mindepth 2 -type f -name 09-changelog.md 2>/dev/null)" ]] \
       && ! find "$change_root" -mindepth 2 -type f -name 09-changelog.md -newer "$red_report" 2>/dev/null | grep -q .; then
      die "GATE-E75: session audit RED unresolved ($red_report is fresher than the last delivered 09-changelog) — clear the red list (§2.14 backfill) before opening a new change, or set AGENT_GUARD_ALLOW_OVER_RED=1 with the justification recorded in 09「重要上下文」"
    fi
    mkdir -p "$(dirname "$active_file")"
    printf '%s\n' "$id" > "$active_file"
    record_stage_receipt "$id" begin
    local _br_dir _br_sha _br_sv _br_rec
    _br_dir=$(git -C "$repo_root" rev-parse --git-path "agent-governance/begin-receipts" 2>/dev/null || true)
    [[ -n "$_br_dir" && "$_br_dir" != /* ]] && _br_dir="$repo_root/$_br_dir"
    if [[ -n "$_br_dir" && ! -s "$_br_dir/${id}.json" ]]; then
      mkdir -p "$_br_dir" 2>/dev/null || true
      _br_sha=$(git -C "$repo_root" rev-parse HEAD 2>/dev/null || echo none)
      _br_rec=$(gov_record "$d/00-governance.json" "$id" 2>/dev/null || true)
      _br_sv=$(json_field "${_br_rec:-}" standards_version_at_begin)
      printf '{"change_id":"%s","begin_sha":"%s","standards_version_at_begin":"%s","recorded_at":"%s"}\n' \
        "$(json_escape "$id")" "$(json_escape "$_br_sha")" "$(json_escape "${_br_sv:-}")" \
        "$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || echo unknown)" > "$_br_dir/${id}.json" 2>/dev/null || true
    fi
    echo "agent-gate: active change is $id"
    # v3.90.2 (CHG-124, P1-1): decision is generated by default at begin (the
    # mandatory waypoint) so it is actually read instead of being an opt-in
    # nobody calls. `AGENT_GUARD_ADAPT=0` removes the line entirely.
    if plan_enabled; then
      plan_run "$id" write | sed -n 's/^plan: /agent-gate: plan: /p' || true
    fi
    review_plan_seed "$id"
    ;;
  end)
    rm -f "$active_file"
    echo "agent-gate: active change cleared"
    ;;
  check-confirm)
    # v3.55.0 (CHG-068, REQ-1002): read-only confirmation-gate probe for
    # tooling (new-change wave-2). Exit 0 = confirmed; 1 = not confirmed
    # (reason on stderr); 2 = usage error. Deliberately NOT die-shaped —
    # keeps the GATE-Exx die domain unique (T41).
    id="${2:-}"
    if [[ -z "$id" ]] || [[ ! "$id" =~ ^[A-Za-z0-9][A-Za-z0-9_-]*$ ]]; then
      printf 'agent-gate: check-confirm requires a valid change id (FU-023 shape). Probe semantics: "is the confirmation in place" — NOT "would the gate pass" (which also honors AGENT_GUARD_ALLOW_UNCONFIRMED). Reported reasons cover six classes: missing 00.5-communication.md; batch member lacking its own ## <id> anchor in 00.5; L0-exclusive single-line declaration at non-L0 risk; missing 用户整体确认记录 section; missing confirmation marker under that section; missing five-element substance anchor (影响范围/风险/候选方案与取舍/测试思路)\n' >&2
      exit 2
    fi
    d=$(change_dir "$id")
    confirmation_gate_reason "$id" "$d"
    if [[ -z "$CONFIRM_REASON" ]]; then exit 0; fi
    printf 'agent-gate: check-confirm: %s\n' "$CONFIRM_REASON" >&2
    exit 1
    ;;
  verify-channel)
    # v3.76.0 (CHG-100, REQ-1116/1117): read-only 验证通道探针（check-confirm
    # 同族）。**不执行**命令、**不写**状态文件，只报四态判定：exit 0 = 有可用
    # 命令或合法跳过（absent/placeholder/tampered/环境变量）；exit 2 = unparsable
    # （GATE-E118 的干跑形态，供 T61 方言矩阵与人工排查使用）。
    _vc_file=".agent-governance.yml"
    _vc_flag=""
    if git rev-parse --is-inside-work-tree >/dev/null 2>&1 \
       && [[ -n "$(git status --porcelain -- "$_vc_file" 2>/dev/null)" ]]; then _vc_flag="pending"; fi
    if [[ -n "${AGENT_GUARD_VERIFY_COMMAND:-}" ]]; then
      _vc_state="env"
      [[ "$_vc_flag" == "pending" ]] && _vc_state="tampered+env"
      echo "agent-gate: verify-channel state=$_vc_state source=env command=${AGENT_GUARD_VERIFY_COMMAND}"
    elif [[ -f "$_vc_file" && "$_vc_flag" == "pending" ]]; then
      echo "agent-gate: verify-channel state=tampered source=$_vc_file reason=yml-modified-in-pending-change"
    else
      _vc_raw=$(yml_scalar "$_vc_file" verification_command)
      case "$_vc_raw" in
        absent*)     echo "agent-gate: verify-channel state=absent reason=ci.verification_command-not-declared" ;;
        unparsable*) _vc_detail="${_vc_raw#*$'\t'}"
                     case "$_vc_detail" in
                       misplaced) _vc_detail="misplaced-key(must-live-under-ci-at-sibling-indent)" ;;
                       multiline) _vc_detail="multiline-plain-scalar(use-one-quoted-line-or-block-scalar)" ;;
                       *)         _vc_detail="dialect-parse-failed(empty-value/unterminated-quote/invalid-block-indicator)" ;;
                     esac
                     echo "agent-gate: verify-channel state=unparsable reason=$_vc_detail" >&2; exit 2 ;;
        ok*)         _vc_cmd="${_vc_raw#*$'\t'}"
                     case "$_vc_cmd" in
                       *"<replace"*) echo "agent-gate: verify-channel state=placeholder source=$_vc_file" ;;
                       *) echo "agent-gate: verify-channel state=yml source=$_vc_file command=$_vc_cmd" ;;
                     esac ;;
        *)           echo "agent-gate: verify-channel state=unparsable reason=read-failed" >&2; exit 2 ;;
      esac
    fi
    ;;
  check-smoke)
    # v3.71.0 (CHG-046, REQ-1088): read-only smoke-gate probe (check-confirm
    # sibling). Exit 0 = pass; 1 = violation (GATE-E111 reason on stderr);
    # 2 = usage. Deliberately non-die-shaped at this level: the probe re-runs
    # check_smoke_gate in a subshell and maps its die to exit 1.
    sm_files="$( { changed_files staged 2>/dev/null; git show --name-only --format= HEAD 2>/dev/null; } | sort -u )"
    if ( check_smoke_gate "$sm_files" ) 2>&1; then
      exit 0
    fi
    exit 1
    ;;
  preflight)
    # v3.72.0 (CHG-094, REQ-1095): read-only begin-artifact probe (check-smoke
    # sibling). Exit 0 = all artifact gates clean; 1 = violations, each collected
    # GATE-Exx reason prefixed "agent-gate: preflight: " on stderr; 2 = usage.
    # Collect-all, not fail-fast: the begin product-layer validators run in a
    # subshell whose `die` is shadowed by a print-and-continue recorder — the
    # real die call sites stay the single reason source (zero new E-codes, zero
    # new die literals, T41/T30 untouched), and no real die ever runs, so the
    # friction ledger is never touched. Product layer only: the session-state
    # gates (E74 water / E89 shift / E75 red) and the active-change pointer
    # write are NOT part of this probe (zero side effects, zero bypass env).
    # v3.82.0 (CHG-109, REQ-1160): the probe face widens to the stop-side
    # delivery shape checks (validate_delivery_shape_front/back) — same die
    # sites, still zero side effects (round ledger excluded, see below).
    id="" pf_json=0
    for pf_arg in "${@:2}"; do
      case "$pf_arg" in
        --json) pf_json=1 ;;
        -*) echo "agent-gate: preflight unknown option '$pf_arg'" >&2; exit 2 ;;
        *) id="$pf_arg" ;;
      esac
    done
    if [[ -z "$id" ]] || [[ ! "$id" =~ ^[A-Za-z0-9][A-Za-z0-9_-]*$ ]]; then
      printf 'agent-gate: preflight requires a valid change id (FU-023 shape: start with [A-Za-z0-9], then alnum/_/-; no dots) — usage: scripts/agent-gate preflight <change-id> [--json] (exit 0 = all artifact gates clean, 1 = violations listed, 2 = usage)\n' >&2
      exit 2
    fi
    if is_change_card "$id"; then
      _cc_err="" _cc_rc=0
      _cc_err=$( ( validate_change_card "$id" ) 2>&1 ) || _cc_rc=$?
      if [[ "$pf_json" -eq 1 ]]; then
        if [[ "$_cc_rc" -eq 0 ]]; then
          printf '{"change_id":"%s","clean":true,"count":0,"violations":[]}\n' "$(json_escape "$id")"
        else
          printf '{"change_id":"%s","clean":false,"count":1,"violations":["%s"]}\n' "$(json_escape "$id")" "$(json_escape "$_cc_err")"
        fi
      elif [[ "$_cc_rc" -eq 0 ]]; then
        echo "agent-gate: preflight: $id: change-card clean"
      else
        printf '%s\n' "$_cc_err" >&2
      fi
      exit "$_cc_rc"
    fi
    pf_d=$(change_dir "$id")
    p_n=0
    p_seen=""
    declare -a p_viols=()
    # v3.90.3 (CHG-125, P2-3): L2/L3 without a confirmed 00.5 is collected as an
    # E130 violation (die shadowed in the subshell, like every other probe).
    _e130_out=$( ( die() { printf 'agent-gate: preflight: %s\n' "$*"; }; confirm_required_check "$id" E130 ) 2>&1 ) || true
    if [[ -n "$_e130_out" ]]; then
      [[ "$pf_json" -eq 1 ]] || printf '%s\n' "$_e130_out" >&2
      p_viols+=("$_e130_out")
      p_n=$(( p_n + 1 )); p_seen="$_e130_out"
    fi
    p_run() {
      unset AGENT_GUARD_ALLOW_UNCONFIRMED AGENT_GUARD_ALLOW_NO_PROJECT_MASTERS  # probe determinism (v3.72.0 erratum, CHG-095, REQ-1099)
      local out p_line
      out=$( ( die() { printf 'agent-gate: preflight: %s\n' "$*"; }; "$@" ) 2>&1 ) || true
      while IFS= read -r p_line; do
        [[ "$p_line" == *GATE-E[0-9]* ]] || continue
        if [[ -z "$p_seen" || "$p_seen" != *"$p_line"* ]]; then
          p_seen="$p_seen"$'\n'"$p_line"
          p_viols+=("$p_line")
          [[ "$pf_json" -eq 1 ]] || printf '%s\n' "$p_line" >&2
          p_n=$((p_n+1))
        fi
      done <<< "$out"
      return 0
    }
    # v3.89.0 (CHG-117, 独立评审 F3): begin 已收窄为入口门，preflight 的 begin
    # face 必须同口径——入口三件齐即绿；01-04 的完整校验只在阶段工作已开动
    # （任一阶段产物在场）时加入，避免把“刚 begin”误报成缺 01-04。
    pf_flow=0
    for pf_a in 01-spec.md 02-code-impact-analysis.md 03-modification-plan.md 03.5-tasks.md 04-test-scripts.md; do
      [[ -s "$pf_d/$pf_a" ]] && pf_flow=1
    done
    p_run required_docs_present "$id" entry
    p_run validate_governance_state "$id"
    if [[ "$pf_flow" == 1 ]]; then
      p_run required_docs_present "$id"
      p_run validate_artifact_content "$id"
      p_run validate_dimensional_begin "$pf_d"
    fi
    p_run validate_project_masters
    # v3.82.0 (CHG-109, REQ-1160): the stop-side delivery shape face joins the
    # probe (same die sites, zero side effects — the round-ledger write stays
    # stop-lane only, so no E116 here by design). The face activates only once
    # the DELIVERY phase has begun (any delivery doc present): a pure begin-era
    # probe stays clean (T56 semantics), while a half-written 07/06/06.5
    # reports at second-level instead of the next 16-minute verify. 07 absent
    # => the 07 faces stay no-ops exactly as at stop.
    if [[ -e "$pf_d/09-changelog.md" || -e "$pf_d/04.5-coding-record.md" || -e "$pf_d/05-test-results.md" ]]; then
      p_run validate_delivery_shape_front "$id"
      p_run validate_delivery_shape_back "$id"
      p_run reviews_pair_check "$id"
      # v3.90.5: the decision-consume face joins the probe too, so a missing
      # hard artifact surfaces at second-level instead of at stop.
      p_run plan_consume_check "$id"
      # v3.99.2 (CHG-142, REQ-1378): stop 侧内容面探针——E104/E107/E110/E157-159
      # 缺口秒级列出（collect-all 同语义）。两函数纯读（track_review_round 写面
      # 留在 validate_delivery / stop lane），round ledger 仍 stop-lane only。
      p_run validate_mechanism_stop "$pf_d"
      p_run validate_dimensional_stop "$pf_d"
    fi
    if [[ "$pf_json" -eq 1 ]]; then
      if [[ "$p_n" -eq 0 ]]; then
        printf '{"change_id":"%s","clean":true,"count":0,"violations":[]}\n' "$(json_escape "$id")"
        exit 0
      else
        printf '{"change_id":"%s","clean":false,"count":%d,"violations":%s}\n' "$(json_escape "$id")" "$p_n" "$(djson_arr ${p_viols[@]+"${p_viols[@]}"})"
        exit 1
      fi
    fi
    if [[ "$p_n" -eq 0 ]]; then
      echo "agent-gate: preflight: $id: all artifact gates clean"
      exit 0
    fi
    exit 1
    ;;
  cost-line)
    # v3.90.2 (CHG-123, P0-15): diagnostic subcommand (same family as metrics /
    # verify-channel). `--stage stop` calls the same writer automatically.
    cid="${2:-}"; cdir=""
    [[ -n "$cid" ]] && cdir=$(change_dir "$cid")
    if [[ -z "$cid" || ! -d "$cdir" ]]; then
      die "GATE-E132: cost-line needs an existing change id (got '${cid:-<none>}') — expected: scripts/agent-gate cost-line CHG-123; allowed: a directory under changes/ or a BATCH dir carrying '## <id>'; fix: pass the right change id and re-run; ref: standards §1.1 / CHG-123 P0-15"
    fi
    record_cost_line "$cid" manual
    ;;
  session-start)
    # v3.90.2 (CHG-123, P0-1): session handshake — the L0 baseline every agent can
    # produce (no hook surface required). Runtime/model/window are self-reported;
    # missing capabilities stay explicit instead of being guessed.
    ss_dir="$repo_root/.agent-state/runtime"
    mkdir -p "$ss_dir" 2>/dev/null || true
    ss_sid="${AGENT_GUARD_SESSION_ID:-$$-$(date -u +%s)}"
    ss_rt="${AGENT_RUNTIME:-}"
    if [[ -z "$ss_rt" && -s "$repo_root/.agent-state/runtime.json" ]]; then
      ss_rt=$(sed -n 's/.*"runtime_id":"\([^"]*\)".*/\1/p' "$repo_root/.agent-state/runtime.json" | head -1)
    fi
    [[ -n "$ss_rt" ]] || ss_rt="unknown"
    ss_prof="$repo_root/.agent-state/model-profile.json"
    ss_model="${AGENT_GUARD_MODEL:-}"; ss_win="${AGENT_GUARD_CONTEXT_WINDOW:-}"; ss_src="declared"
    # CHG-160: 通用变量缺省时回落到按 agent 的 AGENT_GUARD_MODEL_<RUNTIME> / AGENT_GUARD_CONTEXT_WINDOW_<RUNTIME>（与 session-gate 同口径）
    if [[ "$ss_rt" != "unknown" ]]; then
      ss_key=$(printf '%s' "$ss_rt" | tr '[:lower:]' '[:upper:]' | tr -c 'A-Z0-9' '_')
      ss_mv="AGENT_GUARD_MODEL_${ss_key}"; ss_wv="AGENT_GUARD_CONTEXT_WINDOW_${ss_key}"
      [[ -n "$ss_model" ]] || ss_model="${!ss_mv:-}"
      [[ -n "$ss_win" ]] || ss_win="${!ss_wv:-}"
    fi
    if [[ -z "$ss_model" && -s "$ss_prof" ]]; then
      ss_model=$(sed -n 's/.*"model_id":"\([^"]*\)".*/\1/p' "$ss_prof" | head -1)
      ss_win=$(sed -n 's/.*"context_window":\([0-9]*\).*/\1/p' "$ss_prof" | head -1)
      ss_src="profile"
    fi
    [[ -n "$ss_model" ]] || ss_model="unknown"
    [[ -n "$ss_win" ]] || { ss_win=128000; ss_src="assumed"; }
    printf '{"session":"%s","runtime":"%s","model":"%s","context_window":%s,"window_source":"%s","started_at":"%s"}\n' \
      "$ss_sid" "$ss_rt" "$ss_model" "$ss_win" "$ss_src" "$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || echo unknown)" \
      > "$ss_dir/$ss_sid.json" 2>/dev/null \
      || echo "agent-gate: WARN — cannot write session handshake under $ss_dir (P0-1)" >&2
    echo "agent-gate: session handshake recorded ($ss_dir/$ss_sid.json): runtime=$ss_rt model=$ss_model window=$ss_win ($ss_src)"
    ;;
  baseline)
    # v3.90.5 (CHG-126, P0-0): 5-number snapshot; --write persists it in the
    # change dir. Read-only otherwise (never touches code/config).
    bcid="${2:-}"; bmode="${3:-}"; bdir=""
    [[ -n "$bcid" ]] && bdir=$(change_dir "$bcid")
    if [[ -z "$bcid" || ! -d "$bdir" || ( -n "$bmode" && "$bmode" != "--write" ) ]]; then
      die "GATE-E140: usage: scripts/agent-gate baseline <change-id> [--write] (got '${bcid:-<none>}' '${bmode:-}') — expected an existing change; allowed: --write (persist baseline.json + one 09 line); fix: pass a real change id; ref: CHG-126 P0-0"
    fi
    load_gate_cold
    bjs=$(baseline_snapshot)
    echo "baseline: $bjs"
    # v3.93.0 (CHG-130, REQ-1293): an if/fi, not `[[ ... ]] && write` — the
    # short-circuit left the case arm (and the script) at rc=1 for a read-only
    # baseline, which callers read as an environment failure.
    if [[ "$bmode" == "--write" ]]; then
      baseline_write "$bdir" "$bjs"
    fi
    ;;
  tc-index)
    # v3.90.5 (CHG-126, P1-2): three-source union (04 + script headers + 01.5).
    tcid="${2:-}"; tcmode="${3:-}"; tcdir=""
    [[ -n "$tcid" ]] && tcdir=$(change_dir "$tcid")
    if [[ -z "$tcid" || ! -d "$tcdir" || ( -n "$tcmode" && "$tcmode" != "--write" ) ]]; then
      die "GATE-E141: usage: scripts/agent-gate tc-index <change-id> [--write] (got '${tcid:-<none>}' '${tcmode:-}') — expected an existing change; allowed: --write (persist tests/tc-index.tsv cache); fix: pass a real change id; ref: CHG-126 P1-2"
    fi
    tc_index_build "$tcid" "$tcmode"
    ;;
  plan)
    # v3.90.2 (CHG-124, P1-1/P1-2): read-only decision. R2 never blocks on the
    # advice itself; a bad invocation is still a usage error (E136).
    pcid="${2:-}"; pmode="${3:-}"; pdir=""
    [[ -n "$pcid" ]] && pdir=$(change_dir "$pcid")
    if [[ -z "$pcid" || ! -d "$pdir" || ( -n "$pmode" && "$pmode" != "--dry-run" && "$pmode" != "--explain" && "$pmode" != "--refresh-profile" && "$pmode" != "--json" ) ]]; then
      die "GATE-E136: usage: scripts/agent-gate plan <change-id> [--dry-run|--explain|--json] (got '${pcid:-<none>}' '${pmode:-}') — expected an existing change; allowed: --dry-run (no writes) / --explain (print cost basis) / --json; fix: pass a real change id; ref: CHG-124 P1-1 / ADAPT=0 disables this face"
    fi
    if ! plan_enabled; then
      echo "agent-gate: plan disabled (AGENT_GUARD_ADAPT=0) — no decision generated (P1-1)"
    else
      case "$pmode" in
        --json)    plan_json "$pcid"; printf '\n' ;;
        --dry-run) plan_run "$pcid" dry ;;
        --explain) plan_run "$pcid" dry explain ;;
        --refresh-profile) profile_refresh_check || true ;;
        *)         plan_run "$pcid" write ;;
      esac
    fi
    ;;
  review-plan)
    # v3.90.4: runtime-aware review plan. Read-only unless --write/--approve.
    # High-cost models NEVER auto-approve: --approve requires the USER marker.
    rcid="${2:-}"; rmode="${3:-}"; rmodel="${4:-}"; rdir=""
    [[ -n "$rcid" ]] && rdir=$(change_dir "$rcid")
    if [[ -z "$rcid" || ! -d "$rdir" || ( -n "$rmode" && "$rmode" != "--json" && "$rmode" != "--write" && "$rmode" != "--approve" ) ]]; then
      die "GATE-E138: usage: scripts/agent-gate review-plan <change-id> [--json|--write|--approve <model>] (got '${rcid:-<none>}' '${rmode:-}' '${rmodel:-}') — expected an existing change; fix: pass a real change id and a known option; ref: standards §2.1 rule 11 / v3.90.4"
    fi
    case "$rmode" in
      # v3.93.0 (CHG-130, REQ-1309): an explicit arm — the flag used to fall
      # through to the default, so `--json` was accepted but indistinguishable.
      --json) js=$(review_plan_json "$rcid") ;;
      --write) js=$(review_plan_write "$rcid") ;;
      --approve)
        [[ -n "$rmodel" ]] || die "GATE-E139: review-plan --approve needs a model id — fix: review-plan $rcid --approve <model>; ref: standards §2.1 rule 11"
        if [[ "${AGENT_REVIEW_USER_APPROVED:-}" != "1" ]]; then
          echo "agent-gate: review-plan: --approve refused — set AGENT_REVIEW_USER_APPROVED=1 only after the USER chooses the model (AI must not self-approve; §2.1 rule 11)" >&2
          exit 3
        fi
        js=$(review_plan_write "$rcid" "$rmodel")
        ;;
      *) js=$(review_plan_json "$rcid") ;;
    esac
    rt=$(printf '%s' "$js" | sed -n 's/.*"runtime":"\([^"]*\)".*/\1/p')
    fam=$(printf '%s' "$js" | sed -n 's/.*"runtime_family":"\([^"]*\)".*/\1/p')
    tier=$(printf '%s' "$js" | sed -n 's/.*"tier":"\([^"]*\)".*/\1/p')
    scheme=$(printf '%s' "$js" | sed -n 's/.*"scheme":"\([^"]*\)".*/\1/p')
    appr=false
    grep -q '"approval_required":true' <<< "$js" && appr=true
    echo "review-plan: runtime=${rt:-unknown} family=${fam:-unknown} scheme=${scheme:-unknown} tier=${tier:-economy} approval_required=${appr:-false}"
    echo "$js"
    if [[ "$appr" == "true" && "$rmode" != "--approve" ]]; then
      echo "review-plan: USER CONSENT REQUIRED — choose a model from the candidates above, then run: AGENT_REVIEW_USER_APPROVED=1 scripts/agent-gate review-plan $rcid --approve <model> (AI must not choose for you)" >&2
    fi
    ;;
  dispatch)
    # v3.94.0 (CHG-131, REQ-1315): read-only prompt assembler (never on a gate
    # chain). Usage errors are usage errors — E155, not a silent empty prompt.
    # ONE die site per E-code (T41): every branch passes its detail here.
    dispatch_usage() {
      die "GATE-E155: usage: scripts/agent-gate dispatch <stage> [CHG] [--json] ($1) — allowed stages: exploration|intent|spec|impact|design|testplan|code|test|review|delivery; fix: pass one stage and at most one existing change id; ref: standards §2.2 / review-intelligence §2.1 / CHG-131"
    }
    dstage=""; dcid=""; dmode=""
    shift
    while [[ $# -gt 0 ]]; do
      case "$1" in
        --json) dmode="--json" ;;
        --pack) dmode="--pack" ;;
        -*) dispatch_usage "unknown option '$1'" ;;
        *)
          if [[ -z "$dstage" ]]; then dstage="$1"
          elif [[ -z "$dcid" ]]; then dcid="$1"
          else dispatch_usage "too many arguments, extra '$1'"
          fi ;;
      esac
      shift
    done
    case "$dstage" in
      exploration|intent|spec|impact|design|testplan|code|test|review|delivery) ;;
      *) dispatch_usage "got stage '${dstage:-<none>}'" ;;
    esac
    if [[ -z "$dcid" ]]; then dcid=$(active_change_quiet); fi
    if [[ -z "$dcid" ]]; then
      dispatch_usage "no active change pointer; pass the change id explicitly"
    fi
    if [[ ! -d "$(change_dir "$dcid")" ]]; then
      dispatch_usage "change '$dcid' has no directory ($(change_dir "$dcid"))"
    fi
    load_gate_cold
    if [[ "$dmode" == "--pack" ]]; then
      dispatch_pack_run "$dstage" "$dcid"
    else
      dispatch_run "$dstage" "$dcid" "$dmode"
    fi
    ;;
  seed-context) shift; load_gate_cold; seed_context_cmd "$@" ;;
  confirm-context) shift; load_gate_cold; confirm_context_cmd "$@" ;;
  brief) shift; load_gate_cold; brief_cmd "$@" ;;
  docs-snapshot) shift; load_gate_cold; docs_snapshot_cmd "$@" ;;
  runtime-profile) shift; load_gate_cold; runtime_profile_cmd "$@" ;;
  resume)
    resid="${2:-}"
    [[ -n "$resid" ]] || die "GATE-E149: usage: scripts/agent-gate resume <change-id> — expected an existing change; fix: pass the active change id; ref: CHG-127 G17"
    resume_change "$resid"
    ;;
  mutation-spot)
    shift; load_gate_cold; mutation_spot_cmd "$@"
    ;;
  ui-probe)
    shift
    local _up_bin="$scripts_dir/ui-probe.sh"
    [[ -f "$_up_bin" ]] || _up_bin="$repo_root/$scripts_dir/ui-probe.sh"
    [[ -f "$_up_bin" ]] || die_e104 "ui-probe.sh not found at $_up_bin"
    bash "$_up_bin" "$@"
    ;;
    --stage)
      [[ $# -ge 2 && -n "${2:-}" ]] || unknown_stage "${2:-}"
      local stage="$2"; shift 2
      _AG_CURRENT_STAGE="$stage"
      case "$stage" in
      spec|design|testplan)
        stage_gate_check "$stage" ;;
      core)
        # v3.92.2 (CHG-128): stateless explicit validation of the environment /
        # evidence / independence gates (E150/E151/E153) for the active change.
        cc_id=$(active_change); [[ -n "$cc_id" ]] || exit 0
        core_gate_check "$cc_id"
        f2p_replay_check "$cc_id"
        echo "agent-gate: core gate green ($cc_id)" ;;
      scope)
        # v3.92.2 (CHG-128): stateless explicit validation of the scope budget (E152).
        sc_id=$(active_change); [[ -n "$sc_id" ]] || exit 0
        scope_overrun_check "$sc_id"
        echo "agent-gate: scope gate green ($sc_id)" ;;
      rtvm)
        # v3.92.2 (CHG-128 batch 3): stateless E154 — every unverified RTVM REQ
        # must be declared in 09 (silent scope reduction becomes a signed claim).
        rt_id=$(active_change); [[ -n "$rt_id" ]] || exit 0
        unverified_req_check "$rt_id"
        echo "agent-gate: rtvm gate green ($rt_id)" ;;
      shift)
        # v3.91.7 (CHG-127): cheap pre-push handoff gate. Pre-commit deliberately
        # only WARNS (T55 TC-1257), so without this branch a push can bypass E112
        # entirely (no pre-push hook in the source repo). No suite, no delivery
        # shape: shift hygiene only.
        sh_id=$(active_change_quiet)
        [[ -n "$sh_id" ]] || sh_id=$(sed -n 's/.*"change"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$repo_root/.agent-state/last-delivery.json" 2>/dev/null | head -1)
        if [[ -z "$sh_id" ]]; then
          echo "agent-gate: shift gate skipped (no delivered change)"
        else
          shift_gate_check "$sh_id"
          f2p_replay_check "$sh_id"
          echo "agent-gate: shift gate green ($sh_id)"
        fi ;;
      close)
        # v3.90.5: `--stage close <N>` closes a numbered stage; a non-numeric
        # argument keeps the historical meaning (explicit change id).
        if [[ "${1:-}" =~ ^[1-8]$ ]]; then
          _cl_id=$(active_change); [[ -n "$_cl_id" ]] || exit 0
          stage_close_check "$_cl_id" "$1"
        else
          _cl_arg="${1:-}"
          [[ -n "$_cl_arg" ]] || { _cl_arg=$(active_change); [[ -n "$_cl_arg" ]] || exit 0; }
          stage_close_check "$_cl_arg"
        fi ;;
      staged) validate_secret_scan; validate_test_weakening staged; validate_causal_dag staged; rc_cid=$(active_change_quiet); if [[ -n "$rc_cid" ]]; then review_consent_check "$rc_cid"; core_gate_check "$rc_cid"; scope_overrun_check "$rc_cid"; unverified_req_check "$rc_cid"; fi; validate_confirmed_work staged; validate_unaccounted_changes staged; validate_diff staged; validate_ux_conditions; validate_dimensional_active; warn_ux_soft; warn_ai_laziness; check_prewrite_heartbeat "${rc_cid:-}"; record_stage_receipt "${rc_cid:-}" staged; record_delivery staged ;;
      stop) validate_unaccounted_changes worktree; validate_stop; validate_ux_conditions; validate_dimensional_active; warn_ux_soft; cost_cid=$(active_change_quiet); if [[ -n "$cost_cid" ]]; then core_gate_check "$cost_cid"; f2p_replay_check "$cost_cid"; scope_overrun_check "$cost_cid"; unverified_req_check "$cost_cid"; record_cost_line "$cost_cid" stop; record_suite_suggestion "$cost_cid"; e131_dogfood_check "$(change_dir "$cost_cid")"; plan_consume_check "$cost_cid"; record_stage_receipt "$cost_cid" stop; fi; record_delivery stop ;;
      ci)
        base=""
        if [[ "${1:-}" == "--base" ]]; then base="${2:-}"; fi
        validate_diff branch "$base"
        validate_causal_dag ci "$base"
        validate_ux_conditions
        validate_dimensional_active
        ;;
      commit-msg)
        msgfile="${1:-}"
        if [[ -z "$msgfile" ]]; then
          die "GATE-E77: usage: scripts/agent-gate --stage commit-msg <message-file>"
        fi
        validate_commit_msg "$msgfile"
        ;;
      *) unknown_stage "$stage" ;;
      esac
      ;;
    *) die "GATE-E79: unknown command '$command'" ;;
  esac
}
fi
