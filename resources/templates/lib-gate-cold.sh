#!/usr/bin/env bash
# lib-gate-cold.sh — cold-path subcommand handlers lazy-loaded by agent-gate (ITEM-45)
if [[ "${_LIB_GATE_COLD_LOADED:-0}" != "1" ]]; then
_LIB_GATE_COLD_LOADED=1
_cdp() { # <change-dir> <legacy-name> -> resolved artifact path (delegates to dp)
  declare -F dp >/dev/null 2>&1 || { echo "agent-gate: FATAL — dp() dual-name resolver missing from lib-gate-docs.sh" >&2; exit 2; }
  dp "$1" "$2"
}
_cdp_list() { # <change-dir> <legacy-name...> -> resolved paths, one per line, first occurrence only
  local d="$1" n p; shift; local -a seen=()
  for n in "$@"; do
    p=$(_cdp "$d" "$n")
    [[ " ${seen[*]} " == *" $p "* ]] && continue
    seen+=("$p"); printf '%s\n' "$p"
  done
}
_cdl() { # <change-dir> <legacy-name> <legacy-label> -> legacy label verbatim, or the v5 piece name once resolved
  local p; p=$(_cdp "$1" "$2")
  if [[ "${p##*/}" == "$2" ]]; then printf '%s' "$3"; else printf '%s' "${p##*/}"; fi
}
process_honesty_summary() { # <chg> -> P3 honesty summary line (ITEM-23)
  local id="$1" d lg rf redf ac_ok="no" docs_ok="no" pw_ok="no" red_ok="no" retries=0
  d=$(change_dir "$id" 2>/dev/null || true)
  rf=$(stage_receipt_file "$id")
  [[ -s "$rf" ]] && grep -qE $'\tbegin\t' "$rf" 2>/dev/null && ac_ok="yes"
  if [[ -n "$d" && -f "$(_cdp "$d" 00-intent.md)" ]]; then
    if git -C "$repo_root" check-ignore -q "$(_cdp "$d" 00-intent.md)" 2>/dev/null; then
      docs_ok="gitignored"
    elif git -C "$repo_root" cat-file -e "HEAD:$(_cdp "$d" 00-intent.md)" 2>/dev/null; then
      docs_ok="yes"
    fi
  fi
  lg="$repo_root/.agent-state/pre-write-ledger.tsv"
  if [[ -s "$lg" ]] && awk -F'\t' -v id="$id" '$2==id && $4=="pass"{f=1;exit} END{exit !f}' "$lg" 2>/dev/null; then
    pw_ok="yes"
  fi
  redf=$(git -C "$repo_root" rev-parse --git-path "agent-governance/red-receipts/${id}.json" 2>/dev/null || true)
  [[ -n "$redf" && "$redf" != /* ]] && redf="$repo_root/$redf"
  [[ -n "$redf" && -s "$redf" ]] && grep -qE '"exit_code":[1-9]' "$redf" 2>/dev/null && red_ok="yes"
  if [[ -s "$repo_root/.agent-state/pre-commit-streak.tsv" ]]; then
    retries=$(awk -F'\t' -v id="$id" '$1==id{print $2; exit}' "$repo_root/.agent-state/pre-commit-streak.tsv" 2>/dev/null || echo 0)
    [[ "$retries" =~ ^[0-9]+$ ]] || retries=0
  fi
  local hot="none" lim="${AGENT_GUARD_REWORK_WARN_AT:-3}"
  if [[ -s "$lg" && "$lim" =~ ^[1-9][0-9]*$ ]]; then
    hot=$(awk -F'\t' -v id="$id" -v lim="$lim" '$2==id && $4=="pass"{c[$3]++} END{s=""; for(f in c) if(c[f]>=lim) s=s (s?",":"") f "(" c[f] "x)"; print (s==""?"none":s)}' "$lg" 2>/dev/null || echo none)
  fi
  printf '过程诚实度摘要：active_change_before_code=%s | docs_committed_before_code=%s | pre_write_hook_observed=%s | red_receipt_verified=%s | gate_probe_retries_before_pass=%s | rework_hotspots=%s' \
    "$ac_ok" "$docs_ok" "$pw_ok" "$red_ok" "$retries" "$hot"
}
_cold_sha256() { _cold_sha_stdin < "$1"; }
_cold_str_sha256() { printf '%s' "$1" | _cold_sha_stdin; }
_cold_norm_cmd() { # <cmd> -> trimmed single-spaced command
  printf '%s' "$1" | sed -E 's/^[[:space:]]+//;s/[[:space:]]+$//;s/[[:space:]]+/ /g'
}
_cold_layer_rank() { # <unit|api|e2e|manual> -> 1|2|3|0
  case "$1" in
    unit) echo 1 ;;
    api)  echo 2 ;;
    e2e|manual) echo 3 ;;
    *) echo 0 ;;
  esac
}
_cold_diag_section() { # <01-diagnosis.md> <bug-id> -> prints relevant section
  local f="$1" bid="$2" re_bid
  [[ -s "$f" ]] || return 0
  re_bid=$(printf '%s' "$bid" | sed 's/[.[\*^$]/\\&/g')
  if [[ "$(basename "$(dirname "$f")")" =~ ^BATCH- ]] && grep -qE "^##[[:space:]]+${re_bid}([[:space:]]|\$)" "$f" 2>/dev/null; then
    awk -v re="^##[[:space:]]+${re_bid}([[:space:]]|$)" '
      $0 ~ re { on=1; print; next }
      on && /^##[[:space:]]/ { exit }
      on { print }
    ' "$f" 2>/dev/null
  else
    cat "$f"
  fi
}
_cold_diag_field() { # <text> <label> -> trimmed cell value
  local txt="$1" lbl="$2"
  printf '%s\n' "$txt" | awk -F'|' -v k="$lbl" '
    /^[[:space:]]*\|/ {
      c2=$2; gsub(/<!--[^>]*-->/,"",c2); gsub(/^[[:space:]]+|[[:space:]]+$/,"",c2)
      if (c2 == k) {
        c3=$3; gsub(/<!--[^>]*-->/,"",c3); gsub(/^[[:space:]]+|[[:space:]]+$/,"",c3)
        print c3; exit
      }
    }' 2>/dev/null || true
}
classify_red_output() { # <rc> <outfile> -> red-assertion | red-error | unclassified
  local rc="$1" outf="$2" custom_re=""
  if [[ -f "$repo_root/.agent-governance.yml" ]]; then
    custom_re=$(sed -nE 's/^[[:space:]]*red_classifier:[[:space:]]*//p' "$repo_root/.agent-governance.yml" 2>/dev/null | head -1 | sed -E 's/[[:space:]]*#.*$//;s/^[[:space:]]+//;s/[[:space:]]+$//;s/^["'\'']//;s/["'\'']$//' || true)
  fi
  if [[ "$rc" -eq 126 || "$rc" -eq 127 ]]; then
    echo "red-error"; return 0
  fi
  if grep -qiE 'command not found|No such file|ModuleNotFoundError|ImportError|SyntaxError|Cannot find module|collected 0 items|no tests ran' "$outf" 2>/dev/null; then
    echo "red-error"; return 0
  fi
  if [[ -n "$custom_re" ]] && grep -qE "$custom_re" "$outf" 2>/dev/null; then
    echo "red-assertion"; return 0
  fi
  if grep -qE 'FAIL|FAILED|AssertionError|expected|not ok|Failures:[[:space:]]*[1-9]|[1-9][0-9]*[[:space:]]+failed' "$outf" 2>/dev/null; then
    echo "red-assertion"; return 0
  fi
  echo "unclassified"
}
record_red_cmd() { # <chg> [--layer L] [--target-tests T] [--accept-unclassified R] -- <cmd...> — ITEM-21 / E-1 / E-4
  local id="" layer="unit" target_tests="" accept_reason="" cmd="" rc=0 rf d ts sha f05
  local tmpout out_sha out_tail cls
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --) shift; break ;;
      --layer)
        [[ -n "${2:-}" ]] || { echo "agent-gate: record-red --layer requires unit|api|e2e|manual" >&2; exit 2; }
        layer="$2"; shift 2 ;;
      --target-tests)
        [[ -n "${2:-}" ]] || { echo "agent-gate: record-red --target-tests requires a value" >&2; exit 2; }
        target_tests="$2"; shift 2 ;;
      --accept-unclassified)
        [[ -n "${2:-}" ]] || { echo "agent-gate: record-red --accept-unclassified requires a reason" >&2; exit 2; }
        accept_reason="$2"; shift 2 ;;
      -*) echo "agent-gate: record-red unknown option '$1'" >&2; exit 2 ;;
      *)
        if [[ -z "$id" ]]; then id="$1"; shift
        else break; fi ;;
    esac
  done
  case "$layer" in unit|api|e2e|manual) ;; *) echo "agent-gate: record-red invalid --layer '$layer' (expected unit|api|e2e|manual)" >&2; exit 2 ;; esac
  cmd="$*"
  if [[ -z "$id" || -z "$cmd" ]] || [[ ! "$id" =~ ^[A-Za-z0-9][A-Za-z0-9_-]*$ ]]; then
    echo "agent-gate: usage: scripts/agent-gate record-red <change-id> [--layer unit|api|e2e|manual] [--target-tests <spec>] [--accept-unclassified <reason>] -- <failing-test-cmd>" >&2; exit 2
  fi
  d=$(change_dir "$id" 2>/dev/null || true)
  [[ -d "$d" ]] || is_change_card "$id" || { echo "agent-gate: record-red unknown change: $id" >&2; exit 2; }
  # E-4: verify red layer >= bug_ref discovery layer when declared in 01-diagnosis.md
  if [[ -d "$d" && -s "$d/00-governance.json" ]]; then
    local rec brefs bref bgdir diag_txt d_layer_raw d_layer l_rank d_rank
    rec=$(gov_record "$d/00-governance.json" "$id" 2>/dev/null || true)
    if [[ -n "$rec" ]] && grep -q '"bug_ref"' <<< "$rec"; then
      brefs=$(json_field_values "$rec" bug_ref 2>/dev/null || true)
      l_rank=$(_cold_layer_rank "$layer")
      for bref in $brefs; do
        bgdir=$(bug_group_dir "$bref" 2>/dev/null || true)
        [[ -n "$bgdir" && -s "$bgdir/01-diagnosis.md" ]] || continue
        diag_txt=$(_cold_diag_section "$bgdir/01-diagnosis.md" "$bref")
        d_layer_raw=$(_cold_diag_field "$diag_txt" "发现层")
        d_layer=$(printf '%s' "$d_layer_raw" | tr -d '`' | sed -E 's/^[[:space:]]*([A-Za-z0-9_-]+).*/\1/' | tr '[:upper:]' '[:lower:]')
        d_rank=$(_cold_layer_rank "$d_layer")
        if [[ "$d_rank" -gt 0 && "$l_rank" -lt "$d_rank" ]]; then
          echo "agent-gate: record-red refused (E-4) — --layer '$layer' (rank $l_rank) is lower than discovery layer '$d_layer' (rank $d_rank) in $bref" >&2
          exit 2
        fi
      done
    fi
  fi
  tmpout=$(mktemp "${TMPDIR:-/tmp}/ag-red.XXXXXX")
  if [[ $# -eq 1 ]]; then
    bash -lc "$1" >"$tmpout" 2>&1 || rc=$?
  else
    "$@" >"$tmpout" 2>&1 || rc=$?
  fi
  out_sha=$(_cold_sha256 "$tmpout")
  out_tail=$(tail -n 20 "$tmpout" 2>/dev/null | tr '\t\r\n' '   ' | cut -c1-400 || true)
  cls=$(classify_red_output "$rc" "$tmpout")
  rm -f "$tmpout"
  if [[ "$rc" -eq 0 ]]; then
    echo "agent-gate: record-red refused — command exited 0 (a red-first receipt requires a failing test): $cmd" >&2; exit 2
  fi
  if [[ "$cls" == "red-error" ]]; then
    echo "agent-gate: record-red refused (class=red-error, rc=$rc) — infrastructure/syntax/command error is not a test failure: ${out_tail:-$cmd}" >&2; exit 2
  fi
  if [[ "$cls" == "unclassified" && -z "$accept_reason" ]]; then
    echo "agent-gate: record-red refused (class=unclassified, rc=$rc) — output matched no assertion signature; fix test output or pass --accept-unclassified <reason>" >&2; exit 2
  fi
  if [[ "$cls" == "unclassified" ]]; then
    mkdir -p "$repo_root/.agent-state" 2>/dev/null || true
    friction_append RED_UNCLASSIFIED ADVISORY "$id: $accept_reason ($cmd)"
  fi
  rf=$(git -C "$repo_root" rev-parse --git-path "agent-governance/red-receipts/${id}.json" 2>/dev/null || true)
  [[ -n "$rf" ]] || rf="$repo_root/.git/agent-governance/red-receipts/${id}.json"
  [[ "$rf" != /* ]] && rf="$repo_root/$rf"
  mkdir -p "$(dirname "$rf")" 2>/dev/null || { echo "agent-gate: record-red cannot create receipt dir" >&2; exit 2; }
  ts=$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || echo unknown)
  sha=$(tracked_tree_sha 2>/dev/null || echo unknown)
  local ncmd ncmd_sha
  ncmd=$(_cold_norm_cmd "$cmd")
  ncmd_sha=$(_cold_str_sha256 "$ncmd")
  printf '{"change_id":"%s","cmd":"%s","norm_cmd":"%s","norm_cmd_sha":"%s","exit_code":%s,"class":"%s","layer":"%s","target_tests":"%s","output_sha":"%s","output_tail":"%s","unclassified_reason":"%s","recorded_at":"%s","tree_sha":"%s"}\n' \
    "$(json_escape "$id")" "$(json_escape "$cmd")" "$(json_escape "$ncmd")" "$(json_escape "$ncmd_sha")" "$rc" \
    "$(json_escape "$cls")" "$(json_escape "$layer")" "$(json_escape "$target_tests")" \
    "$(json_escape "$out_sha")" "$(json_escape "$out_tail")" "$(json_escape "$accept_reason")" \
    "$ts" "${sha:-unknown}" > "$rf"
  f05=$(_cdp "$d" 05-test-results.md)
  if [[ -d "$d" && -f "$f05" ]] && ! grep -qE '^[[:space:]]*red_repro:' "$f05" 2>/dev/null; then
    printf '\nred_repro: %s -> FAIL rc=%s (%s/%s) @ %s\n' "$cmd" "$rc" "$cls" "$layer" "$ts" >> "$f05"
  fi
  echo "agent-gate: red receipt recorded ($id rc=$rc class=$cls layer=$layer -> $rf)"
}
record_green_cmd() { # <chg> -- <cmd...> — E-2 green receipt verification
  local id="${1:-}" cmd="" rc=0 rf gf d ts sha f05 red_rec red_cmd red_tree red_cls
  local ncmd red_ncmd red_ncmd_sha ncmd_sha tmpout out_sha
  shift || true
  [[ "${1:-}" == "--" ]] && shift
  cmd="$*"
  if [[ -z "$id" || -z "$cmd" ]] || [[ ! "$id" =~ ^[A-Za-z0-9][A-Za-z0-9_-]*$ ]]; then
    echo "agent-gate: usage: scripts/agent-gate record-green <change-id> -- <passing-test-cmd>" >&2; exit 2
  fi
  d=$(change_dir "$id" 2>/dev/null || true)
  [[ -d "$d" ]] || is_change_card "$id" || { echo "agent-gate: record-green unknown change: $id" >&2; exit 2; }
  rf=$(git -C "$repo_root" rev-parse --git-path "agent-governance/red-receipts/${id}.json" 2>/dev/null || true)
  [[ -n "$rf" ]] || rf="$repo_root/.git/agent-governance/red-receipts/${id}.json"
  [[ "$rf" != /* ]] && rf="$repo_root/$rf"
  [[ -s "$rf" ]] || { echo "agent-gate: record-green refused — no red receipt found for $id (run record-red first)" >&2; exit 2; }
  red_rec=$(cat "$rf" 2>/dev/null || true)
  red_cmd=$(json_field "$red_rec" cmd)
  red_ncmd_sha=$(json_field "$red_rec" norm_cmd_sha)
  red_tree=$(json_field "$red_rec" tree_sha)
  red_cls=$(json_field "$red_rec" class)
  if [[ "$red_cls" == "red-error" ]]; then
    echo "agent-gate: record-green refused — red receipt class is red-error" >&2; exit 2
  fi
  ncmd=$(_cold_norm_cmd "$cmd")
  ncmd_sha=$(_cold_str_sha256 "$ncmd")
  if [[ -n "$red_ncmd_sha" ]]; then
    if [[ "$ncmd_sha" != "$red_ncmd_sha" ]]; then
      echo "agent-gate: record-green refused — command mismatch (red_sha='$red_ncmd_sha', green_sha='$ncmd_sha')" >&2; exit 2
    fi
  else
    red_ncmd=$(_cold_norm_cmd "$red_cmd")
    if [[ "$ncmd" != "$red_ncmd" ]]; then
      echo "agent-gate: record-green refused — command mismatch (red='$red_ncmd', green='$ncmd')" >&2; exit 2
    fi
  fi
  sha=$(tracked_tree_sha 2>/dev/null || echo unknown)
  if [[ -n "$red_tree" && "$red_tree" != "unknown" && "$sha" == "$red_tree" ]]; then
    echo "agent-gate: record-green refused — tracked_tree_sha ($sha) is unchanged since red receipt (cannot claim green without code/test change)" >&2; exit 2
  fi
  tmpout=$(mktemp "${TMPDIR:-/tmp}/ag-green.XXXXXX")
  if [[ $# -eq 1 ]]; then
    bash -lc "$1" >"$tmpout" 2>&1 || rc=$?
  else
    "$@" >"$tmpout" 2>&1 || rc=$?
  fi
  out_sha=$(_cold_sha256 "$tmpout")
  rm -f "$tmpout"
  if [[ "$rc" -ne 0 ]]; then
    echo "agent-gate: record-green refused — command exited $rc (green receipt requires rc=0): $cmd" >&2; exit 2
  fi
  gf=$(git -C "$repo_root" rev-parse --git-path "agent-governance/green-receipts/${id}.json" 2>/dev/null || true)
  [[ -n "$gf" ]] || gf="$repo_root/.git/agent-governance/green-receipts/${id}.json"
  [[ "$gf" != /* ]] && gf="$repo_root/$gf"
  mkdir -p "$(dirname "$gf")" 2>/dev/null || { echo "agent-gate: record-green cannot create receipt dir" >&2; exit 2; }
  ts=$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || echo unknown)
  printf '{"change_id":"%s","cmd":"%s","norm_cmd":"%s","exit_code":0,"recorded_at":"%s","tree_sha":"%s","red_tree_sha":"%s","output_sha":"%s"}\n' \
    "$(json_escape "$id")" "$(json_escape "$cmd")" "$(json_escape "$ncmd")" "$ts" \
    "${sha:-unknown}" "${red_tree:-unknown}" "$(json_escape "$out_sha")" > "$gf"
  f05=$(_cdp "$d" 05-test-results.md)
  if [[ -d "$d" && -f "$f05" ]] && ! grep -qE '^[[:space:]]*green_after:' "$f05" 2>/dev/null; then
    printf '\ngreen_after: %s -> PASS rc=0 @ %s\n' "$cmd" "$ts" >> "$f05"
  fi
  echo "agent-gate: green receipt recorded ($id rc=0 -> $gf)"
}
escape_cmd() { # <BUG-id> --should-catch <layer> — E-6 post-claim defect escape registration
  local bug_id="" should_catch="" bgdir diagf sec_txt rel_land reg_ref="" evalf tmpf
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --should-catch)
        [[ -n "${2:-}" ]] || { echo "agent-gate: escape --should-catch requires a layer" >&2; exit 2; }
        should_catch="$2"; shift 2 ;;
      -*) echo "agent-gate: escape unknown option '$1'" >&2; exit 2 ;;
      *)
        [[ -z "$bug_id" ]] || { echo "agent-gate: escape unexpected argument '$1'" >&2; exit 2; }
        bug_id="$1"; shift ;;
    esac
  done
  case "$should_catch" in
    需求|设计|编码前置|测试|门禁|运行监控|无) ;;
    *) echo "agent-gate: usage: scripts/agent-gate escape <BUG-id> --should-catch <需求|设计|编码前置|测试|门禁|运行监控|无>" >&2; exit 2 ;;
  esac
  if [[ -z "$bug_id" ]] || [[ ! "$bug_id" =~ ^BUG-[A-Za-z0-9._-]+$ ]]; then
    echo "agent-gate: escape invalid BUG-id '$bug_id'" >&2; exit 2
  fi
  bgdir=$(bug_group_dir "$bug_id" 2>/dev/null || true)
  [[ -n "$bgdir" && -s "$bgdir/01-diagnosis.md" ]] || { echo "agent-gate: escape defect group not found for $bug_id" >&2; exit 2; }
  diagf="$bgdir/01-diagnosis.md"
  sec_txt=$(_cold_diag_section "$diagf" "$bug_id")
  if ! grep -qE 'escaped_after_claim:[[:space:]]*yes' <<< "$sec_txt" 2>/dev/null; then
    local re_bugid
    re_bugid=$(printf '%s' "$bug_id" | sed 's/[.[\*^$()+?{}|]/\\&/g')
    if [[ "$(basename "$bgdir")" =~ ^BATCH- ]] && grep -qE "^##[[:space:]]+${re_bugid}([[:space:]]|\$)" "$diagf" 2>/dev/null; then
      tmpf=$(mktemp "${TMPDIR:-/tmp}/ag-esc.XXXXXX")
      awk -v bid="$re_bugid" -v sc="$should_catch" '
        $0 ~ ("^##[[:space:]]+" bid "([[:space:]]|$)") { in_sec=1 }
        in_sec && /^##[[:space:]]/ && $0 !~ ("^##[[:space:]]+" bid "([[:space:]]|$)") && !done {
          print "- escaped_after_claim: yes"
          print "- **应捕获层（escape）**：" sc
          done=1; in_sec=0
        }
        { print }
        END {
          if (!done) {
            print "- escaped_after_claim: yes"
            print "- **应捕获层（escape）**：" sc
          }
        }' "$diagf" > "$tmpf" && mv "$tmpf" "$diagf"
    else
      printf '\n- escaped_after_claim: yes\n- **应捕获层（escape）**：%s\n' "$should_catch" >> "$diagf"
    fi
  fi
  if [[ -s "$bgdir/04-matrix.md" ]]; then
    reg_ref=$(_cold_diag_section "$bgdir/04-matrix.md" "$bug_id" | grep -oE 'TC-[A-Za-z0-9_-]+' | head -1 || true)
  fi
  rel_land="${bgdir#"$repo_root"/}"
  evalf="$repo_root/.agent-state/eval-cases.tsv"
  mkdir -p "$(dirname "$evalf")" 2>/dev/null || true
  [[ -s "$evalf" ]] || printf 'case_id\tsource\tbug_id\tcaptured_layer\tlanding\tregression_ref\n' > "$evalf"
  tmpf=$(mktemp "${TMPDIR:-/tmp}/ag-eval.XXXXXX")
  awk -F'\t' -v OFS='\t' -v cid="EC-${bug_id}" -v bid="$bug_id" -v layer="$should_catch" -v land="$rel_land" -v ref="$reg_ref" '
    NR==1 { print; next }
    $1==cid { print cid, "escape", bid, layer, land, ref; seen=1; next }
    { print }
    END { if (!seen) print cid, "escape", bid, layer, land, ref }
  ' "$evalf" > "$tmpf" && mv "$tmpf" "$evalf"
  echo "agent-gate: escape recorded ($bug_id -> should_catch=$should_catch, $evalf)"
}
start_cmd() { # <chg> [--risk L0|L1|L2|L3] — ITEM-25
  local id="" risk="L1" d nc="" _self_bin=""
  _self_bin="${_AG_SELF_BIN:-$_AG_SELF_DIR/agent-gate.sh}"
  [[ -f "$repo_root/$scripts_dir/agent-gate" ]] && _self_bin="$repo_root/$scripts_dir/agent-gate"
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --risk)
        [[ -n "${2:-}" ]] || { echo "agent-gate: start --risk needs L0|L1|L2|L3" >&2; exit 2; }
        risk="$2"; shift 2 ;;
      L0|L1|L2|L3) risk="$1"; shift ;;
      -*) echo "agent-gate: start unknown option '$1'" >&2; exit 2 ;;
      *)
        [[ -z "$id" ]] || { echo "agent-gate: start unexpected argument '$1'" >&2; exit 2; }
        id="$1"; shift ;;
    esac
  done
  case "$risk" in L0|L1|L2|L3) ;; *) echo "agent-gate: start invalid risk '$risk'" >&2; exit 2 ;; esac
  if [[ -z "$id" ]] || [[ ! "$id" =~ ^[A-Za-z0-9][A-Za-z0-9_-]*$ ]]; then
    echo "agent-gate: usage: scripts/agent-gate start <change-id> [--risk L0|L1|L2|L3]" >&2; exit 2
  fi
  d=$(change_dir "$id")
  if [[ ! -d "$d" ]] && ! is_change_card "$id"; then
    for nc in "$repo_root/$scripts_dir/new-change" "$repo_root/scripts/new-change" "$repo_root/scripts/new-change.sh" "$repo_root/resources/templates/new-change.sh"; do
      if [[ -f "$nc" ]]; then
        bash "$nc" "$id" --risk "$risk" || exit $?
        break
      fi
    done
    d=$(change_dir "$id")
    if [[ ! -d "$d" ]] && ! is_change_card "$id"; then
      scaffold_change "$id" "$risk"
    fi
  fi
  bash "$_self_bin" session-start >/dev/null 2>&1 || true
  if bash "$_self_bin" begin "$id" >/dev/null 2>&1; then
    echo "agent-gate: start complete ($id risk=$risk active)"
  else
    echo "agent-gate: start initialized ($id risk=$risk -> $d); fill entry artifacts then run: scripts/agent-gate begin $id"
  fi
}
advance_cmd() { # [chg] — ITEM-26
  local id="${1:-}" rf _self_bin="" cur_ac=""
  _self_bin="${_AG_SELF_BIN:-$_AG_SELF_DIR/agent-gate.sh}"
  [[ -f "$repo_root/$scripts_dir/agent-gate" ]] && _self_bin="$repo_root/$scripts_dir/agent-gate"
  [[ -n "$id" ]] || id=$(active_change_quiet)
  [[ -n "$id" ]] || { echo "agent-gate: advance needs a change id or active change" >&2; exit 2; }
  rf=$(stage_receipt_file "$id")
  cur_ac=$(active_change_quiet)
  if is_change_card "$id"; then
    if [[ "$cur_ac" != "$id" || ! -s "$rf" ]] || ! grep -qE $'\tbegin\t' "$rf" 2>/dev/null; then
      echo "agent-gate: advancing $id -> begin (change-card)"
      bash "$_self_bin" begin "$id"; return $?
    fi
    echo "agent-gate: advancing $id -> preflight (change-card)"
    bash "$_self_bin" preflight "$id"; return $?
  fi
  if [[ "$cur_ac" != "$id" || ! -s "$rf" ]] || ! grep -qE $'\tbegin\t' "$rf" 2>/dev/null; then
    echo "agent-gate: advancing $id -> begin"
    bash "$_self_bin" begin "$id"
  elif ! stage_receipt_valid "$id" spec; then
    echo "agent-gate: advancing $id -> spec"
    bash "$_self_bin" --stage spec
  elif is_v5_light_change "$id"; then
    if light_verify_result_ok "$(dp "$(change_dir "$id")" 05-test-results.md)"; then
      echo "agent-gate: advancing $id -> preflight"
      bash "$_self_bin" preflight "$id" || return $?
      echo "agent-gate: next: scripts/agent-gate --stage stop"
    else
      echo "agent-gate: implement and record a successful run in 03-verify.md before delivery" >&2
      return 1
    fi
  elif ! stage_receipt_valid "$id" design; then
    echo "agent-gate: advancing $id -> design"
    bash "$_self_bin" --stage design
  elif ! stage_receipt_valid "$id" testplan; then
    echo "agent-gate: advancing $id -> testplan"
    bash "$_self_bin" --stage testplan
  else
    echo "agent-gate: advancing $id -> preflight"
    bash "$_self_bin" preflight "$id"
  fi
}
next_cmd() { # [chg] [--json] — ITEM-27 read-only wizard
  local id="" jmode=0 cur_ac rf cur_stage="none" next_cmd_str="" d _blk_raw="" _ln _nr _v5light=0 _v5deliv
  local -a blockers
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --json) jmode=1 ;;
      -*) echo "agent-gate: next unknown option '$1'" >&2; exit 2 ;;
      *) id="$1" ;;
    esac
    shift
  done
  [[ -n "$id" ]] || id=$(active_change_quiet)
  cur_ac=$(active_change_quiet)
  if [[ -z "$id" && -d "$change_root" ]]; then
    local _pend="" _pd _pn _pids _pc=0
    for _pd in "$change_root"/*/; do
      [[ -d "$_pd" && -s "$_pd/00-governance.json" ]] || continue
      if is_batch_dir "$_pd"; then _pids=$(change_ids_in_dir "${_pd%/}" 2>/dev/null || true); else _pids=$(basename "${_pd%/}"); fi
      for _pn in $_pids; do
        [[ -e "$_pd/09-changelog.md" ]] && { ! is_batch_dir "$_pd" || grep -qE "$(anchor_re "$_pn")" "$_pd/09-changelog.md" 2>/dev/null; } && continue
        [[ -e "$_pd/05-delivery.md" ]] && grep -qE "$(anchor_re "$_pn")" "$_pd/05-delivery.md" 2>/dev/null && continue
        _pend="$_pn"; _pc=$((_pc + 1))
      done
    done
    [[ "$_pc" -eq 1 ]] && id="$_pend"
  fi
  if [[ -z "$id" ]]; then
    cur_stage="uninitialized"
    next_cmd_str="scripts/agent-gate start CHG-xxx --risk L1"
    blockers+=("no active change pointer")
  elif is_change_card "$id"; then
    rf=$(stage_receipt_file "$id")
    if [[ "$cur_ac" != "$id" || ! -s "$rf" ]] || ! grep -qE $'\tbegin\t' "$rf" 2>/dev/null; then
      cur_stage="entry"
      next_cmd_str="scripts/agent-gate begin $id"
    else
      cur_stage="ready_for_stop"
      next_cmd_str="scripts/agent-gate --stage stop"
    fi
    _blk_raw=$( ( validate_change_card "$id" ) 2>&1 ) || {
      while IFS= read -r _ln; do [[ -n "$_ln" ]] && blockers+=("$_ln"); done <<< "$_blk_raw"
    }
  else
    d=$(change_dir "$id" 2>/dev/null || true)
    if [[ ! -d "$d" ]]; then
      cur_stage="missing"
      next_cmd_str="scripts/agent-gate start $id --risk L1"
      blockers+=("missing change directory $d")
    else
      rf=$(stage_receipt_file "$id")
      # v5 L0/L1 skeletons carry no 05-delivery (the v5 name of 09-changelog), so the delivery leg would never be satisfied there.
      _nr=$(sed -n 's/.*"risk_level"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$d/00-governance.json" 2>/dev/null | head -1)
      _v5light=0; is_v5_core_layout "$d" && [[ "$_nr" == "L0" || "$_nr" == "L1" ]] && _v5light=1
      _v5deliv=$(_cdp "$d" 09-changelog.md); (( _v5light )) && _v5deliv=$(_cdp "$d" 05-test-results.md)
      if [[ "$cur_ac" != "$id" || ! -s "$rf" ]] || ! grep -qE $'\tbegin\t' "$rf" 2>/dev/null; then
        cur_stage="entry"
        next_cmd_str="scripts/agent-gate begin $id"
      elif ! stage_receipt_valid "$id" spec; then
        cur_stage="spec"
        next_cmd_str="scripts/agent-gate --stage spec"
      elif (( _v5light )) && ! light_verify_result_ok "$_v5deliv"; then
        cur_stage="implementation"
        next_cmd_str="scripts/agent-gate advance $id"
      elif (( !_v5light )) && ! stage_receipt_valid "$id" design; then
        cur_stage="design"
        next_cmd_str="scripts/agent-gate --stage design"
      elif (( !_v5light )) && ! stage_receipt_valid "$id" testplan; then
        cur_stage="testplan"
        next_cmd_str="scripts/agent-gate --stage testplan"
      elif [[ ! -s "$(_cdp "$d" 05-test-results.md)" || ! -s "$_v5deliv" ]]; then
        cur_stage="implementation"
        next_cmd_str="scripts/agent-gate --stage staged"
      else
        cur_stage="delivery"
        next_cmd_str="scripts/agent-gate --stage stop"
      fi
      _blk_raw=$( ( die() { printf '%s\n' "$*"; }; required_docs_present "$id" entry; validate_governance_state "$id" ) 2>&1 || true )
      while IFS= read -r _ln; do
        [[ "$_ln" == *GATE-E[0-9]* ]] && blockers+=("$_ln")
      done <<< "$_blk_raw"
    fi
  fi
  local _n_tier="mid" _n_edoc="AGENTS.md" _n_gmode="guided" _n_sp="" _n_js _n_bytes
  _n_tier=$(_cold_resolve_model_tier "" "" "" 2>/dev/null || echo mid)
  if [[ -s "$repo_root/.agent-state/runtime-profile.json" ]] && ! grep -qE '^[[:space:]]*model_tier:' "$repo_root/.agent-governance.yml" 2>/dev/null; then
    local _rt_mt; _rt_mt=$(sed -nE 's/.*"model_tier"[[:space:]]*:[[:space:]]*"([^"]+)".*/\1/p' "$repo_root/.agent-state/runtime-profile.json" | head -n 1 || true)
    case "$_rt_mt" in high|mid|low) _n_tier="$_rt_mt" ;; esac
  fi
  case "$_n_tier" in low) _n_edoc="AGENTS.lite.md"; _n_gmode="atomic" ;; high) _n_gmode="full" ;; esac
  if [[ "$jmode" -eq 1 ]]; then
    if [[ "$_n_tier" == "low" ]]; then
      _n_sp="Run: $next_cmd_str; read AGENTS.lite.md (1 step only)"
      local -a _low_b=()
      local _nb
      for _nb in ${blockers[@]+"${blockers[@]}"}; do
        [[ ${#_low_b[@]} -ge 3 ]] && break
        _low_b+=("$(printf '%.140s' "$_nb")")
      done
      _n_js=$(printf '{"change_id":"%s","current_stage":"%s","next_command":"%s","blockers":%s,"model_tier":"low","entry_doc":"%s","guidance_mode":"%s","step_prompt":"%s"}' \
        "$(json_escape "${id:-none}")" "$(json_escape "$cur_stage")" "$(json_escape "$next_cmd_str")" \
        "$(djson_arr ${_low_b[@]+"${_low_b[@]}"})" "$_n_edoc" "$_n_gmode" "$(json_escape "$_n_sp")")
      _n_bytes=$(LC_ALL=C printf '%s\n' "$_n_js" | wc -c | tr -d '[:space:]')
      if [[ "${_n_bytes:-0}" -gt 2048 ]]; then
        _n_js=$(printf '{"change_id":"%s","current_stage":"%s","next_command":"%s","blockers":["truncated; run scripts/agent-gate fix --dry-run"],"model_tier":"low","entry_doc":"%s","guidance_mode":"%s","step_prompt":"%s"}' \
          "$(json_escape "$(printf '%.64s' "${id:-none}")")" "$(json_escape "$cur_stage")" "$(json_escape "$(printf '%.200s' "$next_cmd_str")")" "$_n_edoc" "$_n_gmode" "$(json_escape "$(printf '%.200s' "$_n_sp")")")
      fi
      printf '%s\n' "$_n_js"
    else
      printf '{"change_id":"%s","current_stage":"%s","next_command":"%s","blockers":%s,"model_tier":"%s","entry_doc":"%s","guidance_mode":"%s"}\n' \
        "$(json_escape "${id:-none}")" "$(json_escape "$cur_stage")" "$(json_escape "$next_cmd_str")" \
        "$(djson_arr ${blockers[@]+"${blockers[@]}"})" "$_n_tier" "$_n_edoc" "$_n_gmode"
    fi
  else
    echo "next: change=${id:-none} stage=$cur_stage next_command='$next_cmd_str' model_tier=$_n_tier entry_doc=$_n_edoc"
    if [[ -n "${blockers[*]+x}" ]]; then
      local _b
      for _b in "${blockers[@]}"; do echo "  blocker: $_b"; done
    fi
  fi
}
fix_cmd() { # [<chg>] [--dry-run] [--json] [--only <rule>] — mechanical auto-healer v2
  local id="" dry_run=0 jmode=0 only="all" d fixed=0 req sp="" p lbl
  local planned_json="" planned_text="" rl="" f_rtvm f_masters f_deploy f_tasks f_intent f_spec _v5 _rtvm_body _fx_light _fx_risk
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --dry-run) dry_run=1 ;;
      --json)    jmode=1 ;;
      --only)
        shift
        [[ $# -gt 0 ]] || { echo "agent-gate: fix: --only requires a rule (rtvm|masters|provenance|deploy_miss|dispatch_labels|intent_anchors|all)" >&2; exit 2; }
        only="$1" ;;
      --only=*) only="${1#*=}" ;;
      -*) echo "agent-gate: fix: unknown option '$1' (allowed: --dry-run --json --only <rule>)" >&2; exit 2 ;;
      *) [[ -z "$id" ]] || { echo "agent-gate: fix: unexpected argument '$1'" >&2; exit 2; }; id="$1" ;;
    esac
    shift
  done
  case "$only" in
    rtvm|masters|provenance|deploy_miss|dispatch_labels|intent_anchors|all) ;;
    *) echo "agent-gate: fix: unknown --only rule '$only' (allowed: rtvm|masters|provenance|deploy_miss|dispatch_labels|intent_anchors|all)" >&2; exit 2 ;;
  esac
  [[ -n "$id" ]] || id=$(active_change_quiet)
  [[ -n "$id" ]] || { echo "agent-gate: fix needs a change id or active change" >&2; exit 2; }
  d=$(change_dir "$id" 2>/dev/null || true)
  [[ -d "$d" ]] || { echo "agent-gate: fix unknown change dir for $id" >&2; exit 2; }
  check_closed_chg_lock "$id"
  _fix_plan() {
    local r="$1" f="$2" act="$3" item
    item=$(printf '{"rule":"%s","file":"%s","action":"%s"}' "$(json_escape "$r")" "$(json_escape "$f")" "$(json_escape "$act")")
    planned_json="${planned_json:+${planned_json},}${item}"
    planned_text="${planned_text}  plan [$r] $f: $act"$'\n'
  }
  # CHG-179: v5 targets come from _cdp; the skeleton title follows the resolved piece.
  _v5=0; is_v5_core_layout "$d" && _v5=1
  # An empty / ambiguous dir has no layout to resolve against — a full legacy skeleton here would invent pieces nobody asked for.
  [[ -s "$d/01-brief.md" || -e "$d/00-intent.md" ]] || { echo "agent-gate: fix cannot infer a layout for $d (neither 01-brief.md nor 00-intent.md present) — run scripts/new-change $id first, or create the layout piece explicitly" >&2; exit 2; }
  _fx_light=0
  if (( _v5 )); then
    _fx_risk=$(sed -n 's/.*"risk_level"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$d/00-governance.json" 2>/dev/null | head -1)
    [[ "$_fx_risk" == "L0" || "$_fx_risk" == "L1" ]] && _fx_light=1
  fi
  _fx_ttl() { local b="${1##*/}"; if (( _v5 )); then printf '%s：%s' "${b%.md}" "$id"; else printf '%s' "$2"; fi; }
  f_rtvm=$(_cdp "$d" 01.5-rtvm-matrix.md); f_masters=$(_cdp "$d" 09-changelog.md); f_deploy=$(_cdp "$d" 06.5-deployment-config.md)
  f_tasks=$(_cdp "$d" 03.5-tasks.md); f_intent=$(_cdp "$d" 00-intent.md); f_spec=$(_cdp "$d" 01-spec.md)
  _fix_skel() { # <rule> <file> <title> <body> — create a missing required artifact as a machine-field skeleton (idempotent: no-op once the file exists; never rewrites authored content)
    local r="$1" f="$2" ttl="$3" body="$4"
    [[ -f "$f" ]] && return 0
    _fix_plan "$r" "$f" "create_skeleton"
    if [[ "$dry_run" -eq 0 ]]; then
      printf '# %s\n\n%s\n' "$ttl" "$body" > "$f"
      fixed=$((fixed + 1))
    fi
  }
  [[ "$only" == "all" || "$only" == "rtvm" ]] && _fix_skel "rtvm" "$f_rtvm" "$(_fx_ttl "$f_rtvm" "RTVM 矩阵")" '| REQ | 需求简述 | DES | 核心设计方案 | TASK | CHG/位置 | TC | 测试方法 / 脚本 | 验证状态 | 行为类 |
|---|---|---|---|---|---|---|---|---|---|'
  [[ "$only" == "all" || "$only" == "masters" ]] && (( ! _fx_light )) && _fix_skel "masters" "$f_masters" "$(_fx_ttl "$f_masters" "变更日志")" '<!-- 机器骨架：由 agent-gate fix 补齐台账行，正文由作者填写 -->'
  [[ "$only" == "all" || "$only" == "deploy_miss" ]] && (( ! _fx_light )) && _fix_skel "deploy_miss" "$f_deploy" "$(_fx_ttl "$f_deploy" "部署配置")" '未命中，不适用（由 agent-gate fix 补齐，请核对适用性）'
  [[ "$only" == "all" || "$only" == "dispatch_labels" ]] && (( ! _fx_light )) && _fix_skel "dispatch_labels" "$f_tasks" "$(_fx_ttl "$f_tasks" "任务拆解")" '<!-- 机器骨架：由 agent-gate fix 补齐派发标签行，正文由作者填写 -->'
  [[ "$only" == "all" || "$only" == "intent_anchors" ]] && [[ "$f_intent" == */00-intent.md ]] && _fix_skel "intent_anchors" "$f_intent" "变更意图" '## 目录落位

- **目录落位**：独立目录（待补充理由）'
  if [[ "$only" == "all" || "$only" == "rtvm" ]]; then
    if [[ -s "$f_spec" && -f "$f_rtvm" ]]; then
      _rtvm_body=$(awk '/^#+[[:space:]]*需求追溯/{f=1;next} f&&/^#+[[:space:]]/{exit} f' "$f_rtvm" 2>/dev/null); [[ -n "$_rtvm_body" ]] || _rtvm_body=$(cat "$f_rtvm" 2>/dev/null)
      for req in $(grep -oE 'REQ-[0-9]+' "$f_spec" 2>/dev/null | sort -u); do
        if ! grep -qE "^\|[[:space:]]*\`?${req}\`?([[:space:]]|\|)" <<< "$_rtvm_body" 2>/dev/null; then
          _fix_plan "rtvm" "$f_rtvm" "append_req_${req}"
          if [[ "$dry_run" -eq 0 ]]; then
            if [[ "$f_rtvm" == */01-brief.md ]]; then printf '| %s | 待补充 | TBD | TBD | true |\n' "$req" >> "$f_rtvm"; else printf '| %s | 待补充 | TBD | TBD | TBD | %s | TBD | TBD | 待验证 | true |\n' "$req" "$id" >> "$f_rtvm"; fi
            fixed=$((fixed + 1))
          fi
        fi
      done
    fi
  fi
  if [[ "$only" == "all" || "$only" == "masters" ]]; then
    if [[ -f "$f_masters" ]]; then
      if ! grep -q '项目总册回填清单' "$f_masters" 2>/dev/null; then
        _fix_plan "masters" "$f_masters" "append_masters_header"
        if [[ "$dry_run" -eq 0 ]]; then
          printf '\n#### 项目总册回填清单\n\n' >> "$f_masters"
          fixed=$((fixed + 1))
        fi
      fi
      for p in P00 P01 P02 P03 P04 P05 P06 P07 P08 P09 P10 P11 P12; do
        if ! grep -qE "^[[:space:]]*-[[:space:]]*\[[xX ]\][[:space:]]*${p}" "$f_masters" 2>/dev/null; then
          _fix_plan "masters" "$f_masters" "append_${p}"
          if [[ "$dry_run" -eq 0 ]]; then
            printf -- '- [ ] %s — 未命中（由 agent-gate fix 补齐骨架）\n' "$p" >> "$f_masters"
            fixed=$((fixed + 1))
          fi
        fi
      done
    fi
  fi
  if [[ "$only" == "all" || "$only" == "deploy_miss" ]]; then
    if [[ -f "$f_deploy" ]]; then
      if ! grep -q '未命中' "$f_deploy" 2>/dev/null; then
        local _has_real=0
        _has_real=$(awk '
          /<!--/ { if ($0 !~ /-->/) in_c=1; next }
          in_c { if ($0 ~ /-->/) in_c=0; next }
          /^[[:space:]]*$/ { next }
          /^[[:space:]]*(#|>|---)/ { next }
          { c=1; exit }
          END { print c+0 }
        ' "$f_deploy" 2>/dev/null || echo 0)
        if [[ "$_has_real" -eq 0 ]]; then
          _fix_plan "deploy_miss" "$f_deploy" "append_deploy_miss"
          if [[ "$dry_run" -eq 0 ]]; then
            printf '\n未命中，不适用（由 agent-gate fix 补齐，请核对适用性）\n' >> "$f_deploy"
            fixed=$((fixed + 1))
          fi
        fi
      fi
    fi
  fi
  if [[ "$only" == "all" || "$only" == "dispatch_labels" ]]; then
    if [[ -f "$f_tasks" ]]; then
      for lbl in 项目背景 变更上下文 证据包 专业与历史 独立与成本; do
        if ! grep -qE "^[[:space:]]*-[[:space:]]*(\*\*)?${lbl}(\*\*)?(：|:)" "$f_tasks" 2>/dev/null; then
          _fix_plan "dispatch_labels" "$f_tasks" "append_label_${lbl}"
          if [[ "$dry_run" -eq 0 ]]; then
            printf -- '- %s：<待 agent-gate dispatch 填充>\n' "$lbl" >> "$f_tasks"
            fixed=$((fixed + 1))
          fi
        fi
      done
    fi
  fi
  if [[ "$only" == "all" || "$only" == "intent_anchors" ]] && [[ "$f_intent" == */00-intent.md ]]; then
    if [[ -f "$d/00-intent.md" ]]; then
      if ! grep -q '目录落位' "$d/00-intent.md" 2>/dev/null; then
        _fix_plan "intent_anchors" "$d/00-intent.md" "append_directory_placement"
        if [[ "$dry_run" -eq 0 ]]; then
          printf '\n## 目录落位\n\n- **目录落位**：独立目录（待补充理由）\n' >> "$d/00-intent.md"
          fixed=$((fixed + 1))
        fi
      fi
      if [[ -f "$d/00-governance.json" ]]; then
        rl=$(sed -n 's/.*"risk_level"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$d/00-governance.json" | head -1)
        if [[ "$rl" == "L2" || "$rl" == "L3" ]] && ! grep -q '变更定位卡' "$d/00-intent.md" 2>/dev/null; then
          _fix_plan "intent_anchors" "$d/00-intent.md" "append_location_card_skeleton"
          if [[ "$dry_run" -eq 0 ]]; then
            printf '\n## 变更定位卡（≤10行，G-1）\n\n<!-- FILL: 目标链 / 系统位置 / 核心不变量 / 非目标 / 回滚 -->\n' >> "$d/00-intent.md"
            fixed=$((fixed + 1))
          fi
        fi
      fi
    fi
  fi
  if [[ "$only" == "all" || "$only" == "provenance" ]]; then
    local _needs_prov=0 _md
    for _md in "$d"/*.md; do
      [[ -f "$_md" ]] || continue
      if ! grep -q '<!-- provenance' "$_md" 2>/dev/null; then
        _needs_prov=1
        break
      fi
    done
    if [[ "$_needs_prov" -eq 1 ]]; then
      for sp in "$repo_root/$scripts_dir/stamp-provenance.sh" "$repo_root/scripts/stamp-provenance.sh" "$repo_root/resources/templates/stamp-provenance.sh"; do
        if [[ -f "$sp" ]]; then
          _fix_plan "provenance" "$d" "stamp_provenance"
          if [[ "$dry_run" -eq 0 ]]; then
            bash "$sp" --all "$id" >/dev/null 2>&1 && fixed=$((fixed + 1)) || echo "agent-gate: WARN — stamp-provenance failed for $id" >&2
          fi
          break
        fi
      done
    fi
  fi
  if [[ "$dry_run" -eq 0 && "$fixed" -gt 0 && -d "${repo_root:-.}/.agent-state" ]] && command -v friction_append >/dev/null 2>&1; then
    friction_append "fix:${only}" AUTOFIX "applied=${fixed} change=${id}" || true
  fi
  if [[ "$jmode" -eq 1 ]]; then
    local dry_bool="false"
    [[ "$dry_run" -eq 1 ]] && dry_bool="true"
    printf '{"change_id":"%s","dry_run":%s,"applied":%d,"planned":[%s]}\n' \
      "$(json_escape "$id")" "$dry_bool" "$fixed" "$planned_json"
    return 0
  fi
  if [[ "$dry_run" -eq 1 ]]; then
    echo "agent-gate: fix dry-run ($id)"
    [[ -z "$planned_text" ]] || printf '%s' "$planned_text"
    return 0
  fi
  echo "agent-gate: fix applied ($id updates=$fixed)"
}
review_models_cmd() { # [--discover | --print-contract | --verify [path] | --draft [path]]
  local mode="discover" cfg_arg="" cli clis_json="" raw rt fam cfg_def exists="false"
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --discover) mode="discover" ;;
      --print-contract) mode="contract" ;;
      --draft)
        mode="draft"
        if [[ -n "${2:-}" && "${2:-}" != -* ]]; then cfg_arg="$2"; shift; fi
        ;;
      --verify)
        mode="verify"
        if [[ -n "${2:-}" && "${2:-}" != -* ]]; then cfg_arg="$2"; shift; fi
        ;;
      -*) echo "agent-gate: review-models: unknown option '$1' (expected --discover|--print-contract|--draft [path]|--verify [path])" >&2; exit 2 ;;
      *) cfg_arg="$1" ;;
    esac
    shift
  done
  cfg_def=$(review_models_file)
  case "$mode" in
    discover)
      for cli in claude codex opencode gemini aider; do
        if command -v "$cli" >/dev/null 2>&1; then
          clis_json="${clis_json:+${clis_json},}\"${cli}\""
        fi
      done
      raw=$(review_runtime_raw)
      rt=$(printf '%s\n' "$raw" | sed -n 's/^  runtime: *\([^ ]*\).*/\1/p' | head -1 || true)
      fam=$(printf '%s\n' "$raw" | sed -n 's/^  runtime: .*(family: *\([^)]*\)).*/\1/p' | head -1 || true)
      [[ -f "$cfg_def" ]] && exists="true"
      cat <<EOF
{"runtime":"$(json_escape "${rt:-unknown}")","family":"$(json_escape "${fam:-unknown}")","detected_clis":[${clis_json}],"config_file":"$(json_escape "${cfg_def}")","config_exists":${exists},"tiers":["fast","standard","deep"],"deep_requires_user_approval":true}
EOF
      ;;
    contract)
      cat <<'EOF'
{
  "schema_version": "1",
  "target_file": ".agent-review-models.json",
  "rules": {
    "models_non_empty": true,
    "tier_enum": ["fast", "standard", "deep"],
    "deep_requires_user_approval": true
  },
  "example_entry": {
    "id": "claude-sonnet",
    "provider": "anthropic",
    "cli": "claude",
    "tier": "standard",
    "requires_user_approval": false,
    "roles": ["code", "architecture"]
  },
  "verify_command": "scripts/agent-gate review-models --verify .agent-review-models.json"
}
EOF
      ;;
    verify)
      local target_cfg="${cfg_arg:-$cfg_def}"
      [[ -s "$target_cfg" ]] || { echo "agent-gate: review-models --verify failed — missing or empty: $target_cfg" >&2; exit 2; }
      if has_real_python3; then
        python3 - "$target_cfg" <<'PY'
import json, sys
p = sys.argv[1]
try:
    with open(p, encoding='utf-8') as f:
        data = json.load(f)
except Exception as e:
    print(f"agent-gate: review-models --verify failed — invalid JSON ({e})", file=sys.stderr)
    sys.exit(2)
if not isinstance(data, dict) or not isinstance(data.get("models"), list) or len(data["models"]) == 0:
    print("agent-gate: review-models --verify failed — top-level 'models' must be a non-empty array", file=sys.stderr)
    sys.exit(2)
for i, m in enumerate(data["models"]):
    if not isinstance(m, dict) or not str(m.get("id", "")).strip():
        print(f"agent-gate: review-models --verify failed — models[{i}] missing non-empty 'id'", file=sys.stderr)
        sys.exit(2)
    tier = m.get("tier")
    if tier not in ("fast", "standard", "deep"):
        print(f"agent-gate: review-models --verify failed — models[{i}] invalid tier '{tier}' (must be fast|standard|deep)", file=sys.stderr)
        sys.exit(2)
    if tier == "deep" and m.get("requires_user_approval") is not True:
        print(f"agent-gate: review-models --verify failed — deep model '{m.get('id')}' must set requires_user_approval: true", file=sys.stderr)
        sys.exit(2)
PY
      else
        awk '
          BEGIN { raw = "" }
          { raw = raw $0 " " }
          END {
            n = length(raw)
            in_str = 0; esc = 0; br = 0; bk = 0; first = ""; last = ""
            for (i = 1; i <= n; i++) {
              c = substr(raw, i, 1)
              if (c !~ /[ \t\r\n]/ && first == "") first = c
              if (c !~ /[ \t\r\n]/) last = c
              if (in_str) {
                if (esc) { esc = 0; continue }
                if (c == "\\") { esc = 1; continue }
                if (c == "\"") in_str = 0
              } else {
                if (c == "\"") in_str = 1
                else if (c == "{") br++
                else if (c == "}") { br--; if (br < 0) { print "unbalanced }" > "/dev/stderr"; exit 2 } }
                else if (c == "[") bk++
                else if (c == "]") { bk--; if (bk < 0) { print "unbalanced ]" > "/dev/stderr"; exit 2 } }
              }
            }
            if (in_str != 0 || br != 0 || bk != 0 || first != "{" || last != "}") {
              print "agent-gate: review-models --verify failed — malformed JSON" > "/dev/stderr"; exit 2
            }
            if (raw !~ /"models"[ \t]*:[ \t]*\[/ || raw !~ /"id"[ \t]*:[ \t]*"[^"]+"/) {
              print "agent-gate: review-models --verify failed — missing non-empty models[].id" > "/dev/stderr"; exit 2
            }
            sub(/^.*"models"[ \t]*:[ \t]*\[/, "", raw)
            if (raw ~ /^[ \t]*\]/) { print "agent-gate: review-models --verify failed — empty models array" > "/dev/stderr"; exit 2 }
            cnt = split(raw, objs, /\}[ \t]*,[ \t]*\{/)
            for (j = 1; j <= cnt; j++) {
              o = objs[j]
              if (o !~ /"id"[ \t]*:[ \t]*"[^"]+"/) {
                print "agent-gate: review-models --verify failed — missing non-empty models[].id" > "/dev/stderr"; exit 2
              }
              if (o !~ /"tier"[ \t]*:[ \t]*"(fast|standard|deep)"/) {
                print "agent-gate: review-models --verify failed — tier must be fast|standard|deep" > "/dev/stderr"; exit 2
              }
              if (o ~ /"tier"[ \t]*:[ \t]*"deep"/ && o !~ /"requires_user_approval"[ \t]*:[ \t]*true/) {
                print "agent-gate: review-models --verify failed — deep tier requires requires_user_approval: true" > "/dev/stderr"; exit 2
              }
            }
          }
        ' "$target_cfg" || exit 2
      fi
      echo "agent-gate: review-models verified ($target_cfg)"
      ;;
    draft)
      local out_cfg="${cfg_arg:-$repo_root/.agent-review-models.draft.json}" entries="" now_utc
      if [[ "$out_cfg" == "$cfg_def" && -e "$out_cfg" ]]; then
        echo "agent-gate: review-models --draft refuses to overwrite live $out_cfg (write to a draft path instead)" >&2
        exit 2
      fi
      now_utc=$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || echo unknown)
      for cli in claude codex opencode gemini aider; do
        command -v "$cli" >/dev/null 2>&1 || continue
        case "$cli" in
          claude)   entries="${entries:+${entries},}{\"id\":\"claude-sonnet\",\"provider\":\"anthropic\",\"cli\":\"claude\",\"tier\":\"standard\",\"requires_user_approval\":false,\"roles\":[\"code\",\"architecture\"]}" ;;
          codex)    entries="${entries:+${entries},}{\"id\":\"gpt-5\",\"provider\":\"openai\",\"cli\":\"codex\",\"tier\":\"standard\",\"requires_user_approval\":false,\"roles\":[\"code\",\"test\"]}" ;;
          opencode) entries="${entries:+${entries},}{\"id\":\"opencode-default\",\"provider\":\"opencode\",\"cli\":\"opencode\",\"tier\":\"fast\",\"requires_user_approval\":false,\"roles\":[\"code\"]}" ;;
          gemini)   entries="${entries:+${entries},}{\"id\":\"gemini-2.5-pro\",\"provider\":\"google\",\"cli\":\"gemini\",\"tier\":\"standard\",\"requires_user_approval\":false,\"roles\":[\"architecture\",\"business\"]}" ;;
          aider)    entries="${entries:+${entries},}{\"id\":\"aider-default\",\"provider\":\"local\",\"cli\":\"aider\",\"tier\":\"fast\",\"requires_user_approval\":false,\"roles\":[\"code\"]}" ;;
        esac
      done
      [[ -n "$entries" ]] || entries='{"id":"manual-reviewer","provider":"unknown","cli":"manual","tier":"fast","requires_user_approval":false,"roles":["code"]}'
      mkdir -p "$(dirname "$out_cfg")"
      printf '{"schema_version":"1","status":"draft-unconfirmed","generated_at":"%s","models":[%s]}\n' \
        "$now_utc" "$entries" > "$out_cfg"
      chmod 0644 "$out_cfg" 2>/dev/null || true
      echo "agent-gate: wrote unconfirmed draft to $out_cfg (review and copy to .agent-review-models.json to enable; verify: scripts/agent-gate review-models --verify $out_cfg)"
      ;;
  esac
}
dispatch_role() { # <stage> -> role label
  case "$1" in
    exploration) printf '只读勘探子代理' ;;
    intent)      printf '业务 / 行业专家' ;;
    spec)        printf '需求 Agent' ;;
    impact)      printf '影响分析 Agent' ;;
    design)      printf '架构 / 项管专家' ;;
    testplan)    printf '测试专家' ;;
    code)        printf '开发 Agent' ;;
    test)        printf '测试执行 Agent' ;;
    review)      printf '独立评审子代理' ;;
    delivery)    printf '交付 / 验收 Agent' ;;
  esac
}
dispatch_boundary() { # <stage> -> read/write boundary and done criteria
  case "$1" in
    exploration) printf '只读：不改任何文件｜完成判据：每条事实带 文件:行，未覆盖面显式列出' ;;
    intent)      printf '可写：00-intent.md / 00.5-communication.md；禁改源码｜完成判据：问题陈述 + 未决问题（含状态）+ 风险初判，00.5 待用户确认' ;;
    spec)        printf '可写：01-spec.md / 01.5-rtvm-matrix.md；禁改源码｜完成判据：REQ 编号连续、可判定、逐条挂靠 UJ 或声明无用户面' ;;
    impact)      printf '可写：02-code-impact-analysis.md；禁改源码｜完成判据：业务/技术/风险三维影响 + 回滚策略 + 隐式链路三向遍历（或显式未命中）+ 延伸发现 / 历史相似检索节' ;;
    design)      printf '可写：02 / 03 / 03.5（ui_change 命中时 03.6）；禁改源码｜完成判据：≥2 候选对比 + DES + 任务拆解 + 既有范式关系节' ;;
    testplan)    printf '可写：04-test-scripts.md；禁改源码｜完成判据：十一维覆盖表 + SC 枚举 + TC 矩阵 + TC 落点清单' ;;
    code)        printf '可写：DES 范围内源码 + 04.5-coding-record.md；禁改测试断言迁就实现｜完成判据：每 DES 有落点 + ReAct 三段记录 + 镜像同步' ;;
    test)        printf '可执行测试命令；不改源码与测试断言｜完成判据：真实命令 + rc 证据（含 red→green），未执行项显式列出' ;;
    review)      printf '只读：不改任何文件；发现与结论回给编排者，由编排者落 07｜完成判据：07 五节齐备，每条发现带证据，禁泛评' ;;
    delivery)    printf '可写：06-delivery-summary.md / 09-changelog.md（追加式）；禁改上游产物｜完成判据：DoD 逐条 + RTVM 闭环 + 09 回填清单' ;;
  esac
}
dispatch_needs() { # <stage> -> artifact basenames this stage must read
  case "$1" in
    exploration) printf '%s' '00-intent.md 00-governance.json 00.5-communication.md' ;;
    intent)      printf '%s' '00-intent.md 00-governance.json' ;;
    spec)        printf '%s' '00-intent.md 00.5-communication.md' ;;
    impact)      printf '%s' '00-intent.md 01-spec.md 01.5-rtvm-matrix.md' ;;
    design)      printf '%s' '01-spec.md 01.5-rtvm-matrix.md' ;;
    testplan)    printf '%s' '01-spec.md 02-code-impact-analysis.md 03-modification-plan.md 03.5-tasks.md' ;;
    code)        printf '%s' '01-spec.md 03-modification-plan.md 03.5-tasks.md 04-test-scripts.md' ;;
    test)        printf '%s' '04-test-scripts.md 04.5-coding-record.md' ;;
    review)      printf '%s' '01-spec.md 01.5-rtvm-matrix.md 02-code-impact-analysis.md 03-modification-plan.md 03.5-tasks.md 04-test-scripts.md 05-test-results.md' ;;
    delivery)    printf '%s' '05-test-results.md 07-review-report.md' ;;
  esac
}
dispatch_expertise() { # <stage> -> capability profile (review = risk-derived roles)
  case "$1" in
    exploration) printf '系统分析 / 检索纪律 / 证据链' ;;
    intent)      printf '业务领域 / 行业经验 / 风险判断' ;;
    spec)        printf '需求工程 / 可判定性 / UJ 建模' ;;
    impact)      printf '业务建模 / 状态-触发链路审计 / 影响面推理' ;;
    design)      printf '架构设计 / 演进性 / 权衡取舍' ;;
    testplan)    printf '测试设计 / 覆盖推理 / 领域知识' ;;
    code)        printf '实现 / 安全 / 性能 / 最小改动面' ;;
    test)        printf '证据纪律 / 环境排障 / 红测试归因顺序' ;;
    delivery)    printf '追踪矩阵 / DoD / 一致性核对' ;;
    review)      printf '' ;;
  esac
}
dispatch_outputs() { # <stage> -> output contract
  case "$1" in
    exploration) printf '事实清单（文件:行）+ 未覆盖面 + 建议下一步' ;;
    intent)      printf '问题陈述 + 未决问题（含关闭状态）+ 风险初判；00.5 需用户整体确认' ;;
    spec)        printf '01-spec REQ 行（REQ-xxx + 描述 + 验收标准 + 挂靠 UJ/声明）+ 01.5 行' ;;
    impact)      printf '02 业务/技术/风险三维 + 回滚策略 + 隐式链路三向遍历（或显式未命中）+ 延伸发现 / 历史相似检索' ;;
    design)      printf '02 三维 + 回滚；03 选型 + DES + 既有范式关系；03.5 任务表' ;;
    testplan)    printf '04 维度表 + SC-xxx 清单 + TC-xxx 矩阵 + TC 落点清单' ;;
    code)        printf '04.5 ReAct（Thought / Action / Observation）+ 改动清单' ;;
    test)        printf '05 证据（命令 + 过滤后关键输出 + rc）+ 未执行项；禁「测试已通过」式空声明' ;;
    review)      printf '07 五节：输入契约与专业能力 / 模型选择与成本确认 / 独立性声明 / 发现处置 / 评审结论' ;;
    delivery)    printf '06 + 09（DoD 逐条、RTVM 闭环、09 回填清单、重要上下文与未验证 REQ 清单）' ;;
  esac
}
dispatch_lines() { # one line per argument
  local it
  for it in ${1+"$@"}; do printf '%s\n' "$it"; done
}
dispatch_run() { # <stage> <change-id> <text|--json> — print-only, never writes
  local stage="$1" id="$2" mode="${3:-text}"
  local d rec risk ui goal reqs des tcs needs f m mt cnt cap roles n f_spec f_intent f_rtvm
  local -a p0 p1 p2 p3 p4 p5 p6 p7 p8 gaps
  local so io to vo
  d=$(change_dir "$id")
  rec=$(gov_record "$d/00-governance.json" "$id" || true)
  risk=$(json_field "$rec" risk_level); [[ -n "$risk" ]] || risk="未声明"
  f_spec=$(_cdp "$d" 01-spec.md); f_intent=$(_cdp "$d" 00-intent.md); f_rtvm=$(_cdp "$d" 01.5-rtvm-matrix.md)
  if [[ -s "$f_spec" ]]; then
    if review_ui_change "$d"; then ui=true; else ui=false; fi
  else
    ui="未声明（缺 ${f_spec##*/}）"
  fi
  goal=$(awk '/^#{1,6}[[:space:]]*预期结果/{f=1;next} f&&/^[-*][[:space:]]+[^[:space:]]/{sub(/^[-*][[:space:]]+/,"");print;exit}' \
    "$f_intent" 2>/dev/null || true)
  if [[ -z "$goal" && "${f_intent##*/}" == 01-brief.md ]]; then
    goal=$(sed -nE 's/^[[:space:]]*-[[:space:]]*\*\*目标\*\*[:：][[:space:]]*(.*)/\1/p' "$f_intent" | head -1)
  fi
  goal=$(printf '%s' "$goal" | cut -c1-90 | sed -E 's/[[:space:]]+$//')
  reqs=$(grep -E '^#{2,4}[[:space:]]+REQ-[0-9]+|\|[[:space:]]*REQ-[0-9]+[[:space:]]*\|' "$f_spec" 2>/dev/null | grep -oE 'REQ-[0-9]+' | sort -u | tr '\n' ' ' || true)
  if [[ -z "$reqs" ]]; then
    reqs=$(grep -oE 'REQ-[0-9]+' "$f_spec" 2>/dev/null | sort -u | tr '\n' ' ' || true)
  fi
  reqs=${reqs% }
  des=$(grep -oE 'DES-[0-9]+' "$f_rtvm" 2>/dev/null | sort -u | tr '\n' ' ' || true); des=${des% }
  tcs=$(grep -oE 'TC-[0-9]+' "$f_rtvm" 2>/dev/null | sort -u | tr '\n' ' ' || true); tcs=${tcs% }
  p0+=("角色：$(dispatch_role "$stage")")
  p0+=("阶段：${stage} · 变更：${id}（风险 ${risk} · ui_change ${ui}）")
  p0+=("读写边界与完成判据：$(dispatch_boundary "$stage")")
  # v5 五核布局下 P0 的 legacy 件名对应关系（legacy 布局不追加任何行）。
  [[ "${f_intent##*/}" == "00-intent.md" ]] || p0+=("v5 五核布局下上列件名对应：01-brief.md=00/00.5/01/01.5；02-design.md=02/03/03.5；03-verify.md=04/04.5/05；04-review.md=07；05-delivery.md=06/06.5/09")
  p0+=("写法：按本骨架装配 prompt；收到缺项 prompt 时按 P8 声明缺口，只做最小必要读盘")
  for m in P12-product-context.md P01-requirements-master.md P02-architecture-master.md P03-interface-registry.md P04-data-dictionary.md; do
    if [[ -s "$docs_dir/project/$m" ]]; then
      mt=$(grep -m1 -E '^#[[:space:]]+' "$docs_dir/project/$m" 2>/dev/null | sed -E 's/^#[[:space:]]+//' || true)
      p1+=("${m}：${mt:-（无标题）} — $docs_dir/project/$m")
    else
      p1+=("${m}：缺失")
      gaps+=("P1 缺 ${m}（$docs_dir/project/${m}）：项目背景维度未装载")
    fi
  done
  p1+=("仓库入口与约定：$repo_root/AGENTS.md + $docs_dir/DEVELOPMENT_STANDARDS.md")
  p2+=("风险等级：${risk}；ui_change：${ui}")
  p2+=("功能目的：${goal:-（$(_cdl "$d" 00-intent.md 00-intent) 未给出预期结果，先补 $(_cdl "$d" 00-intent.md 00-intent)）}")
  if [[ -n "$reqs" ]]; then p2+=("受影响 REQ：${reqs}"); else gaps+=("P2 缺 REQ 清单：$f_spec 无 REQ-xxx"); fi
  p2+=("业务规则 / UJ：见 $(_cdl "$d" 01-spec.md 01-spec)「用户任务」；非目标：见 $(_cdl "$d" 00-intent.md 00-intent)「非目标」")
  needs=$(dispatch_needs "$stage")
  while IFS= read -r f; do
    n="${f##*/}"
    if [[ -s "$f" ]]; then
      p3+=("${n}（$(wc -l < "$f" 2>/dev/null | tr -d ' ') 行）— $f")
    else
      p3+=("${n}（未产出）")
      gaps+=("P3 缺 ${n}：${stage} 阶段必带输入（$f）")
    fi
  done < <(_cdp_list "$d" $needs)
  [[ -n "$des" || -n "$tcs" ]] && p3+=("DES：${des:-未登记}；TC：${tcs:-未登记}")
  if [[ "$stage" == "review" ]]; then
    p3+=("$(process_honesty_summary "$id")")
  fi
  p3+=("diff 摘要：由编排者贴入 git diff --stat + 关键 hunk（生成器不猜改动面）")
  if [[ -s "$docs_dir/bugfix-log.md" ]]; then
    cnt=$(grep -cE '^#{2,3}[[:space:]]+BUG-' "$docs_dir/bugfix-log.md" 2>/dev/null || true); cnt=${cnt:-0}
    p4+=("bugfix-log：${cnt} 条 BUG 记录 — $docs_dir/bugfix-log.md（先检索同族教训）")
  else
    p4+=("bugfix-log：缺失")
    gaps+=("P4 缺 $docs_dir/bugfix-log.md：同族教训面为空")
  fi
  if [[ -s "$d/06-delivery-summary.md" ]]; then
    cnt=$(grep -oE 'FU-[0-9]+(-[0-9]+)?' "$d/06-delivery-summary.md" 2>/dev/null | sort -u | wc -l | tr -d ' ' || true)
    p4+=("本变更 FU 台账：${cnt:-0} 条 — $d/06-delivery-summary.md")
  fi
  p4+=("既有约定：$docs_dir/project/P11-decision-log.md；既有评审结论：$(_cdp "$d" 07-review-report.md)")
  cap=$(dispatch_expertise "$stage")
  if [[ "$stage" == "review" ]]; then
    roles=$(review_roles_for "$d" "$id" || true)
    cap="评审角色：${roles:-code handoff}（§3 能力矩阵）"
  fi
  p5+=("$cap")
  p5+=("凭什么认为具备：结论里自述经验证据；无法自述＝能力不匹配，视同未评审")
  so=$(json_field "$rec" spec_author); io=$(json_field "$rec" implementation_owner)
  to=$(json_field "$rec" test_owner);  vo=$(json_field "$rec" verification_owner)
  p6+=("生产主体（实现）：${io:-未填}；规格：${so:-未填}；测试：${to:-未填}；验证：${vo:-未填}")
  case "$risk" in
    L2|L3) p6+=("独立性要求：L2/L3 评审须与生产跨主体（会话/模型/厂商分离），禁同会话自评") ;;
    *)     p6+=("独立性要求：四主体互异；同模型独立会话可接受") ;;
  esac
  [[ -z "$io" ]] && gaps+=("P6 未填 implementation_owner：四主体互异无法证明（§2.1 规则 10）")
  if [[ "$stage" == "review" ]]; then
    if [[ -z "$(json_field "$rec" review_owner)" ]]; then
      gaps+=("P6 未填 review_owner：评审签署主体缺失")
    fi
    p6+=("成本：scripts/agent-gate review-plan $id 探测运行时候选；deep/高成本模型须用户确认（AGENT_REVIEW_USER_APPROVED=1）")
  else
    p6+=("成本：沿用会话预算；超预算按 §2.16.6 第 5 条显式声明")
  fi
  p7+=("$(dispatch_outputs "$stage")")
  # v5 五核布局下 P7 的 legacy 件名对应关系（legacy 布局不追加任何行）。
  [[ "${f_intent##*/}" == "00-intent.md" ]] || p7+=("v5 五核布局下上列件名对应：01-brief.md=00/00.5/01/01.5；02-design.md=02/03/03.5；03-verify.md=04/04.5/05；04-review.md=07；05-delivery.md=06/06.5/09")
  p8+=("不自签：不得同时生产本环节产物并签署本环节结论")
  p8+=("未跑≠通过：没有真实命令输出与 rc 的证据，不得宣称通过")
  p8+=("超清单读盘须在结论中声明原因；缺依据写「未验证 / 不适用（理由）」，不猜")
  p8+=("不得改写上游已签署产物；发现上游错误走偏差定责（图纸错 / 代码错 / 理解错）")
  if [[ "$mode" == "--json" ]]; then
    printf '{"stage":"%s","change":"%s","role":"%s","contract":"v2","sections":{"p0":%s,"p1":%s,"p2":%s,"p3":%s,"p4":%s,"p5":%s,"p6":%s,"p7":%s,"p8":%s},"gaps":%s}\n' \
      "$stage" "$id" "$(json_escape "$(dispatch_role "$stage")")" \
      "$(djson_arr ${p0[@]+"${p0[@]}"})" "$(djson_arr ${p1[@]+"${p1[@]}"})" \
      "$(djson_arr ${p2[@]+"${p2[@]}"})" "$(djson_arr ${p3[@]+"${p3[@]}"})" \
      "$(djson_arr ${p4[@]+"${p4[@]}"})" "$(djson_arr ${p5[@]+"${p5[@]}"})" \
      "$(djson_arr ${p6[@]+"${p6[@]}"})" "$(djson_arr ${p7[@]+"${p7[@]}"})" \
      "$(djson_arr ${p8[@]+"${p8[@]}"})" "$(djson_arr ${gaps[@]+"${gaps[@]}"})"
    return 0
  fi
  printf '# dispatch %s · stage=%s · contract=v2\n' "$id" "$stage"
  printf '\n## P0 任务\n'; dispatch_lines ${p0[@]+"${p0[@]}"}
  printf '\n## P1 项目背景\n'; dispatch_lines ${p1[@]+"${p1[@]}"}
  printf '\n## P2 变更上下文\n'; dispatch_lines ${p2[@]+"${p2[@]}"}
  printf '\n## P3 证据包\n'; dispatch_lines ${p3[@]+"${p3[@]}"}
  printf '\n## P4 专业与历史\n'; dispatch_lines ${p4[@]+"${p4[@]}"}
  printf '\n## P5 专业能力\n'; dispatch_lines ${p5[@]+"${p5[@]}"}
  printf '\n## P6 独立与成本\n'; dispatch_lines ${p6[@]+"${p6[@]}"}
  printf '\n## P7 输出契约\n'; dispatch_lines ${p7[@]+"${p7[@]}"}
  printf '\n## P8 红线\n'; dispatch_lines ${p8[@]+"${p8[@]}"}
  printf '\n## gaps（缺失项；先补齐，或在 prompt 中按 P8 显式声明）\n'
  if [[ -z "${gaps[*]+x}" ]]; then
    printf -- '- 无（骨架齐备）\n'
  else
    for m in "${gaps[@]}"; do printf -- '- [gap] %s\n' "$m"; done
  fi
  printf '\n> 五标签映射：项目背景=P1 / 变更上下文=P2 / 证据包=P3 / 专业与历史=P4+P5 / 独立与成本=P6（§2.2 契约 v2）\n'
}
baseline_p50() {
  local lg="$repo_root/.agent-state/cost-ledger.tsv" kind="$1" vals
  [[ -s "$lg" ]] || return 0
  vals=$(awk -F'\t' -v k="$kind" '$2==k && $5 ~ /^[0-9]+$/ {print $5}' "$lg" | tail -5 | sort -n)
  [[ -n "$vals" ]] || return 0
  printf '%s' "$(printf '%s\n' "$vals" | awk '{a[NR]=$1} END{print a[int((NR+1)/2)]}')"
}
baseline_last() {
  local lg="$repo_root/.agent-state/cost-ledger.tsv" kind="$1"
  [[ -s "$lg" ]] || return 0
  awk -F'\t' -v k="$kind" '$2==k && $5 ~ /^[0-9]+$/ {v=$5} END{if (v!="") print v}' "$lg"
}
baseline_count() {
  local lg="$repo_root/.agent-state/cost-ledger.tsv" kind="$1"
  [[ -s "$lg" ]] || { printf '0'; return 0; }
  awk -F'\t' -v k="$kind" '$2==k {n++} END{print n+0}' "$lg"
}
baseline_snapshot() {
  local stop_p50 full_runs audit_p50 assertions wall src
  stop_p50=$(baseline_p50 run-full)
  full_runs=$(baseline_count run-full)
  audit_p50=$(baseline_p50 audit)
  wall=$(baseline_last run-full)
  assertions=""
  if [[ -s "$repo_root/.agent-state/last-suite-receipt.json" ]]; then
    local pa fa
    pa=$(sed -nE 's/.*"passed":[[:space:]]*([0-9]+).*/\1/p' "$repo_root/.agent-state/last-suite-receipt.json" | head -1)
    fa=$(sed -nE 's/.*"failed":[[:space:]]*([0-9]+).*/\1/p' "$repo_root/.agent-state/last-suite-receipt.json" | head -1)
    if [[ -n "$pa" && -n "$fa" ]]; then assertions=$(( pa + fa )); fi
  fi
  if [[ -n "$stop_p50" && -n "$audit_p50" && -n "$assertions" ]]; then src="ledger+receipt"
  elif [[ -n "$stop_p50" || -n "$audit_p50" ]]; then src="ledger"
  elif [[ -n "$assertions" ]]; then src="receipt"
  else src="partial"; fi
  printf '{"measured_at":"%s","source":"%s","stop_p50_s":%s,"full_runs":%s,"audit_p50_s":%s,"full_assertions":%s,"full_wall_s":%s}' \
    "$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || echo unknown)" "$src" \
    "${stop_p50:-null}" "${full_runs:-0}" "${audit_p50:-null}" "${assertions:-null}" "${wall:-null}"
}
baseline_write() {
  local d="$1" js="$2" f="$1/baseline.json" log; log=$(_cdp "$1" 09-changelog.md)
  printf '%s\n' "$js" > "$f" 2>/dev/null || {
    echo "agent-gate: WARN — could not write $f (P0-0)" >&2; return 1; }
  if [[ -s "$log" ]] && ! grep -q '^- \[baseline\]' "$log" 2>/dev/null; then
    printf -- '- [baseline] %s\n' "$js" >> "$log" 2>/dev/null || true
  fi
  echo "agent-gate: baseline recorded at $f"
}
_cold_defect_metrics() { # -> "<bugs> <escaped> <erate> <fps> <reopened> <rrate>"
  local df b_tot=0 b_esc=0 fp_tot=0 fp_re=0 erate="null" rrate="null"
  local _f_list=() _evalf="$repo_root/.agent-state/eval-cases.tsv"
  if [[ -d "$bugs_root" ]]; then
    while IFS= read -r df; do
      [[ -s "$df" ]] && _f_list+=("$df")
    done < <(find "$bugs_root" -name '01-diagnosis.md' -type f 2>/dev/null | LC_ALL=C sort)
  fi
  if [[ ${#_f_list[@]} -gt 0 ]]; then
    read -r b_tot b_esc fp_tot fp_re <<< "$(awk -v evalf="$_evalf" '
      BEGIN {
        if (evalf != "") {
          while ((getline line < evalf) > 0) {
            n = split(line, cols, "\t")
            if (n >= 3 && cols[2] == "escape") esc_id[cols[3]] = 1
          }
          close(evalf)
        }
      }
      function flush_bug(   k) {
        if (cur_id == "") return
        if (!(cur_id in seen_bug)) {
          seen_bug[cur_id] = 1
          bugs++
          if (cur_esc == 1 || (cur_id in esc_id)) escaped++
          if (cur_fp != "" && cur_fp !~ /^</ && cur_fp != "无" && cur_fp != "未命中") {
            fp_cnt[cur_fp]++
          }
        }
      }
      FNR == 1 {
        flush_bug()
        cur_id = ""; cur_esc = 0; cur_fp = ""
        np = split(FILENAME, _p, "/")
        is_batch = (np >= 2 && _p[np - 1] ~ /^BATCH-/)
        if (!is_batch && np >= 2) {
          cur_id = _p[np - 1]
        }
      }
      is_batch && /^##[[:space:]]+BUG-[A-Za-z0-9._-]+/ {
        flush_bug()
        cur_id = $2; sub(/[[:space:]].*$/, "", cur_id)
        cur_esc = 0; cur_fp = ""
        next
      }
      cur_id != "" {
        if ($0 ~ /escaped_after_claim:[[:space:]]*yes/) cur_esc = 1
        if ($0 ~ /^[[:space:]]*\|[[:space:]]*defect_fp[[:space:]]*\|/) {
          split($0, c, "|")
          v = c[3]; gsub(/<!--[^>]*-->/, "", v); gsub(/^[[:space:]]+|[[:space:]]+$/, "", v)
          if (v != "") cur_fp = v
        }
      }
      END {
        flush_bug()
        for (k in fp_cnt) {
          fps++
          if (fp_cnt[k] >= 2) reop++
        }
        printf "%d %d %d %d\n", bugs+0, escaped+0, fps+0, reop+0
      }
    ' "${_f_list[@]}" 2>/dev/null || echo "0 0 0 0")"
  fi
  [[ "$b_tot" -gt 0 ]] && erate=$(awk -v e="$b_esc" -v t="$b_tot" 'BEGIN{printf "%.2f", e/t}')
  [[ "$fp_tot" -gt 0 ]] && rrate=$(awk -v r="$fp_re" -v t="$fp_tot" 'BEGIN{printf "%.2f", r/t}')
  printf '%s %s %s %s %s %s' "$b_tot" "$b_esc" "$erate" "$fp_tot" "$fp_re" "$rrate"
}
_cold_budget_metrics() { # -> "<doc_overhead> <eng_finding> <behavior_tc> <escaped_to_rule> <doc_overhead_base>"; doc_overhead_ratio is BYTE-EXACT: doc_bytes / total_bytes (4dp). doc_bytes = bytes of every file in the active change dir minus the machine-managed 00-governance.json / rtvm.json. total_bytes = doc_bytes + patch bytes of that change's non-document surface (code + tests + config) = `git diff <base> -- . ':(exclude)<change dir>'`. base = 00-governance.json base_sha when it resolves, else HEAD; no base (not a git repo) -> ratio null and base "null". total_bytes 0 -> null (never 0 / NaN). eng = non-process finding rows / all finding rows; behavior = L1/L2-marked TC lines / all TC lines
  local desc="${1:-0}" cr="${change_root:-docs/changes}" ac d="" db=0 pb=0 base="null" ft fe tt tb sr
  ac=$(git rev-parse --git-path agent-governance/active-change 2>/dev/null || true); [[ -n "$ac" && -s "$ac" ]] && d="${cr%/}/$(tr -d '[:space:]' < "$ac" 2>/dev/null)"
  d="${d:-$cr}"
  db=$(find "$d" -type f ! -name '00-governance.json' ! -name 'rtvm.json' -exec cat {} + 2>/dev/null | wc -c | tr -d '[:space:]'); db=${db:-0}
  base=$(sed -n 's/.*"base_sha"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$d/00-governance.json" 2>/dev/null | head -1)
  [[ -n "$base" ]] || base="HEAD"
  base=$(git rev-parse --verify --quiet "${base}^{commit}" 2>/dev/null || true)
  if [[ -n "$base" ]]; then pb=$(git diff "$base" -- . ":(exclude)$d" 2>/dev/null | wc -c | tr -d '[:space:]'); pb=${pb:-0}; else base="null"; fi
  read -r ft fe < <(find "$d" -maxdepth 2 \( -name '07-review-report.md' -o -name '04-review.md' \) -type f -exec cat {} + 2>/dev/null | awk '/^[-*|][[:space:]]/{ft++; if ($0 ~ /(编号|盖章|模板|措辞|对齐|跳号|占位|格式)/) p++; else fe++} END{print ft+0, fe+0}')
  read -r tt tb < <(find "$d" -maxdepth 2 \( -name '04-test-scripts.md' -o -name '03-verify.md' \) -type f -exec cat {} + 2>/dev/null | grep -oE 'TC-[0-9]+.*' | awk '{tt++; if ($0 ~ /L1|L2|运行态|E2E|往返|双身份/) tb++} END{print tt+0, tb+0}')
  sr=$(grep -cE '^[[:space:]]*-?[[:space:]]*cmd:' .agent-governance.yml 2>/dev/null | head -1 || true); sr=${sr:-0}
  awk -v db="${db:-0}" -v pb="${pb:-0}" -v base="$base" -v ft="${ft:-0}" -v fe="${fe:-0}" -v tt="${tt:-0}" -v tb="${tb:-0}" -v sr="$sr" -v de="${desc:-0}" 'BEGIN{tot=db+pb; printf "%s %s %s %s %s", (base=="null"||tot<=0? "null": sprintf("%.4f",db/tot)), (ft>0? sprintf("%.2f",fe/ft):"null"), (tt>0? sprintf("%.2f",tb/tt):"null"), (de>0? sprintf("%.2f",(sr/de>1?1:sr/de)):"null"), base}'
}
_cold_gate_libs() { # -> gate enforcement libs (agent-gate[.sh] + lib-gate-*.sh), one path per line; a dir without lib-gate-*.sh is not the gate dir
  local d e libs
  for d in "${_AG_SELF_DIR:-}" "${repo_root:-.}/${scripts_dir:-scripts}" "${repo_root:-.}/resources/templates"; do
    [[ -n "$d" ]] || continue
    libs=$(find "$d" -maxdepth 1 -name 'lib-gate-*.sh' -type f 2>/dev/null || true)
    [[ -n "$libs" ]] || continue
    for e in agent-gate.sh agent-gate; do
      [[ -f "$d/$e" ]] || continue
      printf '%s\n%s\n' "$d/$e" "$libs"
      return 0
    done
  done
  return 1
}
_cold_hard_gate_count() { # [list] -> "<tier2_plus_denylist> <tier2_rows> <denylist_only> <unique_codes_with_die_site> <physical_throw_sites> <tier1_rows> <t2_die_site> <t3_die_site> <no_site> <tier0_usage_rows>", or with "list" the sorted main hard set. Main caliber = Tier2-HardBlock codes UNION GATE_SOFT_DENY codes (deduped); Tier1-AutoFix carries a fix_cmd and is NEVER a hard gate. "list" and field 1 share the main caliber. Tier0-Usage = caller-argument/usage codes (nothing repairable on disk); they stay hard at runtime but are excluded from all three hard-gate calibers and reported separately in field 10.
  local pf="" sites="" phys="" f libs="" out="" deny="${GATE_SOFT_DENY:-}" _libs=()
  pf=$(_gate_policy_file 2>/dev/null) || return 1
  libs=$(_cold_gate_libs 2>/dev/null) || return 1
  [[ -n "$libs" ]] || return 1
  while IFS= read -r f; do [[ -n "$f" ]] && _libs+=("$f"); done <<< "$libs"
  sites=$(grep -hoE 'die "GATE-E[0-9]+' "${_libs[@]}" 2>/dev/null | sed 's/die "//' | LC_ALL=C sort -u || true)
  phys=$( { grep -hE '(die "|gate_soft )GATE-E[0-9]+' "${_libs[@]}"; grep -hE '(stage_gate_fail|e17_refuse|die_e[0-9]+) "' "${_libs[@]}"; } 2>/dev/null | grep -vE '^[[:space:]]*[A-Za-z_][A-Za-z0-9_]*\(\)[[:space:]]*\{|_libs\[@\]' | sed -E 's/.*e17_refuse ".*/GATE-E17/; s/.*stage_gate_fail ".*/GATE-E126/; s/.*die_e([0-9]+) ".*/GATE-E\1/' | grep -oE 'GATE-E[0-9]+' || true)
  out=$(SITES="$sites" DENY="$deny" PHYS="$phys" awk -F'\t' 'BEGIN{n=split(ENVIRON["SITES"],a,"\n"); for(i=1;i<=n;i++) if(a[i]!="") s[a[i]]=1
    m=split(ENVIRON["DENY"],b," "); for(i=1;i<=m;i++){ sub(/@.*/,"",b[i]); if(b[i]!="") d[b[i]]=1 }
    p=split(ENVIRON["PHYS"],c,"\n"); for(i=1;i<=p;i++) if(c[i]!="") ps[c[i]]++}
    NR>1{gsub(/\r/,""); t[$11]++; if($1 in s){ if($11!="Tier0-Usage"){ds++; ts[$11]++} } else ns++
      if($11=="Tier2-HardBlock"||$1 in d){ if(!($1 in h)){h[$1]=1; mn++; if($11!="Tier2-HardBlock") dx++; print $1}; if($1 in ps) hs+=ps[$1] }}
    END{printf "%d %d %d %d %d %d %d %d %d %d %d\n", mn+0, t["Tier2-HardBlock"]+0, dx+0, ds+0, hs+0, t["Tier1-AutoFix"]+0, ts["Tier2-HardBlock"]+0, ts["Tier3-Retire"]+0, ns+0, t["Tier0-Usage"]+0, t["Tier3-Retire"]+0}' "$pf") || return 1
  [[ -n "$out" ]] || return 1
  if [[ "${1:-}" == "list" ]]; then sed '$d' <<< "$out" | LC_ALL=C sort; else tail -n 1 <<< "$out"; fi
}

emit_metrics() {
  local sum=0 jmode=0 rpt=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --summary) sum=1 ;;
      --json) jmode=1; sum=1 ;;
      --report)
        [[ $# -ge 2 && -n "${2:-}" ]] || { echo "agent-gate: metrics --report requires md|html" >&2; exit 2; }
        rpt="$2"; sum=1; shift ;;
      --report=*) rpt="${1#*=}"; sum=1 ;;
      *) echo "agent-gate: metrics unknown option '$1' (expected --summary [--json] [--report md|html])" >&2; exit 2 ;;
    esac
    shift
  done
  if [[ -n "$rpt" && "$rpt" != "md" && "$rpt" != "html" ]]; then
    echo "agent-gate: metrics --report supports md|html (got '$rpt')" >&2; exit 2
  fi
  if [[ "$sum" -eq 1 ]]; then
    local _raw _dm_bugs _dm_esc _dm_erate _dm_fps _dm_reop _dm_rrate _cutoff _retire="[]"
    _raw=$(_emit_metrics_jsonl)
    _rv_recall=null
    if [[ -s "${repo_root:-.}/.agent-state/eval-score-receipt.json" ]] && ! grep -q '"sample_status":"insufficient"' "${repo_root:-.}/.agent-state/eval-score-receipt.json" 2>/dev/null; then
      _rv_recall=$(sed -n 's/.*"score":\([0-9.]*\),.*/\1/p' "${repo_root:-.}/.agent-state/eval-score-receipt.json" | head -1)
      [[ -n "$_rv_recall" ]] || _rv_recall=null
    fi
    _cutoff=$(( $(date -u +%s 2>/dev/null || echo 0) - 2592000 ))
    if [[ -s "${repo_root:-.}/.agent-state/gate-friction.tsv" ]]; then
      _retire=$(awk -F'\t' 'NF>=4{c=$1;k=$4;seen[c]=1;if(k=="DIE")d[c]++;else a[c]++} END{s="";for(c in seen)if(d[c]+0==0&&a[c]+0>=3)s=s (s?",":"") "\"" c "\"";printf "[%s]",s}' "${repo_root:-.}/.agent-state/gate-friction.tsv" 2>/dev/null || echo "[]")
    fi
    read -r _dm_bugs _dm_esc _dm_erate _dm_fps _dm_reop _dm_rrate <<< "$(_cold_defect_metrics)"
    local _bm_doc _bm_eng _bm_beh _bm_esc _bm_base _bm_hard=null _bm_raw=""
    read -r _bm_doc _bm_eng _bm_beh _bm_esc _bm_base <<< "$(_cold_budget_metrics "$_dm_esc")"
    # a hard-gate caliber that cannot be computed is a real failure, never a silent null
    if _bm_raw=$(_cold_hard_gate_count); then
      _bm_hard=$(awk '{print $1}' <<< "$_bm_raw"); [[ -n "$_bm_hard" ]] || _bm_hard=null
    else
      echo "agent-gate: metrics: hard_gate_codes unavailable — gate-policy.tsv or the gate libs are not locatable" >&2; exit 2
    fi
    local _fp=""
    if _fp=$(_ag_fastpath_py 2>/dev/null); then
      python3 "$_fp" metrics-summary "$jmode" "$rpt" "$_cutoff" "$_retire" "$_rv_recall" "$_dm_bugs" "$_dm_esc" "$_dm_erate" "$_dm_fps" "$_dm_reop" "$_dm_rrate" "$_bm_doc" "$_bm_eng" "$_bm_beh" "$_bm_esc" "$_bm_base" "$_bm_hard" <<< "$_raw" && return 0
    fi
    awk -v jmode="$jmode" -v rpt="$rpt" -v cutoff="$_cutoff" -v retire="$_retire" -v rrecall="$_rv_recall" -v dbugs="$_dm_bugs" -v desc="$_dm_esc" -v derate="$_dm_erate" -v dfps="$_dm_fps" -v dreop="$_dm_reop" -v drrate="$_dm_rrate" -v bdoc="$_bm_doc" -v beng="$_bm_eng" -v bbeh="$_bm_beh" -v besc="$_bm_esc" -v bbase="$_bm_base" -v bhard="$_bm_hard" '
      function jesc(s) { gsub(/\\/, "\\\\", s); gsub(/"/, "\\\"", s); gsub(/[\t\r\n]/, " ", s); return s }
      function hesc(s) { gsub(/&/, "\\&amp;", s); gsub(/</, "\\&lt;", s); gsub(/>/, "\\&gt;", s); gsub(/"/, "\\&quot;", s); return s }
      BEGIN { c=0; l0=0; l1=0; l2=0; l3=0; ready=0; rr=0; ftot=0; fint=0; fpre=0; fr_tot=0; nl=0; dfreq=0 }
      /"change_id":/ {
        c++
        if ($0 ~ /"risk_level":"L0"/) l0++
        else if ($0 ~ /"risk_level":"L1"/) l1++
        else if ($0 ~ /"risk_level":"L2"/) l2++
        else if ($0 ~ /"risk_level":"L3"/) l3++
        is_r = ($0 ~ /"delivery_ready":true/) ? 1 : 0
        if (is_r) ready++
        if (match($0, /"changelog_ts":[0-9]+/)) {
          ts = substr($0, RSTART+15, RLENGTH-15) + 0
          if (is_r && (cutoff+0 <= 0 || ts >= cutoff+0)) dfreq++
        }
        if (match($0, /"intent_to_changelog_s":[0-9]+/)) {
          lts[++nl] = (substr($0, RSTART+24, RLENGTH-24) + 0) / 3600.0
        }
        if (match($0, /"review_rounds":[0-9]+/)) { rv = substr($0, RSTART+16, RLENGTH-16)+0; rr += rv; if (rv <= 1) fpc++ }
        if (match($0, /"findings_total":[0-9]+/)) { ftot += substr($0, RSTART+17, RLENGTH-17)+0 }
        if (match($0, /"findings_introduced":[0-9]+/)) { fint += substr($0, RSTART+22, RLENGTH-22)+0 }
        if (match($0, /"findings_pre_existing":[0-9]+/)) { fpre += substr($0, RSTART+24, RLENGTH-24)+0 }
      }
      /"friction_code":/ {
        if (match($0, /"friction_code":"[^"]+"/)) {
          fc = substr($0, RSTART+17, RLENGTH-18)
          if (match($0, /"count":[0-9]+/)) { fn = substr($0, RSTART+8, RLENGTH-8)+0; fr_tot += fn; frc[fc] += fn }
        }
      }
      END {
        top_code = "none"; top_n = 0
        if (c > 0) { ravg = sprintf("%.2f", rr / c); fprate = sprintf("%.4f", fpc / c) } else { ravg = "null"; fprate = "null" }
        for (k in frc) { if (frc[k] > top_n || (frc[k] == top_n && k < top_code)) { top_n = frc[k]; top_code = k } }
        for (i=1; i<=nl; i++) for (j=i+1; j<=nl; j++) if (lts[j] < lts[i]) { t=lts[i]; lts[i]=lts[j]; lts[j]=t }
        if (nl > 0) {
          lt_med = sprintf("%.2f", lts[int((nl+1)/2)])
          p9i = int((nl*9+9)/10); if (p9i > nl) p9i = nl
          lt_p90 = sprintf("%.2f", lts[p9i])
        } else { lt_med = "null"; lt_p90 = "null" }
        cfr = ((ready + desc) > 0) ? sprintf("%.2f", desc / (ready + desc)) : "null"
        if (rpt == "md") {
          printf "# Governance Metrics Report\n\n| Metric | Value |\n|---|---|\n"
          printf "| Changes (Ready) | %d (%d) |\n| Delivery Freq (30d) | %d |\n", c, ready, dfreq
          printf "| Lead Time Median / P90 (h) | %s / %s |\n| Local Change Failure Rate | %s |\n", lt_med, lt_p90, cfr
          printf "| First Pass Rate / Recall | %s / %s |\n| Top Friction | %s (%d, total=%d) |\n", fprate, rrecall, top_code, top_n, fr_tot
          printf "| Rule Retirement Candidates | %s |\n| doc_overhead_ratio | %s |\n| doc_overhead_base | %s |\n| engineering_finding_ratio | %s |\n| behavior_tc_ratio | %s |\n| escaped_defect_to_rule_rate | %s |\n| hard_gate_codes | %s |\n", retire, bdoc, bbase, beng, bbeh, besc, bhard
        } else if (rpt == "html") {
          printf "<!doctype html><html><head><meta charset=\"utf-8\"><title>Governance Metrics</title>"
          printf "<style>body{font-family:system-ui,sans-serif;max-width:780px;margin:2rem auto;padding:0 1rem}table{border-collapse:collapse;width:100%%}th,td{border:1px solid #ccc;padding:6px 10px;text-align:left}</style></head><body>"
          printf "<h1>Governance Metrics Report</h1><table><tr><th>Metric</th><th>Value</th></tr>"
          printf "<tr><td>Changes (Ready)</td><td>%d (%d)</td></tr><tr><td>Delivery Freq (30d)</td><td>%d</td></tr>", c, ready, dfreq
          printf "<tr><td>Lead Time Median / P90 (h)</td><td>%s / %s</td></tr><tr><td>Local Change Failure Rate</td><td>%s</td></tr>", lt_med, lt_p90, cfr
          printf "<tr><td>Top Friction</td><td>%s (%d)</td></tr><tr><td>Rule Retirement Candidates</td><td>%s</td></tr><tr><td>doc_overhead_ratio</td><td>%s</td></tr><tr><td>doc_overhead_base</td><td>%s</td></tr><tr><td>engineering_finding_ratio</td><td>%s</td></tr><tr><td>behavior_tc_ratio</td><td>%s</td></tr><tr><td>escaped_defect_to_rule_rate</td><td>%s</td></tr><tr><td>hard_gate_codes</td><td>%s</td></tr></table></body></html>\n", hesc(top_code), top_n, hesc(retire), bdoc, hesc(bbase), beng, bbeh, besc, bhard
        } else if (jmode == 1) {
          printf "{\"changes\":%d,\"by_risk\":{\"L0\":%d,\"L1\":%d,\"L2\":%d,\"L3\":%d},\"delivery_ready\":%d,\"review_rounds\":%d,\"findings_total\":%d,\"findings_introduced\":%d,\"findings_pre_existing\":%d,\"friction_events\":%d,\"top_friction\":\"%s\",\"bugs_total\":%d,\"escaped_bugs\":%d,\"escape_rate\":%s,\"fingerprints_total\":%d,\"reopened_fingerprints\":%d,\"same_fp_reopen_rate\":%s,\"rework_rounds_avg\":%s,\"first_pass_rate\":%s,\"review_recall\":%s,\"lead_time_median_h\":%s,\"lead_time_p90_h\":%s,\"delivery_freq_30d\":%d,\"local_change_failure_rate\":%s,\"rule_retirement_candidates\":%s,\"doc_overhead_ratio\":%s,\"engineering_finding_ratio\":%s,\"behavior_tc_ratio\":%s,\"escaped_defect_to_rule_rate\":%s,\"doc_overhead_base\":\"%s\",\"hard_gate_codes\":%s}\n",
            c, l0, l1, l2, l3, ready, rr, ftot, fint, fpre, fr_tot, jesc(top_code),
            dbugs+0, desc+0, derate, dfps+0, dreop+0, drrate, ravg, fprate, rrecall, lt_med, lt_p90, dfreq, cfr, retire, bdoc, beng, bbeh, besc, jesc(bbase), bhard
        } else {
          printf "metrics summary: changes=%d (L0=%d L1=%d L2=%d L3=%d) delivery_ready=%d\n", c, l0, l1, l2, l3, ready
          printf "metrics dora: lead_time_median_h=%s lead_time_p90_h=%s delivery_freq_30d=%d local_change_failure_rate=%s\n", lt_med, lt_p90, dfreq, cfr
          printf "metrics reviews: rounds=%d findings_total=%d introduced=%d pre_existing=%d\n", rr, ftot, fint, fpre
          printf "metrics friction: events=%d top=%s (%d) retirement=%s\n", fr_tot, top_code, top_n, retire
          printf "metrics review: rework_rounds_avg=%s first_pass_rate=%s review_recall=%s\n", ravg, fprate, rrecall
          printf "metrics defects: bugs=%d escaped=%d escape_rate=%s fingerprints=%d reopened=%d same_fp_reopen_rate=%s\n", dbugs+0, desc+0, derate, dfps+0, dreop+0, drrate
          printf "metrics budget: doc_overhead_ratio=%s doc_overhead_base=%s engineering_finding_ratio=%s behavior_tc_ratio=%s escaped_defect_to_rule_rate=%s\n", bdoc, bbase, beng, bbeh, besc
          printf "metrics gates: hard_gate_codes=%s (Tier2-HardBlock UNION GATE_SOFT_DENY; target <=25)\n", bhard
        }
      }
    ' <<< "$_raw"
    return 0
  fi
  _emit_metrics_jsonl
}
_emit_metrics_jsonl() {
  local dir id risk t_intent t_gov t_spec t_plan t_test t_chg t_code f07 _p
  local ad_total ad_yes ad_no ad_over ad_rate
  local sigs esess r_rounds r_limit r_over f_tot f_dis f_rate
  local g_sec g_wasted g_wrate g_stale g_handshake rev_indep r_owner i_owner
  [[ -d "$change_root" ]] || exit 0
  g_sec=0; g_wasted=0
  if [[ -s "$repo_root/.agent-state/cost-ledger.tsv" ]]; then
    read -r g_sec g_wasted <<< "$(awk -F'\t' '$2=="sec" && NF>=11 {n++; if ($11=="wasted") w++} END{print n+0, w+0}' \
      "$repo_root/.agent-state/cost-ledger.tsv")"
  fi
  g_wrate=null
  [[ "$g_sec" -gt 0 ]] && g_wrate=$(awk -v w="$g_wasted" -v n="$g_sec" 'BEGIN{printf "%.2f", w/n}')
  g_stale=0
  [[ -s "$repo_root/.agent-state/stale-decisions.tsv" ]] \
    && g_stale=$(grep -c . "$repo_root/.agent-state/stale-decisions.tsv" 2>/dev/null || true)
  g_handshake=false
  ls "$repo_root/.agent-state/runtime/"*.json >/dev/null 2>&1 && g_handshake=true
  for dir in "$change_root"/*/; do
    [[ -d "$dir" ]] || continue
    for id in $(change_ids_in_dir "${dir%/}"); do
      [[ "$id" =~ ^[A-Za-z0-9._-]+$ ]] || continue
      if [[ -s "$dir/00-governance.json" ]]; then
        risk=$(json_field "$(gov_record "$dir/00-governance.json" "$id")" risk_level)
        if [[ "$risk" =~ ^L[0-3]$ ]]; then risk="\"$risk\""; else risk=null; fi
      else
        risk=null
      fi
      f07=$(_cdp "$dir" 07-review-report.md)
      t_intent=$(first_commit_ts "$(_cdp "$dir" 00-intent.md)")
      t_gov=$(first_commit_ts "$dir/00-governance.json")
      t_spec=$(first_commit_ts "$(_cdp "$dir" 01-spec.md)")
      t_plan=$(first_commit_ts "$(_cdp "$dir" 03-modification-plan.md)")
      t_test=$(first_commit_ts "$(_cdp "$dir" 05-test-results.md)")
      t_chg=$(first_commit_ts "$(_cdp "$dir" 09-changelog.md)")
      t_code=$(first_commit_referencing "$id")
      sigs=$(while IFS= read -r _p; do cat "$_p" 2>/dev/null; done < <(_cdp_list "$dir" 01-spec.md 03-modification-plan.md) \
        | grep -Eo '[A-Za-z0-9][A-Za-z0-9 ._()-]* / [A-Za-z0-9._-]+ / [A-Za-z0-9_-]+' \
        | awk -F'/' '{gsub(/[[:space:]]/,"",$3); print $3}' | sort -u || true)
      esess=$(printf '%s' "$sigs" | grep -c . || true)
      a_files=$(find "$dir" -maxdepth 1 -name '*.md' 2>/dev/null | grep -c . || true)
      a_bytes=$(cat "$dir"/*.md 2>/dev/null | wc -c | tr -d ' ' || true)
      [[ "$a_bytes" =~ ^[0-9]+$ ]] || a_bytes=0
      r_rounds=$(review_rounds_of "$id")
      [[ "$r_rounds" =~ ^[0-9]+$ ]] || r_rounds=0
      r_limit=$(review_round_limit)
      r_over=false
      if [[ "$r_rounds" -gt "$r_limit" ]]; then r_over=true; fi
      f_tot=0
      f_dis=0
      if [[ -s "$f07" ]]; then
        f_tot=$(awk -F'|' '
          /^#{1,6}[[:space:]]*发现处置/ { sec=1; next }
          sec && /^#{1,6}[[:space:]]/ { sec=0 }
          !sec { next }
          /^[[:space:]]*\|/ {
            if (NF < 6) next
            id=$2; gsub(/<!--[^>]*-->/,"",id); gsub(/[[:space:]]/,"",id)
            if (id == "" || id == "编号" || id ~ /^-+$/ || id ~ /^<.*>$/) next
            c++
          } END { print c+0 }' "$f07" 2>/dev/null || true)
        f_dis=$(awk -F'|' '
          /^#{1,6}[[:space:]]*发现处置/ { sec=1; next }
          sec && /^#{1,6}[[:space:]]/ { sec=0 }
          !sec { next }
          /^[[:space:]]*\|/ {
            if (NF < 6) next
            id=$2; dis=$5
            gsub(/<!--[^>]*-->/,"",id); gsub(/<!--[^>]*-->/,"",dis)
            gsub(/[[:space:]]/,"",id); gsub(/[[:space:]]/,"",dis)
            if (id == "" || id == "编号" || id ~ /^-+$/ || id ~ /^<.*>$/) next
            if (dis == "" || dis !~ /^已修复/) c++
          } END { print c+0 }' "$f07" 2>/dev/null || true)
      fi
      [[ "$f_tot" =~ ^[0-9]+$ ]] || f_tot=0
      [[ "$f_dis" =~ ^[0-9]+$ ]] || f_dis=0
      f_rate=null
      if [[ "$f_tot" -gt 0 ]]; then
        f_rate=$(awk -v t="$f_tot" -v d="$f_dis" 'BEGIN { printf "%.2f", d/t }')
      fi
      f_int=null
      f_pre=null
      if [[ -s "$f07" ]]; then
        f_counts=$(finding_source_counts "$f07")
        if [[ "${f_counts##* }" = 0 ]]; then
          f_int=${f_counts%% *}
          f_pre=${f_counts#* }; f_pre=${f_pre%% *}
        fi
      fi
      ad_total=0; ad_yes=0; ad_no=0; ad_over=0
      if [[ -s "$repo_root/.agent-state/adapt-decisions.tsv" ]]; then
        read -r ad_total ad_yes ad_no ad_over <<< "$(awk -F'\t' -v id="$id" '
          $2==id {n++; if ($7=="yes") y++; if ($7=="no") o++; if ($4 ~ /^[0-9]+$/ && $5 ~ /^[0-9]+$/ && $4+0>$5+0) b++}
          END {print n+0, y+0, o+0, b+0}' "$repo_root/.agent-state/adapt-decisions.tsv")"
      fi
      ad_rate=null
      [[ "$ad_total" -gt 0 ]] && ad_rate=$(( ad_yes * 100 / ad_total ))
      rev_indep=null
      if [[ -s "$dir/00-governance.json" ]]; then
        r_owner=$(json_field "$(gov_record "$dir/00-governance.json" "$id")" review_owner)
        i_owner=$(json_field "$(gov_record "$dir/00-governance.json" "$id")" implementation_owner)
        if [[ -n "$r_owner" && -n "$i_owner" ]]; then
          if [[ "$r_owner" != "$i_owner" ]]; then rev_indep=true; else rev_indep=false; fi
        fi
      fi
      printf '{"change_id":"%s","risk_level":%s,"expert_sessions":%s,"artifact_files":%s,"artifact_bytes":%s,"decisions":%s,"adopted":%s,"overridden":%s,"over_budget":%s,"adoption_rate":%s,"wasted_rate":%s,"stale_decisions":%s,"handshake":%s,"review_independent":%s,"intent_ts":%s,"governance_ts":%s,"spec_ts":%s,"plan_ts":%s,"first_code_commit_ts":%s,"test_evidence_ts":%s,"changelog_ts":%s,"intent_to_spec_s":%s,"spec_to_plan_s":%s,"plan_to_code_s":%s,"code_to_evidence_s":%s,"intent_to_changelog_s":%s,"delivery_ready":%s,"review_rounds":%s,"review_rounds_over_limit":%s,"findings_total":%s,"findings_dismissed":%s,"dismissal_rate":%s,"findings_introduced":%s,"findings_pre_existing":%s}\n' \
        "$id" "$risk" "${esess:-0}" "${a_files:-0}" "${a_bytes:-0}" \
        "$ad_total" "$ad_yes" "$ad_no" "$ad_over" "$ad_rate" \
        "$g_wrate" "$g_stale" "$g_handshake" "$rev_indep" \
        "$(ts_or_null "$t_intent")" "$(ts_or_null "$t_gov")" "$(ts_or_null "$t_spec")" \
        "$(ts_or_null "$t_plan")" "$(ts_or_null "$t_code")" "$(ts_or_null "$t_test")" \
        "$(ts_or_null "$t_chg")" \
        "$(delta_or_null "$t_spec" "$t_intent")" \
        "$(delta_or_null "$t_plan" "$t_spec")" \
        "$(delta_or_null "$t_code" "$t_plan")" \
        "$(delta_or_null "$t_test" "$t_code")" \
        "$(delta_or_null "$t_chg" "$t_intent")" \
        "$(delivery_ready "$dir")" \
        "$r_rounds" "$r_over" "$f_tot" "$f_dis" "$f_rate" "$f_int" "$f_pre"
    done
  done
  if [[ -f ".agent-state/gate-friction.tsv" ]]; then
    awk -F'\t' '{ c[$1]++ } END { for (k in c) printf "{\"friction_code\":\"%s\",\"count\":%d}\n", k, c[k] }' \
      .agent-state/gate-friction.tsv 2>/dev/null || true
  fi
}
_cold_json_field_raw() { # <json> <key> -> raw scalar token without quotes
  local k="$2"
  printf '%s' "$1" | tr -d '\n\r' | sed -nE "s/.*\"${k}\"[[:space:]]*:[[:space:]]*([^,}]+).*/\\1/p" | head -1 | sed 's/^[[:space:]]*"//; s/"[[:space:]]*$//; s/[[:space:]]*$//'
}
_cold_resolve_model_tier() { # <mid> <mwin> [explicit] -> high|mid|low
  local mid="${1:-}" mwin="${2:-}" exp="${3:-}" ytier="" mlc=""
  if [[ -n "$exp" ]]; then
    case "$exp" in high|mid|low) printf '%s' "$exp"; return 0 ;; esac
    echo "agent-gate: WARN invalid model_tier '$exp' — falling back to mid" >&2; printf 'mid'; return 0
  fi
  if [[ -f "$repo_root/.agent-governance.yml" ]]; then
    ytier=$(sed -nE 's/^[[:space:]]*model_tier:[[:space:]]*([^#]*).*$/\1/p' "$repo_root/.agent-governance.yml" 2>/dev/null | head -n 1 | tr -d "[:space:]\"'" || true)
    case "$ytier" in high|mid|low) printf '%s' "$ytier"; return 0 ;; esac
  fi
  mlc=$(printf '%s' "$mid" | tr '[:upper:]' '[:lower:]')
  if [[ "$mwin" =~ ^[0-9]+$ && "$mwin" -gt 0 && "$mwin" -lt 65536 ]] || [[ "$mlc" =~ (haiku|mini|nano|lite|small|7b|8b|14b|32b|flash-lite) ]]; then printf 'low'
  elif [[ "$mlc" =~ (opus|pro|o1|o3|gpt-5|sonnet-4|deepseek-r1|max|ultra) ]] || [[ "$mwin" =~ ^[0-9]+$ && "$mwin" -ge 200000 ]]; then printf 'high'
  else printf 'mid'
  fi
}
_cold_generate_runtime_profile() { # <rt> <fam> [write:1|0] [explicit_tier] -> JSON line (dynamically probed for any running agent)
  local rt="${1:-unknown}" fam="${2:-unknown}" do_write="${3:-1}" exp_tier="${4:-}" cfg="" now_utc mid mwin sub hcli bwi="unknown" pm="unknown" evs='"unknown"' cov="unknown" vby="config-inspection" safe_rt js mtier edoc="AGENTS.md" gmode="guided"
  cfg="${AGENT_GUARD_HOOK_CONFIG:-}"
  if [[ -z "$cfg" || ! -f "$cfg" ]]; then
    cfg=""
    case "$rt" in
      claude) [[ -f "$repo_root/.claude/settings.json" ]] && cfg="$repo_root/.claude/settings.json" ;;
      cursor) [[ -f "$repo_root/.cursor/hooks.json" ]] && cfg="$repo_root/.cursor/hooks.json" ;;
      agents-hooks) [[ -f "$repo_root/.agents/hooks.json" ]] && cfg="$repo_root/.agents/hooks.json" ;;
      opencode) [[ -f "$repo_root/.opencode/plugins/dev-standards-gate.js" ]] && cfg="$repo_root/.opencode/plugins/dev-standards-gate.js" ;;
      codex)
        [[ -f "$repo_root/.codex/hooks.json" ]] && cfg="$repo_root/.codex/hooks.json" || fam="git+ci" ;;
      gemini)
        if [[ -f "$repo_root/.agents/hooks.json" ]]; then cfg="$repo_root/.agents/hooks.json"
        else fam="git+ci"
        fi ;;
      *)
        if [[ "$fam" != "git+ci" ]]; then
          if [[ -f "$repo_root/.agents/hooks.json" ]]; then
            cfg="$repo_root/.agents/hooks.json"
          elif [[ "$rt" != "unknown" ]]; then
            local _sc _s_rt; _s_rt=$(printf '%s' "$rt" | tr -c 'A-Za-z0-9_.-' '_')
            for _sc in "$repo_root/.${_s_rt}/hooks.json" "$repo_root/.${_s_rt}/settings.json"; do
              [[ -f "$_sc" ]] && grep -qE 'agent-gate|session-gate' "$_sc" 2>/dev/null && { cfg="$_sc"; break; }
            done
          else
            local _cand
            for _cand in "$repo_root"/.agents/hooks.json "$repo_root"/.claude/settings.json "$repo_root"/.cursor/hooks.json "$repo_root"/.opencode/plugins/dev-standards-gate.js "$repo_root"/.*.json "$repo_root"/.*/hooks.json "$repo_root"/.*/settings.json; do
              [[ -f "$_cand" ]] || continue
              if grep -qE 'agent-gate|session-gate' "$_cand" 2>/dev/null; then cfg="$_cand"; break; fi
            done
          fi
        fi ;;
    esac
  fi
  [[ "$fam" == "unknown" && -n "$cfg" ]] && { case "$cfg" in *.js|*.ts) fam="plugin-api" ;; *) fam="json-hooks" ;; esac; }
  if [[ -n "$cfg" && -f "$cfg" ]]; then
    vby="config-inspection(${cfg#"$repo_root/"})"
    local _fp_ri="" _pout=""
    if [[ "$cfg" == *.json ]] && _fp_ri=$(_ag_fastpath_py 2>/dev/null); then
      _pout=$(python3 "$_fp_ri" runtime-inspect "$(_ag_py_path "$cfg")" 2>/dev/null || true)
      if [[ -n "$_pout" ]]; then
        evs="${_pout%%$'\t'*}"
        local _rest="${_pout#*$'\t'}"
        pm="${_rest%%$'\t'*}"
        bwi="${_rest#*$'\t'}"
        # A matcher alone cannot establish complete hook coverage.
        local _hf="$rt"
        case "$_hf" in claude|codex|cursor) ;; agents-hooks) _hf=generic ;; *) _hf=unknown ;; esac
        if [[ "$_hf" == unknown ]]; then bwi=unknown
        elif (cd "$repo_root" && python3 "$_fp_ri" hook-verify "$(_ag_py_path "$cfg")" "$scripts_dir" "$_hf") >/dev/null 2>&1; then
          bwi=true
        elif [[ "$bwi" != "false" ]]; then
          bwi=unknown
        fi
      fi
    elif [[ "$cfg" == *.json ]]; then
      # Without the structural verifier, coverage cannot be established.
      bwi="unknown"; pm="unknown"
      evs='[]'
    else
      # plugin JS/TS runtime (e.g. opencode plugin): cannot prove bash_write_interception unless explicitly observed
      evs='["plugin-api"]'; pm="write|edit"; bwi='"unknown"'
    fi
  elif [[ "$fam" == "git+ci" ]]; then
    evs='[]'; pm="none"; bwi="false"; vby="config-inspection(git+ci)"
  fi
  case "$bwi" in
    true)  cov="full" ;;
    false)
      case "$pm" in
        ""|none) cov="git-only" ;;
        unknown) cov="unknown" ;;
        *)       cov="write-tool-only" ;;
      esac ;;
    *)     cov="unknown" ;;
  esac
  mid="unknown"; mwin="unknown"
  if [[ -s "$repo_root/.agent-state/model-profile.json" ]]; then
    mid=$(_cold_json_field_raw "$(cat "$repo_root/.agent-state/model-profile.json")" model_id)
    mwin=$(_cold_json_field_raw "$(cat "$repo_root/.agent-state/model-profile.json")" context_window)
  fi
  [[ -n "${AGENT_GUARD_MODEL:-}" ]] && mid="$AGENT_GUARD_MODEL"
  [[ -n "${AGENT_GUARD_CONTEXT_WINDOW:-}" ]] && mwin="$AGENT_GUARD_CONTEXT_WINDOW"
  [[ -n "$mid" ]] || mid="unknown"; [[ -n "$mwin" ]] || mwin="unknown"
  hcli="unknown"; [[ "$rt" != "unknown" ]] && command -v "$rt" >/dev/null 2>&1 && hcli="$rt"
  sub="${AGENT_GUARD_SUBAGENTS:-unknown}"
  now_utc=$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || echo unknown)
  [[ "$bwi" == "true" || "$bwi" == "false" ]] || bwi='"unknown"'
  [[ "$sub" == "true" || "$sub" == "false" ]] || sub="\"$(json_escape "$sub")\""
  mtier=$(_cold_resolve_model_tier "$mid" "$mwin" "$exp_tier")
  case "$mtier" in low) edoc="AGENTS.lite.md"; gmode="atomic" ;; high) gmode="full" ;; esac
  js=$(printf '{"schema_version":"1","source":"generated-at-runtime","client":"%s","runtime_family":"%s","hook_events":%s,"pre_write_matcher":"%s","bash_write_interception":%s,"coverage_level":"%s","subagents":%s,"headless_cli":"%s","model_id":"%s","context_window":"%s","model_tier":"%s","entry_doc":"%s","guidance_mode":"%s","verified_at":"%s","verified_by":"%s"}' \
    "$(json_escape "$rt")" "$(json_escape "$fam")" "$evs" "$(json_escape "$pm")" "$bwi" "$(json_escape "$cov")" \
    "$sub" "$(json_escape "$hcli")" "$(json_escape "$mid")" "$(json_escape "$mwin")" \
    "$mtier" "$edoc" "$gmode" "$now_utc" "$(json_escape "$vby")")
  if [[ "$do_write" -eq 1 ]] && mkdir -p "$repo_root/.agent-state/runtime-profiles" 2>/dev/null; then
    safe_rt=$(printf '%s' "$rt" | tr -c 'A-Za-z0-9_.-' '_')
    printf '%s\n' "$js" > "$repo_root/.agent-state/runtime-profile.json" 2>/dev/null || true
    printf '%s\n' "$js" > "$repo_root/.agent-state/runtime-profiles/${safe_rt}.json" 2>/dev/null || true
  fi
  printf '%s\n' "$js"
}
_cold_coverage_level() { # <rt> <fam> -> full | write-tool-only | git-only | unknown (H-3)
  local rt="${1:-unknown}" fam="${2:-unknown}" bw pm raw_p js
  if [[ -n "${AGENT_GUARD_RUNTIME_PROFILE:-}" && -s "${AGENT_GUARD_RUNTIME_PROFILE}" ]]; then
    raw_p=$(tr -d '\n\r' < "${AGENT_GUARD_RUNTIME_PROFILE}" 2>/dev/null || true)
    bw=$(_cold_json_field_raw "$raw_p" bash_write_interception)
    pm=$(_cold_json_field_raw "$raw_p" pre_write_matcher)
    case "$bw" in
      true)  printf 'full'; return 0 ;;
      false)
        case "$pm" in
          ""|none)  printf 'git-only'; return 0 ;;
          unknown)  printf 'unknown'; return 0 ;;
          *)        printf 'write-tool-only'; return 0 ;;
        esac ;;
      *)     printf 'unknown'; return 0 ;;
    esac
  fi
  js=$(_cold_generate_runtime_profile "$rt" "$fam" 1)
  _cold_json_field_raw "$js" coverage_level
}
runtime_profile_cmd() { # [--json | --no-write | --model-tier high|mid|low] — dynamically generate current agent profile
  local wr=1 raw rt fam mtier=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --json) ;;
      --no-write) wr=0 ;;
      --model-tier) shift; [[ $# -gt 0 ]] || { echo "agent-gate: --model-tier requires high|mid|low" >&2; exit 2; }; mtier="$1" ;;
      --model-tier=*) mtier="${1#*=}" ;;
      -h|--help) echo "Usage: scripts/agent-gate runtime-profile [--json] [--no-write] [--model-tier high|mid|low]"; return 0 ;;
      *) echo "agent-gate: runtime-profile unknown option '$1'" >&2; exit 2 ;;
    esac
    shift
  done
  if [[ -n "$mtier" ]]; then
    case "$mtier" in high|mid|low) ;; *) echo "agent-gate: invalid --model-tier '$mtier' (expected high|mid|low)" >&2; exit 2 ;; esac
  fi
  raw=$(review_runtime_raw)
  rt=$(printf '%s\n' "$raw" | sed -n 's/^[[:space:]]*runtime:[[:space:]]*\([^ ]*\).*/\1/p' | head -1 || true)
  fam=$(printf '%s\n' "$raw" | sed -n 's/.*family:[[:space:]]*\([^)]*\)).*/\1/p' | head -1 || true)
  [[ -n "$rt" && "$rt" != "unknown" ]] || rt="${AGENT_RUNTIME:-unknown}"
  [[ -n "$fam" ]] || fam="unknown"
  _cold_generate_runtime_profile "$rt" "$fam" "$wr" "$mtier"
}
_cold_utc_plus_days() {
  local d="${1:-7}" out=""
  out=$(date -u -v+"${d}"d +%Y-%m-%d 2>/dev/null || date -u -d "+${d} days" +%Y-%m-%d 2>/dev/null || true)
  if [[ -z "$out" ]] && has_real_python3; then
    out=$(python3 -c "import datetime,sys; print((datetime.datetime.utcnow()+datetime.timedelta(days=int(sys.argv[1]))).strftime('%Y-%m-%d'))" "$d" 2>/dev/null || true)
  fi
  printf '%s' "${out:-$(date -u +%Y-%m-%d 2>/dev/null || echo 2026-12-14)}"
}
_cold_wizard_map() {
  local tm="$1" cp="$2" mt="$3"
  case "$tm" in solo|team|org) ;; *) return 2 ;; esac
  case "$cp" in low|standard|high) ;; *) return 2 ;; esac
  case "$mt" in low|mid|high) ;; *) return 2 ;; esac
  if [[ "$cp" == "high" || "$tm" == "org" ]]; then _WIZ_PROF="enterprise-audit"; _WIZ_TIER="enterprise"; _WIZ_TMODE="strict"
  elif [[ "$tm" == "solo" && "$cp" == "low" ]]; then _WIZ_PROF="solo-fast"; _WIZ_TIER="lite"; _WIZ_TMODE="advisory"
  else _WIZ_PROF="startup"; _WIZ_TIER="standard"; _WIZ_TMODE="ratchet"
  fi
  [[ "$mt" == "low" ]] && _WIZ_EDOC="AGENTS.lite.md" || _WIZ_EDOC="AGENTS.md"
}
init_cmd() { # --wizard [--answers <team,compliance,tier>] [--dry-run] [--json]
  local wiz=0 ans="" dry=0 jmode=0 tm="" cp="" mt="" _extra="" adv_until yf="$repo_root/.agent-governance.yml"
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --wizard) wiz=1 ;; --dry-run) dry=1 ;; --json) jmode=1 ;;
      --answers) shift; [[ $# -gt 0 ]] || { echo "agent-gate: --answers requires team,compliance,tier" >&2; exit 2; }; ans="$1" ;;
      --answers=*) ans="${1#*=}" ;;
      -h|--help) echo "Usage: scripts/agent-gate init --wizard [--answers solo|team|org,low|standard|high,low|mid|high] [--dry-run] [--json]"; return 0 ;;
      *) echo "agent-gate: init unknown option '$1'" >&2; exit 2 ;;
    esac; shift
  done
  [[ "$wiz" -eq 1 ]] || { echo "agent-gate: init requires --wizard" >&2; exit 2; }
  if [[ -n "$ans" ]]; then
    local _oifs="$IFS"; IFS=','; read -r tm cp mt _extra <<< "$ans" || true; IFS="$_oifs"
    [[ -z "$_extra" && -n "$tm" && -n "$cp" && -n "$mt" ]] || { echo "agent-gate: --answers must be <team>,<compliance>,<tier>" >&2; exit 2; }
  elif [[ -t 0 ]]; then
    printf 'Q1 Team size (solo|team|org) [team]: ' >&2; IFS= read -r tm || true
    printf 'Q2 Compliance (low|standard|high) [standard]: ' >&2; IFS= read -r cp || true
    printf 'Q3 Model tier (low|mid|high) [mid]: ' >&2; IFS= read -r mt || true
  else
    IFS= read -r tm || true; IFS= read -r cp || true; IFS= read -r mt || true
  fi
  tm="${tm:-team}"; cp="${cp:-standard}"; mt="${mt:-mid}"
  _cold_wizard_map "$tm" "$cp" "$mt" || { echo "agent-gate: invalid wizard answers '$tm,$cp,$mt'" >&2; exit 2; }
  adv_until=$(_cold_utc_plus_days 7)
  if [[ "$dry" -eq 0 ]]; then
    if [[ ! -f "$yf" ]]; then
      local _tpl=""; for _tpl in "$repo_root/$docs_dir/templates/agent-governance.yml" "$repo_root/resources/templates/agent-governance.yml"; do [[ -f "$_tpl" ]] && cp "$_tpl" "$yf" && break; done
      [[ -f "$yf" ]] || : > "$yf"
    fi
    awk -v p="$_WIZ_PROF" -v mt="$mt" -v au="$adv_until" -v tm="$_WIZ_TMODE" '
      BEGIN { dp=0; dm=0; in_e=0; has_e=0 }
      /^[[:space:]]*governance_profile:/ { if (!dp) { print "governance_profile: " p; dp=1 }; next }
      /^[[:space:]]*model_tier:/ { if (!dm) { print "model_tier: " mt; dm=1 }; next }
      /^enforcement:[[:space:]]*$/ { has_e=1; in_e=1; print "enforcement:\n  mode: advisory\n  advisory_until: \"" au "\"\n  target_mode: " tm "\n  ratchet_since: \"" au "\""; next }
      in_e && (/^[[:space:]]+/ || /^[[:space:]]*$/ || /^[[:space:]]*#/) { next }
      { in_e=0; print }
      END { if (!dp) print "governance_profile: " p; if (!dm) print "model_tier: " mt; if (!has_e) printf "enforcement:\n  mode: advisory\n  advisory_until: \"%s\"\n  target_mode: %s\n  ratchet_since: \"%s\"\n", au, tm, au }
    ' "$yf" > "$yf.tmp.$$" && mv "$yf.tmp.$$" "$yf"
    if [[ "$mt" == "low" && ! -e "$repo_root/AGENTS.lite.md" ]]; then
      local _lt=""; for _lt in "$repo_root/$docs_dir/templates/AGENTS.lite.md" "$repo_root/resources/templates/AGENTS.lite.md" "${_AG_SELF_DIR:-.}/../resources/templates/AGENTS.lite.md"; do [[ -f "$_lt" ]] && cp "$_lt" "$repo_root/AGENTS.lite.md" && break; done
      [[ -e "$repo_root/AGENTS.lite.md" ]] || printf '# AGENTS.lite (model_tier=low)\n\n1. Run `scripts/agent-gate next --json` for one step at a time.\n2. Run `scripts/agent-gate --stage staged` before commit.\n' > "$repo_root/AGENTS.lite.md"
    fi
    local _raw _rt _fam; _raw=$(review_runtime_raw); _rt=$(printf '%s\n' "$_raw" | sed -n 's/^[[:space:]]*runtime:[[:space:]]*\([^ ]*\).*/\1/p' | head -1 || true); _fam=$(printf '%s\n' "$_raw" | sed -n 's/.*family:[[:space:]]*\([^)]*\)).*/\1/p' | head -1 || true)
    _cold_generate_runtime_profile "${_rt:-${AGENT_RUNTIME:-unknown}}" "${_fam:-unknown}" 1 "$mt" >/dev/null 2>&1 || true
  fi
  if [[ "$jmode" -eq 1 ]]; then
    printf '{"wizard":true,"dry_run":%s,"team_size":"%s","compliance":"%s","model_tier":"%s","tier":"%s","governance_profile":"%s","entry_doc":"%s","enforcement_mode":"advisory","advisory_until":"%s","target_mode":"%s"}\n' \
      "$([[ "$dry" -eq 1 ]] && echo true || echo false)" "$tm" "$cp" "$mt" "$_WIZ_TIER" "$_WIZ_PROF" "$_WIZ_EDOC" "$adv_until" "$_WIZ_TMODE"
  else
    echo "init --wizard: tier=$_WIZ_TIER profile=$_WIZ_PROF model_tier=$mt entry_doc=$_WIZ_EDOC mode=advisory (until $adv_until -> $_WIZ_TMODE)$([[ "$dry" -eq 1 ]] && echo ' [dry-run]')"
  fi
}
export_cmd() { # [--format sarif|json|csv] [--change CHG] [--sbom f] [--sast f] [--secret f] [--out f]
  local fmt="json" cid="" sbom="" sast="" secret="" outf="" _fp="" _res=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --format) shift; [[ $# -gt 0 ]] || { echo "agent-gate: --format requires sarif|json|csv" >&2; exit 2; }; fmt="$1" ;;
      --format=*) fmt="${1#*=}" ;;
      --change) shift; [[ $# -gt 0 ]] || { echo "agent-gate: --change requires id" >&2; exit 2; }; cid="$1" ;;
      --change=*) cid="${1#*=}" ;;
      --sbom) shift; [[ $# -gt 0 ]] || { echo "agent-gate: --sbom requires path" >&2; exit 2; }; sbom="$1" ;;
      --sbom=*) sbom="${1#*=}" ;;
      --sast) shift; [[ $# -gt 0 ]] || { echo "agent-gate: --sast requires path" >&2; exit 2; }; sast="$1" ;;
      --sast=*) sast="${1#*=}" ;;
      --secret) shift; [[ $# -gt 0 ]] || { echo "agent-gate: --secret requires path" >&2; exit 2; }; secret="$1" ;;
      --secret=*) secret="${1#*=}" ;;
      --out) shift; [[ $# -gt 0 ]] || { echo "agent-gate: --out requires path" >&2; exit 2; }; outf="$1" ;;
      --out=*) outf="${1#*=}" ;;
      -h|--help) echo "Usage: scripts/agent-gate export [--format sarif|json|csv] [--change <CHG>] [--sbom <f>] [--sast <f>] [--secret <f>] [--out <f>]"; return 0 ;;
      *) echo "agent-gate: export unknown option '$1'" >&2; exit 2 ;;
    esac; shift
  done
  case "$fmt" in sarif|json|csv) ;; *) echo "agent-gate: export invalid format '$fmt' (expected sarif|json|csv)" >&2; exit 2 ;; esac
  local _sf; for _sf in "$sbom" "$sast" "$secret"; do
    [[ -z "$_sf" || -f "$_sf" ]] || { echo "agent-gate: export missing signal file: $_sf" >&2; exit 2; }
  done
  local cdir=""
  [[ -n "$cid" ]] || cid=$(active_change_quiet)
  [[ -n "$cid" && "$cid" != "none" ]] && cdir=$(change_dir "$cid" 2>/dev/null || printf '%s/%s' "$change_root" "$cid")
  if _fp=$(_ag_fastpath_py 2>/dev/null); then
    _res=$(python3 "$_fp" export-evidence "$fmt" "$(_ag_py_path "$repo_root")" "$cid" "$(_ag_py_path "$sbom")" "$(_ag_py_path "$sast")" "$(_ag_py_path "$secret")" "$(_ag_py_path "$change_root")" "$(_ag_py_path "$cdir")") || return $?
  else
    for _sf in "$sbom" "$sast" "$secret"; do [[ -z "$_sf" ]] || json_sanity_check "$_sf" || { echo "agent-gate: export invalid signal JSON: $_sf" >&2; return 2; }; done
    [[ -n "$sbom" ]] || { [[ -f "$repo_root/.agent-state/signals/sbom.json" ]] && sbom="$repo_root/.agent-state/signals/sbom.json" || true; }
    [[ -n "$sast" ]] || { for _sf in "$repo_root/.agent-state/signals/sast.sarif" "$repo_root/.agent-state/signals/sast.json"; do [[ -f "$_sf" ]] && { sast="$_sf"; break; }; done; }
    [[ -n "$secret" ]] || { [[ -f "$repo_root/.agent-state/signals/secret.json" ]] && secret="$repo_root/.agent-state/signals/secret.json" || true; }
    local now_utc rsk="unknown" _has_gov=0 sb_p="false" sb_fmt="none" sb_n=0 sa_p="false" sa_n=0 sc_p="false" sc_n=0 _sigs _ev_j="" _sar_r="" _csv_r=""
    now_utc=$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || echo unknown); cid="${cid:-none}"
    [[ -n "$cdir" && -f "$cdir/00-governance.json" ]] && { _has_gov=1; rsk=$(sed -nE 's/.*"risk_level"[[:space:]]*:[[:space:]]*"([^"]+)".*/\1/p' "$cdir/00-governance.json" | head -n 1 || true); }
    [[ -n "$sbom" ]] && { sb_p="true"; if grep -q '"CycloneDX"' "$sbom" 2>/dev/null; then sb_fmt="cyclonedx"; sb_n=$(grep -c '"name"' "$sbom" 2>/dev/null || true); elif grep -q '"spdxVersion"' "$sbom" 2>/dev/null; then sb_fmt="spdx"; sb_n=$(grep -c '"SPDXID"' "$sbom" 2>/dev/null || true); fi; sb_n="${sb_n:-0}"; }
    [[ -n "$sast" ]] && { sa_p="true"; sa_n=$(grep -c '"ruleId"' "$sast" 2>/dev/null || true); sa_n="${sa_n:-0}"; }
    [[ -n "$secret" ]] && { sc_p="true"; sc_n=$(grep -cE '"(RuleID|rule_id|DetectorName)"' "$secret" 2>/dev/null || true); sc_n="${sc_n:-0}"; }
    _sigs=$(printf '{"sbom":{"present":%s,"format":"%s","components":%d},"sast":{"present":%s,"findings":%d},"secret":{"present":%s,"findings":%d,"redacted":true}}' "$sb_p" "$sb_fmt" "$sb_n" "$sa_p" "$sa_n" "$sc_p" "$sc_n")
    [[ "$_has_gov" -eq 1 ]] && { _ev_j=$(printf '{"kind":"governance","rule_id":"GOV-META","severity":"note","status":"pass","source":"00-governance.json","detail":"risk_level=%s"}' "$(json_escape "${rsk:-unknown}")"); _sar_r=$(printf '{"ruleId":"GOV-META","level":"note","message":{"text":"[governance:pass] risk_level=%s"}}' "$(json_escape "${rsk:-unknown}")"); _csv_r=$(printf '%s,governance,GOV-META,note,pass,00-governance.json,risk_level=%s\n' "$cid" "${rsk:-unknown}"); }
    if [[ "$sc_p" == "true" ]]; then
      local _sev="note" _st="pass"; [[ "$sc_n" -gt 0 ]] && { _sev="error"; _st="fail"; }
      _ev_j="${_ev_j:+${_ev_j},}$(printf '{"kind":"secret","rule_id":"SECRET-SIGNAL","severity":"%s","status":"%s","source":"signals","detail":"findings=%d [REDACTED]"}' "$_sev" "$_st" "$sc_n")"
      _sar_r="${_sar_r:+${_sar_r},}$(printf '{"ruleId":"SECRET-SIGNAL","level":"%s","message":{"text":"[secret:%s] findings=%d [REDACTED]"}}' "$_sev" "$_st" "$sc_n")"
      _csv_r="${_csv_r}$(printf '%s,secret,SECRET-SIGNAL,%s,%s,signals,findings=%d [REDACTED]\n' "$cid" "$_sev" "$_st" "$sc_n")"
    fi
    case "$fmt" in
      json) _res=$(printf '{"schema_version":"1","change_id":"%s","exported_at":"%s","evidence":[%s],"signals":%s}' "$(json_escape "$cid")" "$now_utc" "$_ev_j" "$_sigs") ;;
      csv) _res=$(printf 'change_id,kind,rule_id,severity,status,source,detail\n%s' "${_csv_r%$'\n'}") ;;
      sarif) _res=$(printf '{"$schema":"https://json.schemastore.org/sarif-2.1.0.json","version":"2.1.0","runs":[{"tool":{"driver":{"name":"dev-standards-bootstrap","version":"fallback"}},"results":[%s],"properties":{"change_id":"%s","exported_at":"%s","signals":%s}}]}' "$_sar_r" "$(json_escape "$cid")" "$now_utc" "$_sigs") ;;
    esac
  fi
  if [[ -n "$outf" ]]; then
    mkdir -p "$(dirname "$outf")" && printf '%s\n' "$_res" > "$outf"
    echo "export: wrote $fmt bundle to $outf"
  else
    printf '%s\n' "$_res"
  fi
}
_cold_stat_num() { # <file> <key> -> integer or 0
  [[ -s "$1" ]] || { printf '0'; return 0; }
  local v
  v=$(tr -d '\n\r ' < "$1" 2>/dev/null | sed -nE "s/.*\"${2}\":([0-9]+).*/\\1/p" | head -1 || true)
  printf '%s' "${v:-0}"
}
doctor_cmd() { # [--json] [--live [--arm|--verify]] — ITEM-47 + H-1/H-3 diagnostics
  local jmode=0 live=0 arm=0 verify=0 pass=0 warn=0 fail=0 checks_json="" first=1
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --json)   jmode=1 ;;
      --live)   live=1 ;;
      --arm)    live=1; arm=1 ;;
      --verify) live=1; verify=1 ;;
      -h|--help) echo "Usage: scripts/agent-gate doctor [--json] [--live [--arm|--verify]]"; return 0 ;;
      *) echo "agent-gate: doctor unknown option '$1' (expected --json|--live|--arm|--verify)" >&2; exit 2 ;;
    esac
    shift
  done
  local _sf="$repo_root/.agent-state/session-tool-stats.json" _af="$repo_root/.agent-state/doctor-live-arm.json"
  if [[ "$arm" -eq 1 && "$verify" -eq 1 ]]; then
    echo "agent-gate: doctor --arm and --verify are mutually exclusive" >&2; exit 2
  fi
  if [[ "$live" -eq 1 && "$arm" -eq 0 && "$verify" -eq 0 ]]; then
    echo "agent-gate: doctor --live requires --arm or --verify (Usage: scripts/agent-gate doctor [--json] [--live [--arm|--verify]])" >&2; exit 2
  fi
  if [[ "$arm" -eq 1 ]]; then
    local bt bn
    bt=$(_cold_stat_num "$_sf" turns); bn=$(_cold_stat_num "$_sf" total)
    mkdir -p "$repo_root/.agent-state"
    printf '{"turns":%s,"total":%s,"armed_at":"%s"}\n' "$bt" "$bn" "$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || echo unknown)" > "$_af"
    if [[ "$jmode" -eq 1 ]]; then
      printf '{"armed":true,"turns":%s,"total":%s,"arm_file":"%s"}\n' "$bt" "$bn" "$(json_escape "$_af")"
    else
      echo "doctor --live: armed at turns=$bt total=$bn; send a message and run one read tool in your client, then run: $scripts_dir/agent-gate doctor --live --verify"
    fi
    return 0
  fi
  if [[ "$verify" -eq 1 ]]; then
    [[ -s "$_af" ]] || { echo "agent-gate: doctor --live --verify requires prior --arm (missing $_af)" >&2; exit 2; }
    local bt bn ct cn dt dn vst="fail" vrsn="not_triggered" vdet=""
    bt=$(_cold_stat_num "$_af" turns); bn=$(_cold_stat_num "$_af" total)
    ct=$(_cold_stat_num "$_sf" turns); cn=$(_cold_stat_num "$_sf" total)
    dt=$((ct - bt)); dn=$((cn - bn))
    if [[ "$dt" -eq 1 && "$dn" -eq 1 ]]; then
      vst="ok"; vrsn="verified"; vdet="hooks fired once (delta_turns=1, delta_total=1)"
      rm -f "$_af"
    elif [[ "$dt" -ge 2 || "$dn" -ge 2 ]]; then
      vrsn="duplicate"; vdet="duplicate hook wiring detected (delta_turns=$dt, delta_total=$dn; expected 1)"
    else
      vrsn="not_triggered"; vdet="hooks did not fire (delta_turns=$dt, delta_total=$dn; expected 1)"
    fi
    if [[ "$jmode" -eq 1 ]]; then
      printf '{"status":"%s","reason":"%s","delta_turns":%d,"delta_total":%d,"detail":"%s"}\n' \
        "$vst" "$vrsn" "$dt" "$dn" "$(json_escape "$vdet")"
    else
      printf '%s doctor_live: %s\n' "$vst" "$vdet"
    fi
    [[ "$vst" == "ok" ]] && return 0 || return 1
  fi
  _doc_add() { # <name> <ok|warn|fail> <detail> <fix>
    local n="$1" st="$2" det="$3" fix="$4"
    case "$st" in
      ok)   pass=$((pass + 1)) ;;
      warn) warn=$((warn + 1)) ;;
      fail) fail=$((fail + 1)) ;;
    esac
    if [[ "$jmode" -eq 1 ]]; then
      local entry
      entry=$(printf '{"name":"%s","status":"%s","detail":"%s","fix":"%s"}' \
        "$(json_escape "$n")" "$(json_escape "$st")" "$(json_escape "$det")" "$(json_escape "$fix")")
      if [[ "$first" -eq 1 ]]; then checks_json="$entry"; first=0; else checks_json="$checks_json,$entry"; fi
    else
      printf '%-4s %-18s %s' "${st}" "$n" "$det"
      [[ -n "$fix" && "$st" != "ok" ]] && printf ' | fix: %s' "$fix"
      printf '\n'
    fi
  }
  local hp
  hp=$(git -C "$repo_root" config --get core.hooksPath 2>/dev/null || true)
  if [[ "$hp" == "$githooks_dir" || "$hp" == "$repo_root/$githooks_dir" ]]; then
    _doc_add "git_hooks" "ok" "core.hooksPath=$hp" ""
  else
    _doc_add "git_hooks" "warn" "core.hooksPath='${hp:-unset}' (expected $githooks_dir)" "git config core.hooksPath $githooks_dir"
  fi
  local _cs_ok=1 _cs_bad="" _cs_f _cs_dir="$repo_root/$scripts_dir"
  [[ -f "$_cs_dir/lib-gate-cold.sh" ]] || _cs_dir="$repo_root/resources/templates"
  for _cs_f in lib-json.sh lib-gate-staged.sh lib-gate-docs.sh lib-gate-evidence.sh lib-gate-review.sh lib-gate-ui.sh lib-gate-cold.sh; do
    if [[ ! -f "$_cs_dir/$_cs_f" ]] || ! bash -n "$_cs_dir/$_cs_f" >/dev/null 2>&1; then
      _cs_ok=0; _cs_bad="${_cs_bad:+$_cs_bad }$_cs_f"
    fi
  done
  if [[ -f "$_cs_dir/lib-fastpath.py" ]] && command -v has_real_python3 >/dev/null 2>&1 && has_real_python3; then
    python3 -B -c "import ast,sys;ast.parse(open(sys.argv[1],'rb').read())" "$(_ag_py_path "$_cs_dir/lib-fastpath.py")" >/dev/null 2>&1 || { _cs_ok=0; _cs_bad="${_cs_bad:+$_cs_bad }lib-fastpath.py"; }
  fi
  local _ag_f="$repo_root/$scripts_dir/agent-gate"
  [[ -f "$_ag_f" ]] || _ag_f="$repo_root/resources/templates/agent-gate.sh"
  if [[ ! -f "$_ag_f" ]] || ! bash -n "$_ag_f" >/dev/null 2>&1; then
    _cs_ok=0; _cs_bad="${_cs_bad:+$_cs_bad }agent-gate"
  fi
  if [[ "$_cs_ok" -eq 1 ]]; then
    _doc_add "core_scripts" "ok" "agent-gate + lib-json + lib-gate-staged + lib-gate-cold present & valid" ""
  else
    _doc_add "core_scripts" "fail" "missing or invalid bash syntax: $_cs_bad" "bash scripts/bootstrap.sh --guard ."
  fi
  if [[ -f "$repo_root/.agent-governance.yml" ]]; then
    if grep -q '<replace-with-project-test-command>' "$repo_root/.agent-governance.yml" 2>/dev/null && [[ -z "${AGENT_GUARD_VERIFY_COMMAND:-}" ]]; then
      _doc_add "verify_channel" "warn" "ci.verification_command is still placeholder" "set ci.verification_command in .agent-governance.yml or AGENT_GUARD_VERIFY_COMMAND"
    else
      _doc_add "verify_channel" "ok" ".agent-governance.yml configured" ""
    fi
  else
    _doc_add "verify_channel" "warn" ".agent-governance.yml not found" "bash scripts/bootstrap.sh --guard ."
  fi
  local _ad_found=""
  for _ad_p in "$repo_root/.agents/hooks.json" "$repo_root/.claude/settings.json" "$repo_root/.codex/hooks.json" "$repo_root/.cursor/hooks.json" "$repo_root/.gemini/settings.json" "$repo_root/.opencode/plugins"; do
    if [[ -e "$_ad_p" ]]; then _ad_found="$_ad_p"; break; fi
  done
  if [[ -n "$_ad_found" ]]; then
    _doc_add "client_adapter" "ok" "found ${_ad_found#"$repo_root/"}" ""
  else
    _doc_add "client_adapter" "warn" "no client hook adapter detected" "scripts/install-hook-adapter"
  fi
  # H-1 static single-wiring check for .claude/settings.json
  if [[ -f "$repo_root/.claude/settings.json" ]]; then
    local _hw_err="" _fp_dh="" _hw_msg=".claude/settings.json has all 6 hooks wired once"
    if _fp_dh=$(_ag_fastpath_py 2>/dev/null); then
      _hw_err=$(python3 "$_fp_dh" doctor-hooks "$(_ag_py_path "$repo_root/.claude/settings.json")" "$scripts_dir" 2>/dev/null || echo "invalid JSON")
    else
      _hw_msg=".claude/settings.json pre-write hook wired once (fallback check)"
      local _pc_cnt
      _pc_cnt=$(grep -c 'agent-gate --stage pre-write' "$repo_root/.claude/settings.json" 2>/dev/null || true)
      if [[ "${_pc_cnt:-0}" -gt 1 ]]; then _hw_err="duplicate pre-write hooks ($_pc_cnt)"
      elif [[ "${_pc_cnt:-0}" -eq 0 ]]; then _hw_err="missing pre-write hook"; fi
    fi
    if [[ -z "$_hw_err" ]]; then
      _doc_add "hook_wiring" "ok" "$_hw_msg" ""
    else
      _doc_add "hook_wiring" "fail" "$_hw_err" "$scripts_dir/install-hook-adapter --client claude"
    fi
  else
    _doc_add "hook_wiring" "warn" "no .claude/settings.json to verify" "$scripts_dir/install-hook-adapter"
  fi
  local _ac_id _ac_ok=0
  _ac_id=$(active_change_quiet)
  if [[ -z "$_ac_id" ]]; then
    _doc_add "active_change" "ok" "none active" ""
  else
    local _ac_dir
    _ac_dir=$(change_dir "$_ac_id" 2>/dev/null || true)
    if [[ -n "$_ac_dir" && -d "$_ac_dir" ]] || is_change_card "$_ac_id"; then _ac_ok=1; fi
    if [[ "$_ac_ok" -eq 1 ]]; then
      _doc_add "active_change" "ok" "active=$_ac_id" ""
    else
      _doc_add "active_change" "fail" "active-change '$_ac_id' points to missing dir/card" "scripts/agent-gate start $_ac_id"
    fi
  fi
  # H-1 synthetic pre-write probe when no active change is open
  if [[ -z "$_ac_id" && -f "$_ag_f" ]]; then
    local _pw_out _pw_rc=0
    _pw_out=$(cd "$repo_root" && env -u AGENT_GUARD_CHANGE AGENT_GUARD_ENFORCEMENT_MODE=strict bash "$_ag_f" --stage pre-write --file "src/__doctor_probe__.js" 2>&1) || _pw_rc=$?
    if [[ "$_pw_rc" -ne 0 && "$_pw_out" == *GATE-E* ]]; then
      _doc_add "prewrite_probe" "ok" "synthetic pre-write blocked cleanly (rc=$_pw_rc)" ""
    else
      _doc_add "prewrite_probe" "fail" "synthetic pre-write was NOT blocked (rc=$_pw_rc)" "inspect $scripts_dir/agent-gate --stage pre-write"
    fi
  else
    _doc_add "prewrite_probe" "ok" "skipped while active change '${_ac_id}' is open" ""
  fi
  # H-3 hook coverage level transparency
  local _hc_raw _hc_rt _hc_fam _hc_cov
  _hc_raw=$(review_runtime_raw)
  _hc_rt=$(printf '%s\n' "$_hc_raw" | sed -n 's/^[[:space:]]*runtime:[[:space:]]*\([^ ]*\).*/\1/p' | head -1 || true)
  _hc_fam=$(printf '%s\n' "$_hc_raw" | sed -n 's/.*family:[[:space:]]*\([^)]*\)).*/\1/p' | head -1 || true)
  [[ -n "$_hc_rt" && "$_hc_rt" != "unknown" ]] || _hc_rt="${AGENT_RUNTIME:-unknown}"
  [[ -n "$_hc_fam" ]] || _hc_fam="unknown"
  _hc_cov=$(_cold_coverage_level "$_hc_rt" "$_hc_fam")
  if [[ "$_hc_cov" == "full" ]]; then
    _doc_add "hook_coverage" "ok" "runtime=$_hc_rt coverage_level=full (配置声明，需新会话验活)" ""
  else
    _doc_add "hook_coverage" "warn" "runtime=$_hc_rt coverage_level=$_hc_cov (Bash writes fall back to Git hooks/CI)" "$scripts_dir/agent-gate runtime-profile"
  fi
  local _em _em_raw="${AGENT_GUARD_ENFORCEMENT_MODE:-}"
  if [[ -z "$_em_raw" && -f "$repo_root/.agent-governance.yml" ]]; then
    _em_raw=$(sed -nE '/^enforcement:[[:space:]]*$/,/^[^[:space:]#]/s/^[[:space:]]+mode:[[:space:]]*([^#]*).*$/\1/p' "$repo_root/.agent-governance.yml" 2>/dev/null \
      | head -n 1 | tr -d "[:space:]\"'" || true)
  fi
  _em=$(enforcement_mode 2>/dev/null || echo strict)
  if [[ -n "$_em_raw" && "$_em_raw" != "strict" && "$_em_raw" != "ratchet" && "$_em_raw" != "advisory" ]]; then
    _doc_add "enforcement_mode" "warn" "invalid mode '$_em_raw' (falling back to strict)" "set strict|ratchet|advisory in .agent-governance.yml"
  else
    _doc_add "enforcement_mode" "ok" "mode=$_em" ""
  fi
  if [[ "$jmode" -eq 1 ]]; then
    printf '{"passed":%d,"warned":%d,"failed":%d,"enforcement_mode":"%s","coverage_level":"%s","checks":[%s]}\n' \
      "$pass" "$warn" "$fail" "$(json_escape "$_em")" "$(json_escape "$_hc_cov")" "$checks_json"
  else
    printf 'doctor: %d ok, %d warn, %d fail (mode=%s, coverage=%s)\n' "$pass" "$warn" "$fail" "$_em" "$_hc_cov"
  fi
  [[ "$fail" -eq 0 ]]
}
_cold_run_with_timeout() { # <secs> <dir> <outfile> <cmd> -> rc (124 on timeout)
  local secs="${1:-300}" dir="$2" outf="$3" cmd="$4" pid wpid rc=0 to_flag="${3}.to"
  rm -f "$to_flag"
  ( cd "$dir" && eval "$cmd" ) >"$outf" 2>&1 &
  pid=$!
  (
    sleep "$secs" 2>/dev/null || exit 0
    if kill -0 "$pid" 2>/dev/null; then
      : > "$to_flag"
      pkill -TERM -P "$pid" 2>/dev/null || true
      kill -TERM "$pid" 2>/dev/null || true
      sleep 1 2>/dev/null || true
      pkill -KILL -P "$pid" 2>/dev/null || true
      kill -KILL "$pid" 2>/dev/null || true
    fi
  ) >/dev/null 2>&1 &
  wpid=$!
  wait "$pid" 2>/dev/null || rc=$?
  pkill -KILL -P "$wpid" 2>/dev/null || true
  kill -KILL "$wpid" 2>/dev/null || true
  wait "$wpid" 2>/dev/null || true
  if [[ -f "$to_flag" ]]; then
    rm -f "$to_flag"
    return 124
  fi
  return "$rc"
}
_cold_is_test_path() { # <relpath> -> 0 if test file
  local p="$1" tdir=""
  if command -v gov_path_resolve >/dev/null 2>&1; then
    tdir=$(gov_path_resolve tests tests "$repo_root/.agent-governance.yml")
  fi
  [[ -n "$tdir" ]] || tdir="tests"
  case "$p" in
    "${tdir}/"*|*/"${tdir}/"*) return 0 ;;
  esac
  [[ "$p" =~ (^|/)(tests?|spec|__tests__|e2e)/|(\.|_)(test|spec)\.|_test\.|(^|/)test_ ]] && return 0
  return 1
}
f2p_replay_run() { # <id> <dir> <risk> [base-override] -> sets _F2P_STATUS, _F2P_DETAIL, _F2P_ELAPSED
  local id="$1" d="$2" risk="$3" base_override="${4:-}" f05; f05=$(_cdp "$2" 05-test-results.md)
  local raw_cmd="" cmd="" base_sha="" br_file="" setup_cmd="" tmo="${AGENT_GUARD_F2P_TIMEOUT:-300}"
  local norm_cmd cmd_sha tree_fp test_sig cache_key receipt_f hist_f t0 t1
  local tmpd="" wt1="" wt2="" out1 out2 out_s1 out_s2 rc1=0 rc2=0 rcls="" rcls2=""
  local tf f_list="" t_files=""
  _F2P_STATUS="replay-failed"; _F2P_DETAIL=""; _F2P_ELAPSED=0
  [[ "$tmo" =~ ^[0-9]+$ && "$tmo" -gt 0 ]] || tmo=300
  receipt_f="$repo_root/.agent-state/f2p-${id}.json"
  hist_f="$repo_root/.agent-state/f2p-history.tsv"
  mkdir -p "$repo_root/.agent-state" 2>/dev/null || true
  if [[ ! -s "$f05" ]]; then
    _F2P_DETAIL="missing 05-test-results.md"; return 2
  fi
  raw_cmd=$(sed -nE 's/^[[:space:]]*red_repro:[[:space:]]*//p' "$f05" 2>/dev/null | head -1 || true)
  cmd=$(printf '%s' "$raw_cmd" | sed -E 's/[[:space:]]+->[[:space:]]+.*$//; s/^[[:space:]]+//; s/[[:space:]]+$//; s/^`+//; s/`+$//')
  if [[ -z "$cmd" ]] || grep -qE 'FILL|待填|<' <<< "$cmd"; then
    _F2P_DETAIL="missing or placeholder red_repro command in $f05"; return 2
  fi
  br_file=$(git -C "$repo_root" rev-parse --git-path "agent-governance/begin-receipts/${id}.json" 2>/dev/null || true)
  [[ -n "$br_file" && "$br_file" != /* ]] && br_file="$repo_root/$br_file"
  if [[ -s "$br_file" ]]; then
    base_sha=$(sed -n 's/.*"begin_sha":"\([^"]*\)".*/\1/p' "$br_file" 2>/dev/null | head -1 || true)
  fi
  if [[ -z "$base_sha" && -n "$base_override" ]] && git -C "$repo_root" cat-file -e "${base_override}^{commit}" 2>/dev/null; then
    base_sha="$base_override"
  fi
  if [[ -z "$base_sha" ]] || ! git -C "$repo_root" cat-file -e "${base_sha}^{commit}" 2>/dev/null; then
    base_sha=$(git -C "$repo_root" rev-parse HEAD~1 2>/dev/null || git -C "$repo_root" rev-parse HEAD 2>/dev/null || true)
  fi
  if [[ -z "$base_sha" ]] || ! git -C "$repo_root" cat-file -e "${base_sha}^{commit}" 2>/dev/null; then
    _F2P_STATUS="unverifiable"; _F2P_DETAIL="cannot resolve valid baseline commit"; return 2
  fi
  norm_cmd=$(_cold_norm_cmd "$cmd")
  cmd_sha=$(_cold_str_sha256 "$norm_cmd")
  local _bugs_re; _bugs_re=$(re_escape "$bugs_root")
  local _ign_re="^(\\.agent-state/|${docs_re}/|${change_root_re}/|${_bugs_re}/)"
  tree_fp=$(cd "$repo_root" && { git -c core.quotepath=false diff --name-only "$base_sha" 2>/dev/null; git -c core.quotepath=false diff --name-only --cached 2>/dev/null; git -c core.quotepath=false ls-files --others --exclude-standard 2>/dev/null; git ls-files 2>/dev/null | head -n 50; } | awk 'NF' | { grep -vE "$_ign_re" || true; } | sort -u | while IFS= read -r _p; do [[ -f "$repo_root/$_p" ]] && cksum "$repo_root/$_p" 2>/dev/null || printf 'D %s\n' "$_p"; done | cksum | awk '{print $1}')
  cache_key="${base_sha}:${tree_fp}:${cmd_sha}"
  if [[ -s "$receipt_f" ]] && grep -qF "\"cache_key\":\"$cache_key\"" "$receipt_f" 2>/dev/null && grep -qF '"status":"verified"' "$receipt_f" 2>/dev/null; then
    _F2P_STATUS="verified"; _F2P_DETAIL="cached (${cache_key})"
    echo "agent-gate: f2p replay cached (status=verified, cache_key=$cache_key)" >&2
    return 0
  fi
  if [[ -f "$repo_root/.agent-governance.yml" ]]; then
    setup_cmd=$(sed -nE 's/^[[:space:]]*replay_setup_command:[[:space:]]*//p' "$repo_root/.agent-governance.yml" 2>/dev/null | head -1 | sed -E 's/[[:space:]]*#.*$//;s/^[[:space:]]+//;s/[[:space:]]+$//;s/^["'\'']//;s/["'\'']$//' || true)
  fi
  t_files=$(cd "$repo_root" && { git -c core.quotepath=false diff --name-only "$base_sha" 2>/dev/null; git -c core.quotepath=false diff --name-only --cached 2>/dev/null; git -c core.quotepath=false ls-files --others --exclude-standard 2>/dev/null; } | awk 'NF' | sort -u)
  tmpd=$(mktemp -d "${TMPDIR:-/tmp}/ag-f2p.XXXXXX")
  wt1="$tmpd/wt1"; wt2="$tmpd/wt2"
  out1="$tmpd/out1.txt"; out2="$tmpd/out2.txt"; out_s1="$tmpd/s1.txt"; out_s2="$tmpd/s2.txt"
  _f2p_cleanup() {
    git -C "$repo_root" worktree remove --force "$wt1" >/dev/null 2>&1 || true
    git -C "$repo_root" worktree remove --force "$wt2" >/dev/null 2>&1 || true
    [[ -n "$tmpd" ]] && rm -rf "$tmpd" 2>/dev/null || true
  }
  trap '_f2p_cleanup' INT TERM
  t0=$(date +%s 2>/dev/null || echo 0)
  if ! git -C "$repo_root" worktree add --detach "$wt1" "$base_sha" >/dev/null 2>&1; then
    _f2p_cleanup
    _F2P_STATUS="unverifiable"; _F2P_DETAIL="git worktree add failed for base_sha $base_sha"; return 2
  fi
  while IFS= read -r tf; do
    [[ -n "$tf" && -f "$repo_root/$tf" ]] || continue
    _cold_is_test_path "$tf" || continue
    mkdir -p "$wt1/$(dirname "$tf")" 2>/dev/null || true
    cp -p "$repo_root/$tf" "$wt1/$tf" 2>/dev/null || true
  done <<< "$t_files"
  if [[ -n "$setup_cmd" ]]; then
    if ! _cold_run_with_timeout "$tmo" "$wt1" "$out_s1" "$setup_cmd"; then
      _F2P_STATUS="unverifiable"; _F2P_DETAIL="replay_setup_command failed on baseline worktree"
    fi
  fi
  if [[ "$_F2P_STATUS" != "unverifiable" ]]; then
    rc1=0; _cold_run_with_timeout "$tmo" "$wt1" "$out1" "$cmd" || rc1=$?
    if [[ "$rc1" -eq 124 ]]; then
      _F2P_STATUS="unverifiable"; _F2P_DETAIL="baseline+test replay timed out after ${tmo}s"
    elif [[ "$rc1" -eq 0 ]]; then
      _F2P_STATUS="replay-failed"; _F2P_DETAIL="baseline+test unexpectedly passed rc=0 (test does not reproduce bug)"
    else
      rcls=$(classify_red_output "$rc1" "$out1")
      if [[ "$rcls" == "red-error" ]]; then
        _F2P_STATUS="unverifiable"; _F2P_DETAIL="baseline+test hit red-error (rc=$rc1)"
      elif [[ "$rcls" != "red-assertion" ]]; then
        _F2P_STATUS="replay-failed"; _F2P_DETAIL="baseline+test produced $rcls output (requires red-assertion)"
      else
        if ! git -C "$repo_root" worktree add --detach "$wt2" HEAD >/dev/null 2>&1; then
          _F2P_STATUS="unverifiable"; _F2P_DETAIL="git worktree add failed for fixed HEAD"
        else
          local _wf
          while IFS= read -r _wf; do
            [[ -n "$_wf" && "$_wf" != .git/* ]] || continue
            if [[ -f "$repo_root/$_wf" ]]; then
              mkdir -p "$wt2/$(dirname "$_wf")" 2>/dev/null || true
              cp -p "$repo_root/$_wf" "$wt2/$_wf" 2>/dev/null || true
            else
              rm -f "$wt2/$_wf" 2>/dev/null || true
            fi
          done <<< "$(cd "$repo_root" && { git -c core.quotepath=false diff --name-only 2>/dev/null; git -c core.quotepath=false diff --name-only --cached 2>/dev/null; git -c core.quotepath=false ls-files --others --exclude-standard 2>/dev/null; } | awk 'NF' | sort -u)"
          if [[ -n "$setup_cmd" ]] && ! _cold_run_with_timeout "$tmo" "$wt2" "$out_s2" "$setup_cmd"; then
            _F2P_STATUS="unverifiable"; _F2P_DETAIL="replay_setup_command failed on fixed worktree"
          else
            rc2=0; _cold_run_with_timeout "$tmo" "$wt2" "$out2" "$cmd" || rc2=$?
            if [[ "$rc2" -eq 124 ]]; then
              _F2P_STATUS="unverifiable"; _F2P_DETAIL="fixed tree replay timed out after ${tmo}s"
            elif [[ "$rc2" -eq 0 ]]; then
              _F2P_STATUS="verified"; _F2P_DETAIL="baseline red-assertion (rc=$rc1) -> fixed rc=0"
            else
              rcls2=$(classify_red_output "$rc2" "$out2")
              if [[ "$rcls2" == "red-error" ]]; then
                _F2P_STATUS="unverifiable"; _F2P_DETAIL="fixed tree hit red-error (rc=$rc2)"
              else
                _F2P_STATUS="replay-failed"; _F2P_DETAIL="fixed tree test still fails (rc=$rc2, class=$rcls2)"
              fi
            fi
          fi
        fi
      fi
    fi
  fi
  t1=$(date +%s 2>/dev/null || echo 0)
  _F2P_ELAPSED=$(( t1 - t0 ))
  [[ "$_F2P_ELAPSED" -ge 0 ]] 2>/dev/null || _F2P_ELAPSED=0
  local sha_r="" sha_g="" ts_now
  [[ -s "$out1" ]] && sha_r=$(_cold_sha256 "$out1")
  [[ -s "$out2" ]] && sha_g=$(_cold_sha256 "$out2")
  ts_now=$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || echo unknown)
  printf '{"change_id":"%s","status":"%s","base_sha":"%s","cache_key":"%s","red_class":"%s","red_sha":"%s","green_sha":"%s","elapsed_s":%d,"detail":"%s","recorded_at":"%s"}\n' \
    "$(json_escape "$id")" "$(json_escape "$_F2P_STATUS")" "$(json_escape "$base_sha")" "$(json_escape "$cache_key")" \
    "$(json_escape "${rcls:-none}")" "$(json_escape "${sha_r:-}")" "$(json_escape "${sha_g:-}")" \
    "$_F2P_ELAPSED" "$(json_escape "$_F2P_DETAIL")" "$(json_escape "$ts_now")" > "$receipt_f"
  printf '%s\t%s\t%s\t%s\n' "$ts_now" "$id" "$_F2P_STATUS" "$_F2P_ELAPSED" >> "$hist_f"
  _f2p_cleanup
  trap - INT TERM
  [[ "$_F2P_STATUS" == "verified" ]]
}
mutation_spot_cmd() { # --file <path> --cmd "<cmd>" [--json]
  local file="" cmd="" jmode=0 bak="" outf="" rc0=0 tested=0 killed=0 survived=0 lno kind mut_line
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --file) file="${2:-}"; shift 2 ;;
      --cmd)  cmd="${2:-}"; shift 2 ;;
      --json) jmode=1; shift ;;
      *) echo "agent-gate: mutation-spot unknown argument '$1'" >&2; exit 2 ;;
    esac
  done
  [[ -n "$file" && -f "$file" && -n "$cmd" ]] || { echo "agent-gate: usage: scripts/agent-gate mutation-spot --file <path> --cmd \"<cmd>\" [--json]" >&2; exit 2; }
  outf=$(mktemp "${TMPDIR:-/tmp}/ag-mut-out.XXXXXX")
  _cold_run_with_timeout 60 "$repo_root" "$outf" "$cmd" || rc0=$?
  if [[ "$rc0" -ne 0 ]]; then
    rm -f "$outf"
    echo "agent-gate: mutation-spot baseline command failed (rc=$rc0)" >&2
    exit 2
  fi
  bak=$(mktemp "${TMPDIR:-/tmp}/ag-mut-bak.XXXXXX")
  cp -p "$file" "$bak"
  _mut_restore() {
    [[ -n "${bak:-}" && -f "$bak" ]] && cp "$bak" "$file" 2>/dev/null || true
    rm -f "${bak:-}" "${outf:-}" 2>/dev/null || true
  }
  trap '_mut_restore' EXIT INT TERM
  local cands tmp_new
  cands=$(awk '
    /^[[:space:]]*(#|\/\/|\/\*|\*|$)/ { next }
    {
      mkind = ""
      if (!seen["cmp"] && $0 ~ /==/) {
        mkind = "cmp_eq"
      } else if (!seen["cmp"] && $0 ~ /!=/) {
        mkind = "cmp_ne"
      } else if (!seen["cmp"] && $0 ~ / -eq /) {
        mkind = "cmp_dash_eq"
      } else if (!seen["ret"] && $0 ~ /(^|[^A-Za-z0-9_])return 0([^0-9]|$)/) {
        mkind = "ret_0"
      } else if (!seen["ret"] && $0 ~ /(^|[^A-Za-z0-9_])exit 0([^0-9]|$)/) {
        mkind = "ret_exit0"
      } else if (!seen["ret"] && $0 ~ /(^|[^A-Za-z0-9_])return true([^A-Za-z0-9_]|$)/) {
        mkind = "ret_true"
      } else if (!seen["ret"] && $0 ~ /(^|[^A-Za-z0-9_])return True([^A-Za-z0-9_]|$)/) {
        mkind = "ret_True"
      } else if (!seen["bra"] && $0 ~ /(^|[^A-Za-z0-9_])return 1([^0-9]|$)/) {
        mkind = "br_ret1"
      } else if (!seen["bra"] && $0 ~ / -gt /) {
        mkind = "br_gt"
      } else if (!seen["bra"] && $0 ~ / -lt /) {
        mkind = "br_lt"
      }
      if (mkind != "") {
        if (substr(mkind, 1, 2) == "br") seen["bra"] = 1
        else seen[substr(mkind, 1, 3)] = 1
        printf "%d\t%s\n", NR, mkind
        cnt++
        if (cnt >= 3) exit
      }
    }
  ' "$bak" 2>/dev/null || true)
  if [[ -n "$cands" ]]; then
    tmp_new=$(mktemp "${TMPDIR:-/tmp}/ag-mut-new.XXXXXX")
    while IFS=$'\t' read -r lno kind; do
      [[ -n "$lno" && -n "$kind" ]] || continue
      awk -v target="$lno" -v mkind="$kind" '
        NR == target {
          if (mkind == "cmp_eq") sub(/==/, "!=")
          else if (mkind == "cmp_ne") sub(/!=/, "==")
          else if (mkind == "cmp_dash_eq") sub(/ -eq /, " -ne ")
          else if (mkind == "ret_0") sub(/return 0/, "return 1")
          else if (mkind == "ret_exit0") sub(/exit 0/, "exit 1")
          else if (mkind == "ret_true") sub(/return true/, "return false")
          else if (mkind == "ret_True") sub(/return True/, "return False")
          else if (mkind == "br_ret1") sub(/return 1/, "return 0")
          else if (mkind == "br_gt") sub(/ -gt /, " -le ")
          else if (mkind == "br_lt") sub(/ -lt /, " -ge ")
        }
        { print }
      ' "$bak" > "$tmp_new"
      cp "$tmp_new" "$file"
      tested=$(( tested + 1 ))
      local mrc=0
      _cold_run_with_timeout 60 "$repo_root" "$outf" "$cmd" || mrc=$?
      cp "$bak" "$file"
      if [[ "$mrc" -ne 0 ]]; then
        killed=$(( killed + 1 ))
      else
        survived=$(( survived + 1 ))
      fi
    done <<< "$cands"
    rm -f "$tmp_new" 2>/dev/null || true
  fi
  _mut_restore
  trap - EXIT INT TERM
  local status="killed" cmd_sha
  if [[ "$tested" -eq 0 ]]; then status="no_applicable_mutants"
  elif [[ "$killed" -eq 0 ]]; then status="survived"; fi
  cmd_sha=$(_cold_str_sha256 "$cmd")
  mkdir -p "$repo_root/.agent-state" 2>/dev/null || true
  printf '{"file":"%s","cmd_sha":"%s","mutants_tested":%d,"killed":%d,"survived":%d,"status":"%s"}\n' \
    "$(json_escape "$file")" "$(json_escape "$cmd_sha")" "$tested" "$killed" "$survived" "$status" > "$repo_root/.agent-state/mutation-spot.json"
  if [[ "$jmode" -eq 1 ]]; then
    cat "$repo_root/.agent-state/mutation-spot.json"
  else
    printf 'agent-gate: mutation-spot %s: tested=%d killed=%d survived=%d status=%s\n' "$file" "$tested" "$killed" "$survived" "$status"
  fi
  if [[ "$tested" -gt 0 && "$killed" -eq 0 ]]; then
    echo "agent-gate: mutation-spot failed — 0 of $tested injected mutants killed (weak/tautological test)" >&2
    exit 2
  fi
  exit 0
}
_cold_ui_friction() { # <tag> <id> <risk> <msg>
  local tag="$1" id="$2" risk="$3" msg="$4"
  local rr="${repo_root:-.}"
  # node/python error strings can carry tabs/newlines; inline sanitize (friction_sanitize may be absent
  # when this lib is sourced bare) so one event stays exactly one 5-column TSV row.
  msg=$(printf '%s' "$msg" | tr '\t\n\r' '   ')
  echo "agent-gate: WARN ui-baseline ($tag): $msg" >&2
  mkdir -p "$rr/.agent-state" 2>/dev/null || true
  printf '%s\t%s\t%s\t%s\t%s\n' "$tag" "$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || echo unknown)" "$id" "WARN" "$risk: $msg" \
    >> "$rr/.agent-state/gate-friction.tsv" 2>/dev/null || true
}
_cold_ui_probe_json_check() { # <change-dir> <probe-json> <declared-vps-space-sep>
  local d="$1" pf="$2" vps="$3" rr="${repo_root:-.}"
  local nb="" ui_mtime=0 f mt
  nb=$(command -v node 2>/dev/null || true)
  [[ -n "$nb" ]] || { printf 'node executable not found to verify ui-probe.json'; return 1; }
  while IFS= read -r f; do
    [[ -n "$f" && -f "$rr/$f" ]] || continue
    mt=$(gate_mtime "$rr/$f")
    [[ "$mt" =~ ^[0-9]+$ && "$mt" -gt "$ui_mtime" ]] && ui_mtime="$mt"
  done < <(git -C "$rr" status --porcelain -uall 2>/dev/null | cut -c4- | sed -E 's/.* -> //; s/^"//; s/"$//' | grep -E '\.(tsx?|jsx?|vue|html|css|scss|svelte)$' || true)
  local err=""
  err=$("$nb" - "$d" "$pf" "$vps" "$rr" "$ui_mtime" <<'NODEV'
const fs = require("fs");
const path = require("path");
const crypto = require("crypto");
const [,, chgDir, probePath, vpsStr, repoRoot, uiMtimeStr] = process.argv;
function fail(m) { process.stdout.write(m); process.exit(1); }
let data;
try { data = JSON.parse(fs.readFileSync(probePath, "utf8")); }
catch (e) { fail("invalid ui-probe.json: " + e.message); }
if (!data || data.schema !== 1 || data.tool !== "ui-probe") {
  fail("ui-probe.json must declare schema:1 and tool:'ui-probe'");
}
const genMs = Date.parse(data.generated_at || "");
if (!data.generated_at || Number.isNaN(genMs)) {
  fail("ui-probe.json missing valid ISO generated_at");
}
const uiMtime = Number(uiMtimeStr || "0");
if (uiMtime > 0 && Math.floor(genMs / 1000) + 5 < uiMtime) {
  fail("ui-probe.json generated_at is older than modified UI source file(s) — re-run ui-probe");
}
const results = Array.isArray(data.results) ? data.results : [];
if (results.length === 0) fail("ui-probe.json contains empty results");
const declared = vpsStr.split(/\s+/).filter(Boolean).map(Number);
const seenVps = new Set(results.map(r => Number(r.viewport)));
for (const vp of declared) {
  if (!seenVps.has(vp)) fail(`ui-probe.json missing declared viewport ${vp}`);
}
for (const r of results) {
  if (!r.screenshot) fail(`ui-probe.json viewport ${r.viewport} missing screenshot path`);
  const cand = [path.resolve(chgDir, r.screenshot), path.resolve(repoRoot, r.screenshot), path.resolve(r.screenshot)];
  const hit = cand.find(p => fs.existsSync(p) && fs.statSync(p).isFile() && fs.statSync(p).size > 0);
  if (!hit) fail(`ui-probe.json screenshot not found or empty: ${r.screenshot}`);
  const actualSha = crypto.createHash("sha256").update(fs.readFileSync(hit)).digest("hex");
  if (!r.screenshot_sha256 || r.screenshot_sha256 !== actualSha) {
    fail(`ui-probe.json screenshot_sha256 mismatch for ${r.screenshot}`);
  }
}
const today = new Date().toISOString().slice(0, 10);
const waivers = Array.isArray(data.waivers) ? data.waivers : [];
const validWaivers = waivers.filter(w =>
  w && typeof w.kind === "string" && w.kind.trim() !== "" &&
  typeof w.owner === "string" && w.owner.trim() !== "" &&
  typeof w.expires === "string" && /^\d{4}-\d{2}-\d{2}$/.test(w.expires) &&
  w.expires >= today
);
let unwaived = 0;
let countedViol = 0;
for (const r of results) {
  const vs = Array.isArray(r.violations) ? r.violations : [];
  for (const v of vs) {
    if (v && v.confidence === "low") continue;
    countedViol++;
    const matched = validWaivers.some(w => w.kind === v.kind && (!w.selector || w.selector === v.selector));
    if (!matched) unwaived++;
  }
}
if (unwaived > 0) {
  fail(`ui-probe.json has ${unwaived} unwaived/expired violation(s)`);
}
if (Number(data.violations_total || 0) > 0 && countedViol === 0 && validWaivers.length === 0) {
  fail(`ui-probe.json reports violations_total=${data.violations_total} without valid unexpired waivers`);
}
NODEV
  )
  local rc=$?
  printf '%s' "$err"
  return $rc
}
_cold_ui_baseline_verify() { # <d> <id> <risk> <active_416> <res05> <res07>
  local d="$1" id="$2" risk="$3" active="$4" res05="$5" res07="$6"
  local rr="${repo_root:-.}"
  local ratchet=0
  [[ "$risk" == "L3" ]] && ratchet=1
  [[ "$risk" == "L2" && "${AGENT_GUARD_UI_BASELINE:-}" == "ratchet" ]] && ratchet=1
  local ui36="$d/03.6-ui-spec.md" res04; res04=$(_cdp "$d" 04-test-scripts.md); local declared_vps="360 390 768 1280 1920"
  if [[ "$active" -eq 1 ]]; then
    # F-7: 03.6 viewport matrix
    local vp_sec="" vp_parse="" vp_err=""
    vp_sec=$(awk '/^##+ .*多端适配/{f=1;next} f && /^## /{exit} f{print}' "$ui36" 2>/dev/null || true)
    vp_parse=$(printf '%s\n' "$vp_sec" | awk '
      BEGIN { req="360 390 768 1280 1920"; seen=""; decl=""; err="" }
      /^\|/ {
        n = split($0, c, "|")
        if (n >= 4) {
          w = c[3]; gsub(/^[[:space:]]+|[[:space:]]+$/, "", w)
          app = c[4]; gsub(/^[[:space:]]+|[[:space:]]+$/, "", app)
          rsn = (n >= 5 ? c[5] : ""); gsub(/^[[:space:]]+|[[:space:]]+$/, "", rsn)
          gsub(/<!--[^>]*-->/, "", rsn); gsub(/^[[:space:]]+|[[:space:]]+$/, "", rsn)
          if (w ~ /^(360|390|768|1280|1920)$/) {
            seen = seen " " w
            if (app == "" || app ~ /是\/否/) {
              err = "viewport " w " 适用 column cannot be blank or placeholder"
            } else if (app ~ /^否/) {
              if (rsn == "" || rsn ~ /^(-|无|未测|N\/A|NA|TBD|FILL)$/) {
                err = "viewport " w " declared 否 requires concrete reason (not blank/未测)"
              }
            } else if (app ~ /^是/) {
              decl = (decl == "" ? w : decl " " w)
            } else {
              err = "viewport " w " 适用 column must be 是 or 否"
            }
          }
        }
      }
      END {
        if (err == "") {
          split(req, arr, " ")
          for (i in arr) {
            if (seen !~ ("(^| )" arr[i] "($| )")) {
              err = "03.6 多端适配 viewport matrix missing width " arr[i]; break
            }
          }
        }
        print err "\t" decl
      }
    ')
    vp_err="${vp_parse%%	*}"
    local _dv="${vp_parse#*	}"
    [[ -n "$_dv" ]] && declared_vps="$_dv"
    if [[ -n "$vp_err" ]]; then
      if [[ "$risk" == "L0" ]]; then
        echo "agent-gate: NOTE ui-baseline (L0 hint): $vp_err" >&2
      elif [[ "$ratchet" -eq 1 ]]; then
        die_e104 "$vp_err (standards §2.5 / F-7)"
      else
        _cold_ui_friction "UI_VIEWPORT_MATRIX" "$id" "$risk" "$vp_err"
      fi
    fi
    # F-3 (UIX-01..09) & F-4 (extreme data fixtures) in 04-test-scripts.md
    local c04="" chk_err="" uix_i uix_line uix_rhs
    c04=$(sed 's/<!--[^>]*-->//g' "$res04" 2>/dev/null || true)
    for uix_i in 01 02 03 04 05 06 07 08 09; do
      uix_line=$(printf '%s\n' "$c04" | grep -E "UIX-${uix_i}\b" | head -n 1 || true)
      if [[ -z "$uix_line" ]]; then
        chk_err="04-test-scripts.md lacks UIX-${uix_i} entry (standards F-3)"
        break
      fi
      uix_rhs="${uix_line#*：}"; [[ "$uix_rhs" == "$uix_line" ]] && uix_rhs="${uix_line#*:}"
      uix_rhs=$(printf '%s' "$uix_rhs" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
      if [[ -z "$uix_rhs" ]] || ! grep -qE '(适用|不适用|已测)' <<< "$uix_rhs"; then
        chk_err="04-test-scripts.md UIX-${uix_i} must declare 适用 / 不适用（理由） / 已测（证据）, cannot be blank (standards F-3)"
        break
      fi
    done
    if [[ -z "$chk_err" ]]; then
      local ext_sec="" ext_pat ext_line ext_rhs
      ext_sec=$(printf '%s\n' "$c04" | awk '/^##+ .*极端数据/{f=1;next} f && /^## /{exit} f{print}' || true)
      if [[ -z "$ext_sec" ]]; then
        chk_err="04-test-scripts.md lacks 「极端数据夹具声明」 section (standards F-4)"
      else
        for ext_pat in '200' '(^|[^0-9])0[[:space:]]*条' '(^|[^0-9])1[[:space:]]*条' '1000' '30%'; do
          ext_line=$(printf '%s\n' "$ext_sec" | grep -E "$ext_pat" | head -n 1 || true)
          if [[ -z "$ext_line" ]]; then
            chk_err="04-test-scripts.md 「极端数据夹具声明」 must cover 200-char, 0, 1, 1000-row, and 30% text expansion (standards F-4)"
            break
          fi
          ext_rhs="${ext_line#*：}"; [[ "$ext_rhs" == "$ext_line" ]] && ext_rhs="${ext_line#*:}"
          ext_rhs=$(printf '%s' "$ext_rhs" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
          if [[ -z "$ext_rhs" || "$ext_rhs" =~ ^(TBD|FILL|-)$ ]]; then
            chk_err="04-test-scripts.md extreme data fixture row (${ext_pat}) must not be blank (standards F-4)"
            break
          fi
        done
      fi
    fi
    if [[ -n "$chk_err" ]]; then
      if [[ "$risk" == "L0" ]]; then
        echo "agent-gate: NOTE ui-baseline (L0 hint): $chk_err" >&2
      elif [[ "$ratchet" -eq 1 ]]; then
        die_e104 "$chk_err"
      else
        _cold_ui_friction "UI_CHECKLIST_GAP" "$id" "$risk" "$chk_err"
      fi
    fi
  fi
  # F-2 probe JSON OR F-5 degraded=manual
  local probe_file="$d/evidence/ui-probe.json" is_manual=0
  if grep -qE 'degraded[[:space:]]*[:=][[:space:]]*manual' "$res05" "$res07" "$d"/*.md 2>/dev/null \
     || [[ -f "$rr/.agent-state/ui-degraded-${id}" ]]; then
    is_manual=1
  fi
  if [[ -f "$probe_file" ]]; then
    local p_err=""
    if ! p_err=$(_cold_ui_probe_json_check "$d" "$probe_file" "$declared_vps"); then
      if [[ "$risk" == "L0" ]]; then
        echo "agent-gate: NOTE ui-baseline (L0 hint): $p_err" >&2
      elif [[ "$risk" == "L1" ]]; then
        _cold_ui_friction "UI_PROBE_INVALID" "$id" "$risk" "$p_err"
      else
        die_e104 "$p_err (standards F-2)"
      fi
    fi
  elif [[ "$is_manual" -eq 1 ]]; then
    local _up_bin="${scripts_dir:-scripts}/ui-probe.sh"
    [[ -f "$_up_bin" ]] || _up_bin="$rr/${scripts_dir:-scripts}/ui-probe.sh"
    if [[ "${AGENT_GUARD_UI_PROBE_MOCK:-}" == "available" ]] \
       || { [[ -f "$_up_bin" && "${AGENT_GUARD_UI_PROBE_MOCK:-}" != "unavailable" ]] && bash "$_up_bin" --check >/dev/null 2>&1; }; then
      _cold_ui_friction "UI_MANUAL_WHEN_PROBE_AVAILABLE" "$id" "$risk" "ui-probe is available on host but degraded=manual fallback was claimed"
    fi
    local _shot_refs="" _shot_ok=0 _shot_bad=0 _sp=""
    _shot_refs=$(grep -oE '[A-Za-z0-9_./-]+\.(png|jpg|jpeg|webp)' "$res05" "$res07" 2>/dev/null | sed 's/^[^:]*://' | sort -u || true)
    while IFS= read -r _sp; do
      [[ -n "$_sp" ]] || continue
      if [[ -s "$d/$_sp" || -s "$rr/$_sp" || -s "$_sp" ]]; then
        _shot_ok=$(( _shot_ok + 1 ))
      else
        _shot_bad=$(( _shot_bad + 1 ))
      fi
    done <<< "$_shot_refs"
    if [[ "$_shot_ok" -eq 0 ]]; then
      while IFS= read -r _sp; do
        [[ -s "$_sp" ]] && _shot_ok=$(( _shot_ok + 1 ))
      done < <(ls -1 "$d/evidence/"*.png "$d/evidence/"*.jpg "$d/evidence/"*.jpeg "$d/evidence/"*.webp 2>/dev/null || true)
    fi
    if [[ "$_shot_ok" -eq 0 || "$_shot_bad" -gt 0 ]]; then
      if [[ "$risk" == "L0" ]]; then
        echo "agent-gate: NOTE ui-baseline (L0 hint): degraded=manual lacks real screenshot file on disk" >&2
      elif [[ "$risk" == "L1" ]]; then
        _cold_ui_friction "UI_MANUAL_NO_SCREENSHOT" "$id" "$risk" "degraded=manual missing on-disk screenshot file"
      else
        die_e104 "degraded=manual declared for $id without existing screenshot file(s) on disk — text-only claims fall to C-layer reject (standards F-5)"
      fi
    fi
    if [[ "$risk" == "L3" ]]; then
      local c09 _ctx09=""; c09=$(_cdp "$d" 09-changelog.md)
      _ctx09=$(awk '/^#+ .*重要上下文/{f=1;next} f && /^#+ /{exit} f{print}' "$c09" 2>/dev/null | sed 's/<!--[^>]*-->//g' || true)
      if [[ ! -s "$c09" ]] || [[ -z "$_ctx09" ]] || ! { grep -q '确认' <<< "$_ctx09" && grep -qE '(降级|manual|ui-probe|B层)' <<< "$_ctx09"; }; then
        die_e104 "L3 degraded=manual requires explicit user confirmation (mentioning 确认 + 降级/manual/ui-probe) inside 09-changelog.md 「重要上下文」 (standards F-5)"
      fi
    fi
    _cold_ui_friction "UI_DEGRADED_MANUAL" "$id" "$risk" "accepted B-layer degraded=manual with on-disk screenshot evidence"
  else
    if [[ "$risk" == "L0" ]]; then
      echo "agent-gate: NOTE ui-baseline (L0 hint): consider running scripts/agent-gate ui-probe for $id" >&2
    elif [[ "$ratchet" -eq 1 ]]; then
      die_e104 "05/evidence lacks docs/changes/$id/evidence/ui-probe.json (run scripts/agent-gate ui-probe) and no F-5 degraded=manual screenshot fallback (standards F-2/F-5)"
    else
      _cold_ui_friction "UI_PROBE_MISSING" "$id" "$risk" "no evidence/ui-probe.json or degraded=manual found (advisory)"
    fi
  fi
}
_cold_sha_stdin() {
  if command -v shasum >/dev/null 2>&1; then shasum -a 256 | awk '{print $1}'
  elif command -v sha256sum >/dev/null 2>&1; then sha256sum | awk '{print $1}'
  else cksum | awk '{print $1"-"$2}'; fi
}
_cold_hol_enforce() { # <tag> <id> <risk> <msg> <kind: stage|e85|e137|e152>
  local tag="$1" id="$2" risk="$3" msg="$4" kind="$5" ratchet=0
  if [[ "$risk" == "L0" ]]; then echo "agent-gate: NOTE holistic ($tag): $msg" >&2; return 0; fi
  [[ "$risk" == "L3" ]] && ratchet=1
  [[ "$risk" == "L2" && "${AGENT_GUARD_HOLISTIC_BASELINE:-}" == "ratchet" ]] && ratchet=1
  # G-3 is a deterministic set difference: direct ratchet from L2 (design §G-3 tiering).
  [[ "$kind" == "e152" && "$risk" == "L2" ]] && ratchet=1
  if [[ "$ratchet" -eq 1 ]]; then
    case "$kind" in
      e85)  die_e85 "$msg (holistic $tag; standards G-6/G-9)" ;;
      e137) die_e137 "$msg (holistic $tag; standards G-13)" ;;
      e152) die_e152 "$msg (holistic $tag; standards G-3; fix: list the file in 02 affected_files or in 03 「追加影响」 with 02-revisited: yes)" ;;
      *)    stage_gate_fail "holistic/$tag" "$msg" "the named 00/03/04/07 section" ;;
    esac
  fi
  _cold_ui_friction "HOLISTIC_${tag}" "$id" "$risk" "$msg"
}
_cold_strip_comments() { # <file> -> stdout with HTML comments stripped (supports cold unit calls too)
  [[ -f "$1" ]] || return 0
  awk '{ l=$0; while(1){ if(c){p=index(l,"-->"); if(!p){l="";break}; l=substr(l,p+3); c=0} p=index(l,"<!--"); if(!p) break; q=index(substr(l,p+4),"-->"); if(q) l=substr(l,1,p-1) substr(l,p+4+q+2); else {l=substr(l,1,p-1); c=1; break} } print l }' "$1" 2>/dev/null
}
# section body under a heading containing <keyword>, HTML comments (also multi-line) stripped
_cold_sec() { # <file> <keyword>
  [[ -f "$1" ]] || return 0
  _cold_strip_comments "$1" | awk -v k="$2" '
    { if ($0 ~ /^##+ / && index($0, k)) { f = 1; next }
      if (f && $0 ~ /^## /) exit
      if (f) print $0
    }' 2>/dev/null
}
_cold_tc_exists() { # <04-file> <TC-id>
  grep -qE "$2([^0-9A-Za-z]|\$)" "$1" 2>/dev/null
}
_cold_hol_g1() { # <d> <id> <risk> <act>
  local d="$1" id="$2" risk="$3" act="$4" sec msg="" inv inv_n=0 line t refd tok p01 p12 f00 f04
  f00=$(_cdp "$d" 00-intent.md); f04=$(_cdp "$d" 04-test-scripts.md)
  sec=$(_cold_sec "$f00" "变更定位卡")
  if [[ -z "$(printf '%s' "$sec" | tr -d '[:space:]')" ]]; then
    [[ "$act" -eq 1 ]] && _cold_hol_enforce G1 "$id" "$risk" "${f00##*/} lacks 「变更定位卡」 (G-1: goal chain / position / up-downstream / invariants<=5 / non-goals / rollback)" stage
    return 0
  fi
  p01="${repo_root:-.}/${docs_dir:-docs}/project/P01-requirements-master.md"; p12="${repo_root:-.}/${docs_dir:-docs}/project/P12-product-context.md"
  if [[ -s "$p01" || -s "$p12" ]]; then
    for tok in $(printf '%s\n' "$sec" | grep -E '目标链' | grep -oE '(REQ|OBJ)-[A-Za-z0-9]+' || true); do
      grep -qF -- "$tok" "$p01" "$p12" 2>/dev/null || msg="${msg}goal-chain anchor $tok not found in P01/P12; "
    done
  fi
  inv=$(printf '%s\n' "$sec" | awk '/不变量/{f=1;next} f && /^[-*][[:space:]]/{exit} f && /^[[:space:]]+[-*][[:space:]]/{print}')
  inv_n=$(printf '%s\n' "$inv" | grep -c . || true)
  [[ "$inv_n" -le 5 ]] || msg="${msg}${inv_n} invariants declared (max 5); "
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    refd=0
    for t in $(printf '%s\n' "$line" | grep -oE 'TC-[0-9A-Za-z]+|INV-[0-9A-Za-z]+' || true); do
      _cold_tc_exists "$f04" "$t" && refd=1
    done
    [[ "$refd" -eq 1 ]] || msg="${msg}invariant not referenced by any TC in $(_cdl "$d" 04-test-scripts.md 04) (${line# }); "
  done <<< "$inv"
  if [[ "$risk" == "L2" || "$risk" == "L3" ]]; then
    local _vg_miss="" _vg_lbl _vg_line _vg_val
    for _vg_lbl in "价值与目标判据" "为什么现在做" "替代或不做"; do
      _vg_line=$(printf '%s\n' "$sec" | grep -m1 -E "^[[:space:]]*[-*]?[[:space:]]*(\*\*)?${_vg_lbl}" || true)
      _vg_val="${_vg_line#*：}"; [[ "$_vg_val" == "$_vg_line" ]] && _vg_val="${_vg_line#*:}"
      [[ "$_vg_line" == *：* || "$_vg_line" == *:* ]] || _vg_val=""
      _vg_val=$(printf '%s' "$_vg_val" | sed -E 's/^[[:space:]`]+//; s/[[:space:]`]+$//')
      [[ -z "$_vg_line" || -z "$_vg_val" || "$_vg_val" == \<* || "$_vg_val" == *待填* || "$_vg_val" == TBD || "$_vg_val" == TODO ]] && _vg_miss="${_vg_miss}${_vg_lbl}, "
    done
    if [[ -n "$_vg_miss" ]]; then
      echo "agent-gate: ADVISORY [value-gate] $id ($risk): $(_cdl "$d" 00-intent.md 00-intent) missing/placeholder: ${_vg_miss%, }" >&2
      mkdir -p "${repo_root:-.}/.agent-state" 2>/dev/null || true
      command -v friction_append >/dev/null 2>&1 && friction_append "VALUE-GATE" ADVISORY "$(_cdl "$d" 00-intent.md 00-intent) value-gate missing: ${_vg_miss%, }"
    fi
  fi
  [[ -z "$msg" ]] || _cold_hol_enforce G1 "$id" "$risk" "$(_cdl "$d" 00-intent.md 00-intent) 「变更定位卡」: ${msg%; }" stage
}
_cold_hol_g2() { # <d> <id> <risk> <act>
  local d="$1" id="$2" risk="$3" act="$4" sec items n msg="" seen=" " item key
  sec=$(_cold_sec "$(_cdp "$d" 03-modification-plan.md)" "Pre-Mortem")
  if [[ -z "$(printf '%s' "$sec" | tr -d '[:space:]')" ]]; then
    [[ "$act" -eq 1 ]] && _cold_hol_enforce G2 "$id" "$risk" "$(_cdl "$d" 03-modification-plan.md 03-modification-plan.md) lacks 「设计 Pre-Mortem」 (G-2: 3 failure hypotheses, each mapped to a distinct TC or monitor id)" stage
    return 0
  fi
  items=$(printf '%s\n' "$sec" | grep -E '^[[:space:]]*([0-9]+[.)]|[-*])[[:space:]]+' || true)
  n=$(printf '%s\n' "$items" | grep -c . || true)
  [[ "$n" -ge 3 ]] || msg="only $n pre-mortem item(s) (need 3); "
  while IFS= read -r item; do
    [[ -n "$item" ]] || continue
    key=$(printf '%s\n' "$item" | grep -oE 'TC-[0-9A-Za-z]+|MON-[A-Za-z0-9-]+' | head -1 || true)
    if [[ -z "$key" ]]; then msg="${msg}item without TC/MON mapping; "; continue; fi
    case "$key" in
      TC-*) _cold_tc_exists "$(_cdp "$d" 04-test-scripts.md)" "$key" || msg="${msg}mapped $key does not exist in $(_cdl "$d" 04-test-scripts.md 04); " ;;
      *)    { local _mf _mhit=0
              for _mf in "$d"/*.md "${repo_root:-.}/${docs_dir:-docs}/project/"*.md; do
                [[ -f "$_mf" ]] || continue
                case "$_mf" in */03-modification-plan.md|*/03.5-tasks.md|"$(_cdp "$d" 03-modification-plan.md)") continue ;; esac
                if grep -qF -- "$key" "$_mf" 2>/dev/null; then _mhit=1; break; fi
              done
              [[ "$_mhit" -eq 1 ]]
            } || msg="${msg}mapped $key not found in 04/deploy/project docs; " ;;
    esac
    case "$seen" in *" $key "*) msg="${msg}$key used by more than one item; " ;; esac
    seen="${seen}${key} "
  done <<< "$items"
  [[ -z "$msg" ]] || _cold_hol_enforce G2 "$id" "$risk" "$(_cdl "$d" 03-modification-plan.md 03) 「设计 Pre-Mortem」: ${msg%; }" stage
}
_cold_hol_g3() { # <d> <id> <risk>
  local d="$1" id="$2" risk="$3" f02 rr="${repo_root:-.}" decl tok f hit undecl="" add miss=""
  f02=$(_cdp "$1" 02-code-impact-analysis.md)
  [[ -f "$f02" ]] || return 0
  decl=$( { _cold_sec "$f02" "受影响文件清单"; { _cold_strip_comments "$f02" | grep -E 'affected_files:' | sed 's/.*affected_files://'; } || true; } | tr ',;`' '   ' | sed 's/^[[:space:]]*[-*][[:space:]]*//' )
  decl=$(printf '%s\n' "$decl" | tr -s '[:space:]' '\n' | grep -vE '^$|<|^-$|^affected_files:?$' | grep -E '[/.]' || true)
  [[ -n "$decl" ]] || return 0
  while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    is_code_path "$f" || continue
    case "$f" in tests/*|test/*|"${tests_dir:-tests}"/*|*.lock|SHA256SUMS) continue ;; esac
    hit=0
    for tok in $decl; do
      if [[ "$f" == "$tok" || "$f" == "${tok%/}/"* ]]; then hit=1; break; fi
    done
    [[ "$hit" -eq 1 ]] || undecl="${undecl}${f} "
  done < <( { git -C "$rr" -c core.quotepath=false diff --name-only HEAD 2>/dev/null; git -C "$rr" -c core.quotepath=false ls-files --others --exclude-standard 2>/dev/null; } | LC_ALL=C sort -u )
  [[ -n "$undecl" ]] || return 0
  add=$(_cold_sec "$(_cdp "$d" 03-modification-plan.md)" "追加影响")
  for f in $undecl; do grep -qF -- "$f" <<< "$add" || miss="${miss}${f} "; done
  grep -qE '02-revisited:[[:space:]]*yes' <<< "$add" || miss="${miss}(02-revisited: yes) "
  [[ -z "$miss" ]] || _cold_hol_enforce G3 "$id" "$risk" "changed source file(s) not in $(_cdl "$d" 02-code-impact-analysis.md 02) affected_files: ${undecl% } — $(_cdl "$d" 03-modification-plan.md 03) 「追加影响」 must name them and carry '02-revisited: yes' (missing: ${miss% })" e152
}
_cold_review_commit() { # <id> [code] — latest attributed snapshot, or latest code commit
  local id="$1" rr="${repo_root:-.}" c owner f
  while IFS= read -r c; do
    [[ -n "$c" ]] || continue
    owner=$(git -C "$rr" log -1 --format=%B "$c" | grep -oE '[A-Z][A-Z0-9_]*-[0-9]+[A-Za-z0-9_-]*' | head -1 || true)
    [[ "$owner" == "$id" ]] || continue
    # A merge without its own resolution does not own the merged files.
    [[ -n "$(git -C "$rr" diff-tree --root --cc --no-commit-id --name-only -r "$c" 2>/dev/null)" ]] || continue
    if [[ "${2:-}" == code ]]; then
      while IFS= read -r f; do
        if is_code_path "$f"; then printf '%s' "$c"; return 0; fi
      done < <(git -C "$rr" -c core.quotepath=false diff-tree --root --cc --no-commit-id --name-only -r "$c" 2>/dev/null)
    else
      printf '%s' "$c"; return 0
    fi
  done < <(git -C "$rr" log --format=%H --extended-regexp --grep="(^|[^[:alnum:]_-])${id}([^[:alnum:]_-]|$)" HEAD 2>/dev/null)
  return 0
}
_cold_review_face() { # <dir> [commit] — exclude change and defect records
  local d="$1" ref="${2:-HEAD}" live="${2:-}" rr="${repo_root:-.}" tmp rel
  rel=${change_root#"$rr"/}; rel=${rel#./}
  [[ "$rel" != /* && "$rel" != .. && "$rel" != ../* ]] || return 1
  tmp=$(mktemp -d) || return 1
  (
    trap 'rm -rf "$tmp"' EXIT
    export GIT_INDEX_FILE="$tmp/index"
    git -C "$rr" read-tree "$ref" || exit 1
    [[ -n "$live" ]] || git -C "$rr" add -A -- . || exit 1
    git -C "$rr" rm -r -f -q --cached --ignore-unmatch -- "$rel" "${bugs_root#"$rr"/}" .agent-state &&
      git -C "$rr" write-tree
  ) 2>/dev/null
}
_cold_brief_sha() { # <d> <stage> [change-id]
  local p face
  if [[ "$2" == review ]]; then
    face=$(_cold_review_face "$1" "${4:-}")
    [[ -n "$face" ]] || { die_e85 "cannot fingerprint the review worktree"; return 1; }
    {
      printf 'change=%s\nworktree=%s\n' "${3:-${1##*/}}" "$face"
      if is_v5_core_layout "$1"; then
        for p in 01-brief.md 02-design.md 03-verify.md rtvm.json; do
          [[ -f "$1/$p" ]] || continue
          printf '%s\n' "$p"; _cold_strip_comments "$1/$p"
        done
      else
        for p in $(dispatch_needs review) rtvm.json; do
          [[ -f "$1/$p" ]] || continue
          printf '%s\n' "$p"; _cold_strip_comments "$1/$p"
        done
      fi
    } | awk 'NF' | _cold_sha_stdin
    return
  fi
  if is_v5_core_layout "$1"; then
    case "$2" in
      spec|impact|design|testplan|code|test)
        local s=spec
        case "$2" in testplan) s=design ;; code|test) s=testplan ;; esac
        stage_input_sha "$1" "$s" "${3:-${1##*/}}"; return ;;
    esac
  fi
  while IFS= read -r p; do _cold_strip_comments "$p"; done < <(_cdp_list "$1" $(dispatch_needs "$2")) | awk 'NF' | _cold_sha_stdin
}
_cold_hol_g5() { # <d> <id> <risk>
  local d="$1" id="$2" risk="$3" bf stage tgt bsha cur f ack asha claims c row a s note rows=0 acc=0 anchors=" " msg
  for bf in "$d"/handoffs/stage-*.brief.md; do
    [[ -f "$bf" ]] || continue
    stage=$(basename "$bf" .brief.md); stage=${stage#stage-}
    case "$stage" in code) tgt=04.5-coding-record.md ;; test) tgt=05-test-results.md ;; review) tgt=07-review-report.md ;; delivery) tgt=09-changelog.md ;; *) continue ;; esac
    msg=""
    bsha=$(sed -n 's/^- brief_sha:[[:space:]]*\([a-f0-9-]*\).*/\1/p' "$bf" | head -1)
    cur=$(_cold_brief_sha "$d" "$stage" "$id")
    f=$(_cdp "$d" "$tgt")
    ack=$(grep -oE "<!-- ack stage=${stage} brief_sha=[a-f0-9-]+ -->" "$f" 2>/dev/null | head -1 || true)
    if [[ -z "$ack" ]]; then
      msg="${f##*/} lacks '<!-- ack stage=$stage brief_sha=<sha> -->' for handoffs/stage-$stage.brief.md"
    else
      asha=${ack##*brief_sha=}; asha=${asha%% *}
      if [[ "$asha" != "$cur" || "$bsha" != "$cur" ]]; then
        msg="stage-$stage brief/ack hash is stale — upstream artifacts changed after the brief; re-run 'agent-gate brief $stage $id' and re-acknowledge"
      else
        claims=$(sed -n 's/^- claim:[[:space:]]*\(.*\)$/\1/p' "$bf")
        rows=0; acc=0; anchors=" "
        for c in $claims; do
          row=$(grep -E "^\|[[:space:]]*${c}[[:space:]]*\|" "$f" 2>/dev/null | head -1 || true)
          if [[ -z "$row" ]]; then msg="${msg}claim $c has no ack row; "; continue; fi
          a=$(printf '%s' "$row" | awk -F'|' '{gsub(/^[[:space:]]+|[[:space:]]+$/, "", $3); print $3}')
          s=$(printf '%s' "$row" | awk -F'|' '{gsub(/^[[:space:]]+|[[:space:]]+$/, "", $4); print $4}')
          note=$(printf '%s' "$row" | awk -F'|' '{gsub(/^[[:space:]]+|[[:space:]]+$/, "", $5); print $5}')
          case "$s" in 接受|质疑|无法验证) ;; *) msg="${msg}claim $c stance must be 接受/质疑/无法验证; " ;; esac
          [[ -n "$a" ]] || msg="${msg}claim $c has empty anchor; "
          case "$a" in */*|*.*)
            local _ap="${a%%:*}"; _ap="${_ap%%#*}"
            [[ -e "$d/$_ap" || -e "${repo_root:-.}/$_ap" ]] || msg="${msg}claim $c anchor $a does not exist; " ;;
          esac
          if [[ "$s" == "质疑" || "$s" == "无法验证" ]]; then [[ -n "$note" ]] || msg="${msg}claim $c ($s) needs evidence/gap note; "; fi
          rows=$((rows + 1)); [[ "$s" == "接受" ]] && acc=$((acc + 1))
          case "$anchors" in *" $a "*) ;; *) anchors="${anchors}${a} " ;; esac
        done
        if [[ -z "$msg" && "$rows" -ge 2 && "$acc" -eq "$rows" && "$(printf '%s' "$anchors" | wc -w | tr -d '[:space:]')" -eq 1 ]]; then
          _cold_ui_friction "HOLISTIC_G5_RUBBERSTAMP" "$id" "$risk" "stage-$stage ack: every claim 接受 on the same anchor — possible rubber stamp"
        fi
      fi
    fi
    [[ -z "$msg" ]] || _cold_hol_enforce G5 "$id" "$risk" "handoff stage-$stage: ${msg%; }" stage
  done
}
_cold_hol_g6() { # <d> <id> <risk>
  local d="$1" id="$2" risk="$3" rv ledger row did sha brief raw
  rv="$d/07-review-report.md"; [[ -e "$d/04-review.md" ]] && rv="$d/04-review.md"
  ledger="${repo_root:-.}/.agent-state/dispatch-ledger.tsv"
  row=$(awk -F'\t' -v c="$id" 'NR>1 && $2==c && $3=="review" {r=$0} END{print r}' "$ledger" 2>/dev/null || true)
  raw=$(_cold_strip_comments "$rv" | grep -oE '^(-[[:space:]]*)?dispatch_id(:|：)[[:space:]]*[A-Za-z0-9._-]+' | tail -1 || true)
  if [[ -z "$row" && -z "$raw" ]]; then
    if is_v5_core_layout "$d"; then
      [[ -n "$risk" ]] || risk=$(json_field "$(gov_record "$d/00-governance.json" "$id" 2>/dev/null || true)" risk_level)
      case "$risk" in L2|L3) die_e85 "$rv lacks independent review dispatch evidence"; return 1 ;; esac
    fi
    return 0
  fi
  did=${raw##*[[:space:]]}
  local ref=""
  if [[ "${4:-}" == ci ]]; then
    ref=$(_cold_review_commit "$id")
    [[ -n "$ref" ]] || { die_e85 "no delivery commit for $id"; return 1; }
  fi
  brief=$(_cold_brief_sha "$d" review "$id" "$ref") || return 1
  if [[ -z "$did" || "$(sed -nE 's/^(-[[:space:]]*)?brief_sha:[[:space:]]*([a-f0-9]+).*/\2/p' "$rv" | tail -1)" != "$brief" ]]; then
    die_e85 "$rv lacks a current brief_sha and review dispatch_id"; return 1
  fi
  if [[ -n "$row" ]]; then
    sha=$(printf '%s\n' "$row" | awk -F'\t' '{print $6}')
    [[ "$did" == "$(printf '%s\n' "$row" | awk -F'\t' '{print $5}')" &&
       "$(printf '%s\n' "$row" | awk -F'\t' '{print $7}')" == 0 ]] &&
      [[ "$(sed -nE 's/^(-[[:space:]]*)?prompt_sha:[[:space:]]*([a-f0-9]+).*/\2/p' "$rv" | tail -1)" == "$sha" ]] &&
      grep -qF "brief_sha: $brief -->" "${ledger%/*}/dispatch/$did.md" 2>/dev/null ||
      { die_e85 "$rv cites a stale or mismatched review dispatch"; return 1; }
  else
    grep -qE '^(-[[:space:]]*)?prompt_sha:[[:space:]]*[a-f0-9]{16}([[:space:]]|$)' "$rv" 2>/dev/null ||
      { die_e85 "$rv lacks portable prompt_sha evidence"; return 1; }
  fi
}
_cold_hol_g9() { # <d> <id> <risk>
  local d="$1" id="$2" risk="$3" sec row dim score evid tok msg="" rr="${repo_root:-.}" min=1 scored=0
  sec=$(_cold_sec "$(_cdp "$d" 07-review-report.md)" "锚定评分卡")
  [[ -n "$(printf '%s' "$sec" | tr -d '[:space:]')" ]] || return 0
  [[ "$risk" == "L3" ]] && min=2
  while IFS= read -r row; do
    dim=$(printf '%s' "$row" | awk -F'|' '{gsub(/^[[:space:]]+|[[:space:]]+$/, "", $2); print $2}')
    score=$(printf '%s' "$row" | awk -F'|' '{gsub(/^[[:space:]]+|[[:space:]]+$/, "", $3); print $3}')
    evid=$(printf '%s' "$row" | awk -F'|' '{gsub(/^[[:space:]]+|[[:space:]]+$/, "", $4); print $4}')
    [[ "$dim" == "维度" || "$dim" == *"维度"* ]] && continue
    if ! [[ "$score" =~ ^[0-9]+$ ]]; then
      msg="${msg}${dim:-row}: missing or invalid score '${score}' (expected 0..3); "
      continue
    fi
    scored=$((scored + 1))
    if [[ "$score" -gt 3 ]]; then msg="${msg}${dim}: score $score outside 0..3; "; continue; fi
    if [[ "$score" -gt 0 ]]; then
      tok=$(printf '%s' "$evid" | grep -oE '[A-Za-z0-9_./-]+' | head -1 || true); tok=${tok%%:*}
      if [[ -z "$tok" ]]; then msg="${msg}${dim}: non-zero score without evidence; "
      elif [[ ! -e "$rr/$tok" && ! -e "$d/$tok" ]] && ! { [[ "$tok" == TC-* ]] && _cold_tc_exists "$(_cdp "$d" 04-test-scripts.md)" "$tok"; }; then
        msg="${msg}${dim}: evidence ref '$tok' does not resolve; "
      fi
    fi
    [[ "$score" -ge "$min" ]] || msg="${msg}${dim}: score $score below the ${risk} threshold $min; "
  done < <(printf '%s\n' "$sec" | grep -E '^\|' | grep -v -- '---' || true)
  [[ "$scored" -gt 0 ]] || msg="${msg}empty scorecard (at least 1 scored row required); "
  [[ -z "$msg" ]] || _cold_hol_enforce G9 "$id" "$risk" "$(_cdl "$d" 07-review-report.md 07) 「锚定评分卡」: ${msg%; }" e85
}
_cold_model_of() { # <07> <label-regex> -> model field of 'label：platform / model / id'
  local line v
  line=$(_cold_strip_comments "$1" | grep -E "${2}(\*\*)?[[:space:]]*(:|：)" | head -1 || true)
  [[ -n "$line" ]] || { printf ''; return 0; }
  v="${line#*：}"; [[ "$v" == "$line" ]] && v="${line#*:}"
  printf '%s' "$v" | awk -F'/' '{gsub(/^[[:space:]]+|[[:space:]]+$/, "", $2); print $2}'
}
_cold_model_family() { # <model-id> -> canonical vendor/family token (or "")
  local lm; lm=$(printf '%s' "$1" | tr 'A-Z' 'a-z')
  case "$lm" in
    gpt-*|o[1345]|o[1345]-*|4o*|chatgpt*) printf 'openai' ;;
    *claude*|*sonnet*|*opus*|*haiku*)     printf 'anthropic' ;;
    *gemini*|*palm*|*-pro|*pro-*|*flash*|*ultra*) printf 'google' ;;
    *deepseek*)                           printf 'deepseek' ;;
    *qwen*)                               printf 'qwen' ;;
    *llama*)                              printf 'meta' ;;
    *mistral*|*codestral*|*mixtral*)      printf 'mistral' ;;
    *grok*)                               printf 'xai' ;;
    *) printf '%s' "$lm" | sed 's/^[^a-z]*//; s/[^a-z].*$//' ;;
  esac
}
_cold_hol_models() { # <d> <id> <risk>
  local d="$1" id="$2" risk="$3" f am rm fa fr
  f=$(_cdp "$1" 07-review-report.md)
  [[ -f "$f" ]] || return 0
  am=$(_cold_model_of "$f" "生产(模型|主体)"); rm=$(_cold_model_of "$f" "评审(模型|主体)")
  if [[ -z "$am" || "$am" == "unknown" || -z "$rm" || "$rm" == "unknown" ]]; then
    [[ "$risk" == "L2" || "$risk" == "L3" ]] && _cold_ui_friction "HOLISTIC_MODEL_UNKNOWN" "$id" "$risk" "$(_cdl "$d" 07-review-report.md 07) does not record a known producer/reviewer model_id (G-10); cross-family check (G-13) degraded to a hint"
    return 0
  fi
  fa=$(_cold_model_family "$am"); fr=$(_cold_model_family "$rm")
  if [[ "$risk" == "L3" && ( "$am" == "$rm" || ( -n "$fa" && "$fa" == "$fr" ) ) ]]; then
    _cold_hol_enforce MODEL "$id" "$risk" "L3 review uses the same model family as the author (producer '$am' vs reviewer '$rm'); L3 requires a different family (G-13)" e137
  fi
}
_cold_holistic_verify() { # <d> <id> <risk> <armed-by-version>
  local d="$1" id="$2" risk="$3" act="$4"
  [[ "$risk" == "L0" ]] && return 0
  _cold_hol_g1 "$d" "$id" "$risk" "$act"
  _cold_hol_g2 "$d" "$id" "$risk" "$act"
  _cold_hol_g3 "$d" "$id" "$risk"
  _cold_hol_g5 "$d" "$id" "$risk"
  _cold_hol_g6 "$d" "$id" "$risk"
  _cold_hol_g9 "$d" "$id" "$risk"
  _cold_hol_models "$d" "$id" "$risk"
}
seed_context_cmd() {
  cat <<'EOF'
agent-gate seed-context — task sheet for the CURRENT session's AI (this command calls no model).
1. Read: README*, AGENTS.md, dependency manifests (package.json / go.mod / pyproject.toml / pom.xml ...),
   the directory tree (2 levels), existing ADRs.
2. Draft with evidence (every module/interface entry MUST carry `(src: <existing repo path>)`):
   - P12 product context  — who uses it, for what, business goals (OBJ-xxx ids)
   - P02 architecture     — modules / layers / dependency direction
   - P03 interface registry — public interfaces, callers
3. Put `<!-- ai-drafted-unconfirmed -->` on top of each drafted file.
4. The USER reviews, then runs: scripts/agent-gate confirm-context <user>
   (rejects entries whose src: path does not exist; stamps confirmed-by + context_sha256).
EOF
}
confirm_context_cmd() { # <user>
  local user="${1:-}" rr="${repo_root:-.}" pd="${repo_root:-.}/${docs_dir:-docs}/project" f p bad=0 tmp sha ts
  [[ -n "$user" ]] || { echo "agent-gate: usage: confirm-context <user>" >&2; exit 2; }
  for f in P02-architecture-master.md P03-interface-registry.md; do
    [[ -s "$pd/$f" ]] || continue
    for p in $(grep -oE 'src:[[:space:]]*[^)[:space:]]+' "$pd/$f" | sed 's/^src:[[:space:]]*//'); do
      [[ -e "$rr/$p" ]] || { echo "agent-gate: confirm-context: $f cites src: $p which does not exist — invalid entry (G-7)" >&2; bad=1; }
    done
  done
  [[ "$bad" -eq 0 ]] || exit 2
  ts=$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || echo unknown)
  for f in P12-product-context.md P02-architecture-master.md P03-interface-registry.md; do
    [[ -s "$pd/$f" ]] || continue
    tmp="$pd/$f.tmp.$$"
    sed '/<!-- ai-drafted-unconfirmed -->/d; /<!-- confirmed-by:/d' "$pd/$f" > "$tmp"
    sha=$(_cold_sha_stdin < "$tmp")
    printf '<!-- confirmed-by: %s@%s context_sha256=%s -->\n' "$user" "$ts" "$sha" >> "$tmp"
    mv -f "$tmp" "$pd/$f"
  done
  echo "agent-gate: confirm-context: stamped by $user at $ts"
}
brief_cmd() { # <stage> [CHG]
  local stage="${1:-}" cid="${2:-}" d needs sha reqs des c
  needs=$(dispatch_needs "$stage")
  [[ -n "$needs" ]] || { echo "agent-gate: usage: brief <exploration|intent|spec|impact|design|testplan|code|test|review|delivery> [CHG]" >&2; exit 2; }
  [[ -n "$cid" ]] || cid=$(active_change_quiet)
  d=$(change_dir "$cid")
  [[ -n "$cid" && -d "$d" ]] || { echo "agent-gate: brief: change '${cid:-<none>}' has no directory" >&2; exit 2; }
  sha=$(_cold_brief_sha "$d" "$stage" "$cid")
  reqs=$(grep -oE 'REQ-[0-9]+' "$(_cdp "$d" 01-spec.md)" 2>/dev/null | LC_ALL=C sort -u || true)
  des=$(grep -oE 'DES-[0-9]+' "$(_cdp "$d" 03-modification-plan.md)" 2>/dev/null | LC_ALL=C sort -u || true)
  mkdir -p "$d/handoffs"
  {
    printf '# stage-%s brief (%s)\n\n' "$stage" "$cid"
    printf -- '- brief_sha: %s\n- stage: %s\n- upstream: %s\n\n## claims\n' "$sha" "$stage" "$needs"
    for c in $reqs $des; do printf -- '- claim: %s\n' "$c"; done
  } > "$d/handoffs/stage-$stage.brief.md"
  echo "agent-gate: brief written -> $d/handoffs/stage-$stage.brief.md (downstream artifact must carry: <!-- ack stage=$stage brief_sha=$sha --> + one row per claim)"
}
_cold_ctx_confirmed() { # -> 0 when P12/P02/P03 that exist all carry a matching confirmed-by marker
  local pd="${repo_root:-.}/${docs_dir:-docs}/project" f mk want got any=0
  for f in P12-product-context.md P02-architecture-master.md P03-interface-registry.md; do
    [[ -s "$pd/$f" ]] || continue
    any=1
    mk=$(grep -m1 '<!-- confirmed-by:' "$pd/$f" 2>/dev/null || true)
    [[ -n "$mk" ]] || return 1
    want=${mk##*context_sha256=}; want=${want%% *}
    got=$(sed '/<!-- ai-drafted-unconfirmed -->/d; /<!-- confirmed-by:/d' "$pd/$f" | _cold_sha_stdin)
    [[ "$want" == "$got" ]] || return 1
  done
  [[ "$any" -eq 1 ]]
}
dispatch_pack_run() { # <stage> <id> — writes the pack + ledger row (plain dispatch stays print-only)
  local stage="$1" id="$2" d rec risk out gtxt gaps_n psha did conf rr="${repo_root:-.}" dir ledger ts brief=""
  d=$(change_dir "$id")
  rec=$(gov_record "$d/00-governance.json" "$id" 2>/dev/null || true)
  risk=$(json_field "$rec" risk_level 2>/dev/null || true)
  out=$(dispatch_run "$stage" "$id" text)
  gtxt=$(printf '%s\n' "$out" | grep -E '^- \[gap\]' || true)
  gaps_n=$(printf '%s\n' "$gtxt" | grep -c . || true)
  if [[ "$gaps_n" -gt 0 ]]; then
    printf '%s\n' "$gtxt" >&2
    if [[ "$risk" == "L2" || "$risk" == "L3" ]]; then
      echo "agent-gate: dispatch --pack refused — $gaps_n context gap(s) at $risk; establish context first: scripts/agent-gate seed-context (G-6/G-7)" >&2
      exit 2
    fi
    echo "agent-gate: WARN dispatch --pack: $gaps_n context gap(s) at ${risk:-unknown} (advisory below L2)" >&2
  fi
  conf=false; _cold_ctx_confirmed && conf=true
  psha=$(printf '%s' "$out" | _cold_sha_stdin | cut -c1-16)
  ts=$(date -u +%Y%m%d%H%M%S 2>/dev/null || echo 0)
  did="DISP-${ts}-${psha:0:8}"
  dir="$rr/.agent-state/dispatch"; ledger="$rr/.agent-state/dispatch-ledger.tsv"
  mkdir -p "$dir"
  [[ "$stage" != review ]] || brief=$(_cold_brief_sha "$d" "$stage" "$id")
  {
    printf '<!-- dispatch_id: %s prompt_sha: %s' "$did" "$psha"
    [[ -z "$brief" ]] || printf ' brief_sha: %s' "$brief"
    printf ' -->\n'
    [[ "$conf" == true ]] || printf '> 项目背景总册未经确认（ai-drafted-unconfirmed 或确认后被改动）——评审者须据此降低对背景的信任。\n\n'
    printf '%s\n' "$out"
  } > "$dir/$did.md"
  [[ -s "$ledger" ]] || printf 'ts\tchange\tstage\trole\tdispatch_id\tprompt_sha\tgaps\tconfirmed_context\truntime\tmodel_id\n' > "$ledger"
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || echo unknown)" "$id" "$stage" "$(dispatch_role "$stage")" "$did" "$psha" "$gaps_n" "$conf" "${AGENT_RUNTIME:-unknown}" "${AGENT_GUARD_MODEL:-unknown}" >> "$ledger"
  printf '%s\n' "$out"
  printf '\ndispatch_id: %s\nprompt_sha: %s\n' "$did" "$psha"
  [[ -z "$brief" ]] || printf 'brief_sha: %s\n' "$brief"
  echo 'Copy these fields into the review receipt.'
}
docs_snapshot_cmd() { # [CHG] — local archive only, never tracked
  local rr="${repo_root:-.}" ts out sha p10
  ts=$(date -u +%Y%m%dT%H%M%SZ 2>/dev/null || echo 0)
  out="$rr/.agent-state/snapshots/docs-$ts.tar.gz"
  mkdir -p "$rr/.agent-state/snapshots"
  tar -czf "$out" -C "$rr" "${docs_dir:-docs}" 2>/dev/null || { echo "agent-gate: docs-snapshot: tar failed" >&2; exit 2; }
  sha=$(_cold_sha_stdin < "$out")
  printf '%s  %s\n' "$sha" "$(basename "$out")" > "$out.sha256"
  p10="${repo_root:-.}/${docs_dir:-docs}/project/P10-change-ledger.md"
  [[ -f "$p10" ]] && printf -- '- docs-snapshot %s sha256=%s at %s\n' "$(basename "$out")" "$sha" "$ts" >> "$p10"
  echo "agent-gate: docs-snapshot $out sha256=$sha (local archive; not tracked, not distributed)"
}
plan_check_cmd() { # [<chg>|<file>] [--json] — P1-5 task DAG cycle, critical-path & est-ratio analyzer
  local tgt="" jmode=0 dir="" explicit=0
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --json) jmode=1 ;;
      -*) echo "agent-gate: plan-check unknown option '$1'" >&2; exit 2 ;;
      *) [[ -z "$tgt" ]] && { tgt="$1"; explicit=1; } || { echo "agent-gate: plan-check unexpected arg '$1'" >&2; exit 2; } ;;
    esac
    shift
  done
  if [[ -z "$tgt" ]]; then
    tgt=$(active_change_quiet 2>/dev/null || true)
  fi
  if [[ -n "$tgt" && -f "$tgt" ]]; then
    :
  elif [[ -n "$tgt" ]]; then
    dir=$(change_dir "$tgt" 2>/dev/null || true)
    if [[ -n "$dir" && -f "$dir/03.5-tasks.md" ]]; then
      tgt="$dir/03.5-tasks.md"
    elif [[ "$explicit" -eq 1 ]]; then
      echo "agent-gate: plan-check target not found: $tgt" >&2; exit 2
    fi
  fi
  if [[ "$explicit" -eq 0 && ! -f "$tgt" ]]; then
    tgt="${repo_root:-.}/${docs_dir:-docs}/project/P05-task-plan.md"
  fi
  [[ -s "$tgt" ]] || { echo "agent-gate: plan-check target not found: $tgt" >&2; exit 2; }
  local _fp=""
  if _fp=$(_ag_fastpath_py 2>/dev/null); then
    python3 "$_fp" plan-check "$jmode" "$(_ag_py_path "$tgt")"; return $?
  fi
  awk -F'|' -v jmode="$jmode" '
    function trim(s){ gsub(/^[[:space:]`]+|[[:space:]`]+$/,"",s); gsub(/<!--[^>]*-->/,"",s); gsub(/^[[:space:]]+|[[:space:]]+$/,"",s); return s }
    BEGIN{ ci=2; cdep=4; cst=6; cest=0; cact=0; n=0; rc=0; rsum=0; done_c=0; blk_c=0 }
    /^[[:space:]]*\|/{
      if (NF < 4) next
      f1 = trim($2)
      if (f1 ~ /^-+$/) next
      if (f1 == "任务" || tolower(f1) ~ /^(task|id)([[:space:]（(]|编号|$)/) {
        for (i=2; i<NF; i++) {
          h = tolower(trim($i))
          if (h ~ /^(任务|task|id)/) ci = i
          else if (h ~ /依赖|depend/) cdep = i
          else if (h ~ /状态|status/) cst = i
          else if (h ~ /预估|est_h|est/) cest = i
          else if (h ~ /实耗|actual_h|actual/) cact = i
        }
        next
      }
      id = trim($ci); gsub(/（.*$/,"",id); gsub(/\(.*$/,"",id); id = trim(id)
      if (id !~ /^(T|TASK)[-A-Za-z0-9_]*[0-9]/) next
      if (!(id in seen)) { order[++n] = id; seen[id] = n }
      raw_d = (cdep > 0 && cdep < NF) ? trim($cdep) : ""
      depstr[id] = raw_d
      st = (cst > 0 && cst < NF) ? trim($cst) : ""
      if (st ~ /完成|done/) done_c++; else if (st ~ /阻断|blocked/) blk_c++
      eh = (cest > 0 && cest < NF) ? trim($cest) : ""
      ah = (cact > 0 && cact < NF) ? trim($cact) : ""
      est[id] = (eh ~ /^[0-9]+(\.[0-9]+)?$/ && eh+0 > 0) ? eh+0 : 1
      if (eh ~ /^[0-9]+(\.[0-9]+)?$/ && eh+0 > 0 && ah ~ /^[0-9]+(\.[0-9]+)?$/ && ah+0 > 0) { rc++; rsum += (ah+0)/(eh+0) }
    }
    END{
      for (i=1; i<=n; i++) {
        u = order[i]; indeg[u] = 0; fout[u] = 0
        ds = depstr[u]
        if (ds != "" && ds != "无" && tolower(ds) != "none" && ds != "-") {
          m = split(ds, arr, /[,;[:space:]]+/)
          for (j=1; j<=m; j++) {
            d = trim(arr[j]); if (d == "" || d == "无" || d == "-") continue
            if (!(d in seen)) { printf "plan-check: ERROR: task %s depends on unknown task %s\n", u, d > "/dev/stderr"; exit 1 }
            if (!(d SUBSEP u in has_edge)) { has_edge[d,u] = 1; ec[d]++; edge[d,ec[d]] = u; indeg[u]++; fout[d]++ }
          }
        }
      }
      qh=1; qt=0
      for (i=1; i<=n; i++) { u = order[i]; if (indeg[u] == 0) { q[++qt] = u; dist[u] = est[u]; prev[u] = "" } }
      while (qh <= qt) {
        u = q[qh++]; vis++
        for (k=1; k<=ec[u]; k++) {
          v = edge[u,k]
          if (dist[u] + est[v] > dist[v]) { dist[v] = dist[u] + est[v]; prev[v] = u }
          indeg[v]--; if (indeg[v] == 0) q[++qt] = v
        }
      }
      if (vis+0 < n) { printf "plan-check: ERROR: dependency cycle detected\n" > "/dev/stderr"; exit 1 }
      mx = -1; endn = ""
      for (i=1; i<=n; i++) { u = order[i]; if (dist[u] > mx) { mx = dist[u]; endn = u } }
      cp = ""; cps = ""; bn = endn; bscore = -1; cur = endn
      while (cur != "") {
        cp = cur (cp == "" ? "" : " -> " cp)
        cps = "\"" cur "\"" (cps == "" ? "" : "," cps)
        sc = est[cur] * 100 + fout[cur]
        if (sc > bscore) { bscore = sc; bn = cur }
        cur = prev[cur]
      }
      ratio = (rc > 0) ? sprintf("%.2f", rsum / rc) : "null"
      if (jmode == 1) printf "{\"status\":\"ok\",\"tasks\":%d,\"completed\":%d,\"blocked\":%d,\"critical_path\":[%s],\"bottleneck\":\"%s\",\"avg_est_ratio\":%s}\n", n, done_c, blk_c, cps, bn, ratio
      else printf "plan-check: ok tasks=%d completed=%d blocked=%d critical_path=%s bottleneck=%s avg_est_ratio=%s\n", n, done_c, blk_c, (cp==""?"none":cp), (bn==""?"none":bn), ratio
    }' "$tgt"
}
policy_cmd() { # [--code <GATE-E>|--family <name>|--json|--check [--file <path>]] — P2-1 declarative policy
  local mode="summary" arg="" pf="" fams="env-cli|artifact-layout|governance-schema|spec-design|confirmation-auth|provenance-identity|defect-track|delivery-masters|verification-ci|review-quality|ui-behavior|accountability-security"
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --code) shift; [[ $# -gt 0 && -n "${1:-}" ]] || { echo "agent-gate: policy --code requires a GATE-E code" >&2; exit 2; }; mode="code"; arg="$1" ;;
      --family) shift; [[ $# -gt 0 && -n "${1:-}" ]] || { echo "agent-gate: policy --family requires a family name" >&2; exit 2; }; mode="family"; arg="$1" ;;
      --tier) shift; [[ $# -gt 0 && -n "${1:-}" ]] || { echo "agent-gate: policy --tier requires Tier0-Usage|Tier1-AutoFix|Tier2-HardBlock|Tier3-Retire" >&2; exit 2; }; mode="tier"; arg="$1" ;;
      --json) [[ "$mode" == "hard" ]] || mode="json" ;;
      --hard-codes) mode="hard" ;;
      --check) mode="check" ;;
      --file) shift; [[ $# -gt 0 && -n "${1:-}" ]] || { echo "agent-gate: policy --file requires a path" >&2; exit 2; }; pf="$1" ;;
      *) echo "agent-gate: policy unknown arg '$1'" >&2; exit 2 ;;
    esac; shift
  done
  [[ -n "$pf" ]] || pf=$(_gate_policy_file 2>/dev/null) || { echo "agent-gate: cannot locate gate-policy.tsv" >&2; exit 2; }
  [[ -f "$pf" ]] || { echo "agent-gate: policy file not found: $pf" >&2; exit 2; }
  case "$mode" in
    check)
      awk -F'\t' -v fams="$fams" 'BEGIN{split(fams,a,"|"); for(i in a) okf[a[i]]=1}
        {gsub(/\r/,"")} NR==1{if((NF!=10&&NF!=11)||$1!="code"){print "bad header" > "/dev/stderr"; e=1}; next}
        {if(NF!=10&&NF!=11){printf "line %d: expected 10 or 11 fields, got %d\n",NR,NF > "/dev/stderr"; e=1; next}
         if($1!~/^GATE-E[0-9]+$/){printf "line %d: bad code %s\n",NR,$1 > "/dev/stderr"; e=1}
         if(seen[$1]++){printf "line %d: duplicate %s\n",NR,$1 > "/dev/stderr"; e=1}
         if(!($2 in okf)){printf "line %d: unknown family %s\n",NR,$2 > "/dev/stderr"; e=1}
         if($3!="hard"&&$3!="gate"){printf "line %d: bad severity %s\n",NR,$3 > "/dev/stderr"; e=1}
         for(i=1;i<=10;i++) if($i==""){printf "line %d: empty col %d\n",NR,i > "/dev/stderr"; e=1}}
        END{if(NR<2){print "empty policy" > "/dev/stderr"; e=1}; exit (e?1:0)}' "$pf" || exit 1
      echo "policy: OK ($pf)" ;;
    hard)
      read -r _hc _ht2 _hdx _hds _hps _h1 _h2s _h3s _hns _h0 _h3r < <(_cold_hard_gate_count) || { echo "agent-gate: policy --hard-codes needs gate-policy.tsv plus the gate libs" >&2; exit 2; }
      printf 'policy hard-codes: tier2_plus_denylist=%s (target=25 gap=%s) | unique_codes_with_die_site=%s (gap=%s) | physical_throw_sites=%s (gap=%s) [Tier2=%s denylist_only=%s Tier1=%s Tier2_die_site=%s Tier3_die_site=%s no_die_site=%s tier0_usage=%s Tier3=%s]\n' "$_hc" "$(( _hc - 25 ))" "$_hds" "$(( _hds - 25 ))" "$_hps" "$(( _hps - 25 ))" "$_ht2" "$_hdx" "$_h1" "$_h2s" "$_h3s" "$_hns" "$_h0" "$_h3r"
      printf '{"hard_codes":%s,"target":25,"gap":%s,"tier2_plus_denylist":{"count":%s,"gap":%s},"unique_codes_with_die_site":{"count":%s,"gap":%s},"physical_throw_sites":{"count":%s,"gap":%s},"by_tier":{"Tier0-Usage":%s,"Tier1-AutoFix":%s,"Tier2-HardBlock":%s,"Tier3-Retire":%s},"denylist_only":%s,"no_die_site":%s,"tier0_usage":%s,"codes":[%s]}\n' "$_hc" "$(( _hc - 25 ))" "$_hc" "$(( _hc - 25 ))" "$_hds" "$(( _hds - 25 ))" "$_hps" "$(( _hps - 25 ))" "$_h0" "$_h1" "$_ht2" "$_h3r" "$_hdx" "$_hns" "$_h0" "$(_cold_hard_gate_count list 2>/dev/null | awk '{printf "%s\"%s\"", (NR>1?",":""), $0}')" ;;
    json)
      read -r _nf _nc _t1 _t2 _t3 _t0 < <(awk -F'\t' 'NR>1{gsub(/\r/,""); f[$2]=1; n++; if($11=="Tier1-AutoFix")t1++; else if($11=="Tier2-HardBlock")t2++; else if($11=="Tier3-Retire")t3++; else if($11=="Tier0-Usage")t0++} END{for(k in f) nf++; printf "%d %d %d %d %d %d\n",nf+0,n+0,t1+0,t2+0,t3+0,t0+0}' "$pf")
      printf '{"families":%d,"total_codes":%d,"core_env_vars":10,"tier1_autofix":%d,"tier2_hard_block":%d,"tier3_retire":%d,"tier0_usage":%d,"policy_file":"%s"}\n' "$_nf" "$_nc" "$_t1" "$_t2" "$_t3" "$_t0" "$(json_escape "$pf")" ;;
    tier)
      awk -F'\t' -v t="$arg" 'NR>1{gsub(/\r/,"")} NR>1 && $11==t {printf "%s\t%s\t%s\t%s\n",$1,$2,$3,$4}' "$pf" ;;
    code)
      awk -F'\t' -v c="$arg" 'NR>1{gsub(/\r/,"")} NR>1 && $1==c {printf "code: %s\nfamily: %s\nseverity: %s\nmin_risk: %s\nevidence: %s\nexemption: %s\nexpected: %s\nallowed: %s\nfix: %s\nref: %s\ntier: %s\n",$1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11; ok=1; exit} END{exit (ok?0:2)}' "$pf" || { echo "agent-gate: unknown policy code '$arg'" >&2; exit 2; } ;;
    family)
      [[ "|$fams|" == *"|$arg|"* ]] || { echo "agent-gate: unknown policy family '$arg'" >&2; exit 2; }
      awk -F'\t' -v fam="$arg" 'NR>1{gsub(/\r/,"")} NR>1 && $2==fam {printf "%s\t%s\t%s\t%s\n",$1,$3,$4,$5}' "$pf" ;;
    summary)
      printf 'family\tcount\thard\tgate\n'
      awk -F'\t' 'NR>1{gsub(/\r/,""); tot[$2]++; if($3=="hard") h[$2]++; else g[$2]++} END{for(k in tot) printf "%s\t%d\t%d\t%d\n",k,tot[k],h[k]+0,g[k]+0}' "$pf" | LC_ALL=C sort ;;
  esac
}
_rtvm_md_default() { _cdp "$1" 01.5-rtvm-matrix.md; } # <dir> -> the RTVM matrix piece, resolved by layout
_rtvm_v5_call() { # <fn> <md> <change-id> — legacy whole-file parser vs the v5 brief's 4-column 需求追溯 section
  local t rc=0
  [[ "${2##*/}" == "01-brief.md" ]] || { "$1" "$2" "$3"; return; }
  t=$(mktemp 2>/dev/null) || { echo "agent-gate: rtvm: cannot create a temp file" >&2; return 2; }
  awk '/^#+[[:space:]]*需求追溯/{f=1;next} f&&/^#+[[:space:]]/{exit} f&&/^[[:space:]]*\|/{print $0 " |"}' "$2" > "$t"
  "$1" "$t" "$3"; rc=$?; rm -f "$t"; return $rc
}
rtvm_cmd() { # check|render|import|stats <CHG|file> [--json] — P2-2 structured RTVM
  local sub="${1:-}" tgt="${2:-}" d="" f="" out=""
  [[ -n "$sub" && -n "$tgt" ]] || { echo "agent-gate: usage: scripts/agent-gate rtvm check|render|import|stats <CHG|file>" >&2; exit 2; }
  if [[ -f "$tgt" ]]; then f="$tgt"; d=$(dirname "$tgt")
  else d=$(change_dir "$tgt" 2>/dev/null) || { echo "agent-gate: change not found: $tgt" >&2; exit 2; }; fi
  case "$sub" in
    check)  [[ -n "$f" ]] || { [[ -f "$d/rtvm.json" ]] && f="$d/rtvm.json" || f=$(_rtvm_md_default "$d"); }; if [[ "$f" == *.json ]]; then rtvm_json_validate "$f"; else _rtvm_v5_call rtvm_md_to_json "$f" "$tgt" >/dev/null; fi ;;
    render) [[ -n "$f" ]] || f="$d/rtvm.json"; rtvm_json_render_md "$f" ;;
    import) [[ -n "$f" ]] || f=$(_rtvm_md_default "$d"); out=$(_rtvm_v5_call rtvm_md_to_json "$f" "${tgt##*/}") || exit 1; printf '%s\n' "$out" > "$d/rtvm.json"; echo "rtvm: wrote $d/rtvm.json" ;;
    stats)  [[ -n "$f" ]] || { [[ -f "$d/rtvm.json" ]] && f="$d/rtvm.json" || f=$(_rtvm_md_default "$d"); }; _rtvm_v5_call rtvm_stats_json "$f" "$tgt" ;;
    *) echo "agent-gate: unknown rtvm subcommand '$sub'" >&2; exit 2 ;;
  esac
}
print_help_cmd() {
  cat <<'EOF'
Usage:
  scripts/agent-gate begin <change-id> [--scaffold [--risk L0|L1|L2|L3]]
  scripts/agent-gate end | status [--json] | resume <change-id>
  scripts/agent-gate metrics [--summary [--json]] [--report md|html]
  scripts/agent-gate plan-check [<change-id>|<file>] [--json]  # P1-5: DAG cycle/critical-path/est-ratio check
  scripts/agent-gate doctor [--json|--live [--arm|--verify [--json]]]  # governance health & live hook wiring verification (v4.10.0/v4.18.0)
  scripts/agent-gate runtime-profile [--json] [--no-write] [--model-tier high|mid|low]  # v4.18.0/v4.21.0: runtime & model_tier profile
  scripts/agent-gate init --wizard [--answers <t,c,m>] [--dry-run] [--json]  # v4.21.0: 3-question wizard + 7d advisory window
  scripts/agent-gate export [--format sarif|json|csv] [--change <CHG>] [--sbom <f>] [--sast <f>] [--secret <f>] [--out <f>]  # v4.21.0: evidence bundle export
  scripts/agent-gate session-start          # v3.90.2: write the session handshake (runtime/model/window, P0-1)
  scripts/agent-gate plan <change-id> [--dry-run|--explain|--json] [--refresh-profile]  # v3.90.2: read-only test-scope decision
  scripts/agent-gate baseline <change-id> [--write]          # v3.90.5: 5-number baseline snapshot (P0-0)
  scripts/agent-gate tc-index <change-id> [--write]          # v3.90.5: three-source TC index cache (P1-2)
  scripts/agent-gate review-plan <change-id> [--json|--write|--approve <model>]  # v3.90.4: runtime-aware review plan; deep/high-cost needs USER consent
  scripts/agent-gate start <change-id> [--risk L0|L1|L2|L3]  # v4.8.0: atomic scaffold + session-start + begin (ITEM-25)
  scripts/agent-gate advance [change-id]                     # v4.8.0: auto-advance next unpassed stage gate (ITEM-26)
  scripts/agent-gate next [change-id] [--json]               # v4.8.0: read-only state-machine wizard (ITEM-27)
  scripts/agent-gate fix [change-id] [--dry-run] [--json] [--only <rule>]  # v4.8.0/P0-5: mechanical rtvm/masters/provenance fix
  scripts/agent-gate policy [--code <GATE-E>|--family <name>|--file <path>|--json|--check|--tier <Tier>|--hard-codes]  # P2-1: declarative gate policy table (v5.1.0: tier drives RUNTIME enforcement via gate_soft — Tier3-Retire sites downgrade to WARN + friction ledger, denylist/unknown tier stays hard-blocked; --tier queries the ledger, --hard-codes prints the three hard-gate calibers)
  scripts/agent-gate reopen <change-id> [--reason <text>]  # v4.22: explicitly reopen a closed change (re-verification + independent review required)
  scripts/agent-gate rtvm check|render|import|stats <CHG|file>  # P2-2: structured rtvm.json validator/renderer
  scripts/agent-gate record-red <change-id> [--layer unit|api|e2e|manual] [--target-tests <spec>] [--accept-unclassified <reason>] -- <cmd> # v4.8.0/v4.15.0: record classified red-first receipt
  scripts/agent-gate record-green <change-id> -- <cmd>       # v4.15.0: record matching green receipt after tree change
  scripts/agent-gate escape <BUG-id> --should-catch <layer>  # v4.15.0: register post-claim defect escape + eval case
  scripts/agent-gate mutation-spot --file <path> --cmd "<cmd>" [--json] # v4.15.1: 3-mutant spot check for target repos
  scripts/agent-gate ui-probe [--check|--eval-fixture <json>|--url <url>] # v4.16.0: optional Playwright DOM geometry probe (exit 3 when unavailable)
  scripts/agent-gate seed-context | confirm-context <user>   # v4.17.0: draft / confirm P12-P02-P03 project context (src: paths must exist)
  scripts/agent-gate brief <stage> [CHG]                     # v4.17.0: stage handoff brief with brief_sha (downstream must ack)
  scripts/agent-gate docs-snapshot [CHG]                     # v4.17.0: local sha256 archive of docs/ (not tracked)
  scripts/agent-gate review-models [--discover|--print-contract|--verify [path]|--draft [path]] # v4.7.0/v4.18.0: zero-dep review model discovery, schema check & unconfirmed draft
  scripts/agent-gate dispatch <stage> [CHG] [--json|--pack]   # v3.94.0/v4.17.0: read-only dispatch skeleton or --pack ledger
  scripts/agent-gate cost-line <change-id>        # v3.90.2: append the execution-cost line to 09 (P0-15)
  scripts/agent-gate --stage pre-write [--file path]
  scripts/agent-gate --stage spec | --stage design | --stage testplan | --stage close [<1-8>|<CHG>]
  scripts/agent-gate --stage core   # v3.92.2: stateless E150/E151/E153 (environment + red→green + independence)
  scripts/agent-gate --stage scope  # v3.92.2: stateless E152 (change-scope budget)
  scripts/agent-gate --stage rtvm   # v3.92.2: stateless E154 (unverified RTVM REQs must be declared)
  scripts/agent-gate --stage shift               # v3.91.7: pre-push handoff gate (E112, no suite)
  scripts/agent-gate --stage staged
  scripts/agent-gate --stage stop               # v3.83.0: successful-verify receipt cache (key = version+cmd+tree-fingerprint+change-id, TTL 30min, rc=0 only; repos whose tests read external mutable state set AGENT_GUARD_VERIFY_CACHE=0)
  scripts/agent-gate --stage ci [--base ref]
  scripts/agent-gate --stage commit-msg <message-file>
  scripts/agent-gate check-confirm <change-id>   # exit 0/1/2, read-only (v3.55.0)
  scripts/agent-gate verify-channel              # exit 0/2, read-only channel probe (v3.76.0)
  scripts/agent-gate check-smoke                 # exit 0/1/2, read-only (v3.71.0)
  scripts/agent-gate preflight <change-id> [--json] # exit 0/1/2, read-only probe (v3.72.0; v3.82.0 adds the delivery shape face E85/E114/E115/E117/E46)
metrics prints one JSON object per change (JSON Lines) with stage timestamps and derived review/artifact telemetry.
All projects default to 3 core masters (P02/P10/P11; full 13 masters P00..P12 via --pack enterprise-masters) under docs/project/.
EOF
}
fi
