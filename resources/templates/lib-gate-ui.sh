#!/usr/bin/env bash
# lib-gate-ui.sh — pure structural sub-lib sourced by lib-gate-staged.sh (P3-3b, CHG-173)
[[ "${_LIB_GATE_UI_LOADED:-0}" == "1" ]] && return 0
_LIB_GATE_UI_LOADED=1
# v3.67.0 (CHG-090, REQ-1056): the UI-change declaration is the switch for the
# whole UX conditional lane (03.6 artifact + E2E threshold + usability UAT).
# Anchored to the value right after the colon so a template comment that merely
ui_change_true() { # <spec-file> -> 0 when frontmatter or bullet declares ui_change: true
  local fm=""; command -v md_frontmatter_get >/dev/null 2>&1 && fm=$(md_frontmatter_get "$1" ui_change 2>/dev/null || true)
  case "$fm" in true) return 0 ;; false) return 1 ;; esac
  sed 's/<!--[^>]*-->//g' "$1" 2>/dev/null \
    | grep -qE '^[[:space:]]*[-*][[:space:]]*\*\*ui_change\*\*(：|:)[[:space:]]*`?true`?([[:space:]]|$|）|\))'
}
spec_decl() { # <spec-file> <key> -> declared value or "" (frontmatter first, then bullet)
  local v=""; command -v md_frontmatter_get >/dev/null 2>&1 && v=$(md_frontmatter_get "$1" "$2" 2>/dev/null || true)
  [[ -n "$v" ]] || v=$(sed 's/<!--[^>]*-->//g' "$1" 2>/dev/null \
    | grep -m1 -E "^[[:space:]]*[-*][[:space:]]*\*\*$2\*\*(：|:)" \
    | sed -E "s/^[[:space:]]*[-*][[:space:]]*\*\*$2\*\*(：|:)[[:space:]]*//" \
    | tr -d '`' || true)
  case "$v" in 未命中*|未声明*|"") printf '' ;; *) printf '%s' "$v" ;; esac
}
ui_baseline_gate_check() { # <change-dir> <spec> <res05> <res07> (Batch F: F-2/F-3/F-4/F-5/F-7)
  local d="$1" spec="$2" res05="$3" res07="$4"
  local id rec risk sv _sv_maj _sv_min _active=0 _has_explicit=0
  id=$(active_change_quiet)
  [[ -n "$id" ]] || id=$(basename "$d")
  rec=$(gov_record "$d/00-governance.json" "$id" 2>/dev/null || true)
  risk=$(json_field "$rec" risk_level 2>/dev/null || echo L1)
  sv=$(json_field "$rec" standards_version_at_begin 2>/dev/null || true)
  if [[ "$sv" =~ ^([0-9]+)\.([0-9]+)\. ]]; then
    _sv_maj="${BASH_REMATCH[1]}"; _sv_min="${BASH_REMATCH[2]}"
    if [[ "$_sv_maj" -gt 4 ]] || [[ "$_sv_maj" -eq 4 && "$_sv_min" -ge 16 ]]; then
      _active=1
    fi
  fi
  if [[ "$sv" == "0.0.0" ]]; then _active=1; fi   # v5.0.1 unknown-anchor sentinel: arm (fail-closed); an EMPTY anchor stays a legacy exemption
  if [[ -f "$d/evidence/ui-probe.json" ]] || grep -qE 'degraded[[:space:]]*[:=][[:space:]]*manual' "$res05" "$res07" "$d"/*.md 2>/dev/null; then
    _has_explicit=1
  fi
  [[ "$_active" -eq 1 || "$_has_explicit" -eq 1 ]] || return 0
  load_gate_cold
  _cold_ui_baseline_verify "$d" "$id" "${risk:-L1}" "$_active" "$res05" "$res07"
}
# v3.67.0 (CHG-090): soft fallback for a MISSED ui_change declaration (the
# declaration is author-written and can be forgotten). A staged diff that
# touches UI-looking paths while the active 01-spec does not declare
# ui_change: true prints a one-line warning (non-fatal — the hard gate stays
# keyed off the explicit declaration; record the justification in 09).
warn_ux_soft() {
  local id d spec af
  af=$(git rev-parse --git-path agent-governance/active-change 2>/dev/null || true)
  [[ -n "$af" && -s "$af" ]] || return 0
  id=$(tr -d '[:space:]' < "$af" 2>/dev/null || true)
  [[ -n "$id" ]] || return 0
  d=$(change_dir "$id" 2>/dev/null || true)
  [[ -n "$d" && -d "$d" ]] || return 0
  spec=$(_ui_dp "$d" 01-spec.md)
  [[ -s "$spec" ]] || return 0
  ui_change_true "$spec" && return 0
  if git diff --cached --name-only 2>/dev/null \
     | grep -Eq '\.(vue|tsx|jsx|html|css|scss|xaml)$|(^|/)(web|frontend|ui|pages|views|components)/'; then
    echo "agent-gate: UX soft warning: staged diff touches UI-looking paths but $spec does not declare ui_change: true — declare it or record the justification in 09「重要上下文」 (standards §2.5 stage 1, v3.67.0)" >&2
  fi
}
# v3.67.0 (CHG-090, REQ-1056..1060): the conditional UX lane. Only fires when
# 01-spec declares ui_change: true, so non-UI changes stay byte-for-byte
# equivalent to pre-upgrade behavior. Runs on stop/staged (03.6/04 already
# exist by then; 07 exists at stop), never at begin (design/test not yet made).
validate_ux_conditions() {
  local id d spec risk n e2e af src_line
  # Read the active-change marker directly: active_change() dies when absent,
  # and this conditional lane must stay dormant on repos with no active change.
  af=$(git rev-parse --git-path agent-governance/active-change 2>/dev/null || true)
  [[ -n "$af" && -s "$af" ]] || return 0
  id=$(tr -d '[:space:]' < "$af" 2>/dev/null || true)
  [[ -n "$id" ]] || return 0
  d=$(change_dir "$id" 2>/dev/null || true)
  [[ -n "$d" && -d "$d" ]] || return 0
  spec=$(_ui_dp "$d" 01-spec.md)
  [[ -s "$spec" ]] || return 0
  ui_change_true "$spec" || return 0
  risk=$(json_field "$(gov_record "$d/00-governance.json" "$id" 2>/dev/null || true)" risk_level 2>/dev/null || true)
  [[ -s "$d/03.6-ui-spec.md" ]] \
    || gate_soft GATE-E92 "ui_change: true but $d/03.6-ui-spec.md is missing (conditional artifact, standards §2.5 stage 3, v3.67.0)"
  grep -qE "主键映射|显示名.*主键|主键.*显示名" "$d/03.6-ui-spec.md" \
    || gate_soft GATE-E94 "$d/03.6-ui-spec.md missing the 显示名↔主键映射 section — a bare DB key field is not a user interface (standards §2.5 stage 3, v3.67.0)"
  if grep -qE "直接输入[^。]*[A-Za-z_]*[Ii]d([^A-Za-z]|$)" "$d/03.6-ui-spec.md" 2>/dev/null; then
    gate_soft GATE-E97 "$d/03.6-ui-spec.md describes a bare primary-key entry as the user's main input — entities must be chosen via list/search/context (standards §2.5 stage 3, v3.67.0)"
  fi
  if [[ ! -s "$(_ui_dp "$d" 03.5-tasks.md)" ]] \
     || ! sed 's/<!--[^>]*-->//g' "$(_ui_dp "$d" 03.5-tasks.md)" 2>/dev/null | grep -qE '^\|.*\b(UX|UI)\b'; then
    gate_soft GATE-E93 "ui_change: true but $(_ui_dp "$d" 03.5-tasks.md) is missing or carries no UX/UI task row — UX work was never broken out (standards §2.5 stage 3, v3.67.0)"
  fi
  case "$risk" in L0|L1) n=1 ;; *) n=3 ;; esac
  e2e=$(grep -cE "E2E|用户旅程" "$(_ui_dp "$d" 04-test-scripts.md)" 2>/dev/null || true)
  [[ "$e2e" -ge "$n" ]] \
    || gate_soft GATE-E95 "ui_change: true but $(_ui_dp "$d" 04-test-scripts.md) has $e2e user-journey E2E case(s), below threshold $n (L0/L1=1, L2/L3=3 or full main flow) (standards §2.5 stage 4, v3.67.0)"
  # v3.84.0 (CHG-111, REQ-1164, N2): external-source mapping completeness — a
  # declared non-未命中 外部来源物 (prototype/design doc/upstream spec) obliges a
  # per-item 来源物映射 section in 03.6 (audit G15 checks row closure).
  src_line=$(sed 's/<!--[^>]*-->//g' "$spec" 2>/dev/null | grep -E '^[[:space:]]*[-*][[:space:]]*\*\*外部来源物\*\*(：|:)' | head -1 || true)
  if [[ -n "$src_line" && ! "$src_line" =~ 未命中 ]]; then
    sed 's/<!--[^>]*-->//g' "$d/03.6-ui-spec.md" 2>/dev/null | grep -q "来源物映射" \
      || gate_soft GATE-E123 "$d/03.6-ui-spec.md missing 「来源物映射」 section while 01-spec declares an external source artifact (standards §2.5 stage 3, v3.84.0 CHG-111)"
  fi
  if [[ -s "$(_ui_dp "$d" 07-review-report.md)" ]]; then
    grep -q "用户可用性验收" "$(_ui_dp "$d" 07-review-report.md)" \
      || gate_soft GATE-E96 "$(_ui_dp "$d" 07-review-report.md) missing 「用户可用性验收」 signature section (standards §2.5 stage 8, v3.67.0)"
    grep -q "建议人类走查" "$(_ui_dp "$d" 07-review-report.md)" \
      || gate_soft GATE-E98 "$(_ui_dp "$d" 07-review-report.md) missing 「建议人类走查（非阻塞）」 line (standards §2.5 stage 8, v3.67.0)"
    # v3.84.0 (CHG-111, REQ-1162, N1): business-reasonableness final review by an
    # independent business subject with an OUT-OF-CHAIN evidence base (P12 +
    # industry experience + bugfix lessons; the change's own 01-spec/03.6 are
    # NOT admissible grounds) — the sensor that fires the existing 图纸错 lane.
    sed 's/<!--[^>]*-->//g' "$(_ui_dp "$d" 07-review-report.md)" 2>/dev/null | grep -q "业务合理性终审" \
      && sed 's/<!--[^>]*-->//g' "$(_ui_dp "$d" 07-review-report.md)" 2>/dev/null | grep -qE '业务终审主体.*(task-|ses-)' \
      || gate_soft GATE-E124 "$(_ui_dp "$d" 07-review-report.md) missing 「业务合理性终审」 section or 业务终审主体 signature line carrying a task-/ses- id (standards §2.5 stage 8, v3.84.0 CHG-111)"
  fi
}
# cold may load without lib-gate-docs.sh, so dp() can be absent: resolve by LAYOUT
# with the same v5 map rather than letting the lane degrade into a silent no-op.
_ui_dp() { # <change-dir> <legacy-name> -> resolved artifact path
  if declare -F dp >/dev/null 2>&1; then dp "$1" "$2"; return 0; fi
  local d="$1" v=""
  case "$2" in
    00-intent.md|00.5-communication.md|01-spec.md|01.5-rtvm-matrix.md) v=01-brief.md ;;
    02-code-impact-analysis.md|03-modification-plan.md|03.5-tasks.md) v=02-design.md ;;
    04-test-scripts.md|04.5-coding-record.md|05-test-results.md) v=03-verify.md ;;
    07-review-report.md) v=04-review.md ;;
    06-delivery-summary.md|06.5-deployment-config.md|09-changelog.md) v=05-delivery.md ;;
  esac
  if [[ -n "$v" && -s "$d/01-brief.md" && ! -e "$d/00-intent.md" ]]; then printf '%s' "$d/$v"; else printf '%s' "$d/$2"; fi
}
review_ui_change() { # <change-dir> -> 0 when 01-spec declares ui_change: true
  ui_change_true "$(_ui_dp "$1" 01-spec.md)" 2>/dev/null
}
