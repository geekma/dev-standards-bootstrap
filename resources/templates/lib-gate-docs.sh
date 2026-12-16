#!/usr/bin/env bash
# lib-gate-docs.sh — pure structural sub-lib sourced by lib-gate-staged.sh (P3-3b, CHG-173)
[[ "${_LIB_GATE_DOCS_LOADED:-0}" == "1" ]] && return 0
_LIB_GATE_DOCS_LOADED=1
# BEFORE coding (exposure left-shift): inventory presence (E99), artifact hash
# freshness (E100, anchor anti-rot), data-flow spec table completeness (E105),
# negation-test spot-check section (E106). All trigger-gated by 01-spec
# declarations; undeclared changes short-circuit (no cost, no fatigue).
validate_dimensional_begin() { # <change-dir>
  # AGENT_GUARD_DIM_PROBE=1 disables this lane for structural completeness
  # probes (complete_valid_change_exists): the probe answers "artifact set
  # present?", not "anchors fresh?" — E99/E100/E105/E106 belong to the real
  # enforcement points (begin / staged / stop via validate_dimensional_active).
  [[ "$(_gate_opt dim_probe AGENT_GUARD_DIM_PROBE 0)" == "1" ]] && return 0
  local d="$1" spec oa cc inv hrec hcur f plan tests
  spec=$(dp "$d" 01-spec.md); plan=$(dp "$d" 03-modification-plan.md); tests=$(dp "$d" 04-test-scripts.md)
  [[ -s "$spec" ]] || return 0
  oa=$(spec_decl "$spec" "origin_artifact")
  cc=$(spec_decl "$spec" "chain_change")
  if [[ -n "$oa" ]]; then
    [[ -f "$oa" ]] \
      || gate_soft GATE-E109 "origin_artifact '$oa' not found relative to repo root (standards §2.5 stage 1, v3.68.0)"
    inv="$d/behavior-inventory.json"
    [[ -s "$inv" ]] \
      || gate_soft GATE-E99 "origin_artifact declared but $inv missing — run behavior-extract.sh on the artifact during 勘察, before coding (standards §2.5 stage 1, v3.68.0)"
    hrec=$(grep -m1 -o '"artifact_hash": *"[a-f0-9]\{64\}"' "$inv" 2>/dev/null | grep -o '[a-f0-9]\{64\}' || true)
    hcur=$(sha256_file "$oa")
    hfail=""
    if [[ -z "$hrec" || -z "$hcur" ]]; then
      hfail="cannot verify artifact hash — inventory header line or sha256 tool missing"
    elif [[ "$hrec" != "$hcur" ]]; then
      hfail="origin artifact hash mismatch — artifact changed after extraction, anchors rotted; re-run behavior-extract.sh and re-anchor"
    fi
    [[ -z "$hfail" ]] \
      || gate_soft GATE-E100 "$hfail (standards §2.5 stage 1, v3.68.0)"
  fi
  if [[ "$cc" == "true" ]]; then
    e105=""
    require_section_or_decl "$spec" "数据流规格表" \
      || require_section_or_decl "$plan" "数据流规格表" 2>/dev/null \
      || e105="chain_change declared but no 数据流规格表 in 01-spec/03 (字段→来源→变换→落点→展示位置 per chain)"
    if [[ -z "$e105" ]]; then
      for f in "$spec" "$plan"; do
        [[ -s "$f" ]] || continue
        if grep -qE '\|[[:space:]]{0,3}\|' <(awk '/^#{1,6} /{f=($0 ~ /数据流规格表/); next} f' "$f"); then
          e105="$f 数据流规格表 has blank cell(s) — a blank row is a design gap, back to design"
          break
        fi
      done
    fi
    [[ -z "$e105" ]] \
      || gate_soft GATE-E105 "$e105 (standards §2.5 stage 2, v3.68.0)"
    require_section_or_decl "$tests" "否定测试" \
      || gate_soft GATE-E106 "chain_change declared but 04 lacks 否定测试 spot-check section — REQ without a regression TC is a test blind spot (standards §2.5 stage 4, v3.68.0)"
  fi
  return 0
}
# v3.89.0 (CHG-117, DES-1960): E113 TC-landing extracted from
# validate_dimensional_stop — same scan, same single die literal, two
# callers: the stop lane (require-section=0 keeps the legacy soft warn for 04
# files without the section) and the testplan stage gate (require-section=1
# demands the section before source edits).
tc_landing_check() { # <04-file> <require-section:0|1>
  local f="$1" req="$2" tcl tc_path tc_id e113
  if grep -q '^## TC 落点清单' "$f" 2>/dev/null; then
    while IFS= read -r tcl; do
      [[ -n "$tcl" ]] || continue
      case "$tcl" in *"自动化"*) ;; *) continue ;; esac
      tc_id=$(printf '%s\n' "$tcl" | sed -E 's/^[[:space:]]*-[[:space:]]*(TC-[A-Za-z0-9_-]+)[[:space:]]*:[[:space:]].*/\1/')
      tc_path="${tcl#*:}"; tc_path="${tc_path%%（*}"; tc_path="${tc_path%%(*}"
      tc_path="$(printf '%s' "$tc_path" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
      e113=""
      if [[ -z "$tc_path" || ! -f "$tc_path" ]]; then
        e113="TC landing '$tc_id' points at '$tc_path' which does not exist — every automated TC must land an executable file (standards §2.5 stage 7)"
      elif ! grep -qE 'describe\(|\bit\(|\btest\(|expect\(|assert|def test_|@Test' "$tc_path" 2>/dev/null; then
        e113="'$tc_id' landing '$tc_path' carries no recognizable test assertion marker"
      fi
      [[ -z "$e113" ]] \
        || gate_soft GATE-E113 "$e113 (v3.71.0; escape review: 人工-typed rows are skipped)"
    done < <(sed -n '/^## TC 落点清单/,/^## /p' "$f" | grep -E '^[[:space:]]*-[[:space:]]*TC-')
  elif [[ "$req" == "1" ]]; then
    stage_gate_fail "G-测试门 (testplan)" \
      "$f lacks the 「TC 落点清单」 section" \
      "04 用例矩阵 (TC-xxx + 覆盖维度) plus a TC 落点清单 (every automated TC → real executable test file); then agent-gate --stage testplan"
  else
    echo "agent-gate: TC landing soft warning: $f has no 「TC 落点清单」 section (legacy shape passes unblocked; new changes must land TC→file mappings, REQ-1091, v3.71.0)" >&2
  fi
}
req_seq_gaps() { # <file> <prefix> -> gap count inside the file's own min..max
  # Definition-form rows only (G2 audit audit-docs-consistency.sh DEF_RE, same
  # rule and rationale: prose references must not inflate the numbering set).
  local re nums
  re=$(printf '^#{1,6}[[:space:]]*%s-[0-9]+|^\\|[[:space:]]*`?%s-[0-9]+`?[[:space:]]*\\||^-[[:space:]]*`?%s-[0-9]+' "$2" "$2" "$2")
  nums=$(grep -ohE "$re" "$1" 2>/dev/null \
    | grep -oE '[0-9]+' | awk '{printf "%d\n", $1}' | sort -n | uniq || true)
  [[ -z "$nums" ]] && { printf 0; return; }
  printf '%s\n' "$nums" \
    | awk -v mn="$(printf '%s\n' "$nums" | head -1)" -v mx="$(printf '%s\n' "$nums" | tail -1)" \
      '{a[$1+0]=1} END{n=0; for(i=mn;i<=mx;i++) if(!(i in a)) n++; print n}'
}
entry_gate_docs_present() { # <id> — narrowed begin face (v3.89.0, DES-1960)
  # One die site per code: the entry subset is the SAME loop and the
  # SAME content checks as the legacy full gate, just scoped to three docs.
  required_docs_present "$1" entry
}
# v3.91.5 (2026-10-27 user directive): stage delivery, not post-hoc backfill.
# A stage gate may only open when the PREVIOUS stage's deliverables are actually
# on disk — including the RTVM row it owes. Placeholder shapes (<REQ-xxx>) do
# not count; only numbered ids do.
rtvm_has() { # <file> <REQ|DES|T|TC> -> 0 when a numbered id exists (rtvm.json preferred)
  local f="$1" dim="$2" rj="$(dirname "$1")/rtvm.json" src
  if [[ -s "$rj" ]] && command -v rtvm_json_has >/dev/null 2>&1; then rtvm_json_has "$rj" "$dim"; return $?; fi
  [[ -s "$f" ]] || return 1
  # v5.1.0 (CHG-179): a v5 brief merges 01-spec + 01.5, so its §3 需求表 would satisfy
  # every dimension from the whole file — v5 reads ONLY the RTVM section (legacy whole-file).
  src=$(cat "$f" 2>/dev/null || true)
  [[ "${f##*/}" == "01-brief.md" ]] && src=$(awk '/^#+[[:space:]]*需求追溯/{f=1;next} f&&/^#+[[:space:]]/{exit} f{print}' "$f" 2>/dev/null || true)
  case "$dim" in
    REQ) grep -qE '(^|[|`[:space:]])`?REQ-[0-9]+' <<< "$src" ;;
    DES) grep -qE '(^|[|`[:space:]])`?DES-[0-9]+' <<< "$src" ;;
    T)   grep -qE '(^|[|`[:space:]])`?T-[0-9]+([^A-Za-z0-9]|$)' <<< "$src" ;;
    TC)  grep -qE '(^|[|`[:space:]])`?TC-[0-9]+' <<< "$src" ;;
    *) return 0 ;;
  esac
}
# v3.91.6 (CHG-127, user directive 2026-10-27): every artifact declares BOTH its
# delivery trigger (when it is produced + which stage consumes it) and its
# background input (which upstream artifact + business/requirement context was
# actually read before the stage started). PMP chain rule — the next stage's
# input IS the previous stage's output — is enforced here, not narrated.
marker_text() { # <file> <label> -> the marker line's payload (empty when absent)
  # Use `(：|:)` alternation, never a multibyte bracket class — the latter
  # silently fails under LANG=C (regression-pinned).
  sed -nE "s/^[[:space:]]*>?[[:space:]]*([-*][[:space:]]*)?${2}(：|:)[[:space:]]*(.*)$/\\3/p" "$1" 2>/dev/null | head -1
}
delivery_markers_ok() { # <file> -> 0 when 交付触发点 + 背景输入 both carry real text
  local f="$1" t b
  [[ -s "$f" ]] || return 1
  t=$(marker_text "$f" "交付触发点")
  b=$(marker_text "$f" "背景输入")
  [[ -n "$t" && -n "$b" ]] || return 1
  # Placeholders are NOT declarations: scaffold text and hand-written TODO
  # shapes must be filled before the stage gate opens.
  if grep -qE 'FILL|待填|<[^>]*>' <<< "$t"$'\n'"$b"; then return 1; fi
  return 0
}
marker_cites() { # <file> <upstream-anchor ERE> -> 0 when 背景输入 names that input
  grep -qE "$2" <(marker_text "$1" "背景输入")
}
stage_gate_check() { # <spec|design|testplan> — active-change scoped, disk anchors only
  local stage="$1" id d gaps
  id=$(active_change)
  d=$(change_dir "$id")
  case "$stage" in
    spec)
      [[ -s "$(dp "$d" 01-spec.md)" ]] \
        || stage_gate_fail "G-规格门 (spec)" "docs/changes/$id/$(basename "$(dp "$d" 01-spec.md)") missing" "the 01-spec REQ table (REQ-xxx rows)"
      grep -qE "REQ-[0-9]+" "$(dp "$d" 01-spec.md)" \
        || stage_gate_fail "G-规格门 (spec)" "01-spec has no REQ- anchors (E06 anchor)" "the 01-spec REQ table (REQ-xxx rows)"
      gaps=$(req_seq_gaps "$(dp "$d" 01-spec.md)" REQ)
      [[ "$gaps" == 0 ]] \
        || stage_gate_fail "G-规格门 (spec)" "REQ numbering has $gaps gap(s) inside the file's own min..max range" "continuous REQ rows in 01-spec (no gaps, standards §1.2)"
      delivery_markers_ok "$(dp "$d" 01-spec.md)" \
        || stage_gate_fail "G-规格门 (spec)" "01-spec has no 交付触发点/背景输入 declaration (PMP input contract)" "two header lines: '> 交付触发点：…；下游输入：…' and '> 背景输入：…（P01/P12/业务）'"
      marker_cites "$(dp "$d" 01-spec.md)" 'P01|P12|业务' \
        || stage_gate_fail "G-规格门 (spec)" "01-spec 背景输入 names no business/requirement context" "a 背景输入 line citing P01 需求册 / P12 产品上下文 / 业务背景"
      ;;
    design)
      # v3.91.5: design may not start before the REQUIREMENTS are on disk and
      # their RTVM row is backfilled (no "design first, write REQ later").
      [[ -s "$(dp "$d" 01-spec.md)" ]] && grep -qE "REQ-[0-9]+" "$(dp "$d" 01-spec.md)" \
        || stage_gate_fail "G-设计门 (design)" "$(basename "$(dp "$d" 01-spec.md)") missing/empty or carries no REQ- numbering — requirements must exist before design" "01-spec REQ rows written at the spec stage"
      rtvm_has "$(dp "$d" 01.5-rtvm-matrix.md)" REQ \
        || stage_gate_fail "G-设计门 (design)" "$(basename "$(dp "$d" 01.5-rtvm-matrix.md)") missing or has no REQ row — backfill the RTVM at spec delivery, not at the end" "01.5 row carrying REQ-xxx, filled when the spec stage closed"
      [[ -s "$(dp "$d" 02-code-impact-analysis.md)" && -s "$(dp "$d" 03-modification-plan.md)" ]] \
        || stage_gate_fail "G-设计门 (design)" "$(basename "$(dp "$d" 02-code-impact-analysis.md)") / $(basename "$(dp "$d" 03-modification-plan.md)") missing or empty" "02 (业务影响/风险/回滚策略) + 03 (选型比较 + 既有范式关系)"
      [[ -s "$(dp "$d" 03.5-tasks.md)" ]] \
        || stage_gate_fail "G-设计门 (design)" "docs/changes/$id/$(basename "$(dp "$d" 03.5-tasks.md)") missing or empty" "03.5 task breakdown (dependencies + milestones)"
      grep -qE "^(#{1,6}[[:space:]].*业务影响|\|.*业务影响|[[:space:]]*[-*][[:space:]]+\*\*业务影响)" "$(dp "$d" 02-code-impact-analysis.md)" \
        || stage_gate_fail "G-设计门 (design)" "02 missing business-impact (业务影响) section" "the 02 三维影响 sections (业务影响/风险/回滚策略)"
      grep -qE "^(#{1,6}[[:space:]].*风险|\|.*风险|[[:space:]]*[-*][[:space:]]+\*\*风险)" "$(dp "$d" 02-code-impact-analysis.md)" \
        || stage_gate_fail "G-设计门 (design)" "02 missing risk (风险) section" "the 02 三维影响 sections (业务影响/风险/回滚策略)"
      grep -qE "^(#{1,6}[[:space:]].*回滚策略|\|.*回滚策略|[[:space:]]*[-*][[:space:]]+\*\*回滚策略)" "$(dp "$d" 02-code-impact-analysis.md)" \
        || stage_gate_fail "G-设计门 (design)" "02 missing rollback (回滚策略) section" "the 02 三维影响 sections (业务影响/风险/回滚策略)"
      grep -qE "备选|选型" "$(dp "$d" 03-modification-plan.md)" \
        || stage_gate_fail "G-设计门 (design)" "03 has no option-comparison (备选/选型) content" "the 03 选型比较 section (≥2 candidates)"
      grep -q "既有范式关系" <(sed 's/<!--[^>]*-->//g' "$(dp "$d" 03-modification-plan.md)" 2>/dev/null) \
        || stage_gate_fail "G-设计门 (design)" "03 missing 既有范式关系 section or declaration" "the 03 既有范式关系 section (E122 anchor)"
      # v3.91.6: the design artifacts must prove they were fed by the spec stage.
      for f in 01.5-rtvm-matrix.md 02-code-impact-analysis.md 03-modification-plan.md 03.5-tasks.md; do
        delivery_markers_ok "$(dp "$d" "$f")" \
          || stage_gate_fail "G-设计门 (design)" "$(basename "$(dp "$d" "$f")") lacks 交付触发点/背景输入 (PMP input contract)" "the two header lines on $(basename "$(dp "$d" "$f")") (交付触发点 + 背景输入)"
      done
      for f in 02-code-impact-analysis.md 03-modification-plan.md 03.5-tasks.md; do
        marker_cites "$(dp "$d" "$f")" '01-spec|REQ-[0-9]' \
          || stage_gate_fail "G-设计门 (design)" "$(basename "$(dp "$d" "$f")") 背景输入 does not cite the spec-stage output" "a 背景输入 line citing 01-spec / REQ-xxx"
      done
      marker_cites "$(dp "$d" 01.5-rtvm-matrix.md)" 'P01|01-spec|REQ-[0-9]' \
        || stage_gate_fail "G-设计门 (design)" "01.5 背景输入 does not cite the requirement baseline" "a 背景输入 line citing P01 / 01-spec / REQ-xxx"
      ;;
    testplan)
      # v3.91.5: the test plan may not start before design + tasks are delivered,
      # and their RTVM dimensions (DES/T) are already backfilled.
      [[ -s "$(dp "$d" 02-code-impact-analysis.md)" && -s "$(dp "$d" 03-modification-plan.md)" && -s "$(dp "$d" 03.5-tasks.md)" ]] \
        || stage_gate_fail "G-测试门 (testplan)" "02/03/03.5 missing or empty — the design stage was not delivered" "02 + 03 + 03.5 filled before the test plan"
      rtvm_has "$(dp "$d" 01.5-rtvm-matrix.md)" DES \
        || stage_gate_fail "G-测试门 (testplan)" "01.5 has no DES row — design was not backfilled to the RTVM" "01.5 DES-xxx row filled at design delivery"
      rtvm_has "$(dp "$d" 01.5-rtvm-matrix.md)" T \
        || stage_gate_fail "G-测试门 (testplan)" "01.5 has no TASK (T-xxx) row — tasks were not backfilled to the RTVM" "01.5 T-xxx row filled at task delivery"
      [[ -s "$(dp "$d" 04-test-scripts.md)" ]] \
        || stage_gate_fail "G-测试门 (testplan)" "docs/changes/$id/$(basename "$(dp "$d" 04-test-scripts.md)") missing" "04 用例矩阵 (TC-xxx + 覆盖维度) + TC 落点清单"
      grep -qE "TC-[0-9]+" "$(dp "$d" 04-test-scripts.md)" \
        || stage_gate_fail "G-测试门 (testplan)" "04 has no TC- numbering" "04 用例矩阵 (TC-xxx rows)"
      grep -q "覆盖维度" "$(dp "$d" 04-test-scripts.md)" \
        || stage_gate_fail "G-测试门 (testplan)" "04 has no coverage-dimension (覆盖维度) column" "04 用例矩阵 with a 覆盖维度 column"
      tc_landing_check "$(dp "$d" 04-test-scripts.md)" 1
      # v3.91.6: the test plan must cite the design/task deliverables it consumed,
      # and the upstream artifacts must already carry their own declarations.
      for f in 02-code-impact-analysis.md 03-modification-plan.md 03.5-tasks.md 04-test-scripts.md; do
        delivery_markers_ok "$(dp "$d" "$f")" \
          || stage_gate_fail "G-测试门 (testplan)" "$(basename "$(dp "$d" "$f")") lacks 交付触发点/背景输入 (PMP input contract)" "the two header lines on $(basename "$(dp "$d" "$f")") (交付触发点 + 背景输入)"
      done
      marker_cites "$(dp "$d" 04-test-scripts.md)" '02|03|DES-[0-9]|REQ-[0-9]' \
        || stage_gate_fail "G-测试门 (testplan)" "04 背景输入 does not cite the design-stage output" "a 背景输入 line citing 02 / 03 / DES-xxx / REQ-xxx"
      ;;
    *) unknown_stage "$stage" ;;
  esac
  record_stage_receipt "$id" "$stage"
  echo "agent-gate: stage gate $stage green ($id)"
}
# v3.68.0 (CHG-043): G13/G14 stop lane — the delivery backstop for the
# reference-corruption incident class (all downstream checks validated against
# a lossy transcription; nobody compared back to the approved origin artifact):
# declared-missing behaviors (E101), three-way reconciliation orphans (E102),
# demo-script replay evidence (E103), per-UJ runtime evidence (E104), review
# journey evidence (E107), waiver transitivity (E108). Prints upstream-error
# counters on success (all-zero is a danger signal — playbook stage 8).
# v3.71.0 (CHG-046, REQ-1090): stop-lane shift enforcement — closes the GATE-E89
# blind spot (E89 fires only at begin; same-change long sessions never re-run
# begin). v3.91.7 (CHG-127): extracted into a single function so `--stage shift`
# (pre-push) reuses the SAME die site — push no longer bypasses handoff.
shift_gate_check() { # <change-id> — E112 single die site
  local id="$1" d lastd lc l_started l_delivered ch
  d=$(change_dir "$id")
  lastd="$repo_root/.agent-state/last-delivery.json"
  [[ -s "$lastd" && ! -s "$d/handoff.md" ]] || return 0
  ch=$(dp "$d" 09-changelog.md)
  grep -qE '^[[:space:]]*-[[:space:]]*\*\*换挡声明\*\*(：|:).+' "$ch" 2>/dev/null && return 0
  [[ "${AGENT_GUARD_ALLOW_NO_SHIFT:-}" == "1" ]] && return 0
  [[ -s "$repo_root/.agent-state/session-started.json" ]] || return 0
  lc=$(sed -n 's/.*"change"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$lastd" | head -1)
  [[ "$lc" == "$id" ]] || return 0
  l_started=$(sed -n 's/.*"started_at"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$repo_root/.agent-state/session-started.json" | head -1)
  l_delivered=$(sed -n 's/.*"delivered_at"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$lastd" | head -1)
  [[ -n "$l_started" && -n "$l_delivered" ]] || return 0
  [[ "$l_delivered" > "$l_started" ]] || return 0
  gate_soft GATE-E112 "change $id was delivered earlier in this session but has neither handoff.md nor a 09 「换挡声明」 line — shift the session (write handoff), record the declaration, or set AGENT_GUARD_ALLOW_NO_SHIFT=1 with the justification in 09 (standards §2.9.6, v3.71.0)"
}
_hol_no_comments() { # <file> -> stdout without HTML comments (single/multi-line)
  [[ -f "$1" ]] || return 0
  awk '{ l=$0; while(1){ if(c){p=index(l,"-->"); if(!p){l="";break}; l=substr(l,p+3); c=0} p=index(l,"<!--"); if(!p) break; q=index(substr(l,p+4),"-->"); if(q) l=substr(l,1,p-1) substr(l,p+4+q+2); else {l=substr(l,1,p-1); c=1; break} } print l }' "$1" 2>/dev/null
}
is_l1_spec_delta() { # <dir> <id> -> 0 when L0/L1 lightweight spec-delta 3-artifact mode
  local d="$1" id="$2" rec rk
  [[ -s "$d/spec-delta.md" && ! -f "$d/01-spec.md" ]] || return 1
  rec=$(gov_record "$d/00-governance.json" "$id" 2>/dev/null || true)
  rk=$(json_field "$rec" risk_level 2>/dev/null || true)
  [[ "$rk" == "L0" || "$rk" == "L1" ]]
}
validate_l1_spec_delta() { # <spec-delta.md>
  local f="$1"
  [[ -s "$f" ]] || die_e03 "missing required artifact: $f"
  ! grep -q '^<!-- TEMPLATE-MARKER' "$f" 2>/dev/null || die_e06 "$f still contains TEMPLATE-MARKER"
  grep -q "目标" "$f" 2>/dev/null || die_e04 "$f missing 目标 section (L1 spec-delta)"
  grep -q "验证" "$f" 2>/dev/null || die_e05 "$f missing 验证 section (L1 spec-delta)"
}
holistic_gate_check() { # <id> — Batch G (v4.17.0): arm the cold verifier only for >=4.17.0 changes or explicit G-blocks
  local id="$1" d rec risk sv _act=0 _explicit=0
  d=$(change_dir "$id")
  is_l1_spec_delta "$d" "$id" && return 0
  rec=$(gov_record "$d/00-governance.json" "$id" 2>/dev/null || true)
  risk=$(json_field "$rec" risk_level 2>/dev/null || echo L1)
  sv=$(json_field "$rec" standards_version_at_begin 2>/dev/null || true)
  if [[ "$sv" =~ ^([0-9]+)\.([0-9]+)\. ]]; then
    if [[ "${BASH_REMATCH[1]}" -gt 4 ]] || [[ "${BASH_REMATCH[1]}" -eq 4 && "${BASH_REMATCH[2]}" -ge 17 ]]; then _act=1; fi
  fi
  if [[ "$sv" == "0.0.0" ]]; then _act=1; fi   # sentinel for "version undeterminable": arm the cold verifier (fail-closed); an EMPTY anchor stays a legacy exemption
  if ls "$d"/handoffs/stage-*.brief.md >/dev/null 2>&1 \
     || _hol_no_comments "$(dp "$d" 07-review-report.md)" | grep -E '锚定评分卡|dispatch_id[:：][[:space:]]*[A-Za-z0-9._-]+' >/dev/null 2>&1 \
     || _hol_no_comments "$(dp "$d" 02-code-impact-analysis.md)" | grep -E 'affected_files:' >/dev/null 2>&1; then
    _explicit=1
  fi
  [[ "$_act" -eq 1 || "$_explicit" -eq 1 ]] || return 0
  load_gate_cold
  _cold_holistic_verify "$d" "$id" "${risk:-L1}" "$_act"
}
validate_dimensional_stop() { # <change-dir>
  local d="$1" spec oa cc inv ids cov orph uj res05 res07 led row jsec="" bhv="" n_bhv="" n_wv=""
  spec=$(dp "$d" 01-spec.md); res05=$(dp "$d" 05-test-results.md); res07=$(dp "$d" 07-review-report.md)
  [[ -s "$spec" ]] || return 0
  oa=$(spec_decl "$spec" "origin_artifact")
  cc=$(spec_decl "$spec" "chain_change")
  if [[ -n "$oa" ]]; then
    inv="$d/behavior-inventory.json"
    if [[ ! -s "$inv" ]]; then
      # E99 single die point lives in the begin lane (validate_dimensional_active,
      # dispatched right after this at staged/stop/ci) — keep the skip visible.
      echo "agent-gate: G13/G14 stop lane skipped — behavior-inventory.json missing (E99 reported by the begin lane)" >&2
      return 0
    fi
    if grep -qE '"status": *"missing"' "$inv"; then
      gate_soft GATE-E101 "behavior inventory contains 遗漏 (missing) entries — close them or waive explicitly via the 拆除/豁免登记簿; stopping (standards §2.5 stage 2, v3.68.0)"
    fi
    ids=$(grep -oE '"id": *"BHV-[0-9]+"' "$inv" 2>/dev/null | grep -oE 'BHV-[0-9]+' | sort -u || true)
    n_bhv=""
    if [[ -n "$ids" ]]; then
      n_bhv=$(printf '%s\n' "$ids" | grep -c . || true)
      cov=$(cat "$d"/*.md 2>/dev/null | grep -oE 'BHV-[0-9]+' | sort -u || true)
      orph=$(comm -23 <(printf '%s\n' "$ids") <(printf '%s\n' "$cov") 2>/dev/null | tr '\n' ' ' || true)
      if [[ -n "$(printf '%s' "$orph" | tr -d '[:space:]')" ]]; then
        gate_soft GATE-E102 "orphan behavior(s) never referenced by any change artifact nor waived: $orph (three-way reconciliation 清单↔事件链↔登记簿, standards §2.5 stage 2, v3.68.0)"
      fi
    fi
    case "$(spec_decl "$spec" "demo_script")" in [1-9]*)
      grep -q "REPLAY:" "$res05" 2>/dev/null \
        || gate_soft GATE-E103 "demo_script declared but 05 lacks per-sentence REPLAY: runtime evidence — the approver already wrote the correct answers into the artifact (standards §2.5 stage 7, v3.68.0)" ;;
    esac
    n_wv=$(grep -cE '"status": *"waived"' "$inv" 2>/dev/null || true)
  fi
  if ui_change_true "$spec"; then
    ujs=$(grep -oE 'UJ-[0-9]+' "$spec" 2>/dev/null | sort -u || true)
    while IFS= read -r uj; do
      [[ -n "$uj" ]] || continue
      local e104_msg="" _kv_e104=""
      _kv_e104=$(grep -E "uj_evidence:.*${uj}([^0-9A-Za-z]|$)" "$res05" 2>/dev/null | head -n 1 || true)
      if [[ -n "$_kv_e104" ]]; then
        if grep -qE 'kind=(db|response_body|snapshot|click_chain|screenshot|geometry|DB|响应体|快照|点击链路|截图|几何断言)' <<< "$_kv_e104"; then
          e104_msg=""
        elif grep -qiE 'kind=http' <<< "$_kv_e104" && grep -qE 'latency=[0-9]+(\.[0-9]+)?(ms|s)|timeout=[0-9]+' <<< "$_kv_e104"; then
          e104_msg=""
        else
          e104_msg="05 structured uj_evidence for $uj lacks kind=(response_body|screenshot|db|...) or latency=<N>ms (standards §0.6/§2.5 stage 7, v4.7.0)"
        fi
      elif ! grep -E "$uj.*(HTTP|DB|响应体|快照|点击链路|截图|几何断言)" "$res05" >/dev/null 2>&1; then
        e104_msg="05 lacks runtime evidence row for $uj (HTTP/响应体/DB/快照/点击链路/截图/几何断言 + timestamp, grep-verifiable) — incident-hardened delivery gate (standards §2.5 stage 7, v3.68.0/v3.99.1)"
      elif ! grep -E "$uj.*(DB|响应体|快照|点击链路|截图|几何断言)" "$res05" >/dev/null 2>&1 \
        && ! grep -E "$uj.*([^A-Za-z0-9_][0-9]+(\.[0-9]+)?(ms|s)([^A-Za-z0-9_]|$)|(耗时|max-time)(:|：|=|[[:space:]])*[0-9]+)" "$res05" >/dev/null 2>&1; then
        # v4.5.0/v4.5.1 (CHG-149/150, REQ-1388/1402): bare HTTP 200 masks 90s+ hung/empty pages —
        # a UJ row matching HTTP must also carry body/DOM/interaction evidence
        # (DB/响应体/快照/点击链路/截图/几何断言) or an explicit numeric latency/timeout measure.
        e104_msg="05 runtime evidence for $uj relies on bare HTTP without body/DOM/click-chain/screenshot or latency measure — HTTP 200 alone cannot prove availability (standards §0.6/§2.5 stage 7, v4.5.0)"
      fi
      [[ -z "$e104_msg" ]] || die_e104 "$e104_msg"
    done <<EOF
$ujs
EOF
    # v4.5.0 (CHG-149, REQ-1385): GATE-E161 outbound exit inventory (conditional
    # on section presence so legacy fixtures stay green; once present, every row
    # must bind to UJ-xxx / 豁免 / 降级 without placeholders).
    local osec="" e161_msg="" _kv_o=""
    osec=$(awk '/^##+ .*出站出口/{f=1;next} f && /^## /{exit} f{print}' "$spec" 2>/dev/null \
      | sed 's/<!--[^>]*-->//g' || true)
    if [[ -n "$osec" ]]; then
      _kv_o=$(kv_field "$osec" "outbound_exits")
      if grep -qE '(FILL|待填|<[^>]+>)' <<< "$osec"; then
        e161_msg="01-spec 「出站出口」 section still contains placeholders (<...>/FILL/待填) — enumerate every clickable outbound target (standards §0.6/§2.5 stage 1, v4.5.0)"
      elif [[ -n "$_kv_o" ]]; then
        grep -qE '(^none$|UJ-[0-9]+|waived|degraded|豁免|降级|未命中)' <<< "$_kv_o" \
          || e161_msg="01-spec structured outbound_exits lacks UJ-xxx / waived / degraded / none (standards §0.6/§2.5 stage 1, v4.7.0)"
      elif ! grep -qE '(UJ-[0-9]+|豁免|降级|未命中)' <<< "$osec"; then
        e161_msg="01-spec 「出站出口」 section lacks UJ-xxx / 豁免 / 降级 verdicts — outbound links/cards must enter UJ or be explicitly waived/degraded (standards §0.6/§2.5 stage 1, v4.5.0)"
      fi
      [[ -z "$e161_msg" ]] || die "GATE-E161: $e161_msg"
    fi
    # v4.5.0 (CHG-149, REQ-1386): GATE-E162 entry-owns-exit delivery completeness —
    # forbid marking 已交付 while an exposed downstream page is hung/unreachable
    # or deferred via 挂接待其 owner without entry degradation or blocking status.
    local c09; c09=$(dp "$d" 09-changelog.md)
    if [[ -s "$c09" ]]; then
      local _c09_t="" _e162_all="" _deliv_kv="" _down_kv="" _deg_kv=""
      _c09_t=$(cat "$c09" 2>/dev/null || true)
      _deliv_kv=$(kv_field "$_c09_t" "delivery_status")
      if [[ "$_deliv_kv" == "delivered" ]] || grep -q '已交付' "$c09" 2>/dev/null; then
        _e162_all=$(cat "$res05" "$res07" "$c09" 2>/dev/null || true)
        _down_kv=$(kv_field "$_e162_all" "downstream_status")
        _deg_kv=$(kv_field "$_c09_t" "entry_degraded")
        if { [[ "$_down_kv" =~ ^(hung|unreachable|deferred_to_owner)$ ]] || grep -qE '下游挂起|下游不可达|挂接待其 ?owner' "$res05" "$res07" "$c09" 2>/dev/null; } \
          && [[ ! "$_deg_kv" =~ ^(true|yes|hidden|disabled)$ ]] \
          && [[ "$_deliv_kv" != "blocked" && "$_deliv_kv" != "partial" ]] \
          && ! grep -qE '已降级|已隐藏|已置灰|部分完成|阻塞' "$c09" 2>/dev/null; then
          die "GATE-E162: 09 declares 已交付 while an exposed downstream target is hung/unreachable or deferred via 挂接待其 owner without entry degradation (已降级/已隐藏/已置灰) or status 阻塞/部分完成 (standards §0.6/§2.5 stage 9, v4.5.0)"
        fi
      fi
    fi
    e107=""
    [[ -s "$res07" ]] || e107="ui_change declared but 07-review-report.md missing"
    if [[ -z "$e107" ]]; then
      grep -q "运行时走查" "$res07" \
        || e107="07 lacks 「运行时走查」 journey-evidence section — 走查证据须评审会话自产，结论所见即所评；document-level walkthrough alone is not availability acceptance"
    fi
    if [[ -z "$e107" ]]; then
      grep -qE 'ses-[a-z0-9-]+|task-[a-z0-9-]+' "$res07" \
        || e107="07 运行时走查 lacks a traceable ses-/task- id"
    fi
    if [[ -z "$e107" ]]; then
      # v3.99.1: section-scoped read (whole-file grep would false-green on an
      # unrelated 07 section mentioning 截图). awk slices the 运行时走查 section;
      # herestring greps avoid the pipefail/SIGPIPE false-red (CHG-127 lesson).
      local _kv_self="" _kv_miss="" _kv_vpack="" _kv_gap="" _kv_verd=""
      jsec=$(awk '/^## .*运行时走查/{f=1;next} f && /^## /{exit} f{print}' "$res07" 2>/dev/null)
      _kv_self=$(kv_field "$jsec" "self_evidence")
      _kv_miss=$(kv_field "$jsec" "tool_surface_missing")
      _kv_vpack=$(kv_field "$jsec" "visual_pack")
      [[ "$_kv_self" =~ ^(screenshot|browser|visual_pack)$ ]] \
        || { [[ "$_kv_miss" == "true" && -n "$_kv_vpack" && "$_kv_vpack" != "none" ]]; } \
        || grep -qE '截图|浏览器|视觉证据包' <<< "$jsec" \
        || { grep -q '工具面缺失' <<< "$jsec" && grep -q '视觉证据包' <<< "$jsec"; } \
        || e107="07 「运行时走查」节内 lacks a self-produced evidence marker (截图/浏览器), and no 工具面缺失声明+视觉证据包补偿 pair — 走查证据须评审会话自产 (session-produced), 结论所见即所评 (standards §2.5 stage 8, v3.99.1)"
      # v4.5.0 (CHG-149, REQ-1387): compensation coverage reconciliation — when
      # 工具面缺失 compensation reports a non-empty uncovered gap, 07 must not
      # conclude bare PASS/通过 (must be 有条件通过/CONDITIONAL/退回).
      _kv_gap=$(kv_field "$jsec" "compensation_uncovered_gap")
      if [[ -z "$e107" ]] && { [[ "$_kv_miss" == "true" ]] || grep -q '工具面缺失' <<< "$jsec"; } \
        && { [[ "$_kv_gap" =~ ^(non_empty|non-empty|open|pending)$ ]] || grep -qE '未覆盖差集.*(非空|待补|未覆盖)|差集非空' <<< "$jsec"; }; then
        local csec=""
        csec=$(awk '/^## .*评审结论/{f=1;next} f && /^## /{exit} f{print}' "$res07" 2>/dev/null || true)
        _kv_verd=$(kv_field "$csec" "review_verdict")
        if [[ "$_kv_verd" == "pass" || "$_kv_verd" == "approved" ]] \
          || { [[ "$_kv_verd" != "conditional" && "$_kv_verd" != "rejected" ]] && grep -qE '通过|PASS' <<< "$csec" && ! grep -qE '有条件通过|CONDITIONAL|退回' <<< "$csec"; }; then
          e107="07 「运行时走查」工具面缺失补偿存在未覆盖差集非空，但评审结论仍给 通过/PASS — 差集非空最高仅可给 有条件通过（待补测）或 退回 (standards §0.6/§2.5 stage 8, v4.5.0)"
        fi
      fi
    fi
    [[ -z "$e107" ]] \
      || die "GATE-E107: $e107 (standards §2.5 stage 8, v3.68.0/v3.99.1)"
    # v3.71.0 (CHG-046, REQ-1087): restoration-assertion gate — the E92–E98/E104
    # family checks artifact EXISTENCE only (external-project retro: five review rounds
    # all returned "build+unit green ≠ done"); the restoration bar must be
    # machine-checkable. 05 carries 「还原度断言」: either a waiver declaration
    # or a pointer to a real test file (exists + a test-assertion marker).
    local ra ra_file e110=""
    ra=$(grep -E '^[[:space:]]*-[[:space:]]*\*\*还原度断言\*\*(：|:)' "$res05" 2>/dev/null | head -1 || true)
    if [[ -z "$ra" ]]; then
      e110="05 lacks a 「还原度断言」 line — ui_change restoration must be machine-checkable (an assertion test file: section-order/placeholder/section-header DOM assertions) or explicitly waived: 「还原度断言」：未命中，不适用（理由）"
    elif ! grep -q '未命中，不适用' <<< "$ra"; then
      # BSD sed C-locale mangling lesson: multibyte negated classes capture
      # wrong spans — extract with bash parameter expansion (byte-safe).
      ra_file="${ra#*：}"; [[ "$ra_file" == "$ra" ]] && ra_file="${ra#*:}"
      ra_file="${ra_file%%（*}"; ra_file="${ra_file%%(*}"
      ra_file="$(printf '%s' "$ra_file" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
      if [[ -z "$ra_file" || ! -f "$ra_file" ]]; then
        e110="the 05 还原度断言 line points at '$ra_file' which does not exist — name the real assertion test file"
      elif ! grep -qE 'describe\(|\bit\(|\btest\(|expect\(|assert|def test_|@Test' "$ra_file" 2>/dev/null; then
        e110="$ra_file carries no recognizable test assertion marker — a plan document is not a test"
      fi
    fi
    [[ -z "$e110" ]] \
      || gate_soft GATE-E110 "$e110 (standards §2.5 stage 7, v3.71.0)"
    ui_baseline_gate_check "$d" "$spec" "$res05" "$res07"
  fi
  # v3.71.0 (CHG-046, REQ-1090): stop-lane shift enforcement — extracted to
  # shift_gate_check so `--stage shift` (pre-push) shares the same E112 die site.
  local _sg_id
  _sg_id=$(active_change_quiet)
  [[ -n "$_sg_id" ]] || _sg_id=$(basename "$d")
  shift_gate_check "$_sg_id"
  # v3.71.0 (CHG-046, REQ-1091): TC-landing gate — blocks "test planning posing
  # as tests" (external-project retro: 04 promised ~25 test files, zero materialized).
  # v3.89.0 (CHG-117, DES-1960): the row-level scan moved into tc_landing_check
  # so the testplan stage gate reuses the SAME die site (E113 single-source).
  # 「人工」-typed entries are skipped (manual walkthroughs have no executable
  # file); automated entries must point at an existing file carrying a
  # test-assertion marker.
  tc_landing_check "$(dp "$d" 04-test-scripts.md)" 0
  # G14d waiver transitivity (v3.70.0，CHG-045 收窄)：①「行为豁免」表行只允许出现在
  # 01-spec「拆除/豁免登记簿」节内——节外豁免行直接 E108（堵"节外豁免行躲检"）；
  # ②触真实业务链的节内豁免行须行内同时含 00.5 引用与「确认」——静默扩大豁免范围
  # 是本门禁族要杀的语义漂移失效形态。单一 die 点（码唯一性）。
  e108=""
  led=$(awk '/^#{1,6} /{f=($0 ~ /拆除\/豁免登记簿/); next} f' "$spec")
  if grep -qE '^\|.*行为豁免' <(awk '/^#{1,6} /{f=($0 ~ /拆除\/豁免登记簿/); next} !f' "$spec"); then
    e108="「行为豁免」表行出现在拆除/豁免登记簿节之外 — waiver rows are only legal inside the ledger section (v3.70.0 CHG-045 收窄)"
  elif [[ -n "$led" ]]; then
    while IFS= read -r row; do
      case "$row" in *行为豁免*) ;; *) continue ;; esac
      bhv=$(printf '%s' "$row" | grep -oE 'BHV-[0-9]+' | head -1 || true)
      [[ -n "$bhv" ]] || continue
      # chain behavior = referenced anywhere in 01-spec OUTSIDE the ledger section
      if grep -q "$bhv" <(awk '/^#{1,6} /{f=($0 ~ /拆除\/豁免登记簿/); next} !f' "$spec"); then
        if ! { grep -q '00\.5' <<< "$row" && grep -q '确认' <<< "$row"; }; then
          e108="行为豁免 $bhv touches a real business chain but carries no inline 00.5 追加沟通轮确认 reference — waivers must not transit (豁免演示数据≠豁免演示所走真实链路) (standards §2.5 stage 2, v3.68.0; narrowed v3.70.0)"
          break
        fi
      fi
    done <<EOF
$led
EOF
  fi
  [[ -z "$e108" ]] || die "GATE-E108: $e108"
  if [[ -n "$n_bhv" ]]; then
    echo "agent-gate: G13/G14 stop lane clean — behaviors=$n_bhv waived=${n_wv:-0} orphans=0 (upstream-error counters: record nonzero finds in 07; all-zero is a danger signal, playbook stage 8)"
  fi
  return 0
}
# v3.68.0 (CHG-043): resolve the active change and run the G13/G14 BEGIN lane
# at staged/stop as well — begin gates them before coding, this catches
# mid-flight anchor rot (prototype edited after extraction) at commit staging
# and re-verifies at delivery. Dormant without an active change.
validate_dimensional_active() {
  local af id d
  af=$(git rev-parse --git-path agent-governance/active-change 2>/dev/null || true)
  [[ -n "$af" && -s "$af" ]] || return 0
  id=$(tr -d '[:space:]' < "$af" 2>/dev/null || true)
  [[ -n "$id" ]] || return 0
  d=$(change_dir "$id" 2>/dev/null || true)
  [[ -n "$d" && -d "$d" ]] || return 0
  validate_dimensional_begin "$d"
}
# v3.55.0 (CHG-068): communication-first gate semantics, single source —
# shared by validate_artifact_content (GATE-E83 die) and the check-confirm
# subcommand (exit-code protocol). Sets CONFIRM_REASON ("" = confirmed).
confirmation_gate_reason() { # <id> <dir>
  local id="$1"
  local d="$2"
  CONFIRM_REASON=""
  local comm05="$d/00.5-communication.md" scope05; is_v5_core_layout "$d" && comm05="$d/01-brief.md"
  if [[ ! -s "$comm05" ]]; then
    CONFIRM_REASON="missing $comm05"
    return 0
  fi
  local intent_f; intent_f=$(dp "$d" 00-intent.md)
  if [[ -f "$intent_f" ]] && grep -qE "^##[[:space:]]+${id}([[:space:]]|\$)" "$intent_f" 2>/dev/null; then
    # batch member (§1.1): the shared 00.5 must carry THIS change's own anchor
    # section — a sibling's confirmation never counts (fail-closed). The
    # section runs to the NEXT SIBLING ANCHOR (not the next h2): member
    # sections legitimately contain h2 structural headings. Sibling ids come
    # from the authoritative roster (00-governance.json, v3.19 semantics).
    if grep -qE "^##[[:space:]]+${id}([[:space:]]|\$)" "$comm05"; then
      local others05
      # `|| true` inside the subshell: a single-member batch leaves grep -vx
      # with no output — with pipefail that would abort the whole script
      # (silent exit 1), the exact trap documented at the top of this file.
      others05=$( (change_ids_in_dir "$d" | grep -vx "$id" || true) | sort -u | tr '\n' '|')
      others05="${others05%|}"
      if [[ -n "$others05" ]]; then
        scope05=$(awk -v cur="^##[[:space:]]+${id}([[:space:]]|\$)" -v stop="^##[[:space:]]+(${others05})([[:space:]]|\$)" '$0 ~ cur {f=1; next} f && $0 ~ stop {f=0} f' "$comm05")
      else
        scope05=$(awk -v cur="^##[[:space:]]+${id}([[:space:]]|\$)" '$0 ~ cur {f=1; next} f' "$comm05")
      fi
    else
      # v3.61.1 (FU-916): message no longer presumes batch membership — this
      # branch fires whenever 00-intent carries the anchor, even for a
      # single-member/独立 directory; the roster-accurate wording lives in the
      # roster branch below.
      CONFIRM_REASON="$id declares a ## $id anchor in ${intent_f##*/} (batch-shaped) but its own ## $id anchor is missing in $comm05 — fail-closed: sibling/absent confirmations never count (§2.17.2d)"
      return 0
    fi
  else
    # v3.61.1 (CHG-078, FU-913 closure): member detection now follows the
    # authoritative roster (same source as GATE-E86) instead of the 00-intent
    # anchor scan — a multi-member batch member without its own 00.5 anchor
    # used to fall back to whole-file scope here (a sibling's confirmation
    # could satisfy this gate). Independent dirs / single-member batches keep
    # the whole-file fallback: the file IS this change's scope.
    local others05b
    others05b=$( (change_ids_in_dir "$d" | grep -vx "$id" || true) | sort -u | tr '\n' '|')
    others05b="${others05b%|}"
    if [[ -n "$others05b" ]] && grep -qE "^##[[:space:]]+${id}([[:space:]]|\$)" "$comm05"; then
      scope05=$(awk -v cur="^##[[:space:]]+${id}([[:space:]]|\$)" -v stop="^##[[:space:]]+(${others05b})([[:space:]]|\$)" '$0 ~ cur {f=1; next} f && $0 ~ stop {f=0} f' "$comm05")
    elif [[ -n "$others05b" ]]; then
      CONFIRM_REASON="batch member $id lacks its own ## $id anchor section in $comm05 (roster: {${others05b}}; fail-closed, aligned with GATE-E86, v3.61.1)"
      return 0
    else
      scope05=$(cat "$comm05")
    fi
  fi
  local rec05 risk05=""
  rec05=$(gov_record "$d/00-governance.json" "$id")
  [[ -n "$rec05" ]] && risk05=$(json_field "$rec05" risk_level)
  if grep -qE '^[[:space:]]*-[[:space:]]*\*\*沟通确认\*\*(：|:)[[:space:]]*未命中，不适用（.+）' <<< "$scope05"; then
    if [[ "$risk05" == "L0" ]]; then
      : # L0 lightweight single-line declaration satisfies the gate (§2.17.2d)
    else
      CONFIRM_REASON="L0-only single-line declaration found in $comm05 but risk_level is ${risk05:-unknown} — the lightweight channel is L0-exclusive (§2.17.2d)"
    fi
  elif ! grep -q "用户整体确认记录" <<< "$scope05"; then
    CONFIRM_REASON="missing 用户整体确认记录 section in $comm05"
  elif ! grep -qE '(确认状态|confirmation)[[:space:]]*(：|:)[[:space:]]*(已整体确认|confirmed)' <<< "$scope05"; then
    CONFIRM_REASON="no user-overall-confirmation marker under 用户整体确认记录 in $comm05"
  fi
  [[ -z "$CONFIRM_REASON" ]] || return 0
  # v3.60.0 (REQ-1009): five-element substance extension — a bare
  # confirmation marker on an otherwise hollow 00.5 must not pass (the
  # round-1 communication carries 需求理解/影响/风险/方案/测试思路 per
  # §2.17.2d). L0 single-line declaration stays exempt (checked above).
  if [[ "$risk05" != "L0" ]]; then
    local a05
    for a05 in 影响范围 风险 候选方案与取舍 测试思路; do
      grep -qE "^(#{1,6}[[:space:]]*$a05([[:space:]]|\$)|[[:space:]]*[-*][[:space:]]+\*\*$a05\*\*)" <<< "$scope05" \
        || { CONFIRM_REASON="${comm05##*/} substance: missing '$a05' anchor (five-element round-1, §2.17.2d v3.60.0)"; return 0; }
    done
  fi
  return 0
}
is_v5_core_layout() { [[ -s "$1/01-brief.md" && ! -e "$1/00-intent.md" ]]; }
# Dual-name resolution by LAYOUT — the same predicate as is_v5_core_layout, so a mixed
# dir (v5 + legacy pieces side by side) resolves to the legacy name and the create path
# of every fix rule never writes a legacy piece into a v5 five-core dir. ONE resolver.
dp() { # <change-dir> <legacy-name> -> resolved artifact path
  local d="$1" n="$2" v=""
  case "$n" in
    00-intent.md|00.5-communication.md|01-spec.md|01.5-rtvm-matrix.md) v=01-brief.md ;;
    02-code-impact-analysis.md|03-modification-plan.md|03.5-tasks.md) v=02-design.md ;;
    04-test-scripts.md|04.5-coding-record.md|05-test-results.md) v=03-verify.md ;;
    07-review-report.md) v=04-review.md ;;
    06-delivery-summary.md|06.5-deployment-config.md|09-changelog.md) v=05-delivery.md ;;
  esac
  [[ -n "$v" && -s "$d/01-brief.md" && ! -e "$d/00-intent.md" ]] && { printf '%s' "$d/$v"; return 0; }
  printf '%s' "$d/$n"
}
# fail-closed: this file owns dp — a mixed install that dropped it must never turn
# every dual-name call into a silent no-op.
declare -F dp >/dev/null 2>&1 || { echo "agent-gate: FATAL — dp() dual-name resolver missing from lib-gate-docs.sh" >&2; exit 2; }
required_docs_present() { # <id> [entry]
  local id="$1" scope="${2:-full}" doc d
  local docs=("${required_docs[@]}")
  [[ "$scope" == "entry" ]] && docs=(00-intent.md 00-governance.json 00.5-communication.md)
  [[ "$id" =~ ^[A-Za-z0-9][A-Za-z0-9_-]*$ ]] || die_e02 "invalid change id '$id' (start with [A-Za-z0-9], then alnum/_/-; no dots)"
  d=$(change_dir "$id")
  if is_v5_core_layout "$d"; then
    if [[ "$scope" == "entry" ]]; then docs=(00-governance.json 01-brief.md)
    else
      local _v5r; _v5r=$(json_field "$(gov_record "$d/00-governance.json" "$id" 2>/dev/null || true)" risk_level 2>/dev/null || true)
      if [[ "$_v5r" == "L0" || "$_v5r" == "L1" ]]; then docs=(00-governance.json 01-brief.md 03-verify.md)
      else docs=(00-governance.json 01-brief.md 02-design.md 03-verify.md 04-review.md 05-delivery.md); fi
    fi
  elif is_l1_spec_delta "$d" "$id"; then
    docs=(00-governance.json spec-delta.md)
  fi
  for doc in "${docs[@]}"; do
    if [[ "$doc" == "00.5-communication.md" && "${AGENT_GUARD_ALLOW_UNCONFIRMED:-}" == "1" ]]; then
      friction_append "GATE-E83BYPASS" BYPASS "AGENT_GUARD_ALLOW_UNCONFIRMED=1"
      continue
    fi
    [[ -s "$d/$doc" ]] || die_e03 "missing required artifact: $d/$doc"
  done
  if is_v5_core_layout "$d"; then
    validate_artifact_content "$id"; return 0
  elif is_l1_spec_delta "$d" "$id"; then
    validate_l1_spec_delta "$d/spec-delta.md"
  elif [[ "$scope" == "entry" ]]; then
    validate_entry_content "$id"
  else
    validate_artifact_content "$id"
  fi
}
# --- A-layer artifact content checks (DEVELOPMENT_STANDARDS §2.5) -----------
# Presence alone is not acceptance: a hollow skeleton with no numbering system
# must not pass as a complete artifact set. These checks are deterministic
# greps; quality judgment (B layer) stays with independent roles.
validate_entry_confirmation() { # <id> <dir> — the single E83 site; shared by the legacy entry gate and the v5 core layout
  if [[ "${AGENT_GUARD_ALLOW_UNCONFIRMED:-}" == "1" ]]; then
    : # explicit bypass — register the justification in 09 重要上下文 (§2.17.2d)
  else
    confirmation_gate_reason "$1" "$2"
    [[ -z "$CONFIRM_REASON" ]] \
      || die "GATE-E83: communication-first gate: $CONFIRM_REASON — record the user overall confirmation (standards §2.17.2d; L0 single-line declaration allowed; AGENT_GUARD_ALLOW_UNCONFIRMED=1 is the explicit automation bypass)"
  fi
}
validate_entry_content() { # <id> — shared by the entry gate and the full gate
  local id="$1" d
  d=$(change_dir "$id")
  grep -q "预期结果" "$(dp "$d" 00-intent.md)" \
    || die_e04 "$d/00-intent.md missing expected-outcome section (A-layer acceptance, standards §2.5)"
  grep -q "开放问题" "$(dp "$d" 00-intent.md)" \
    || die_e05 "$d/00-intent.md missing open-questions section (A-layer acceptance, standards §2.5)"
  # v3.52.0 communication-first gate (standards §2.17.2d): 00.5 must exist and
  # carry a non-empty user-overall-confirmation record before any batch doc
  # body or source edit. Semantics live in confirmation_gate_reason (single
  # source, shared with the check-confirm subcommand, v3.55.0).
  validate_entry_confirmation "$id" "$d"
}
validate_artifact_content() {
  local id="$1" d
  d=$(change_dir "$id")
  if is_v5_core_layout "$d"; then
    grep -qE '(REQ-|目标|验收)' "$d/01-brief.md" || die_e04 "$d/01-brief.md missing REQ/goal section (v5 5-core layout)"
    validate_entry_confirmation "$id" "$d"; return 0
  fi
  validate_entry_content "$id"
  grep -qE "REQ-[0-9]+" "$(dp "$d" 01-spec.md)" \
    || die_e06 "$d/01-spec.md has no REQ- numbering (A-layer acceptance, standards §2.5)"
  grep -qE "DES-[0-9]+" "$(dp "$d" 03-modification-plan.md)" \
    || gate_soft GATE-E07 "$d/03-modification-plan.md has no DES- numbering (A-layer acceptance, standards §2.5)"
  # v3.84.0 (CHG-111, REQ-1165, N4): every new write path must declare its
  # relation to existing same-family implementations (reuse + anchor, or why
  # different). Comment legends don't count — strip before grep (E93 lesson).
  grep -q "既有范式关系" <(sed 's/<!--[^>]*-->//g' "$(dp "$d" 03-modification-plan.md)" 2>/dev/null) \
    || gate_soft GATE-E122 "$d/03-modification-plan.md missing 既有范式关系 section or declaration (standards §2.5 stage 3, v3.84.0 CHG-111)"
  grep -qE "TC-[0-9]+" "$(dp "$d" 04-test-scripts.md)" \
    || gate_soft GATE-E08 "$d/04-test-scripts.md has no TC- numbering (A-layer acceptance, standards §2.5)"
  # v3.3.0 scenario inventory: business scenarios enumerated with SC-
  # numbering and mapped to TCs (standards §2.5 stage 4).
  grep -qE "SC-[0-9]+" "$(dp "$d" 04-test-scripts.md)" \
    || gate_soft GATE-E09 "$d/04-test-scripts.md has no SC- scenario numbering (A-layer, standards §2.5 stage 4, v3.3.0)"
  # v2.20.0 professional-role markers: option comparison in the plan and a
  # coverage-dimension column in the test matrix (standards §2.5 stages 3-4).
  grep -qE "备选|选型" "$(dp "$d" 03-modification-plan.md)" \
    || gate_soft GATE-E10 "$d/03-modification-plan.md has no option-comparison (备选/选型) content (A-layer, standards §2.5 stage 3)"
  grep -q "覆盖维度" "$(dp "$d" 04-test-scripts.md)" \
    || gate_soft GATE-E11 "$d/04-test-scripts.md has no coverage-dimension (覆盖维度) column (A-layer, standards §2.5 stage 4)"
  # Stage 2 is unconditional: "analyze before designing" (standards §2.5
  # stage 2) is a hard gate, not an optional extra. 03.5 may alternatively
  # carry an explicit no-breakdown exemption marker instead of task rows.
  # FU-008: the keyword must sit in a structural position (heading / table row /
  # bold list item), not anywhere in prose — a negated or passing mention like
  # "本变更无业务影响" used to satisfy a bare substring grep.
  grep -qE "^(#{1,6}[[:space:]].*业务影响|\|.*业务影响|[[:space:]]*[-*][[:space:]]+\*\*业务影响)" "$(dp "$d" 02-code-impact-analysis.md)" \
    || gate_soft GATE-E12 "$d/02-code-impact-analysis.md missing business-impact (业务影响) section (A-layer, standards §2.5 stage 2)"
  grep -qE "^(#{1,6}[[:space:]].*风险|\|.*风险|[[:space:]]*[-*][[:space:]]+\*\*风险)" "$(dp "$d" 02-code-impact-analysis.md)" \
    || gate_soft GATE-E13 "$d/02-code-impact-analysis.md missing risk (风险) content (A-layer, standards §2.5 stage 2)"
  grep -qE "^(#{1,6}[[:space:]].*回滚策略|\|.*回滚策略|[[:space:]]*[-*][[:space:]]+\*\*回滚策略)" "$(dp "$d" 02-code-impact-analysis.md)" \
    || gate_soft GATE-E14 "$d/02-code-impact-analysis.md missing rollback (回滚策略) content (A-layer, standards §2.5 stage 2)"
  # v3.48.0 (CHG-058): 延伸发现即时落盘（标题或"未发现"声明行均含关键词）
  require_section_or_decl "$(dp "$d" 02-code-impact-analysis.md)" "延伸发现" \
    || gate_soft GATE-E80 "$d/02-code-impact-analysis.md missing 延伸发现 section (A-layer, standards §2.5 stage 2, v3.48.0; renumbered from E15 in v3.48.1, CHG-060 — E15/E16 collide with pre-existing stage-3 codes)"
  # v3.54.0 (CHG-067, REQ-998): stage-2 历史相似检索 step machine-checked like
  # its sibling 延伸发现 (E80) — section heading OR an explicit
  # 未命中（<检索词>） declaration line. Single die point keeps code uniqueness.
  require_section_or_decl "$(dp "$d" 02-code-impact-analysis.md)" "历史相似检索" '未命中（[^）]+）' \
    || gate_soft GATE-E84 "$d/02-code-impact-analysis.md missing 历史相似检索 section (or 未命中（检索词） declaration) (A-layer, standards §2.5 stage 2, v3.54.0 CHG-067)"
  # v3.94.0 (CHG-131, REQ-1314): dispatch contract v2 — five labels, real
  # values (placeholders are not declarations). The v2 lane runs OUTSIDE the
  # 直接实施/未拆任务 exemption below (review F1): an exemption from task
  # breakdown must not silently bypass the dispatch input contract. Changes
  # WITHOUT the dispatch_contract field keep the v3.39.0 substring judgement:
  # tightening it would red every pre-v3.94 artifact set and fixture at once.
  # ONE die site per E-code: every E17 branch passes its detail here.
  e17_refuse() { gate_soft GATE-E17 "$d/03.5-tasks.md $1 (A-layer, standards §2.2 input contract; ref: standards §2.2 / review-intelligence §2 / CHG-131)"; }
  dc=$(sed -n 's/.*"dispatch_contract"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$d/00-governance.json" 2>/dev/null | head -1 || true)
  if [[ "$dc" == "v2" && "${AGENT_GUARD_DISPATCH_CONTRACT:-v2}" != "v1" ]]; then
    for lbl in 项目背景 变更上下文 证据包 专业与历史 独立与成本; do
      # `grep -m1 … || true`: a label-less file must DIE with E17, not abort
      # the gate silently through pipefail + set -e (FU-130-9 family).
      line=$(grep -m1 -E "^[[:space:]]*-[[:space:]]*${lbl}(：|:)" "$(dp "$d" 03.5-tasks.md)" || true)
      [[ -n "$line" ]] \
        || e17_refuse "missing dispatch-input label '$lbl' (dispatch_contract v2; expected labels: 项目背景 变更上下文 证据包 专业与历史 独立与成本; fix: add the label line or run scripts/agent-gate dispatch design $id)"
      # Strip the LABEL literally and split on `(：|:)` — never a bracket class
      # containing the full-width colon. Under a C locale BSD sed matches such a
      # class byte-wise, consumes ONE byte of the 3-byte `：`, and the leftover
      # bytes make an empty value look non-empty (silent E17 pass).
      val=$(printf '%s' "$line" | sed -E "s/^[[:space:]]*-[[:space:]]*${lbl}[[:space:]]*(：|:)[[:space:]]*//")
      [[ -n "$val" ]] \
        || e17_refuse "dispatch-input label '$lbl' is empty (dispatch_contract v2; fix: name the loaded source or write 未命中（理由）)"
      if grep -qE '待填|FILL|<[^>]*>' <<< "$val"; then
        e17_refuse "dispatch-input label '$lbl' still holds a placeholder ('$val') — an unfilled label is not a declaration (dispatch_contract v2)"
      fi
    done
  fi
  if ! grep -qE "直接实施|未拆任务" "$(dp "$d" 03.5-tasks.md)"; then
    grep -q "依赖" "$(dp "$d" 03.5-tasks.md)" \
      || gate_soft GATE-E15 "$d/03.5-tasks.md missing dependency (依赖) info (A-layer, standards §2.5 stage 3)"
    grep -q "里程碑" "$(dp "$d" 03.5-tasks.md)" \
      || gate_soft GATE-E16 "$d/03.5-tasks.md missing milestone (里程碑) info (A-layer, standards §2.5 stage 3)"
    if [[ "$dc" != "v2" ]]; then
      # v3.39.0 (CHG-041): review/test subagents must receive their evidence
      # pack from the orchestrator, not re-explore the repo for it. The
      # legacy field is only demanded on non-trivial task lists — the
      # lightweight one-line channel above stays exempt.
      grep -q "评审输入" "$(dp "$d" 03.5-tasks.md)" \
        || e17_refuse "missing review-input (评审输入) field (v3.39.0)"
    elif [[ "${AGENT_GUARD_DISPATCH_CONTRACT:-v2}" == "v1" ]]; then
      # v1 downgrade of a v2 contract keeps a lane（降级通道）: the five
      # labels or the legacy field both satisfy it — a v2-shaped 03.5 must
      # not turn red only because the operator downgraded the check.
      echo "agent-gate: WARN — dispatch_contract v2 downgraded to v1 by AGENT_GUARD_DISPATCH_CONTRACT=v1 ($id; record the reason in 09「重要上下文」)" >&2
      if ! grep -q "评审输入" "$(dp "$d" 03.5-tasks.md)" && ! grep -qE '^[[:space:]]*-[[:space:]]*(项目背景|变更上下文|证据包|专业与历史|独立与成本)(：|:)' "$(dp "$d" 03.5-tasks.md)"; then
        e17_refuse "missing review-input (评审输入) field (v3.39.0)"
      fi
    fi
    # v2 with the env unset: the five labels were already enforced above,
    # outside this exemption — nothing left to check here.
  fi
  # v3.67.0 (CHG-090, REQ-1053): requirements carry UX when the change touches a
  # user-visible interface — every REQ block must anchor to a UJ-xxx user task.
  # Block = from a REQ- mention to the next REQ-/top-level section; the anchor
  # may sit on the REQ line itself or on a later line inside the block (template
  # form: `**挂靠 UJ**：UJ-001`). An unfilled `UJ-xxx` placeholder anchor fails.
  # Non-UI changes stay exempt (conditional gate keyed off 01-spec ui_change).
  if [[ -s "$(dp "$d" 01-spec.md)" ]] && ui_change_true "$(dp "$d" 01-spec.md)"; then
    unanchored=$(awk '
      /REQ-[0-9A-Za-z]+/ { if (pending && !anchored) bad++; pending=1 }
      pending && /UJ-[0-9]+/ { anchored=1 }
      /^## / { if (pending && !anchored) bad++; pending=0 }
      END { if (pending && !anchored) bad++; print bad+0 }
    ' "$(dp "$d" 01-spec.md)")
    [[ "$unanchored" == 0 ]] \
      || gate_soft GATE-E90 "$d/01-spec.md declares ui_change: true but $unanchored REQ block(s) carry no UJ-xxx anchor (A-layer, standards §2.5 stage 1, v3.67.0)"
  fi
  # v3.69.0 (CHG-044): G13/G14 begin lane — G14e element dimension ships inside
  # the same inventory (kind=element rows; word table = behavior-extract.sh
  # header, single source — A43 forbids copying it into narrative layers).
  validate_dimensional_begin "$d"
}
# Placeholder owner values are governance debt, not a real assignment: an
# owner set to PENDING/TODO/TBD/待定 must fail the gate now instead of
# silently passing role-independence checks later. (v3.5.0)
reject_placeholder_owner() { # file field value
  local file="$1" field="$2" value="$3" norm
  norm=$(printf '%s' "$value" | tr -d '[:space:]' | tr '[:lower:]' '[:upper:]')
  case "$norm" in
    PENDING|TODO|TBD|*待定*) die "GATE-E18: $file field '$field' must name a concrete owner (placeholder '$value' rejected)" ;;
  esac
}
# v3.17.0 file provenance (standards §1.1). The block is written by
# scripts/stamp-provenance.sh from the RUNNING ENVIRONMENT (git identity,
# hostname, platform, UTC time) — values a hand-writer cannot know, which is
# exactly what makes them evidence rather than a claim. What a gate can check is
# therefore: the block exists, its fields are filled, `generated_at` looks like a
# real ISO date, and `generated_by` names the script — a hand-written block
# naming itself something else fails here. Truthfulness of `author` itself is not
# machine-verifiable; the producer requirement is what narrows the gap.
provenance_block() { # file -> block lines, or empty
  # v3.62.2 (CHG-082, REQ-1029): fence-aware extraction. The old sed range
  # grabbed EVERY `<!-- provenance`..`-->` span — a fenced EXAMPLE block in
  # the document body (docs showing what a block looks like) was extracted
  # instead of (or in addition to) the real block. ``` state tracking keeps
  # the real block (never inside a fence: it is written right after the H1)
  # and ignores fenced sample markers; \r is tolerated on read (CRLF files)
  # without rewriting the file.
  awk '
    { sub(/\r$/, "") }
    !inblk && /^[[:space:]]*```/ { infence = !infence; next }
    !inblk && !infence && /^<!-- provenance$/ { inblk = 1; print; next }
    inblk && !infence && /^-->$/ { print; inblk = 0; next }
    inblk { print }
  ' "$1" 2>/dev/null || true
}
validate_provenance() { # file
  local f="$1" blk k norm
  blk=$(provenance_block "$f")
  [[ -n "$blk" ]] || die "GATE-E19: cannot finish: $f carries no provenance block — run scripts/stamp-provenance.sh <CHG-id> (standards §1.1)"
  # Placeholder first: an unfilled template should hear "run the script", not a
  # downstream symptom about date formats.
  norm=$(printf '%s' "$blk" | tr -d '[:space:]' | tr '[:lower:]' '[:upper:]')
  case "$norm" in
    *PENDING*|*TODO*|*TBD*|*待定*) die "GATE-E20: cannot finish: $f provenance block still holds a placeholder — run scripts/stamp-provenance.sh <CHG-id>" ;;
  esac
  for k in author email generated_at generated_by; do
    grep -qE "^${k}:[[:space:]]*[^[:space:]]" <<< "$blk" \
      || die "GATE-E21: cannot finish: $f provenance block is missing '$k' — regenerate with scripts/stamp-provenance.sh"
  done
  grep -qE '^generated_at:[[:space:]]*[0-9]{4}-[0-9]{2}-[0-9]{2}' <<< "$blk" \
    || die "GATE-E22: cannot finish: $f provenance 'generated_at' is not an ISO-8601 date — regenerate with scripts/stamp-provenance.sh"
  grep -qE '^generated_by:[[:space:]]*stamp-provenance\.sh' <<< "$blk" \
    || die "GATE-E23: cannot finish: $f provenance block was not produced by scripts/stamp-provenance.sh (a hand-written block cannot pass this)"
}
validate_governance_state() {
  local id="$1" file risk implementation test_owner review_owner declared_id d rec
  d=$(change_dir "$id")
  [[ -d "$change_root/$id" ]] || { [[ "$(git diff --cached --name-status -- "$change_root/$id" 2>/dev/null | head -1 | cut -f1)" == D ]] && d="$change_root/$id"; }   # own dir deleted in this commit: no batch fallback (else E24 is under-reported)
  file="$d/00-governance.json"
  [[ -s "$file" ]] || die "GATE-E24: missing required artifact: $file"
  # CHG-121 (batch 0): structural validation. 12/12 batch rosters failed an
  # external json.load (bare concatenated objects); the internal reader tolerates
  # that shape, so the breakage stayed invisible. Brace/quote parity plus a
  # read-back per declared id turns it into a loud refusal.
  local _opens _closes _quotes _gid _bad=""
  _opens=$(tr -cd '{' < "$file" 2>/dev/null | wc -c | tr -d ' ')
  _closes=$(tr -cd '}' < "$file" 2>/dev/null | wc -c | tr -d ' ')
  _quotes=$(tr -cd '"' < "$file" 2>/dev/null | wc -c | tr -d ' ')
  if [[ "$_opens" -ne "$_closes" ]] || (( _quotes % 2 != 0 )); then
    die "GATE-E133: $file is not structurally valid (braces ${_opens}/${_closes}, quotes ${_quotes}) — expected: one JSON object per line or a proper array; allowed: balanced braces/quotes; fix: repair the record file, then re-run begin; ref: CHG-121 batch 0 / CHG-123 P0-7"
  fi
  # The observed 12/12 failure shape: sibling objects concatenated on ONE line
  # (`"..."}{"..."`) — not valid JSON for any external reader. A comma-separated
  # array (`},{`) and the documented one-object-per-line batch style both pass.
  if grep -qE '\}[[:space:]]*\{' "$file" 2>/dev/null; then
    die "GATE-E134: $file concatenates JSON objects on one line ('}{' without a comma) — expected: one object per line or a comma-separated array; allowed: '{\"...\"}\n{\"...\"}' or '[{...},{...}]'; fix: rewrite the record file, then re-run begin; ref: CHG-121 batch 0 / CHG-123 P0-7"
  fi
  while IFS= read -r _gid; do
    [[ -n "$_gid" ]] || continue
    [[ -n "$(gov_record "$file" "$_gid")" ]] || _bad+=" $_gid"
  done < <(gov_ids "$file")
  [[ -z "$_bad" ]] || die "GATE-E135: $file declares change_id(s)$_bad that cannot be read back as records — expected: every change_id has a complete, self-contained object; allowed: truncated/overlapping JSON is rejected; fix: repair the record file, then re-run begin; ref: CHG-121 batch 0 / CHG-123 P0-7"
  # A dedicated <CHG>/ directory holds one record; a batch holds one line per
  # bundled change. Scope to THIS change's line so a sibling's risk/owners can
  # never satisfy our checks (or be misread as ours).
  rec=$(gov_record "$file" "$id")
  [[ -n "$rec" ]] || die "GATE-E25: $file declares no governance record for '$id' (expected a JSON line with \"change_id\": \"$id\")"
  declared_id=$(json_field "$rec" change_id)
  [[ "$declared_id" == "$id" ]] || die "GATE-E26: $file must declare change_id '$id'"
  risk=$(json_field "$rec" risk_level)
  [[ "$risk" =~ ^L[0-3]$ ]] || die "GATE-E27: $file must declare risk_level L0, L1, L2, or L3"
  # v3.18.0 change batches are L0/L1 ONLY (standards §1.1). Bundling weakens the
  # per-change evidence boundary — artifacts of several changes share one file —
  # which is tolerable for low-risk work and not for anything needing role
  # independence or release authorization. Enforced here, on the record, so it
  # cannot be bypassed by simply dropping artifacts into a BATCH-*/ directory.
  if is_batch_dir "$d" && [[ "$risk" != L0 && "$risk" != L1 ]]; then
    die_e28 "$d is a change batch but '$id' declares risk_level $risk — batches are L0/L1 only; move '$id' to $change_root/$id/ (standards §1.1)"
  fi
  if is_l1_spec_delta "$d" "$id"; then
    reason86=""
  else
  local intent_f="$d/00-intent.md" scope_i decl86 others_i reason86="" scope_resolved=0
  if [[ ! -s "$intent_f" ]]; then
    reason86="missing $intent_f (placement declaration carrier)"
  fi
  if [[ -z "$reason86" ]]; then
  if grep -qE "^##[[:space:]]+${id}([[:space:]]|\$)" "$intent_f"; then
    others_i=$( (change_ids_in_dir "$d" | grep -vx "$id" || true) | sort -u | tr '\n' '|')
    others_i="${others_i%|}"
    if [[ -n "$others_i" ]]; then
      scope_i=$(awk -v cur="^##[[:space:]]+${id}([[:space:]]|\$)" -v stop="^##[[:space:]]+(${others_i})([[:space:]]|\$)" '$0 ~ cur {f=1; next} f && $0 ~ stop {f=0} f' "$intent_f")
    else
      scope_i=$(awk -v cur="^##[[:space:]]+${id}([[:space:]]|\$)" '$0 ~ cur {f=1; next} f' "$intent_f")
    fi
    scope_resolved=1
  else
    # v3.61.0 (FU-912): fail-closed alignment with GATE-E83. A batch member
    # without its own anchor section used to fall back to whole-file scope,
    # letting a sibling's placement declaration satisfy this gate (fail-open
    # asymmetry). Multi-member batch + missing anchor => die; independent dir
    # (or single-member batch) whole-file fallback is the legitimate form and
    # stays (the file IS this change's scope, no ambiguity).
    others_i=$( (change_ids_in_dir "$d" | grep -vx "$id" || true) | sort -u | tr '\n' '|')
    others_i="${others_i%|}"
    if [[ -n "$others_i" ]]; then
      reason86="missing anchor section '## $id' in $intent_f — batch member among {${others_i}} must declare placement in its own section (fail-closed, aligned with GATE-E83)"
    else
      scope_i=$(cat "$intent_f")
      scope_resolved=1
    fi
  fi
  fi
  if [[ "$scope_resolved" == 1 ]]; then
  decl86=$(printf '%s\n' "$scope_i" | awk '/^[[:space:]]*-[[:space:]]*\*\*目录落位\*\*(：|:)/{print; exit}')
  if [[ -z "$decl86" ]]; then
    reason86="missing placement declaration '- **目录落位**：BATCH-YYYYMMDD | 独立目录（<理由>）'"
  elif grep -q 'BATCH-' <<< "$decl86"; then
    is_batch_dir "$d" || reason86="'$id' declares BATCH-YYYYMMDD placement but lives in independent dir $d — declaration and directory disagree"
    [[ -n "$reason86" ]] || [[ "$risk" =~ ^L[01]$ ]] || reason86="'$id' risk $risk cannot declare BATCH placement — batches are L0/L1 only"
  elif grep -q '独立目录' <<< "$decl86"; then
    is_batch_dir "$d" && reason86="'$id' declares 独立目录 placement but lives in batch dir $d — declaration and directory disagree"
    # v3.62.2 (CHG-082, REQ-1028): L0/L1 must never declare independent
    # placement — standards §1.1 first-of-day rule (v3.61.2) makes the day
    # batch the ONLY legal form for L0/L1, both forward (a same-day batch
    # exists and must be joined) and reverse (no batch yet: the FIRST L0/L1
    # of the day creates it). E73 enforces this on directory reality at
    # begin only; this declaration-level check closes the reverse direction
    # and the stop/CI paths (validate_governance_state callers). The CHG-081
    # 立项 interception was the live proof of the gap.
    if [[ -z "$reason86" && "$risk" =~ ^L[01]$ && "${AGENT_GUARD_ALLOW_INDEPENDENT:-}" != "1" ]]; then
      if [[ -d "$change_root/BATCH-$(date -u +%Y%m%d)" ]]; then
        reason86="'$id' risk $risk declares 独立目录 placement while $change_root/BATCH-$(date -u +%Y%m%d) exists — same-day L0/L1 changes must join the batch (standards §1.1); set AGENT_GUARD_ALLOW_INDEPENDENT=1 only with a recorded justification"
      else
        reason86="'$id' risk $risk must declare BATCH-YYYYMMDD placement — the first L0/L1 change of the day creates the day batch (standards §1.1 first-of-day rule); set AGENT_GUARD_ALLOW_INDEPENDENT=1 only with a recorded justification"
      fi
    fi
  else
    reason86="'$id' placement declaration must state BATCH-YYYYMMDD or 独立目录（<理由>）"
  fi
  fi
  is_v5_core_layout "$d" && reason86=""; [[ -z "$reason86" ]] || die "GATE-E86: $reason86 (standards §1.1, v3.60.0)"
  fi
  implementation=$(json_field "$rec" implementation_owner)
  [[ -n "$implementation" ]] || die "GATE-E29: $file must declare implementation_owner"
  reject_placeholder_owner "$file" implementation_owner "$implementation"
  # v3.33.0 (FU-039/FU-041, CHG-033): standards §2.1 rule 10 (one role per
  # subject) enforced on the record — the spec/document author must be
  # declared at every level, differ from the reviewer at the lowest bar, and
  # differ from all three owners for L2/L3 (two-batch separation, §2.2).
  spec_author=$(json_field "$rec" spec_author)
  [[ -n "$spec_author" ]] || die "GATE-E30: $file must declare spec_author (standards §2.1 rule 10: author, implementer, tester, reviewer are distinct subjects)"
  reject_placeholder_owner "$file" spec_author "$spec_author"
  if [[ "$risk" == L2 || "$risk" == L3 ]]; then
    test_owner=$(json_field "$rec" test_owner)
    review_owner=$(json_field "$rec" review_owner)
    [[ -n "$test_owner" && -n "$review_owner" ]] || die "GATE-E31: $file must declare test_owner and review_owner for $risk"
    reject_placeholder_owner "$file" test_owner "$test_owner"
    reject_placeholder_owner "$file" review_owner "$review_owner"
    [[ "$implementation" != "$test_owner" && "$implementation" != "$review_owner" && "$test_owner" != "$review_owner" ]] || die "GATE-E32: $file requires distinct implementation, test, and review owners for $risk"
    [[ "$spec_author" != "$implementation" && "$spec_author" != "$test_owner" && "$spec_author" != "$review_owner" ]] || die "GATE-E33: $file requires spec_author distinct from implementation, test, and review owners for $risk (standards §2.1 rule 10)"
  else
    # v3.61.1 (CHG-078, REQ-1016): lowest-bar closure — DS §0.5.2 requires an
    # independent review subject even at L0/L1 ("评审不可与作者/开发合并"),
    # so an undeclared review_owner used to skip E34/E35 entirely. Declare it
    # mandatory here; the distinctness checks below now always run.
    review_owner=$(json_field "$rec" review_owner)
    [[ -n "$review_owner" ]] || die "GATE-E88: $file must declare review_owner for $risk (lowest bar: the review subject itself is mandatory — review may not merge with author/implementer, standards §0.5.2, v3.61.1)"
    reject_placeholder_owner "$file" review_owner "$review_owner"
    [[ "$spec_author" != "$review_owner" ]] || die "GATE-E34: $file: spec_author must differ from review_owner (lowest bar, standards §2.1 rule 10)"
    [[ "$implementation" != "$review_owner" ]] || die "GATE-E35: $file: review_owner must differ from implementation_owner (reviewer independence at the lowest bar, standards §2.1 rule 10)"
  fi
  # v3.5.0 L3 release authorization: flat string fields, not a nested object —
  # the record is extracted with a single-line sed, so nested JSON cannot parse.
  if [[ "$risk" == L3 ]]; then
    local auth_by auth_at auth_ev
    auth_by=$(json_field "$rec" release_authorized_by)
    auth_at=$(json_field "$rec" release_authorized_at)
    auth_ev=$(json_field "$rec" release_authorization_evidence)
    [[ -n "$auth_by" ]] || die "GATE-E36: $file must declare release_authorized_by for L3"
    reject_placeholder_owner "$file" release_authorized_by "$auth_by"
    [[ -n "$auth_at" ]] || die "GATE-E37: $file must declare release_authorized_at for L3"
    [[ -n "$auth_ev" ]] || die "GATE-E38: $file must declare release_authorization_evidence for L3"
  fi
  # v3.6.0 bug document set: bug_ref binds this change to defect document group(s)
  # under <bugs_root>/<bug_ref>/; when declared, the six-piece set must exist and
  # be non-empty (standards §2.5 stage 6). v3.28.0 (CHG-071 复盘): the check was
  # FAIL-OPEN — it only parsed flat strings, so changes declaring an array
  # ("bug_ref": ["BUG-040", …]) extracted empty and SKIPPED validation entirely.
  # Now both forms parse; a declared-but-unparseable bug_ref dies (fail-closed).
  # Validated refs are exported in bug_refs_current for the stop-stage
  # provenance check (stamp-provenance.sh --bug).
  local bug_ref _r
  bug_refs_current=""
  if grep -q '"bug_ref"' <<< "$rec"; then
    while IFS= read -r _r; do
      [[ -n "$_r" ]] && bug_refs_current="$bug_refs_current $_r"
    done < <(json_field_values "$rec" bug_ref)
    if [[ -z "${bug_refs_current// /}" ]]; then
      # An EXPLICIT empty value ("bug_ref": "" or []) means "no defect bound" —
      # same semantics as the field being absent (golden: 'begin skips bug_ref
      # validation when empty'). Only a present-but-unparseable value fails.
      if grep -qE "\"bug_ref\"[[:space:]]*:[[:space:]]*(\"\"|\[[[:space:]]*\])" <<< "$rec"; then
        :
      else
        gate_soft GATE-E39 "$file field 'bug_ref' is present but unparseable — use a flat string or a flat JSON string array of defect ids"
      fi
    fi
    for bug_ref in $bug_refs_current; do
      [[ "$bug_ref" =~ ^[A-Za-z0-9._-]+$ ]] || gate_soft GATE-E40 "$file field 'bug_ref' has invalid defect id '$bug_ref'"
      local bug_gdir p3_exempt=""
      bug_gdir=$(bug_group_dir "$bug_ref") || gate_soft GATE-E41 "$file bug_ref '$bug_ref': defect group not found under $bugs_root (standalone, BATCH-*/<id>, or flat BATCH-*/ anchor — standards §1.1)"
      # v3.40.0 (CHG-045): P3 copy-class groups may omit the three optional
      # pieces; flat batches read severity from the member's own section.
      local re_bid
      re_bid=$(printf '%s' "$bug_ref" | sed 's/[.[\*^$]/\\&/g')
      if [[ "$(basename "$bug_gdir")" =~ ^BATCH- ]] \
        && grep -qE "^##[[:space:]]+${re_bid}([[:space:]]|\$)" "$bug_gdir/01-diagnosis.md" 2>/dev/null; then
        bug_p3_lightweight "$bug_gdir" "$bug_ref" && p3_exempt=" 02-impact.md 05-config.md 06-tasks.md "
      else
        bug_p3_lightweight "$bug_gdir" && p3_exempt=" 02-impact.md 05-config.md 06-tasks.md "
      fi
      for doc in 01-diagnosis.md 02-impact.md 03-test-plan.md 04-matrix.md 05-config.md 06-tasks.md; do
        [[ " $p3_exempt " == *" $doc "* ]] && continue
        [[ -s "$bug_gdir/$doc" ]] || gate_soft GATE-E42 "$file bug_ref '$bug_ref' is missing defect document: $bug_gdir/$doc"
      done
      # v3.48.0 (CHG-058): BUG 轨延伸发现即时落盘（文件级机校；分节质量由评审 B 层核对）
      # v3.54.0 (CHG-067): same family covers 历史相似检索 (E84 semantics, BUG track)
      require_section_or_decl "$bug_gdir/01-diagnosis.md" "延伸发现" 2>/dev/null \
        && require_section_or_decl "$bug_gdir/01-diagnosis.md" "历史相似检索" '未命中（[^）]+）' 2>/dev/null \
        || die_e81 "$file bug_ref '$bug_ref': 01-diagnosis missing 延伸发现/历史相似检索 section (BUG track, standards §2.5 stage 6, v3.48.0; renumbered from E16 in v3.48.1, CHG-060; 历史相似检索 added v3.54.0 CHG-067)"
    done
  fi
}
validate_active_change() {
  local id
  id=$(active_change)
  if is_change_card "$id"; then
    validate_change_card "$id"
    return 0
  fi
  required_docs_present "$id"
  validate_governance_state "$id"
}
# be deleted once filled (same trick as bugfix-log.md's '### BUG-xxx' placeholder,
# which deliberately fails the '[0-9]' count).
check_delivery_doc() { # change-dir legacy-filename content-regex label
  local d="$1" name="$2" pat="$3" label="$4" f="" cand pdir
  name=$(basename "$(dp "$d" "$name")")
  # 落点三选一：① 变更目录（常态）② 仓库级 <docs>/（无功能目录的仓库，如本仓库）
  # ③ 功能目录 <docs>/<feature>/（§2.17 产物目录双轨约定）
  for cand in "$d/$name" "$docs_dir/$name"; do
    [[ -f "$cand" ]] && { f="$cand"; break; }
  done
  # ③ 刻意**不用**裸 glob `<docs>/*/`——独立复核实测：那样只要有人在文档根下任意子目录
  #   （如 <docs>/unrelated/）放一个同名占位文件，所有变更的交付门禁就永久放行了。
  #   故此处要求该目录"看起来像功能目录"：须含 01-spec.md 或 01.5-rtvm-matrix.md。
  #   这是本族根因的反向形态——覆盖面过宽比过窄更危险，因为它制造的是假绿。
  if [[ -z "$f" ]]; then
    for cand in "$docs_dir"/*/"$name"; do
      [[ -f "$cand" ]] || continue
      pdir=$(dirname "$cand")
      [[ -f "$pdir/01-spec.md" || -f "$pdir/01.5-rtvm-matrix.md" ]] || continue
      f="$cand"; break
    done
  fi
  [[ -n "$f" ]] || die "GATE-E44: cannot finish: missing $label ($name) — standards §1.1 eight-category minimum doc set"
  # Sentinel must be the template's own first-line marker form, anchored to
  # line start — a bare substring match false-positives on prose that merely
  # MENTIONS the marker (live-found when a ledger row describing it tripped).
  if grep -q '^<!-- TEMPLATE-MARKER' "$f"; then
    die "GATE-E45: cannot finish: $f is still the unfilled template — delete the TEMPLATE-MARKER line once filled (standards §1.1)"
  fi
  grep -qE "$pat" "$f" \
    || die "GATE-E46: cannot finish: $f must declare '未命中，不适用' with evidence, or carry real $label rows (standards §1.1)"
}
# REQ-962 (v3.44.0): a lightweight-channel declaration stub may only carry the
# delivery bar for L0 (standards §1.1 two-tier non-placeholder sets). Off-L0 it
# is the channel escaping its lane → literal GATE-E52 (static gate-code literal check).
# The stub test is deliberately SHAPE-AGNOSTIC (review P1 fix): one content line
# (HTML comment spans stripped — single-line and multi-line, so a `<!-- x -->`
# prefix cannot blind the counter) containing 未命中 in any bracket variant is
# still a stub. L0's own admission stays on the strict §1.1 declaration shape.
stub_guard() { # file risk id
  local f="$1" risk="$2" id="$3" stub
  stub=$(awk '
    { line=$0
      while (1) {
        if (!c) {
          i = index(line, "<!--"); if (!i) break
          pre = substr(line, 1, i - 1); rest = substr(line, i + 4)
          j = index(rest, "-->")
          if (j) { line = pre substr(rest, j + 3) } else { c = 1; line = pre; break }
        } else {
          j = index(line, "-->"); if (!j) { line = ""; break }
          line = substr(line, j + 3); c = 0
        }
      }
      if (line ~ /[^ \t]/) n++
    }
    END { print n + 0 }' "$f")
  if [[ "$stub" -eq 1 ]] && grep -q '未命中' "$f" 2>/dev/null; then
    die "GATE-E52: cannot finish: $f is a declaration-only stub but '$id' declares risk_level ${risk:-unknown} — the L0 minimal-set carve-out (standards §1.1) does not apply"
  fi
  return 0
}
# Delivery evidence a change must carry before it may leave the machine: the
# v3.7.0 coding record, test results, a changelog, and the v2.21.0 ReAct
# Observation records in it (standards §2.16.2). Shared by --stage stop and
# branch-mode CI so both enforcement lines hold the same bar. (v3.5.0)
# v3.82.0 (CHG-109, REQ-1160): the deep check is split into two PROBE-SAFE pure
# faces around the round-ledger write (the ONLY side effect in this lane):
#   validate_delivery_shape_front — E47/E48/E49/stub_guard/E85
#   validate_delivery_shape_back  — E114/E115/E117/E50/E51/E46/masters/E82/provenance
# Stop-lane call order and every die site stay byte-identical; the preflight
# probe (v3.82.0) reuses both faces verbatim so shape feedback is second-level.
validate_delivery() { # change-id
  local id="$1" d rv
  d=$(change_dir "$id")
  reviews_pair_check "$id"
  review_consent_check "$id"
  validate_delivery_shape_front "$id"
  rv=$(dp "$d" 07-review-report.md)
  if [[ -s "$rv" ]]; then
    track_review_round "$d" "$id" "$rv"
  fi
  validate_delivery_shape_back "$id"
}
validate_delivery_shape_front() { # change-id — probe-safe face 1 (no side effects)
  local id="$1" d rec risk="" l1sd=0 cr tr ch rv \
    dcl='^[[:space:]]*-[[:space:]]*\*\*.*\*\*(：|:)[[:space:]]*未命中，不适用（.+）'
  d=$(change_dir "$id")
  rec=$(gov_record "$d/00-governance.json" "$id")
  [[ -n "$rec" ]] && risk=$(json_field "$rec" risk_level)
  if is_v5_core_layout "$d"; then
    [[ -s "$d/03-verify.md" ]] || die_e48 "cannot finish: missing $d/03-verify.md (v5 layout)"
    # the v5 light channel (01-brief + 03-verify) stays L0/L1-only; L2/L3 falls
    # through to the shared body below and is held to the legacy bar.
    [[ "$risk" == "L0" || "$risk" == "L1" ]] && return 0
  fi
  is_l1_spec_delta "$d" "$id" && l1sd=1
  cr=$(dp "$d" 04.5-coding-record.md); tr=$(dp "$d" 05-test-results.md)
  ch=$(dp "$d" 09-changelog.md); rv=$(dp "$d" 07-review-report.md)
  if [[ "$l1sd" -eq 1 ]] || { [[ "$risk" == "L0" ]] && grep -qE "$dcl" "$cr" 2>/dev/null; }; then
    :
  else
    [[ -s "$cr" ]] || die "GATE-E47: cannot finish: missing coding record $cr"
    stub_guard "$cr" "$risk" "$id"
  fi
  if [[ "$risk" == "L0" ]] && grep -qE "$dcl" "$tr" 2>/dev/null; then
    :
  else
    [[ -s "$tr" ]] || die_e48 "cannot finish: missing test evidence $tr"
    stub_guard "$tr" "$risk" "$id"
  fi
  [[ -s "$ch" ]] || die_e49 "cannot finish: missing changelog $ch"
  # Every L2/L3 delivery must SHIP a review artifact — an absent one is not a
  # silent pass; the signature below only proves the one that exists is real.
  if [[ "$risk" == L2 || "$risk" == L3 ]]; then
    [[ -s "$rv" ]] || die_e49 "cannot finish: $risk delivery carries no independent review report ($rv) — a review artifact with a traceable independent signature is mandatory at this risk (standards §2.5 stage 8)"
  fi
  if [[ -e "$rv" ]] && [[ -s "$rv" ]]; then
    grep -Eq "${sig_head}(task[-_][A-Za-z0-9_-]+|ses[-_][A-Za-z0-9_-]+)" "$rv" \
      || die_e85 "$rv lacks an independent-review signature with a traceable subtask/session id (§2.1.7 'platform / model / task-… or ses-…') — self-reviews posing as reviews are a gate-5 violation (standards §2.5 stage 8, v3.56.0 CHG-069)"
  fi
}
validate_delivery_shape_back() { # change-id — probe-safe face 2 (no side effects)
  local id="$1" d ch rv rec risk=""
  d=$(change_dir "$id")
  validate_anti_fake_tests "$d"
  rv=$(dp "$d" 07-review-report.md); ch=$(dp "$d" 09-changelog.md)
  if [[ -s "$rv" ]]; then
    assert_finding_disposition "$d" "$rv"
    assert_finding_source "$d" "$rv"
  fi
  rec=$(gov_record "$d/00-governance.json" "$id" 2>/dev/null || true)
  [[ -n "$rec" ]] && risk=$(json_field "$rec" risk_level)
  # v5 light channel (L0/L1) keeps its two-piece shape; L2/L3 runs the full body.
  if is_v5_core_layout "$d" && [[ "$risk" == "L0" || "$risk" == "L1" ]]; then return 0; fi
  grep -q "Observation" "$ch" \
    || die "GATE-E50: cannot finish: changelog missing ReAct Observation records (standards §2.16.2)"
  local req hit
  for req in $(grep -oE 'REQ-[0-9]+' "$ch" | sort -u); do
    hit=0
    for m in "$(dp "$d" 01.5-rtvm-matrix.md)" "$docs_dir"/*/01.5-rtvm-matrix.md "$change_root"/*/01.5-rtvm-matrix.md; do
      [[ -f "$m" ]] || continue
      grep -qE "^\| \`?${req}\`?" "$m" && { hit=1; break; }
    done
    [[ "$hit" == 1 ]] || die "GATE-E51: cannot finish: REQ $req referenced in changelog but not backfilled in $docs_dir/<feature>/01.5-rtvm-matrix.md (gate 4)"
  done
  if ! is_l1_spec_delta "$d" "$id"; then
    check_delivery_doc "$d" 06.5-deployment-config.md '^([#>-][[:space:]]*)*未命中|^[|].*(未命中|(CFG|DB)-[0-9]+)|(CFG|DB)-[0-9]+' 'config/DB record'
    check_delivery_doc "$d" 06-delivery-summary.md '^[|].*FU-[0-9]+|^[-*][[:space:]]+.*FU-[0-9]+|^(#{1,6}[[:space:]]*).*遗留' 'delivery summary / FU ledger'
  fi
  validate_master_backfill "$d"
  local sigf sigsec sigp
  for sigf in 01-spec.md 03-modification-plan.md; do
    sigp=$(dp "$d" "$sigf")
    [[ -s "$sigp" ]] || continue
    sigsec=$(awk '/^#{1,6}.*专家评审记录/{flag=1;next} flag && /^#{1,6}[[:space:]]/{flag=0} flag' "$sigp")
    [[ -n "$sigsec" ]] || continue
    echo "$sigsec" | grep -Eq "${sig_head}[A-Za-z0-9_-]+" \
      || die "GATE-E82: $sigp 专家评审记录 section lacks an agent signature (§2.1.7 'platform / model / task') — standards §2.2 two-batch rule; renumbered from E52 in v3.48.1, CHG-060 (E52 stays with the declaration-only stub check, whose code is pinned by the static gate-code and die-uniqueness checks)"
  done
  local pf
  for pf in "$d"/*.md; do
    [[ "$(basename "$pf")" == "00-governance.json" ]] && continue
    validate_provenance "$pf"
  done
}
# v3.35.0 (BUG-005, standards §1.1): defect doc groups live in a per-day batch;
# v3.36.0 (BUG-006, standards §1.1): the batch is FLAT — six pieces live DIRECTLY
# in <bugs_root>/BATCH-YYYYMMDD/ and same-day members are separated by
# `## <BUG-id>` anchors (isomorphic with the change track). THREE legal layouts
# resolve through THIS function, exactly one must match; two at once is a
# fail-closed defect, not a warning:
#   1. standalone  <bugs_root>/<BUG-id>/            (legacy + single-of-day)
#   2. nested      <bugs_root>/BATCH-*/<BUG-id>/    (v3.35.0 form, legacy-legal)
#   3. flat        <bugs_root>/BATCH-*/ (anchors)   (v3.36.0 default)
bug_group_dir() { # <BUG-id> -> prints the group dir (exit 1 if absent)
  local id="$1" standalone="" nested="" flat="" b
  [[ -d "$bugs_root/$id" ]] && standalone="$bugs_root/$id"
  for b in "$bugs_root"/BATCH-*/; do
    if [[ -d "${b}${id}" ]]; then
      if [[ -n "$nested" ]]; then
        gate_soft GATE-E53 "defect group '$id' exists in more than one day batch under $bugs_root — keep one (standards §1.1)"
      fi
      nested="${b%/}/$id"
    fi
    # v3.36.0 (BUG-006): flat member = `## <id>` anchor in the batch's own
    # six pieces. Anchor on 01-diagnosis.md — the group's identity piece.
    if [[ -s "${b}01-diagnosis.md" ]] \
      && grep -qE "^##[[:space:]]+${id}([[:space:]]|\$)" "${b}01-diagnosis.md" 2>/dev/null; then
      if [[ -n "$flat" ]]; then
        gate_soft GATE-E54 "defect group '$id' is anchored in more than one day batch under $bugs_root — keep one (standards §1.1)"
      fi
      flat="${b%/}"
    fi
  done
  local hits=0
  [[ -n "$standalone" ]] && hits=$((hits+1))
  [[ -n "$nested" ]] && hits=$((hits+1))
  [[ -n "$flat" ]] && hits=$((hits+1))
  if [[ "$hits" -gt 1 ]]; then
    gate_soft GATE-E55 "defect group '$id' exists in more than one legal layout under $bugs_root (standalone=$standalone nested=$nested flat=$flat) — keep exactly one (standards §1.1)"
  fi
  if [[ -n "$standalone" ]]; then printf '%s' "$standalone"; return 0; fi
  if [[ -n "$nested" ]]; then printf '%s' "$nested"; return 0; fi
  if [[ -n "$flat" ]]; then printf '%s' "$flat"; return 0; fi
  return 1
}
# v3.40.0 (CHG-045, FU-106②): P3 lightweight channel for defect doc groups.
# A group whose 01-diagnosis HEAD carries the EXACT line `severity: P3` (copy-class
# defect) may omit 02-impact/05-config/06-tasks entirely. Everything else stays
# fail-closed: no declaration, a different value, a shape mismatch, or a
# severity line outside the first 20 lines → the full six-piece check. The
# mandatory pieces (01-diagnosis/03-test-plan/04-matrix) can never be waived.
# Flat batches must declare severity INSIDE their own `## <BUG-id>` section
# (pass <gid>); for standalone/nested groups the file head is scanned (omit
# <gid>). <gid> is escaped before it is used in a regex (BUG ids may contain '.').
bug_p3_lightweight() { # <group-or-batch-dir> [<BUG-id>] -> 0 if channel applies
  local dir="$1" gid="${2:-}" re
  re=$(printf '%s' "$gid" | sed 's/[.[\*^$]/\\&/g')
  if [[ -n "$gid" ]]; then
    [[ -s "$dir/01-diagnosis.md" ]] || return 1
    grep -qE '^severity:[[:space:]]*P3[[:space:]]*$' <(awk -v id="$re" '
      $0 ~ ("^##[[:space:]]+" id "([[:space:]]|$)") { on=1; next }
      on && /^##[[:space:]]/ { on=0 }
      on { print }
    ' "$dir/01-diagnosis.md" 2>/dev/null | head -20)
  else
    grep -qE '^severity:[[:space:]]*P3[[:space:]]*$' <(head -20 "$dir/01-diagnosis.md" 2>/dev/null)
  fi
}
die_e81() { gate_soft GATE-E81 "$*"; }
# E-5 (CHG-164):同缺陷指纹计数与第 2/3 次升级门槛
bug_fingerprint_check() { # <change-id>
  local id="$1" d rec risk brefs bref bgdir diagf sec_txt fp diag_owner
  local prev_cnt last_owner f_list df d_dir is_b prev_fp prev_stat prev_owner
  local has_esc=0 e5_msg="" c_opts=0
  d=$(change_dir "$id" 2>/dev/null || true)
  [[ -d "$d" && -s "$d/00-governance.json" ]] || return 0
  rec=$(gov_record "$d/00-governance.json" "$id" 2>/dev/null || true)
  [[ -n "$rec" ]] || return 0
  grep -q '"bug_ref"' <<< "$rec" || return 0
  brefs=$(json_field_values "$rec" bug_ref 2>/dev/null || true)
  [[ -n "${brefs// /}" ]] || return 0
  risk=$(json_field "$rec" risk_level 2>/dev/null || echo L1)
  [[ -d "$bugs_root" ]] || return 0
  f_list=()
  while IFS= read -r df; do
    [[ -s "$df" ]] && f_list+=("$df")
  done < <(find "$bugs_root" -name '01-diagnosis.md' -type f 2>/dev/null | LC_ALL=C sort)
  for bref in $brefs; do
    bgdir=$(bug_group_dir "$bref" 2>/dev/null || true)
    [[ -n "$bgdir" && -s "$bgdir/01-diagnosis.md" ]] || continue
    diagf="$bgdir/01-diagnosis.md"
    local re_bref
    re_bref=$(printf '%s' "$bref" | sed 's/[.[\*^$()+?{}|]/\\&/g')
    if [[ "$(basename "$bgdir")" =~ ^BATCH- ]] && grep -qE "^##[[:space:]]+${re_bref}([[:space:]]|\$)" "$diagf" 2>/dev/null; then
      sec_txt=$(awk -v re="^##[[:space:]]+${re_bref}([[:space:]]|$)" '$0 ~ re {on=1;print;next} on && /^##[[:space:]]/ {exit} on {print}' "$diagf" 2>/dev/null)
    else
      sec_txt=$(cat "$diagf" 2>/dev/null || true)
    fi
    fp=$(printf '%s\n' "$sec_txt" | awk -F'|' '
      /^[[:space:]]*\|[[:space:]]*defect_fp[[:space:]]*\|/ {
        v=$3; gsub(/<!--[^>]*-->/,"",v); gsub(/^[[:space:]]+|[[:space:]]+$/,"",v); print v; exit
      }' 2>/dev/null || true)
    if [[ -z "$fp" || "$fp" == "<"* || "$fp" == "无" || "$fp" == "未命中" ]]; then
      # DES-1643: defect_fp undeclared -> advisory if >=50% affected files overlap with an existing bug
      if [[ ${#f_list[@]} -gt 0 ]]; then
        local cur_files="" ov_hit=""
        cur_files=$( { git -C "$repo_root" diff --name-only HEAD 2>/dev/null || true; git -C "$repo_root" diff --cached --name-only 2>/dev/null || true; } | awk 'NF' | LC_ALL=C sort -u )
        if [[ -z "$cur_files" && -s "$bgdir/02-impact.md" ]]; then
          cur_files=$(grep -oE '[A-Za-z0-9_./-]+\.[A-Za-z0-9]+' "$bgdir/02-impact.md" 2>/dev/null | LC_ALL=C sort -u || true)
        fi
        if [[ -n "$cur_files" ]]; then
          ov_hit=$(awk -v target_id="$bref" -v cfiles="$cur_files" '
            BEGIN {
              nc = split(cfiles, arr, "\n")
              for (i = 1; i <= nc; i++) if (arr[i] != "") cur[arr[i]] = 1
              total = 0; for (k in cur) total++
            }
            function flush_ov(   k, m, pct) {
              if (cid == "" || cid == target_id || total == 0) return
              m = 0
              for (k in cur) if (k in bfiles) m++
              pct = int((m * 100) / total)
              if (pct >= 50 && hit == "") hit = cid ":" pct
            }
            FNR == 1 {
              flush_ov()
              cid = ""; delete bfiles
              np = split(FILENAME, _p, "/")
              is_b = (np >= 2 && _p[np - 1] ~ /^BATCH-/)
              if (!is_b && np >= 2) cid = _p[np - 1]
            }
            is_b && /^##[[:space:]]+BUG-[A-Za-z0-9._-]+/ {
              flush_ov()
              cid = $2; sub(/[[:space:]].*$/, "", cid); delete bfiles; next
            }
            cid != "" && /影响文件|impact/ {
              s = $0
              while (match(s, "[A-Za-z0-9_.-]+/[A-Za-z0-9_./-]+\\.[A-Za-z0-9]+")) {
                bfiles[substr(s, RSTART, RLENGTH)] = 1
                s = substr(s, RSTART + RLENGTH)
              }
            }
            END { flush_ov(); if (hit != "") print hit }
          ' "${f_list[@]}" 2>/dev/null || true)
          if [[ -n "$ov_hit" ]]; then
            echo "agent-gate: WARN — defect_fp missing for $bref, but >=50% affected files overlap with ${ov_hit%%:*} (${ov_hit##*:}%); consider declaring defect_fp" >&2
          fi
        fi
      fi
      continue
    fi
    diag_owner=$(printf '%s\n' "$sec_txt" | awk -F'|' '
      /^[[:space:]]*\|[[:space:]]*诊断人 \/ 处置主体[[:space:]]*\|/ {
        v=$3; gsub(/<!--[^>]*-->/,"",v); gsub(/^[[:space:]]+|[[:space:]]+$/,"",v); print v; exit
      }' 2>/dev/null || true)
    prev_cnt=0; last_owner=""
    if [[ ${#f_list[@]} -gt 0 ]]; then
      read -r prev_cnt last_owner <<< "$(awk -v target_id="$bref" -v target_fp="$fp" '
        function flush_b() {
          if (cid != "" && cid != target_id && cfp == target_fp && cstat ~ /已闭环/) {
            cnt++
            if (cown != "") last = cown
          }
        }
        FNR == 1 {
          flush_b()
          cid=""; cfp=""; cstat=""; cown=""
          np = split(FILENAME, _p, "/")
          is_b = (np >= 2 && _p[np - 1] ~ /^BATCH-/)
          if (!is_b) {
            cid = (np >= 2 ? _p[np - 1] : "")
          }
        }
        is_b && /^##[[:space:]]+BUG-[A-Za-z0-9._-]+/ {
          flush_b()
          cid = $2; sub(/[[:space:]].*$/, "", cid)
          cfp=""; cstat=""; cown=""
          next
        }
        cid != "" && /^[[:space:]]*\|/ {
          split($0, c, "|")
          k=c[2]; v=c[3]
          gsub(/<!--[^>]*-->/,"",k); gsub(/^[[:space:]]+|[[:space:]]+$/,"",k)
          gsub(/<!--[^>]*-->/,"",v); gsub(/^[[:space:]]+|[[:space:]]+$/,"",v)
          if (k == "defect_fp") cfp = v
          else if (k == "状态") cstat = v
          else if (k == "诊断人 / 处置主体") cown = v
        }
        END {
          flush_b()
          printf "%d\t%s\n", cnt+0, last
        }' "${f_list[@]}" 2>/dev/null || echo "0	")"
    fi
    e5_msg=""
    if [[ "${prev_cnt:-0}" -ge 1 ]]; then
      has_esc=0
      if grep -qE '升级节|观测先行' <<< "$sec_txt" 2>/dev/null && grep -qE '上次为何未修好|上次为什么没修好' <<< "$sec_txt" 2>/dev/null; then
        has_esc=1
      fi
      if [[ "$has_esc" -ne 1 ]]; then
        e5_msg="$id bug_ref '$bref' (defect_fp=$fp, occurrence=$((prev_cnt + 1))): 01-diagnosis missing escalation section (观测先行 + 上次为何未修好)"
      elif [[ -n "$last_owner" && ( -z "$diag_owner" || "$diag_owner" == "$last_owner" ) ]]; then
        e5_msg="$id bug_ref '$bref' (defect_fp=$fp, occurrence=$((prev_cnt + 1))): diagnosis owner '${diag_owner:-<empty>}' must differ from previous closed fix owner '$last_owner'"
      fi
    fi
    if [[ -z "$e5_msg" && "${prev_cnt:-0}" -ge 2 ]]; then
      c_opts=$(grep -cE '方案[[:space:]]*[A-Z0-9一二三]|候选[[:space:]]*[A-Z0-9一二三]|备选[[:space:]]*[A-Z0-9一二三]' "$(dp "$d" 03-modification-plan.md)" 2>/dev/null || true)
      [[ "$c_opts" =~ ^[0-9]+$ ]] || c_opts=0
      if [[ "$c_opts" -lt 2 ]]; then
        e5_msg="$id bug_ref '$bref' (defect_fp=$fp, occurrence=$((prev_cnt + 1))): 3rd+ fix forbids patch-only repair — 03-modification-plan must compare >=2 candidate options"
      elif [[ ! -s "$(dp "$d" 07-review-report.md)" ]] || ! grep -qE '架构' "$(dp "$d" 07-review-report.md)" 2>/dev/null; then
        e5_msg="$id bug_ref '$bref' (defect_fp=$fp, occurrence=$((prev_cnt + 1))): 3rd+ fix requires architecture-role signature in 07-review-report.md"
      fi
    fi
    if [[ -n "$e5_msg" ]]; then
      case "$risk" in
        L2|L3) die_e81 "$e5_msg" ;;
        *) echo "agent-gate: WARN — defect_fp advisory ($e5_msg)" >&2 ;;
      esac
    fi
  done
}
# E-3 (CHG-165): F2P worktree replay gate (ratchet L2+, advisory L0/L1, 30% rollback valve)
f2p_replay_check() { # <change-id> [base-sha]
  local id="$1" base_override="${2:-}" d rec bref sv risk has_chg=0 br_f base_sha="" f
  [[ -n "$id" ]] || return 0
  is_change_card "$id" && return 0
  d=$(change_dir "$id" 2>/dev/null || true)
  [[ -d "$d" && -s "$d/00-governance.json" ]] || return 0
  rec=$(gov_record "$d/00-governance.json" "$id" 2>/dev/null || true)
  [[ -n "$rec" ]] || return 0
  bref=$(json_field_values "$rec" bug_ref 2>/dev/null | head -n 1 || true)
  sv=$(json_field "$rec" standards_version_at_begin)
  risk=$(json_field "$rec" risk_level)
  [[ -n "$bref" && -n "$sv" ]] || return 0
  br_f=$(git -C "$repo_root" rev-parse --git-path "agent-governance/begin-receipts/${id}.json" 2>/dev/null || true)
  [[ -n "$br_f" && "$br_f" != /* ]] && br_f="$repo_root/$br_f"
  [[ -s "$br_f" ]] && base_sha=$(sed -n 's/.*"begin_sha":"\([^"]*\)".*/\1/p' "$br_f" 2>/dev/null | head -1 || true)
  [[ -n "$base_sha" ]] || base_sha="$base_override"
  if [[ -n "$(core_changed_files)" ]]; then
    has_chg=1
  else
    while IFS= read -r f; do
      [[ -n "$f" ]] || continue
      if is_code_path "$f"; then has_chg=1; break; fi
    done <<< "$(cd "$repo_root" && { git diff --name-only 2>/dev/null; git diff --name-only --cached 2>/dev/null; [[ -n "$base_sha" ]] && git diff --name-only "$base_sha"..HEAD 2>/dev/null; } | awk 'NF' | sort -u)"
  fi
  [[ "$has_chg" -eq 1 ]] || return 0
  load_gate_cold
  if f2p_replay_run "$id" "$d" "$risk" "$base_override"; then
    return 0
  fi
  local skip_env="${AGENT_GUARD_ALLOW_F2P_SKIP:-0}"
  if [[ "$skip_env" == "1" ]]; then
    local ctx="" _f09; _f09=$(dp "$d" 09-changelog.md)
    [[ -s "$_f09" ]] && ctx=$(awk '/重要上下文/{f=1;next} f && /^#/{exit} f{print}' "$_f09" 2>/dev/null | sed '/^[[:space:]]*$/d')
    if [[ -n "$ctx" ]] && ! grep -qE '<.*>|FILL|待填' <<< "$ctx"; then
      friction_append F2P_SKIP EXEMPT "$id: $_F2P_STATUS ($_F2P_DETAIL)"
      local streak=0
      if [[ -s "$repo_root/.agent-state/gate-friction.tsv" ]]; then
        streak=$(tail -n 3 "$repo_root/.agent-state/gate-friction.tsv" 2>/dev/null | awk -F'\t' '$1=="F2P_SKIP"{c++} END{print c+0}' || echo 0)
      fi
      if [[ "${streak:-0}" -ge 3 ]]; then
        echo "agent-gate: WARN — F2P_SKIP used $streak consecutive times (anti-pattern §5; fix replay environment or replay_setup_command)" >&2
      else
        echo "agent-gate: WARN — F2P replay bypassed via AGENT_GUARD_ALLOW_F2P_SKIP=1 ($id; logged F2P_SKIP)" >&2
      fi
      return 0
    fi
  fi
  local hist_f="$repo_root/.agent-state/f2p-history.tsv" tot=0 unv=0
  if [[ "$_F2P_STATUS" == "unverifiable" && -s "$hist_f" ]]; then
    read -r tot unv <<< "$(awk -F'\t' '{t++; if($3=="unverifiable") u++} END{printf "%d %d\n", t+0, u+0}' "$hist_f" 2>/dev/null || echo "0 0")"
    if [[ "${tot:-0}" -ge 5 ]] && [[ $(( ${unv:-0} * 100 )) -gt $(( tot * 30 )) ]]; then
      friction_append F2P_VALVE_DOWNGRADE ADVISORY "$id: unverifiable ${unv}/${tot} (>30%)"
      echo "agent-gate: WARN — F2P rollback valve active (F2P_VALVE_DOWNGRADE: ${unv}/${tot} unverifiable > 30% threshold); downgrading $id to advisory WARN" >&2
      return 0
    fi
  fi
  if [[ "$risk" == "L0" || "$risk" == "L1" ]]; then
    friction_append F2P_ADVISORY "$risk" "$id: $_F2P_STATUS ($_F2P_DETAIL)"
    echo "agent-gate: WARN — F2P replay ($risk advisory): status=$_F2P_STATUS — $_F2P_DETAIL" >&2
    return 0
  fi
  die_e150 "$id F2P replay failed (status=$_F2P_STATUS): $_F2P_DETAIL — expected: baseline+test=red-assertion and fixed=rc0; allowed: AGENT_GUARD_ALLOW_F2P_SKIP=1 with reason in 09「重要上下文」; ref: CHG-165 REQ-1651"
}
# v3.28.0 (CHG-071 / BUG-040~055 复盘): defect doc groups are enforced by
# EXISTENCE of <bugs_root>/<BUG-id>/, not only through a change's bug_ref —
# 16 groups shipped with only 01-diagnosis.md (and self-checked "[x] done" in
# the log) because every machine check was scoped to the change track. The
# sweep runs at staged / stop / CI so pure bug-track处置 hits the same bar.
# Escape hatch: <bugs_root>/.gate-allowlist lists legacy incomplete groups,
# one id per line, reason in a trailing comment — listed groups WARN (visible,
# counted by audit G8), unlisted groups die.
validate_bug_groups() {
  local group doc missing allow listed gid e57_all=""
  [[ -d "$bugs_root" ]] || return 0
  allow="$bugs_root/.gate-allowlist"
  # v3.35.0 (BUG-005): sweep BOTH layouts — standalone and day-batched.
  for group in "$bugs_root"/BUG-*/ "$bugs_root"/BATCH-*/BUG-*/; do
    [[ -d "$group" ]] || continue
    [[ -s "$group/01-diagnosis.md" ]] || continue
    missing=""
    # v3.40.0 (CHG-045): P3 copy-class groups may omit the three optional pieces.
    local p3_exempt=""
    bug_p3_lightweight "$group" && p3_exempt=" 02-impact.md 05-config.md 06-tasks.md "
    for doc in 01-diagnosis.md 02-impact.md 03-test-plan.md 04-matrix.md 05-config.md 06-tasks.md; do
      [[ " $p3_exempt " == *" $doc "* ]] && continue
      [[ -s "$group/$doc" ]] || missing="$missing $doc"
    done
    [[ -z "$missing" ]] && continue
    gid=$(basename "$group")
    listed=""
    if [[ -f "$allow" ]]; then
      listed=$(grep -vE '^[[:space:]]*(#|$)' "$allow" 2>/dev/null | awk '{print $1}' | grep -Fx "$gid" || true)
    fi
    if [[ -n "$listed" ]]; then
      echo "agent-gate: WARN defect group $gid incomplete (allowlisted):$missing"
    else
      # v3.84.0 (CHG-111): accumulate (see flat-batch note below) — one E56/E57
      # die reports every incomplete group at once.
      e57_all="$e57_all
defect group $gid is missing:$missing — complete the six-piece set (standards §2.5 stage 6) or register a reason in $allow"
    fi
  done
  # v3.36.0 (BUG-006): FLAT day-batches — the six pieces live directly in
  # BATCH-YYYYMMDD/ and members are `## <BUG-id>` anchor sections (isomorphic
  # with change batches). Completeness is ANCHOR-based: every id anchored in
  # 01-diagnosis.md must carry its own section in all six pieces. Legacy
  # day-folders that only ever held a merged single file are caught here too —
  # that is the backfill list (§2.14), with the allowlist as the escape hatch.
  for batch in "$bugs_root"/BATCH-*/; do
    [[ -s "${batch}01-diagnosis.md" ]] || continue
    # v3.61.1 (CHG-078, REQ-1015): roster-diff guard. The per-gid loop below
    # only iterates ids anchored in 01-diagnosis.md — a BUG id anchored in a
    # sibling doc but missing from 01-diagnosis escaped both bug_group_dir and
    # E57 entirely. Union across the six docs and die on the diff (this
    # is E87's single die site).
    local diag_ids all_ids stray
    diag_ids=$(sed -nE 's/^##[[:space:]]+(BUG-[A-Za-z0-9._-]+)([[:space:]].*)?$/\1/p' "${batch}01-diagnosis.md" | sort -u)
    all_ids=$( (cat "${batch}01-diagnosis.md" "${batch}02-impact.md" "${batch}03-test-plan.md" "${batch}04-matrix.md" "${batch}05-config.md" "${batch}06-tasks.md" 2>/dev/null || true) | sed -nE 's/^##[[:space:]]+(BUG-[A-Za-z0-9._-]+)([[:space:]].*)?$/\1/p' | sort -u)
    stray=$(comm -13 <(printf '%s\n' "$diag_ids") <(printf '%s\n' "$all_ids"))
    if [[ -n "$stray" ]]; then
      gate_soft GATE-E87 "defect group anchor(s)$stray present in sibling docs but missing from ${batch}01-diagnosis.md — the 01-diagnosis anchor set is the authoritative roster (standards §2.5 stage 6, v3.61.1)"
    fi
    for gid in $(sed -nE 's/^##[[:space:]]+(BUG-[A-Za-z0-9._-]+)([[:space:]].*)?$/\1/p' "${batch}01-diagnosis.md" | sort -u); do
      missing=""
      # v3.40.0 (CHG-045): severity must be declared inside the member's own
      ## `## <BUG-id>` section; undeclared members keep the full anchor set.
      p3_exempt=""
      bug_p3_lightweight "$batch" "$gid" && p3_exempt=" 02-impact.md 05-config.md 06-tasks.md "
      local re_gid
      re_gid=$(printf '%s' "$gid" | sed 's/[.[\*^$]/\\&/g')
      for doc in 01-diagnosis.md 02-impact.md 03-test-plan.md 04-matrix.md 05-config.md 06-tasks.md; do
        [[ " $p3_exempt " == *" $doc "* ]] && continue
        grep -qE "^##[[:space:]]+${re_gid}([[:space:]]|\$)" "$batch/$doc" 2>/dev/null || missing="$missing $doc"
      done
      [[ -z "$missing" ]] && continue
      listed=""
      if [[ -f "$allow" ]]; then
        listed=$(grep -vE '^[[:space:]]*(#|$)' "$allow" 2>/dev/null | awk '{print $1}' | grep -Fx "$gid" || true)
      fi
      if [[ -n "$listed" ]]; then
        echo "agent-gate: WARN defect group $gid incomplete (allowlisted):$missing"
      else
        # v3.84.0 (CHG-111): ACCUMULATE instead of first-die — external-incident
        # lesson (14 defects iterated 6 rounds because each run surfaced one
        # incomplete group). Collect every incomplete group across every batch
        # and report them all in one E57 die.
        e57_all="$e57_all
GATE-E57: defect group $gid is missing:$missing — complete the six-piece anchor set in $batch (standards §2.5 stage 6, v3.36.0 flat form) or register a reason in $allow"
      fi
    done
  done
  [[ -z "$e57_all" ]] || gate_soft GATE-E56 "$e57_all"
  # v3.35.0 (BUG-005): the day-batch default is ENFORCED, mirroring the change
  # track (v3.27.0) — a defect group created TODAY outside the day batch must
  # join it. Detection uses the group's provenance block (script-written UTC
  # date; un-stamped groups are skipped here and caught by the delivery-time
  # stamping checks instead).
  # v3.62.2 (CHG-082, REQ-1028): the check now runs BOTH directions,
  # mirroring GATE-E86 on the change track — forward (batch exists: today's
  # standalone groups must join) and reverse (no batch yet: the FIRST L0/L1
  # defect of the day creates the day batch, standards §1.1 first-of-day
  # rule, v3.61.2). The old `|| return 0` silently passed the reverse shape.
  if [[ "${AGENT_GUARD_ALLOW_INDEPENDENT:-}" != "1" ]]; then
    local today pb pdate batch_exists e58_why
    today=$(date -u +%Y-%m-%d)
    batch_exists=0
    [[ -d "$bugs_root/BATCH-$(date -u +%Y%m%d)" ]] && batch_exists=1
    for group in "$bugs_root"/BUG-*/; do
      [[ -d "$group" ]] || continue
      pb="$group/01-diagnosis.md"
      [[ -s "$pb" ]] || continue
      pdate=$(sed -n 's/^generated_at:[[:space:]]*\([0-9-]\{4\}-[0-9-]\{2\}-[0-9-]\{2\}\).*/\1/p' "$pb" | head -1)
      [[ "$pdate" == "$today" ]] || continue
      gid=$(basename "$group")
      listed=""
      [[ -f "$allow" ]] && listed=$(grep -vE '^[[:space:]]*(#|$)' "$allow" 2>/dev/null | awk '{print $1}' | grep -Fx "$gid" || true)
      if [[ -z "$listed" ]]; then
        # single die point (code uniqueness): message branches on direction
        if [[ "$batch_exists" == 1 ]]; then
          e58_why="was created today ($pdate) while $bugs_root/BATCH-$(date -u +%Y%m%d) exists — move it into the day batch (standards §1.1)"
        else
          e58_why="was created today ($pdate) with no $bugs_root/BATCH-$(date -u +%Y%m%d) yet — the first L0/L1 defect of the day creates the day batch (standards §1.1 first-of-day rule)"
        fi
        gate_soft GATE-E58 "standalone defect group $gid $e58_why; set AGENT_GUARD_ALLOW_INDEPENDENT=1 only with a recorded justification"
      fi
    done
  fi
}
# v3.28.0: defect groups bound to the active change (bug_ref) must carry the
# provenance header on all six pieces — stamp with
# `scripts/stamp-provenance.sh --bug <BUG-id>` at delivery time. Relies on
# bug_refs_current set by validate_governance_state (stop stage only; begin
# must not demand provenance on freshly created groups).
validate_bug_ref_provenance() {
  local ref doc gdir _brc="${bug_refs_current:-}"
  [[ -z "${_brc// /}" ]] && return 0
  for ref in $_brc; do
    gdir=$(bug_group_dir "$ref") || gdir="$bugs_root/$ref"
    for doc in 01-diagnosis.md 02-impact.md 03-test-plan.md 04-matrix.md 05-config.md 06-tasks.md; do
      validate_provenance "$gdir/$doc"
    done
  done
}
# v3.35.0 (standards §1.3): the changelog of a delivered change must carry the
# project-master backfill checklist — one row per master P00..P12, each either
# `[x]` (backfilled) or explicitly `未命中（理由）`. An unchecked `[ ]` row
# without a reason is an open loop, not a completion.
enterprise_masters_active() {
  [[ -f ".agent-governance.yml" ]] && grep -qE '^[[:space:]]*governance_profile:[[:space:]]*enterprise-audit([[:space:]]|$)' ".agent-governance.yml" 2>/dev/null && return 0
  [[ -f "$docs_dir/project/P00-project-charter.md" ]] && return 0
  return 1
}
validate_master_backfill() { # change-dir
  local d="$1" p row ch masters=(P02 P10 P11)
  ch=$(dp "$d" 09-changelog.md)
  grep -q "项目总册回填清单" "$ch" \
    || die "GATE-E59: cannot finish: changelog missing 「项目总册回填清单」 section (standards §1.3)"
  if enterprise_masters_active || grep -qE '^- \[[ x]\] P00([^0-9]|$)' "$ch" 2>/dev/null; then
    masters=(P00 P01 P02 P03 P04 P05 P06 P07 P08 P09 P10 P11 P12)
  fi
  for p in "${masters[@]}"; do
    row=$(grep -m1 -E "^- \[[ x]\] ${p}([^0-9]|$)" "$ch" || true)
    [[ -n "$row" ]] || die "GATE-E60: cannot finish: 项目总册回填清单 missing row for $p (standards §1.3)"
    grep -qE "^- \[x\]|未命中" <(echo "$row") \
      || die "GATE-E61: cannot finish: 项目总册回填清单 row $p is neither '[x]' nor '未命中（理由）' (standards §1.3)"
  done
}
validate_project_masters() {
  local f missing="" mfiles=(P02-architecture-master.md P10-change-ledger.md P11-decision-log.md)
  [[ -d "$docs_dir/project" ]] || die "GATE-E62: project masters not initialized: $docs_dir/project/ missing — copy <docs>/templates/project/ (skill resources/templates/project/) first (standards §1.3); set AGENT_GUARD_ALLOW_NO_PROJECT_MASTERS=1 only with a recorded justification"
  if enterprise_masters_active; then
    mfiles=(P00-project-charter.md P01-requirements-master.md P02-architecture-master.md P03-interface-registry.md P04-data-dictionary.md P05-task-plan.md P06-test-master.md P07-test-verdicts.md P08-deployment-master.md P09-risk-register.md P10-change-ledger.md P11-decision-log.md P12-product-context.md)
  fi
  for f in "${mfiles[@]}"; do
    [[ -s "$docs_dir/project/$f" ]] || missing="$missing $f"
  done
  [[ -z "$missing" ]] || die "GATE-E63: project masters incomplete:$missing — initialize required masters under $docs_dir/project/ (standards §1.3; default 3-core P02/P10/P11, or all 13 with --pack enterprise-masters / P12 产品上下文册)"
}
# v3.90.3 (CHG-125, P2): R3 hard gates. All of them act ONLY on the active change
# and each has its own off switch, so a single bad gate cannot disable the rest.
stage_close_enabled() { [[ "${AGENT_GUARD_STAGE_CLOSE:-1}" != "0" ]]; }
stage_history_last() { # <change> <field> [stage] -> last matching value
  local id="$1" field="$2" want="${3:-}" hf="$repo_root/.agent-state/stage-close.tsv"
  [[ -s "$hf" ]] || return 0
  awk -F'\t' -v c="$id" -v w="$want" -v fld="$field" '
    $2==c && (w=="" || $3==w) { v=$fld } END { if (v!="") print v }' "$hf"
}
stage_backfilled() { # <d> <stage> <change> -> csv of Pxx backfilled at this stage FOR THIS CHANGE
  # v3.90.5: project masters are repo-global. A `filled-at` line must name the
  # change it belongs to, otherwise CHG-A's stage-1 marker would leak into
  # CHG-B's stage-2 close (and every [x] row in 09 would be re-attributed on
  # every close). The 09 checklist is deliberately NOT used here.
  local d="$1" n="$2" cid="$3" out="" p f pdir="$docs_dir/project"
  if [[ -d "$pdir" ]]; then
    for f in "$pdir"/P*.md; do
      [[ -s "$f" ]] || continue
      grep -qE "filled-at[[:space:]]+stage=${n}[[:space:]]+(chg|change)=${cid}([^A-Za-z0-9_-]|$)" "$f" 2>/dev/null || continue
      p=$(basename "$f"); p="${p%%-*}"
      out="${out}${out:+,}$p"
    done
  fi
  printf '%s' "${out:-none}"
}
stage_master_expected() { # <Pxx> -> mapped stage number(s), space-separated (empty = unmapped)
  # §5.5 table: a master may legitimately be touched again at a later stage
  # (P11 decision changes at 7, P09 closes at 8, P12 note at 8) — list them all
  # so a valid re-fill is never reported as a wrong stage.
  case "$1" in
    P00) echo "1" ;;
    P01) echo "2" ;;
    P12) echo "2 8" ;;
    P02|P03|P04|P05|P11) echo "3" ;;
    P06) echo "4" ;;
    P07) echo "5" ;;
    P09) echo "7 8" ;;
    P08|P10) echo "8" ;;
    *) echo "" ;;
  esac
}
stage_close_check() { # <id> [stage-number] — E127 prerequisites + E145/E146 ordering
  local id="$1" argn="${2:-}" d os reason f rec n prev late line at hts p first missing="" exp_stage
  stage_close_enabled || { echo "agent-gate: stage close disabled (AGENT_GUARD_STAGE_CLOSE=0)"; return 0; }
  d=$(change_dir "$id")
  reason=""
  grep -qE '(确认状态|confirmation)[[:space:]]*(：|:)[[:space:]]*(已整体确认|confirmed)' <(printf '%s\n' "$(cat "$(dp "$d" 00.5-communication.md)" 2>/dev/null)") \
    || reason="00.5 has no user-overall-confirmation record"
  if [[ -z "$reason" ]]; then
    os=$(grep -E '子 Agent 放行' "$(dp "$d" 09-changelog.md)" 2>/dev/null | grep -vc '待' || true)
    [[ "$os" -ge 1 ]] || reason="09 has no completed 子 Agent 放行 record (child-agent release; a '待…' placeholder does not count)"
  fi
  if [[ -n "$reason" ]]; then
    gate_soft GATE-E127 "$id cannot close: $reason — expected: confirmation + child-agent release recorded before closing; allowed: L0 single-line exemption; fix: record both, then re-run --stage close; ref: CHG-125 P2-1 / standards §2.17.2d"
  fi
  # v3.90.5 (CHG-126, P2-5): stage number defaults to "next after the last close".
  n="$argn"
  [[ "$n" =~ ^[1-8]$ ]] || n=$(( $(stage_history_last "$id" 3) + 1 ))
  [[ "$n" -ge 1 && "$n" -le 8 ]] || n=1
  # v3.91.5 (2026-10-27 user directive): closing a stage CERTIFIES that stage's
  # RTVM dimension is already backfilled. Late "fill the matrix at the end" is
  # rejected here, at the stage boundary, not only at stop.
  case "$n" in
    2) rtvm_has "$(dp "$d" 01.5-rtvm-matrix.md)" REQ \
         || stage_gate_fail "G-RTVM门 (stage 2)" "01.5 has no REQ row — the spec stage was not backfilled" "01.5 REQ-xxx row, filled before closing stage 2" ;;
    3) rtvm_has "$(dp "$d" 01.5-rtvm-matrix.md)" DES \
         || stage_gate_fail "G-RTVM门 (stage 3)" "01.5 has no DES row — the design stage was not backfilled" "01.5 DES-xxx row, filled before closing stage 3"
       rtvm_has "$(dp "$d" 01.5-rtvm-matrix.md)" T \
         || stage_gate_fail "G-RTVM门 (stage 3)" "01.5 has no TASK (T-xxx) row — the task stage was not backfilled" "01.5 T-xxx row, filled before closing stage 3" ;;
    4) rtvm_has "$(dp "$d" 01.5-rtvm-matrix.md)" TC \
         || stage_gate_fail "G-RTVM门 (stage 4)" "01.5 has no TC row — the test-plan stage was not backfilled" "01.5 TC-xxx row, filled before closing stage 4" ;;
  esac
  # A) late backfill: a master marked for a FUTURE stage, or stamped after that
  # stage already closed, is evidence of "fill it all at the end" (Q7 forbids it).
  late=""
  for f in "$docs_dir"/project/P*.md; do
    [[ -s "$f" ]] || continue
    # Only THIS change's marker counts; `at=` is the per-change time (provenance
    # `generated_at` is file-global and would compare across changes).
    # v3.91.0 (CHG-127, G14): accept the final-plan HTML-comment shape
    # `<!-- filled-at stage=N chg=CHG by=role -->` and the v3.90.5 alias
    # `> filled-at stage=N change=CHG at=ISO`. `revision` lines are not late.
    line=$(grep -E "filled-at[[:space:]]+stage=[1-8][[:space:]]+(chg|change)=${id}([^A-Za-z0-9_-]|$)" "$f" 2>/dev/null | head -1 || true)
    [[ -n "$line" ]] || continue
    local fa
    fa=$(printf '%s' "$line" | sed -nE 's/.*stage=([1-8]).*/\1/p')
    at=$(printf '%s' "$line" | sed -nE 's/.*[[:space:]]at=([^[:space:]]+).*/\1/p')
    [[ -n "$fa" ]] || continue
    p=$(basename "$f"); p="${p%%-*}"
    if [[ "$line" == *revision* ]]; then continue; fi
    exp_stage=$(stage_master_expected "$p")
    if [[ -n "$exp_stage" ]]; then
      case " $exp_stage " in
        *" $fa "*) ;;
        *) late="$late $p(stage=$fa!=mapped=$exp_stage)"; continue ;;
      esac
    fi
    if [[ "$fa" -gt "$n" ]]; then late="$late $p(stage=$fa>N=$n)"; continue; fi
    hts=$(stage_history_last "$id" 4 "$fa")
    if [[ -n "$at" && -n "$hts" && "$at" > "$hts" ]]; then late="$late $p(at=$at>closed[$fa]=$hts)"; fi
  done
  [[ -z "$late" ]] || die "GATE-E145: $id stage $n late backfill:$late — expected: a master is filled at its mapped stage (filled-at stage=M chg=$id; revision lines exempt); allowed: re-open the stage and fill it there; fix: move the content to the mapped stage and update the marker; ref: CHG-127 G14 / final-plan §5.5"
  # B) the next stage must read what the previous stage backfilled.
  prev=$(stage_history_last "$id" 5 "$(( n - 1 ))")
  if [[ -n "$prev" && "$prev" != "none" ]]; then
    first=$(awk -v m="阶段 $(( n - 1 )) 关闭" 'index($0,m){f=1;next} f && /Observation/ {print; exit}' "$(dp "$d" 09-changelog.md)" 2>/dev/null)
    for p in $(printf '%s' "$prev" | tr ',' ' '); do
      grep -q "$p" 2>/dev/null <<< "$first" || missing="$missing $p"
    done
    [[ -z "$missing" ]] || die "GATE-E146: $id stage $n did not read the previous stage's backfill:$missing — expected: the first Observation after '阶段 $(( n - 1 )) 关闭' names every backfilled master; allowed: an Observation line quoting the anchors; fix: add the read-back Observation, then re-run; ref: CHG-126 P2-5 / Q7"
  fi
  rec=$(stage_backfilled "$d" "$n" "$id")
  f="$repo_root/.agent-state/stage-close.json"
  mkdir -p "$(dirname "$f")" 2>/dev/null || true
  hf="$repo_root/.agent-state/stage-close.tsv"
  [[ -s "$hf" ]] || printf 'ts\tchange\tstage\tstamped_at\tbackfilled\n' > "$hf" 2>/dev/null || true
  printf '%s\t%s\t%s\t%s\t%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || echo unknown)" \
    "$id" "$n" "$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || echo unknown)" "$rec" >> "$hf" 2>/dev/null || true
  printf '{"change":"%s","closed_at":"%s","release":"child-agent","stage":%s,"backfilled":"%s","changelog_lines":%s}\n' \
    "$id" "$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || echo unknown)" "$n" "$rec" \
    "$(wc -l < "$(dp "$d" 09-changelog.md)" 2>/dev/null | tr -d ' ' || echo 0)" > "$f" 2>/dev/null || true
  printf -- '- 阶段 %s 关闭：%s；回填：%s\n' "$n" "$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || echo unknown)" "$rec" >> "$(dp "$d" 09-changelog.md)" 2>/dev/null || true
  echo "agent-gate: stage close recorded for $id (stage=$n backfilled=$rec, $f)"
}
confirm_required_check() { # <id> <code> — E129 (staged) / E130 (preflight) for L2/L3
  local id="$1" code="$2" d risk
  [[ "${AGENT_GUARD_ALLOW_UNCONFIRMED:-}" == "1" ]] && return 0
  [[ "${AGENT_GUARD_STAGE_CLOSE:-1}" != "0" ]] || return 0
  d=$(change_dir "$id" 2>/dev/null || true)
  [[ -d "$d" ]] || return 0
  risk=$(sed -n 's/.*"risk_level":[[:space:]]*"\(L[0-3]\)".*/\1/p' "$d/00-governance.json" 2>/dev/null | head -1)
  case "$risk" in L2|L3) ;; *) return 0 ;; esac
  grep -qE '(确认状态|confirmation)[[:space:]]*(：|:)[[:space:]]*(已整体确认|confirmed)' <(printf '%s\n' "$(cat "$(dp "$d" 00.5-communication.md)" 2>/dev/null)") \
    && return 0
  if [[ "$code" == "E129" ]]; then
    die "GATE-E129: $id is $risk but 00.5 has no user-overall-confirmation — expected: '确认状态：已整体确认' before code evidence enters the staged face; allowed: record the user's overall confirmation; fix: present the communication draft and record it, then re-run; ref: CHG-125 P2-3 / standards §2.17.2d"
  fi
  die "GATE-E130: $id is $risk but 00.5 has no user-overall-confirmation — expected: '确认状态：已整体确认' before the preflight probe accepts evidence; allowed: record the user's overall confirmation; fix: record it, then re-run preflight; ref: CHG-125 P2-3 / standards §2.17.2d"
}
# v3.90.5 (CHG-126, P2-2/P2-3): consume the decision the engine already wrote.
