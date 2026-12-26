#!/usr/bin/env bash
# Zero-dependency JSON & scalar YAML helpers (Bash 3.2+, ITEM-44)
if [[ "${_LIB_JSON_LOADED:-0}" != "1" ]]; then
_LIB_JSON_LOADED=1

json_escape() {
  printf '%s' "${1:-}" | tr '\t\n\r' '   ' | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g'
}

json_field() { # <json-line> <key> -> value (quoted string only; null/missing -> empty)
  local rec="${1:-}" key="${2:-}"
  printf '%s' "$rec" | sed -nE "s/.*\"${key}\"[[:space:]]*:[[:space:]]*\"([^\"]*)\".*/\1/p" 2>/dev/null | head -n 1 || true
}

json_str() { # <json-line> <key> [default] -> string
  local rec="${1:-}" key="${2:-}" def="${3:-}" v=""
  v=$(printf '%s' "$rec" | sed -nE "s/.*\"${key}\"[[:space:]]*:[[:space:]]*\"([^\"]*)\".*/\1/p" | head -n 1 || true)
  [[ -n "$v" ]] && printf '%s' "$v" || printf '%s' "$def"
}

json_bool() { # <json-line> <key> [default=false] -> true|false
  local rec="${1:-}" key="${2:-}" def="${3:-false}" v=""
  v=$(printf '%s' "$rec" | sed -nE "s/.*\"${key}\"[[:space:]]*:[[:space:]]*(true|false)([[:space:],}]|$).*/\1/p" | head -n 1 || true)
  [[ "$v" == "true" || "$v" == "false" ]] && printf '%s' "$v" || printf '%s' "$def"
}

json_int() { # <json-line> <key> [default=0] -> int
  local rec="${1:-}" key="${2:-}" def="${3:-0}" v=""
  v=$(printf '%s' "$rec" | sed -nE "s/.*\"${key}\"[[:space:]]*:[[:space:]]*(-?[0-9]+)([[:space:],}]|$).*/\1/p" | head -n 1 || true)
  [[ "$v" =~ ^-?[0-9]+$ ]] && printf '%s' "$v" || printf '%s' "$def"
}

yml_flat_scalar() { # <file> <key> [default] -> scalar without quotes or # comment
  local f="${1:-}" k="${2:-}" def="${3:-}" v=""
  [[ -f "$f" ]] || { printf '%s' "$def"; return 0; }
  v=$(sed -nE "s/^[[:space:]]*${k}:[[:space:]]*([^#]*).*$/\1/p" "$f" 2>/dev/null \
    | head -n 1 | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//' | tr -d "\"'" || true)
  [[ -n "$v" ]] && printf '%s' "$v" || printf '%s' "$def"
}

is_windows_shell() {
  case "${AGENT_GUARD_FORCE_OS:-$(uname -s 2>/dev/null || echo unknown)}" in
    MINGW*|MSYS*|CYGWIN*) return 0 ;;
    *) return 1 ;;
  esac
}

if is_windows_shell; then
  export MSYS_NO_PATHCONV=1
  export MSYS2_ARG_CONV_EXCL='*'
fi

has_real_python3() {
  local _py3
  _py3=$(command -v python3 2>/dev/null) || return 1
  if [[ "$_py3" != "${_AG_PY3_BIN:-}" ]]; then
    _AG_PY3_BIN="$_py3"
    "$_py3" -c 'import sys' >/dev/null 2>&1 && _AG_PY3_RC=0 || _AG_PY3_RC=1
  fi
  return "${_AG_PY3_RC:-1}"
}

_ag_py_path() { # <path> -> mixed Windows path for native python3 under MSYS_NO_PATHCONV=1
  local p="${1:-}"
  if is_windows_shell && command -v cygpath >/dev/null 2>&1 && [[ -n "$p" ]]; then
    cygpath -m "$p" 2>/dev/null || printf '%s' "$p"
  else
    printf '%s' "$p"
  fi
}

_ag_fastpath_py() {
  [[ "${AGENT_GUARD_FORCE_BASH:-0}" == "1" ]] && return 1
  has_real_python3 || return 1
  local _sd="" _d
  [[ "${BASH_SOURCE[0]}" == */* ]] && _sd="$(cd "${BASH_SOURCE[0]%/*}" 2>/dev/null && pwd)" || _sd="$PWD"
  for _d in "${_AG_SELF_DIR:-}" "$_sd" "${_sd}/../resources/templates" "${repo_root:-.}/${scripts_dir:-scripts}"; do
    [[ -n "$_d" && -f "$_d/lib-fastpath.py" ]] && { _ag_py_path "$_d/lib-fastpath.py"; return 0; }
  done
  return 1
}

json_extract_fields() { # <json-line> <key1> [key2 ...] -> tab-separated values
  [[ $# -ge 2 ]] || return 2
  local _fp="" _rec="${1:-}" _k _out="" _first=1
  if _fp=$(_ag_fastpath_py 2>/dev/null); then
    python3 "$_fp" json-extract "$@"; return $?
  fi
  shift || true
  for _k in "$@"; do
    [[ "$_first" -eq 1 ]] && _first=0 || _out="${_out}"$'\t'
    _out="${_out}$(json_str "$_rec" "$_k")"
  done
  printf '%s\n' "$_out"
}

md_frontmatter_get() { # <file> <key> [default] -> scalar inside leading ---...--- block
  local f="${1:-}" k="${2:-}" def="${3:-}" v=""
  [[ -f "$f" ]] || { printf '%s' "$def"; return 0; }
  v=$(awk -v k="$k" '
    { gsub(/\r/,"") }
    NR==1 { if ($0!="---") exit; infm=1; next }
    !infm { exit }
    $0=="---" { exit }
    {
      if ($0 ~ "^[[:space:]]*" k "[[:space:]]*:") {
        sub("^[[:space:]]*" k "[[:space:]]*:[[:space:]]*", "", $0)
        if ($0 ~ /^"/) { if (match($0, /^"([^"\\]|\\.)*"/)) $0 = substr($0, 2, RLENGTH - 2) }
        else if ($0 ~ /^\047/) { if (match($0, /^\047[^\047]*\047/)) $0 = substr($0, 2, RLENGTH - 2) }
        else { sub(/[[:space:]]+#.*$/, "", $0); gsub(/^[[:space:]]+|[[:space:]]+$/, "", $0) }
        print $0; exit
      }
    }' "$f" 2>/dev/null || true)
  [[ -n "$v" ]] && printf '%s' "$v" || printf '%s' "$def"
}

_rtvm_row_check_awk() { # <mode:validate|rows|stats> <file>
  local _fp=""
  if _fp=$(_ag_fastpath_py 2>/dev/null); then
    python3 "$_fp" rtvm-check "$1" "$(_ag_py_path "$2")"; return $?
  fi
  awk -v mode="$1" '
    function jf(s, k,   re, m) {
      re = "\"" k "\"[[:space:]]*:[[:space:]]*\"([^\"]*)\""
      if (match(s, re)) {
        m = substr(s, RSTART, RLENGTH)
        sub("^\"" k "\"[[:space:]]*:[[:space:]]*\"", "", m)
        sub("\"$", "", m)
        return m
      }
      return ""
    }
    BEGIN { inrows=0; has_rows=0; has_cid=0; bad=0; tot=0; ok=0 }
    {
      gsub(/\r/, "")
      if ($0 ~ /"change_id"[[:space:]]*:[[:space:]]*"[^"]+"/) has_cid=1
      if ($0 ~ /"rows"[[:space:]]*:[[:space:]]*\[/) { inrows=1; has_rows=1 }
      if (!inrows) next
      if ($0 ~ /\]/) { inrows=0; if ($0 !~ /\{/) next }
      if ($0 ~ /"rows"[[:space:]]*:[[:space:]]*\[[[:space:]]*\]/) next
      if ($0 ~ /"rows"[[:space:]]*:[[:space:]]*\[/ && $0 !~ /"rows"[[:space:]]*:[[:space:]]*\[[[:space:]]*\{/) next
      if ($0 ~ /^[[:space:]]*[\]}]+[[:space:]]*,?[[:space:]]*$/) next
      if ($0 ~ /^[[:space:]]*$/) next
      tot++
      if ($0 ~ /\}[[:space:]]*,?[[:space:]]*\{/) { printf "ERR\t%d\tconcatenated row objects\n", NR > "/dev/stderr"; bad++; next }
      req=jf($0,"req"); des=jf($0,"des"); task=jf($0,"task"); tc=jf($0,"tc"); st=jf($0,"status")
      if (req !~ /^REQ-[0-9]+$/) { printf "ERR\t%d\tinvalid req (%s)\n", NR, req > "/dev/stderr"; bad++; next }
      if (des == "") { printf "ERR\t%d\tempty des\n", NR > "/dev/stderr"; bad++; next }
      if (task == "") { printf "ERR\t%d\tempty task\n", NR > "/dev/stderr"; bad++; next }
      if (tc != "-" && tc !~ /^TC-[0-9]+([, ]+TC-[0-9]+)*$/) { printf "ERR\t%d\tinvalid tc (%s)\n", NR, tc > "/dev/stderr"; bad++; next }
      if (st != "verified" && st != "pending" && st != "waived" && st != "failed") { printf "ERR\t%d\tinvalid status (%s)\n", NR, st > "/dev/stderr"; bad++; next }
      ok++
      if (mode == "rows") printf "%s\t%s\t%s\t%s\t%s\n", req, des, task, tc, st
    }
    END {
      if (!has_cid || !has_rows) { print "ERR\t0\tmissing change_id or rows array" > "/dev/stderr"; bad++ }
      if (mode == "stats") printf "%d\t%d\t%d\n", tot, ok, bad
      exit (bad > 0 ? 1 : 0)
    }' "$2"
}

rtvm_json_validate() { # <rtvm.json>
  [[ -s "${1:-}" ]] || { echo "rtvm_json_validate: missing or empty file '${1:-}'" >&2; return 1; }
  _rtvm_row_check_awk validate "$1"
}

rtvm_json_has() { # <rtvm.json> <REQ|DES|T|TC>
  local f="${1:-}" dim="${2:-}" rows
  [[ -s "$f" ]] || return 1
  rows=$(_rtvm_row_check_awk rows "$f" 2>/dev/null) || return 1
  case "$dim" in
    REQ) printf '%s\n' "$rows" | awk -F'\t' '$1~/^REQ-[0-9]+$/{ok=1;exit} END{exit(ok?0:1)}' ;;
    DES) printf '%s\n' "$rows" | awk -F'\t' '$2~/^DES-[0-9]+$/{ok=1;exit} END{exit(ok?0:1)}' ;;
    T)   printf '%s\n' "$rows" | awk -F'\t' '$3~/^T-?[0-9]+/{ok=1;exit} END{exit(ok?0:1)}' ;;
    TC)  printf '%s\n' "$rows" | awk -F'\t' '$4~/TC-[0-9]+/{ok=1;exit} END{exit(ok?0:1)}' ;;
    *) return 0 ;;
  esac
}

rtvm_json_unverified() { # <rtvm.json> -> space-separated UNIQUE req ids not verified/waived (REQ-1822: sort -u; 空集仍为空)
  local f="${1:-}"
  [[ -s "$f" ]] || return 0
  _rtvm_row_check_awk rows "$f" 2>/dev/null \
    | awk -F'\t' '$5!="verified" && $5!="waived" { print $1 }' | sort -u | tr '\n' ' ' | sed -e 's/[[:space:]]*$//'
}

rtvm_json_render_md() { # <rtvm.json> -> md 表（6 列，含 行为类；逐 row 对象作用域解析，往返保 behavior — REQ-1811 判据 6）
  local f="${1:-}" cid
  rtvm_json_validate "$f" || return 1
  cid=$(sed -nE 's/.*"change_id"[[:space:]]*:[[:space:]]*"([^"]+)".*/\1/p' "$f" | head -n 1)
  printf '# %s 需求追踪验证矩阵（RTVM）\n\n| REQ | DES | TASK | TC | 验证状态 | 行为类 |\n|---|---|---|---|---|---|\n' "${cid:-CHG}"
  awk '
    function jf(s, k,   re, m) {
      re = "\"" k "\"[[:space:]]*:[[:space:]]*\"([^\"]*)\""
      if (match(s, re)) { m = substr(s, RSTART, RLENGTH); sub("^\"" k "\"[[:space:]]*:[[:space:]]*\"", "", m); sub("\"$", "", m); return m }
      return ""
    }
    { s=$0
      while ((i = index(s, "}")) > 0) { seg = substr(s, 1, i); s = substr(s, i + 1)
        if (!match(seg, /"req"[[:space:]]*:[[:space:]]*"[^"]*"/)) continue
        st = jf(seg, "status"); bh = jf(seg, "behavior")
        lbl = "[ ] 待验证"; if (st == "verified") lbl = "✅ 已验证"; else if (st == "waived") lbl = "豁免"; else if (st == "failed") lbl = "❌ 失败"
        printf "| `%s` | `%s` | `%s` | `%s` | %s | %s |\n", jf(seg, "req"), jf(seg, "des"), jf(seg, "task"), jf(seg, "tc"), lbl, (bh == "" ? "-" : bh)
      } }' "$f"
}

rtvm_md_to_json() { # <01.5-rtvm-matrix.md> <change-id> — 全列按表头名定位（REQ/DES/TASK|T/TC/验证状态|状态/行为类|behavior|行为），不按列序；往返保 behavior；表头缺列 / 取值非法 → fail-closed（REQ-1811 判据 6 / REQ-1816 判据 3）
  local f="${1:-}" cid="${2:-}"
  [[ -s "$f" ]] || { echo "rtvm_md_to_json: missing file '$f'" >&2; return 1; }
  awk -F'|' -v cid="$cid" '
    function trim(s) { gsub(/`/, "", s); gsub(/^[[:space:]]+|[[:space:]]+$/, "", s); return s }
    function jesc(s) { gsub(/\\/,"\\\\",s); gsub(/"/,"\\\"",s); return s }
    BEGIN { n=0; bad=0; hdr=0; reqcol=0; descol=0; tcol=0; tccol=0; stcol=0; bcol=0 }
    { gsub(/\r/, "") }
    /^[[:space:]]*\|/ {
      if (!hdr) { hdr=1
        for (i=2; i<=NF; i++) {
          t=trim($i)
          if (t=="行为类" || t=="behavior" || t=="行为") bcol=i
          else if (t=="REQ") reqcol=i
          else if (t=="DES") descol=i
          else if ((t=="TASK" || t=="T") && tcol==0) tcol=i
          else if (t=="TC") tccol=i
          else if ((t=="验证状态" || t=="状态") && stcol==0) stcol=i
        }
        if (bcol==0) { printf "rtvm_md_to_json: %s: RTVM 表头缺 行为类/behavior 列 — 补该列后重跑（fail-closed：不写缺字段 json、不静默填 false）\n", FILENAME > "/dev/stderr"; bad++; exit 1 }
        miss=""
        if (reqcol==0) miss=miss " REQ"
        if (descol==0) miss=miss " DES"
        if (tcol==0) miss=miss " TASK|T"
        if (tccol==0) miss=miss " TC"
        if (miss!="") { printf "rtvm_md_to_json: %s: RTVM 表头缺%s 列 — 补该列后重跑（fail-closed：不写缺字段 json、不静默填 false）\n", FILENAME, miss > "/dev/stderr"; bad++; exit 1 }
        next
      }
      c1=trim($reqcol); c2=trim($descol); c3=trim($tcol); c4=trim($tccol); c5=(stcol>0 ? trim($stcol) : "")
      if (c1=="REQ" || c1 ~ /^-+$/) next
      if (c1 !~ /^REQ-[0-9]+$/ || c2=="" || c3=="" || (c4!="-" && c4 !~ /^TC-[0-9]+([, ]+TC-[0-9]+)*$/)) {
        printf "rtvm_md_to_json: %s:%d unparsed RTVM row\n", FILENAME, NR > "/dev/stderr"
        bad++; next
      }
      st="pending"
      if (c5 ~ /✅|PASS|Pass|pass|已验|通过/) st="verified"
      else if (c5 ~ /豁免|waive/) st="waived"
      else if (c5 ~ /❌|FAIL|fail|失败/) st="failed"
      bv=""; cb=tolower(trim($bcol))
      if (cb=="true" || cb=="是" || cb=="yes" || cb=="y" || cb=="1") bv="true"
      else if (cb=="false" || cb=="否" || cb=="no" || cb=="n" || cb=="0") bv="false"
      if (bv=="") { printf "rtvm_md_to_json: %s:%d 行为类 列取值非法（须 true|false）\n", FILENAME, NR > "/dev/stderr"; bad++; next }
      rows[++n]=sprintf("  {\"req\":\"%s\",\"des\":\"%s\",\"task\":\"%s\",\"tc\":\"%s\",\"status\":\"%s\",\"behavior\":\"%s\"}", jesc(c1), jesc(c2), jesc(c3), jesc(c4), st, bv)
    }
    END {
      if (bad > 0) exit 1
      printf "{\"schema_version\":1,\"change_id\":\"%s\",\"rows\":[\n", jesc(cid)
      for (i=1; i<=n; i++) printf "%s%s\n", rows[i], (i<n ? "," : "")
      print "]}"
    }' "$f"
}

rtvm_json_backfill_status() { # <rtvm.json> <tc> [tc...] — 机器回填：tc 字段命中任一 TC 的 row 对象 status 写 verified（不新增键，REQ-1812 判据 4）
  local f="${1:-}" tmp tcs; shift || true
  [[ -s "$f" && $# -gt 0 ]] || return 1
  tcs=$(printf '%s\n' "$@" | sort -u | tr '\n' ' ')
  tmp="${f}.ag.$$"
  awk -v tcs=" $tcs" 'BEGIN { n=split(tcs, arr, " ") }
    { out=""; s=$0
      while ((i = index(s, "}")) > 0) { seg = substr(s, 1, i); s = substr(s, i + 1)
        if (match(seg, /"tc"[[:space:]]*:[[:space:]]*"[^"]*"/)) {
          t = substr(seg, RSTART, RLENGTH); hit = 0
          for (k=1; k<=n; k++) if (arr[k] != "" && match(t, "(^|[^A-Za-z0-9_-])" arr[k] "([^A-Za-z0-9_-]|$)") > 0) hit = 1
          if (hit) sub(/"status"[[:space:]]*:[[:space:]]*"[^"]*"/, "\"status\":\"verified\"", seg)
        }
        out = out seg }
      print out s }' "$f" > "$tmp" || { rm -f "$tmp"; return 1; }
  mv "$tmp" "$f"
}

rtvm_stats_json() { # <rtvm.json|01.5-rtvm-matrix.md> <change-id>
  local f="${1:-}" cid="${2:-}" src="markdown" tot=0 ok=0 bad=0 rate="null"
  [[ -s "$f" ]] || { echo "rtvm_stats_json: missing or empty file '$f'" >&2; return 1; }
  if [[ "$f" == *.json ]]; then
    src="rtvm.json"
    read -r tot ok bad < <(_rtvm_row_check_awk stats "$f" 2>/dev/null || printf '0\t0\t1\n')
    cid=$(sed -nE 's/.*"change_id"[[:space:]]*:[[:space:]]*"([^"]+)".*/\1/p' "$f" | head -n 1)
  else
    read -r tot ok bad < <(awk -F'|' '
      function trim(s) { gsub(/`/, "", s); gsub(/^[[:space:]]+|[[:space:]]+$/, "", s); return s }
      function issep(s,   t) { t=s; gsub(/[|[:space:]:-]/, "", t); return (t == "") }
      BEGIN { hdr=0; reqcol=0; descol=0; tcol=0; tccol=0; tot=0; ok=0; bad=0 }
      { gsub(/\r/, "") }
      /^[[:space:]]*\|/ {
        if (!hdr) { hdr=1
          for (i=2; i<=NF; i++) {
            t=trim($i)
            if (t=="REQ") reqcol=i
            else if (t=="DES") descol=i
            else if ((t=="TASK" || t=="T") && tcol==0) tcol=i
            else if (t=="TC") tccol=i
          }
          next
        }
        if (reqcol==0) { if (issep($0)) next; tot++; bad++; next }
        c1=trim($reqcol); c2=trim($descol); c3=trim($tcol); c4=trim($tccol)
        if (c1=="REQ" || c1 ~ /^-+$/) next
        tot++
        if (descol>0 && tcol>0 && tccol>0 && c1~/^REQ-[0-9]+$/ && c2!="" && c3!="" && (c4=="-" || c4~/^TC-[0-9]+([, ]+TC-[0-9]+)*$/)) ok++; else bad++
      }
      END { printf "%d\t%d\t%d\n", tot+0, ok+0, bad+0 }' "$f")
  fi
  if [[ "$tot" -gt 0 ]]; then
    rate=$(awk -v o="$ok" -v t="$tot" 'BEGIN{printf "%.2f", o/t}')
  fi
  printf '{"change_id":"%s","source":"%s","total":%d,"parsed":%d,"unparsed":%d,"tc_parse_rate":%s}\n' \
    "$(json_escape "${cid:-unknown}")" "$src" "$tot" "$ok" "$bad" "$rate"
}

json_sanity_check() { # <file> — zero-dep structural JSON validator (Bash 3.2+)
  [[ -s "${1:-}" ]] || return 1
  awk '
    BEGIN { b=0; k=0; q=0; esc=0; non_ws=0; first="" }
    {
      n = length($0)
      for (i = 1; i <= n; i++) {
        c = substr($0, i, 1)
        if (first == "" && c !~ /[ \t\r\n]/) first = c
        if (c !~ /[ \t\r\n]/) non_ws = 1
        if (esc) { esc = 0; continue }
        if (q) { if (c == "\\") esc = 1; else if (c == "\"") q = 0; continue }
        if (c == "\"") { q = 1; continue }
        if (c == "{") b++; else if (c == "}") { b--; if (b < 0) exit 1 }
        else if (c == "[") k++; else if (c == "]") { k--; if (k < 0) exit 1 }
      }
    }
    END { if (!non_ws || (first != "{" && first != "[") || q != 0 || b != 0 || k != 0) exit 1 }
  ' "$1"
}
fi
