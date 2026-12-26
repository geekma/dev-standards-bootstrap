#!/usr/bin/env bash
# lib-gate-evidence.sh — pure structural sub-lib sourced by lib-gate-staged.sh (P3-3b, CHG-173)
[[ "${_LIB_GATE_EVIDENCE_LOADED:-0}" == "1" ]] && return 0
_LIB_GATE_EVIDENCE_LOADED=1
# fail-closed: dp() (lib-gate-docs.sh) resolves v5-first / legacy-fallback; sourced
# alone it would be undefined and every layout check would silently no-op.
declare -F dp >/dev/null 2>&1 || { echo "agent-gate: FATAL — dp() dual-name resolver missing (source lib-gate-docs.sh first)" >&2; exit 2; }
check_prewrite_heartbeat() { # <chg>
  local id="${1:-}" lg="$repo_root/.agent-state/pre-write-ledger.tsv" has_code=0 cf _p
  [[ -n "$id" ]] || return 0
  cf=$( { git -C "$repo_root" -c core.quotepath=false diff --cached --name-only --diff-filter=ACMR 2>/dev/null || true; git -C "$repo_root" -c core.quotepath=false diff --name-only 2>/dev/null || true; } )
  while IFS= read -r _p; do
    [[ -n "$_p" ]] || continue
    is_code_path "$_p" && { has_code=1; break; }
  done <<< "$cf"
  [[ "$has_code" -eq 1 ]] || return 0
  if [[ ! -s "$lg" ]] || ! awk -F'\t' -v id="$id" '$2==id && $4=="pass"{f=1;exit} END{exit !f}' "$lg" 2>/dev/null; then
    echo "agent-gate: WARN [PRE-WRITE] $id has code changes with 0 pre-write hook pass records in .agent-state/pre-write-ledger.tsv" >&2
  else
    local hot="" lim="${AGENT_GUARD_REWORK_WARN_AT:-3}"
    if [[ "$lim" =~ ^[1-9][0-9]*$ ]]; then
      hot=$(awk -F'\t' -v id="$id" -v lim="$lim" '$2==id && $4=="pass"{c[$3]++} END{for(f in c) if(c[f]>=lim) printf "%s(%dx) ", f, c[f]}' "$lg" 2>/dev/null || true)
      [[ -n "$hot" ]] && echo "agent-gate: WARN [REWORK-AUDIT] $id high-churn file(s) (>=$lim edits): ${hot% } — 核对是否陷入盲修循环" >&2 || true
    fi
  fi
}
validate_causal_dag() { # <staged|ci> [base] — ITEM-19 GATE-E163 (one die site)
  local mode="$1" base="${2:-}" e163_msg="" id d risk sf has_code=0 f
  if [[ "$mode" == "staged" ]]; then
    id="${2:-$(active_change_quiet)}"
    [[ -n "$id" ]] || return 0
    is_change_card "$id" && return 0
    d=$(change_dir "$id" 2>/dev/null || true)
    [[ -d "$d" ]] || return 0
    risk=$(json_field "$(gov_record "$d/00-governance.json" "$id" 2>/dev/null || true)" risk_level)
    case "$risk" in L2|L3) ;; *) return 0 ;; esac
    if [[ "${AGENT_GUARD_ALLOW_CAUSAL_SKIP:-0}" == "1" ]]; then
      echo "agent-gate: WARN — E163 causal DAG skipped by AGENT_GUARD_ALLOW_CAUSAL_SKIP=1" >&2; return 0
    fi
    if git -C "$repo_root" check-ignore -q "$(dp "$d" 00-intent.md)" 2>/dev/null; then
      echo "agent-gate: NOTE — E163 causal DAG skipped ($(dp "$d" 00-intent.md) is gitignored)" >&2; return 0
    fi
    sf=$(git -C "$repo_root" -c core.quotepath=false diff --cached --name-only --diff-filter=ACMRDT 2>/dev/null || true)
    while IFS= read -r f; do
      [[ -n "$f" ]] || continue
      is_code_path "$f" && { has_code=1; break; }
    done <<< "$sf"
    if [[ "$has_code" -eq 1 ]] && ! git -C "$repo_root" cat-file -e "HEAD:$(dp "$d" 00-intent.md)" 2>/dev/null; then
      e163_msg="$id ($risk) stages code without prior committed $(dp "$d" 00-intent.md) in HEAD (staged causal violation)"
    fi
  elif [[ "$mode" == "ci" ]]; then
    local range="" commit paths owner cdir crisk intent
    if [[ -n "$base" ]]; then range="$base..HEAD"
    elif git -C "$repo_root" rev-parse --verify -q HEAD~1 >/dev/null 2>&1; then range="HEAD~1..HEAD"
    else return 0; fi
    while IFS= read -r commit; do
      paths=$(git -C "$repo_root" -c core.quotepath=false diff-tree --root --cc --no-commit-id --name-only -r "$commit" 2>/dev/null || true)
      has_code=0
      while IFS= read -r f; do
        [[ -n "$f" ]] && is_code_path "$f" && { has_code=1; break; }
      done <<< "$paths"
      [[ "$has_code" == 1 ]] || continue
      owner=$(git -C "$repo_root" log -1 --format=%B "$commit" | grep -oE '[A-Z][A-Z0-9_]*-[0-9]+[A-Za-z0-9_-]*' | head -1 || true)
      [[ -n "$owner" ]] || { e163_msg="code commit $commit lacks a change ID"; break; }
      if is_change_card "$owner"; then validate_change_card "$owner"; continue; fi
      cdir=$(change_dir "$owner" 2>/dev/null || true)
      if [[ ! -d "$cdir" ]]; then
        git -C "$repo_root" check-ignore -q "$change_root/$owner" 2>/dev/null && continue
        e163_msg="code commit $commit has no change record for $owner"; break
      fi
      crisk=$(json_field "$(gov_record "$cdir/00-governance.json" "$owner" 2>/dev/null || true)" risk_level)
      case "$crisk" in L2|L3) ;; *) continue ;; esac
      intent=$(dp "$cdir" 00-intent.md)
      if [[ "${AGENT_GUARD_ALLOW_CAUSAL_SKIP:-0}" == 1 ]] || git -C "$repo_root" check-ignore -q "$intent" 2>/dev/null; then
        echo "agent-gate: NOTE — E163 skipped for $owner (explicit skip or ignored intent)" >&2; continue
      fi
      git -C "$repo_root" cat-file -e "$commit^:$intent" 2>/dev/null || {
        e163_msg="$owner code $commit lacks a prior committed $intent"; break;
      }
    done < <(git -C "$repo_root" rev-list --reverse --topo-order "$range")
  fi
  [[ -z "$e163_msg" ]] || die "GATE-E163: $e163_msg"
}
# cold handlers process_honesty_summary / record_red_cmd / start_cmd / advance_cmd /
# next_cmd / fix_cmd live in resources/templates/lib-gate-cold.sh (ITEM-45).
# v3.89.0 (CHG-117, REQ-1199/1200, DES-1956): unaccounted source-change gate —
# signal class ③ of §2.17.2b (three signal classes). A source-path diff with
# NO active change, NO same-day defect batch, and a non-docs-only face is
# unaccounted work (修完不留痕). The exclusion face is is_code_path above —
# ONE source for "what is source" (session-gate.sh and the G16 audit lane keep
# byte-compatible replicas with a pinned sync duty; changing one side obliges
# the other two).
# Exemption ladder (fail-closed, never silent):
#   1. active-change pointer present (git-path, same resolution as stop);
#   2. same-day defect batch WITH its identity piece (<bugs_root>/BATCH-<UTCday>/
#      01-diagnosis.md carrying at least one `## BUG-` anchor) — an empty
#      directory is not a batch (independent review F2); full anchor
#      completeness stays with G8 / the existing group validators;
#   3. AGENT_GUARD_ALLOW_UNACCOUNTED=1 — same ladder as ALLOW_NO_SHIFT /
#      ALLOW_OVER_RED: the bypass prints a WARN line and appends a
#      GATE-E125BYPASS row to the friction ledger; the justification is owed
#      to 09「重要上下文」.
# SKIP_VERIFY judgment (DES-1958): this check NEVER consults
# AGENT_GUARD_SKIP_VERIFY — that env only ever waived the verification_command
# run (v3.28.0) and keeps meaning exactly that. session-gate idle passes the
# internal marker AGENT_GUARD_SKIP_VERIFY_CONTEXT=idle (parent-process
# injection only) purely as a stated contract that the unaccounted check must
# run regardless of any skip semantics; setting both variables by hand has NO
# bypass effect — the only bypass keys are the three exemptions above.
# v3.76.0 (CHG-100, REQ-1115~1116): 验证通道标量读取器——**唯一解析权威**（旧 sed
# 一次性解析已删，禁止回退成第二权威）。方言（越界一律 unparsable，fail-closed，
# 绝不猜）：双引号 "…"（含 \\ \" \n 反转义）；单引号 '…'（'' 转义）；裸标量
# （剥行尾 ` #` 注释与行尾空白）；块标量 | / >（含 - / + 裁剪、块内相对缩进保留、
# 折叠 > 用空行分段）。作用域：只认 `<sect>:` 段内、缩进等于该段首个子键缩进的
# `key:` —— 顶层、其它段内、其它键的块正文里的同名键一律 unparsable（显式，不
# 静默 absent："配了却没跑且无痕"正是要消灭的事故形态）。
# 输出协议（调用端唯一契约）：ok<TAB>值 / absent<TAB> / unparsable<TAB>细节
# 细节 ∈ value-invalid（空值/未闭合引号/非法块标量）| multiline（多行裸标量）
#        | misplaced（不在 <sect>: 段内或层级不对）
yml_dump_block() { # <fold> <chomp> <blk> — 块标量收尾（裁剪 + 折叠收口）
  local fold="$1" chomp="$2" val="$3"
  if [[ "$fold" == 1 ]]; then
    while [[ "$val" == *" " ]]; do val="${val% }"; done
    case "$chomp" in '-'*) : ;; *) val="$val"$'\n' ;; esac
  fi
  case "$chomp" in
    '-') while [[ "$val" == *$'\n' ]]; do val="${val%$'\n'}"; done ;;
    '+') : ;;
    *)   while [[ "$val" == *$'\n'$'\n' ]]; do val="${val%$'\n'}"; done ;;
  esac
  [[ -n "$val" ]] || { printf 'unparsable\tvalue-invalid\n'; return 0; }
  printf 'ok\t%s\n' "$val"
}
yml_scalar() { # <file> <key> [section=ci]
  local f="$1" key="$2" sect="${3:-ci}"
  local _l _r _ind _ki=-1 _st=seek _val _fold=0 _chomp=keep _blk="" _prevblank=0
  local _i _c _n _closed _top="" _sect_ind=-1 _ans=-1 _bi=-1 _misplaced=0
  local _hk _rest _isblk
  [[ -f "$f" ]] || { printf 'absent\t\n'; return 0; }
  while IFS= read -r _l || [[ -n "$_l" ]]; do
    _l="${_l//$'\r'/}"
    _ind=0
    while [[ "${_l:_ind:1}" == " " || "${_l:_ind:1}" == $'\t' ]]; do _ind=$((_ind+1)); done
    _r="${_l:_ind}"
    case "$_st" in
      block)
        # 我们的键的块正文：空行保留；更浅的非空行 = 块结束 → 立即出值（首个命中
        # 即返回，不能因为后面还有同级键/别的段就把已收集的块丢掉，独立评审 F1）。
        if [[ -z "$_r" ]]; then
          if [[ "$_fold" == 1 ]]; then _prevblank=1; else _blk="$_blk"$'\n'; fi
          continue
        fi
        if (( _ind <= _ans )); then
          yml_dump_block "$_fold" "$_chomp" "$_blk"
          return 0
        fi
        (( _bi >= 0 )) || _bi=$_ind
        _r="${_l:_bi}"
        if [[ "$_fold" == 1 ]]; then
          if (( _prevblank == 1 )); then _blk="$_blk"$'\n'"$_r"; else
            [[ -n "$_blk" ]] && _blk="$_blk "
            _blk="$_blk$_r"
          fi
        else
          _blk="$_blk$_r"$'\n'
        fi
        _prevblank=0
        continue
        ;;
      skip)
        # 其它键的块正文：整段跳过（正文里的同名键不得被当成配置）。但正文里出现
        # **同名行**要 fail-closed（misplaced）：它"看起来配了"却永不被解析——正是
        # 本变更要消灭的形态（yml 注释是方言声明唯一权威载体，已声明这类形态
        # "一律 unparsable，不静默忽略"；独立评审 R1 复评收口）。
        [[ -z "$_r" ]] && continue
        if (( _ind > _ans )); then
          case "$_r" in "$key":*) _misplaced=1 ;; esac
          continue
        fi
        _st=seek
        ;;
      scalar)
        # 标量值的续行判定：更深缩进 = 多行裸标量（不支持）→ unparsable（不静默截断）。
        if [[ -n "$_r" ]] && (( _ind > _ki )); then
          printf 'unparsable\tmultiline\n'; return 0
        fi
        printf 'ok\t%s\n' "$_val"; return 0
        ;;
    esac
    [[ -n "$_r" ]] || continue
    case "$_r" in '#'*) continue ;; esac
    if (( _ind == 0 )); then
      # 顶层段：记录当前段名并重置段内子键缩进基准。顶层出现同名键 = 位置非法
      # （旧 sed 会匹配到并执行，新读取器必须显式 reject，不能静默 absent）。
      case "$_r" in *:*) _top="${_r%%:*}" ;; *) _top="" ;; esac
      [[ "$_top" == "$key" ]] && _misplaced=1
      _sect_ind=-1
      continue
    fi
    # 非空子行：拆出键名与值区。
    case "$_r" in
      *:*) _hk="${_r%%:*}" ;;
      *)   _hk="" ;;
    esac
    _rest="${_r#*:}"
    while [[ "$_rest" == " "* || "$_rest" == $'\t'* ]]; do _rest="${_rest:1}"; done
    _isblk=0
    case "$_rest" in
      '|'*|'>'*)
        _n="${_rest:1}"
        case "$_n" in [-+]*) _n="${_n:1}" ;; esac
        while [[ "$_n" == " "* || "$_n" == $'\t'* ]]; do _n="${_n:1}"; done
        [[ -z "$_n" || "$_n" == "#"* ]] && _isblk=1
        ;;
    esac
    if [[ "$_hk" != "$key" ]]; then
      # 段内第一个子键定义缩进基准（`ci: sub:` 之后的更深同名键因此落 misplaced，
      # 而不是被当成真配置——独立评审 F6② 同族）。
      [[ "$_top" == "$sect" ]] && (( _sect_ind < 0 )) && _sect_ind=$_ind
      (( _isblk == 1 )) && { _ans=$_ind; _st=skip; }
      continue
    fi
    if [[ "$_top" == "$sect" ]] && (( _sect_ind < 0 )); then _sect_ind=$_ind; fi
    if [[ "$_top" != "$sect" || "$_ind" != "$_sect_ind" ]]; then _misplaced=1; continue; fi
    _ki=$_ind
    if (( _isblk == 1 )); then
      _ans=$_ind; _bi=-1; _blk=""; _prevblank=0; _st=block
      case "$_rest" in '|'*) _fold=0 ;; *) _fold=1 ;; esac
      _n="${_rest:1}"
      case "$_n" in [-+]*) _chomp="${_n:0:1}" ;; *) _chomp=keep ;; esac
      continue
    fi
    if [[ -z "$_rest" || "$_rest" == "#"* ]]; then printf 'unparsable\tvalue-invalid\n'; return 0; fi
    # `|` / `>` 是保留指示符：不是合法块标量开头就不能当裸标量（`|x` 曾静默成命令）。
    case "$_rest" in '|'*|'>'*) printf 'unparsable\tvalue-invalid\n'; return 0 ;; esac
    case "$_rest" in
      '"'*)
        _val=""; _i=1; _closed=0
        while (( _i < ${#_rest} )); do
          _c="${_rest:_i:1}"
          if [[ "$_c" == '\' ]]; then
            _n="${_rest:_i+1:1}"
            case "$_n" in
              '"') _val="$_val\"" ;;
              '\') _val="$_val\\" ;;
              'n') _val="$_val"$'\n' ;;
              '') _closed=-1; break ;;
              *) _val="$_val\\$_n" ;;
            esac
            _i=$((_i+2))
          elif [[ "$_c" == '"' ]]; then
            _closed=1; _i=$((_i+1)); break
          else
            _val="$_val$_c"; _i=$((_i+1))
          fi
        done
        (( _closed == 1 )) || { printf 'unparsable\tvalue-invalid\n'; return 0; }
        _rest="${_rest:_i}"
        while [[ "$_rest" == " "* || "$_rest" == $'\t'* ]]; do _rest="${_rest:1}"; done
        [[ -z "$_rest" || "$_rest" == "#"* ]] || { printf 'unparsable\tvalue-invalid\n'; return 0; }
        [[ -n "$_val" ]] || { printf 'unparsable\tvalue-invalid\n'; return 0; }
        _st=scalar; continue ;;
      "'"*)
        _val=""; _i=1; _closed=0
        while (( _i < ${#_rest} )); do
          _c="${_rest:_i:1}"
          if [[ "$_c" == "'" ]]; then
            if [[ "${_rest:_i+1:1}" == "'" ]]; then _val="$_val'"; _i=$((_i+2)); continue; fi
            _closed=1; _i=$((_i+1)); break
          fi
          _val="$_val$_c"; _i=$((_i+1))
        done
        (( _closed == 1 )) || { printf 'unparsable\tvalue-invalid\n'; return 0; }
        _rest="${_rest:_i}"
        while [[ "$_rest" == " "* || "$_rest" == $'\t'* ]]; do _rest="${_rest:1}"; done
        [[ -z "$_rest" || "$_rest" == "#"* ]] || { printf 'unparsable\tvalue-invalid\n'; return 0; }
        [[ -n "$_val" ]] || { printf 'unparsable\tvalue-invalid\n'; return 0; }
        _st=scalar; continue ;;
      *)
        _val="$_rest"
        case "$_val" in *[[:space:]]#*) _val="${_val%%[[:space:]]#*}" ;; esac
        while [[ "$_val" == *" " ]]; do _val="${_val% }"; done
        while [[ "$_val" == *$'\t' ]]; do _val="${_val%$'\t'}"; done
        [[ -n "$_val" ]] || { printf 'unparsable\tvalue-invalid\n'; return 0; }
        _st=scalar; continue ;;
    esac
  done < "$f"
  if [[ "$_st" == block ]]; then yml_dump_block "$_fold" "$_chomp" "$_blk"; return 0; fi
  if [[ "$_st" == scalar ]]; then printf 'ok\t%s\n' "$_val"; return 0; fi
  (( _misplaced == 1 )) && { printf 'unparsable\tmisplaced\n'; return 0; }
  printf 'absent\t\n'
}
channel_fingerprint() {
  local y="none"
  if [[ -f "$repo_root/.agent-governance.yml" ]]; then
    y=$(sha256_file "$repo_root/.agent-governance.yml" 2>/dev/null) || y=""
    [[ -n "$y" ]] || y="unhashed"
    y="${y:0:12}"
  fi
  printf '%s/%s/yml:%s' "${BASH_VERSION%%(*}" "$(uname -sm 2>/dev/null | tr -d '\n')" "$y"
}
# 换行**折叠为空格**（不是删除——独立评审 F10：删掉会把多行命令粘成
# `bash a.shbash b.sh`，与真实执行值不符）。
write_verify_channel() { # <state> <source> <command> <exit_code-json> <reason>
  local st="$1" src="$2" cmd="$3" ec="$4" reason="$5" out
  out="$repo_root/.agent-state/verify-channel.json"
  mkdir -p "$repo_root/.agent-state" 2>/dev/null || return 0
  printf '{"state":"%s","source":"%s","command":"%s","exit_code":%s,"reason":"%s","env_fingerprint":"%s","generated_at":"%s","head":"%s"}\n' \
    "$(json_escape "$st")" "$(json_escape "$src")" "$(json_escape "$cmd")" "$ec" \
    "$(json_escape "$reason")" "$(json_escape "$(channel_fingerprint)")" \
    "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    "$(json_escape "$(git -C "$repo_root" rev-parse --short HEAD 2>/dev/null || echo '')")" \
    > "$out" 2>/dev/null \
    || echo "agent-gate: note — 无法写 ${out}（fail-open，不阻断交付）" >&2
  return 0
}
append_verify_evidence() { # <line>（单行；调用端负责折叠换行）
  local line="$1" af id dir f ref tmp
  af=$(git rev-parse --git-path agent-governance/active-change 2>/dev/null || true)
  [[ -n "$af" && -s "$af" ]] || return 0
  id=$(tr -d '[:space:]' < "$af" 2>/dev/null || true)
  [[ -n "$id" ]] || return 0
  dir=$(change_dir "$id" 2>/dev/null || true)
  [[ -n "$dir" && -d "$dir" ]] || return 0
  f=$(dp "$dir" 05-test-results.md)
  [[ -s "$f" ]] || return 0
  ref="$f.time-ref"; tmp="$f.tmp.$$"
  cp -p "$f" "$ref" 2>/dev/null || ref=""
  grep -v -e '- 通道自检证据：' -e '- 通道未验证（' "$f" > "$tmp" 2>/dev/null || cp "$f" "$tmp" 2>/dev/null || return 0
  printf '%s\n' "$line" >> "$tmp" 2>/dev/null || { rm -f "$tmp" "$ref"; return 0; }
  [[ -n "$ref" ]] && touch -r "$ref" "$tmp" 2>/dev/null
  mv "$tmp" "$f" 2>/dev/null || { rm -f "$tmp" "$ref"; return 0; }
  [[ -n "$ref" ]] && rm -f "$ref"
  return 0
}
cl_json() { # <file> <key> — flat-JSON string/number field, empty when absent
  sed -n "s/.*\"$2\":[[:space:]]*\"\{0,1\}\([^\",}]*\)\"\{0,1\}.*/\1/p" "$1" 2>/dev/null | head -1 || true
}
record_cost_line() { # <change-id> [verdict]
  local id="$1" verdict="${2:-ok}" d f stats prof started marker ts
  local stage tin tout chars wall calls src wmin dev
  d=$(change_dir "$id")
  [[ -d "$d" ]] || { echo "agent-gate: cost line skipped — no change dir for $id" >&2; return 0; }
  f=$(dp "$d" 09-changelog.md)
  [[ -s "$f" ]] || { echo "agent-gate: cost line skipped — $f missing (write 09 first)" >&2; return 0; }
  stats="$repo_root/.agent-state/session-tool-stats.json"
  prof="$repo_root/.agent-state/model-profile.json"
  [[ -s "$stats" ]] || { echo "agent-gate: cost line skipped — no $stats (session-gate start/count not wired)" >&2; return 0; }
  started=""
  [[ -s "$repo_root/.agent-state/session-started.json" ]] \
    && started=$(sed -n 's/.*"started_at":"\([^"]*\)".*/\1/p' "$repo_root/.agent-state/session-started.json" | head -1 || true)
  marker="$repo_root/.agent-state/cost-line.json"
  if [[ -n "$started" ]]; then
    if [[ -s "$marker" ]] \
       && grep -qF "\"change\":\"$id\"" "$marker" 2>/dev/null \
       && grep -qF "\"session\":\"$started\"" "$marker" 2>/dev/null; then
      echo "agent-gate: cost line already recorded for $id in this session (P0-15)"
      return 0
    fi
  else
    # No session-start marker (hook-less/legacy repos): fall back to one line
    # per change — better than appending on every stop (review CHG-123 #8).
    if [[ -s "$marker" ]] && grep -qF "\"change\":\"$id\"" "$marker" 2>/dev/null; then
      echo "agent-gate: cost line already recorded for $id (no session marker; one per change) — P0-15"
      return 0
    fi
    started="unknown-session"
  fi
  ts=$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || echo unknown)
  stage=$(cl_json "$stats" stage); [[ -n "$stage" ]] || stage="delivery"
  tin=$(cl_json "$stats" tokens_in); [[ -n "$tin" ]] || tin=0
  tout=$(cl_json "$stats" tokens_out); [[ -n "$tout" ]] || tout=0
  chars=$(cl_json "$stats" context_chars); [[ -n "$chars" ]] || chars=0
  wall=$(cl_json "$stats" wall_s); [[ -n "$wall" ]] || wall=0
  calls=$(cl_json "$stats" total); [[ -n "$calls" ]] || calls=0
  src=$(cl_json "$stats" exec_source); [[ -n "$src" ]] || { src=$(cl_json "$prof" source); [[ -n "$src" ]] || src="unavailable"; }
  wmin=$(( wall / 60 ))
  dev="n/a（基线缺失见 05）"
  local tok_show
  # v3.91.2: never print 0/0 as if it were a measurement.
  if [[ "$src" == "unavailable" ]]; then tok_show="不可测"; else tok_show="${tin}/${tout}"; fi
  {
    printf '\n#### 本次执行成本（P0-15，v3.90.2）\n\n'
    printf -- '- %s | stage=%s | wall_min=%s | tokens_in/out=%s（%s） | tool_calls=%s | 预算偏差=%s | verdict=%s\n' \
      "$id" "$stage" "$wmin" "$tok_show" "$src" "$calls" "$dev" "$verdict"
  } >> "$f" 2>/dev/null \
    || { echo "agent-gate: WARN — cannot append cost line to $f (P0-15)" >&2; return 0; }
  printf '{"change":"%s","session":"%s","recorded_at":"%s"}\n' "$id" "$started" "$ts" > "$marker" 2>/dev/null || true
  echo "agent-gate: cost line recorded in $f (P0-15: wall ${wmin}min, tokens ${tin}/${tout} $src, calls ${calls})"
}
djson_arr() { # one argument per element -> JSON string array
  local it first=1
  printf '['
  for it in ${1+"$@"}; do
    [[ $first -eq 1 ]] || printf ','
    printf '"%s"' "$(json_escape "$it")"
    first=0
  done
  printf ']'
}
# Cold handlers review_models_cmd, dispatch_*, baseline_* live in lib-gate-cold.sh (ITEM-45).
plan_enabled() { [[ "${AGENT_GUARD_ADAPT:-1}" != "0" ]]; }
tc_section_exists() { # <section-id>
  local sec="$1"
  [[ -n "$sec" && "$sec" != "-" ]] || return 1
  tc_sections_load
  case " $TC_SEC_SET " in *" $sec "*) return 0 ;; esac
  return 1
}
TC_SEC_SET=""
TC_SEC_LOADED=""
tc_sections_load() {
  [[ -z "$TC_SEC_LOADED" ]] || return 0
  TC_SEC_LOADED=1
  local f="$repo_root/tests/run-tests.sh" ids=""
  [[ -f "$f" ]] || return 0
  ids=$(sed -n 's/^SECTIONS=(\(.*\))/\1/p' "$f" 2>/dev/null | head -1 || true)
  ids="$ids $(grep -oE '^section_[A-Za-z0-9_]+\(\)' "$f" 2>/dev/null \
    | sed 's/^section_//;s/()$//' | tr '\n' ' ' || true)"
  TC_SEC_SET=$(printf '%s' "$ids" | tr -s '[:space:]' ' ')
}
tc_emit() { # <rows-file> <tc> <source> <section|-> <file|->
  local rows="$1" tc="$2" src="$3" sec="$4" fil="$5" sok="-" fok="-"
  [[ -n "$sec" ]] || sec="-"
  [[ -n "$fil" ]] || fil="-"
  if [[ "$sec" != "-" ]]; then
    tc_section_exists "$sec" && sok="ok" || sok="missing"
  fi
  if [[ "$fil" != "-" ]]; then
    [[ -f "$repo_root/$fil" ]] && fok="ok" || fok="missing"
  fi
  printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$tc" "$src" "$sec" "$sok" "$fil" "$fok" >> "$rows"
}
tc_index_scan() { # <change-dir> -> sets TC_INDEX_OUT / TC_INDEX_OK / TC_INDEX_TOTAL / TC_INDEX_DANGLING
  local d="$1" f04 f15; f04=$(dp "$1" 04-test-scripts.md); f15=$(dp "$1" 01.5-rtvm-matrix.md)
  local raw agg line spec secs fil method tc s f files fp
  raw=$(mktemp 2>/dev/null) || { TC_INDEX_TOTAL=0; TC_INDEX_OK=0; TC_INDEX_DANGLING=""; return 0; }
  agg=$(mktemp 2>/dev/null) || { rm -f "$raw"; TC_INDEX_TOTAL=0; TC_INDEX_OK=0; TC_INDEX_DANGLING=""; return 0; }
  local secset fileset tc_awk
  tc_sections_load
  secset=" $TC_SEC_SET "
  fileset=" $( cd "$repo_root" 2>/dev/null && find tests scripts -type f 2>/dev/null | tr '\n' ' ' ) "
  tc_awk='
function trim(s) { gsub(/^[[:space:]]+|[[:space:]]+$/, "", s); return s }
function emit(tc,  n, i, a, b, sok, fok) {
  n = split(ROWSEC, a, " ")
  for (i = 1; i <= n; i++) {
    if (a[i] == "") continue
    sok = (index(secset, " " a[i] " ") > 0) ? "ok" : "missing"
    print tc "\t" SRC "\t" a[i] "\t" sok "\t-\t-" >> out
  }
  n = split(ROWFIL, b, " ")
  for (i = 1; i <= n; i++) {
    if (b[i] == "") continue
    fok = (index(fileset, " " b[i] " ") > 0) ? "ok" : "missing"
    print tc "\t" SRC "\t-\t-\t" b[i] "\t" fok >> out
  }
  if (ROWSEC == "" && ROWFIL == "") {
    if (mode == "04" && ROWMETHOD != "" && ROWMETHOD != "-") print tc "\tmanual\t-\t-\t-\t-" >> out
    else print tc "\t" SRC "\t-\t-\t-\t-" >> out
  }
}
function scan(line,  tmp, tok) {
  ROWSEC = ""; ROWFIL = ""; ROWMETHOD = ""
  tmp = line
  while (match(tmp, /T[0-9]+[a-z]?/)) {
    tok = substr(tmp, RSTART, RLENGTH)
    if (index(" " ROWSEC " ", " " tok " ") == 0) ROWSEC = ROWSEC (ROWSEC == "" ? "" : " ") tok
    tmp = substr(tmp, RSTART + RLENGTH)
  }
  tmp = line
  while (match(tmp, /(tests|scripts)\/[A-Za-z0-9._\/-]+\.(sh|py|js|ts|java|go|rb)/)) {
    tok = substr(tmp, RSTART, RLENGTH)
    if (index(" " ROWFIL " ", " " tok " ") == 0) ROWFIL = ROWFIL (ROWFIL == "" ? "" : " ") tok
    tmp = substr(tmp, RSTART + RLENGTH)
  }
  if (mode == "04") ROWMETHOD = trim($5)
}
function expand(spec,  p, a, b, i) {
  p = index(spec, "~")
  if (p == 0) { emit(spec); return }
  a = substr(spec, 1, p - 1); b = substr(spec, p + 1)
  sub(/^TC-/, "", a); sub(/^T/, "", a)
  sub(/^TC-/, "", b); sub(/^T/, "", b)
  if (a !~ /^[0-9]+$/ || b !~ /^[0-9]+$/ || b + 0 < a + 0) { emit(spec); return }
  for (i = a + 0; i <= b + 0; i++) emit("TC-" i)
}
BEGIN { SRC = (mode == "04" ? "04" : "01.5") }
{
  if (mode == "04") {
    if ($0 !~ /^\|[[:space:]]*TC-[0-9]/) next
    if (!match($0, /TC-[0-9]+(~(TC-)?[0-9]+)?/)) next
    spec = substr($0, RSTART, RLENGTH)
    scan($0)
    expand(spec)
  } else {
    if ($0 !~ /TC-[0-9]+/) next
    scan($0)
    tmp = $0; seentc = ""
    while (match(tmp, /TC-[0-9]+/)) {
      tok = substr(tmp, RSTART, RLENGTH)
      if (index(" " seentc " ", " " tok " ") == 0) { seentc = seentc (seentc == "" ? "" : " ") tok; emit(tok) }
      tmp = substr(tmp, RSTART + RLENGTH)
    }
  }
}'
  # S1: 04 matrix rows (TC id + landing section/file)
  [[ -s "$f04" ]] && awk -F'|' -v mode=04 -v secset="$secset" -v fileset="$fileset" -v out="$raw" "$tc_awk" "$f04" || true
  # S2: test scripts referenced by 04/01.5 that declare TC ids themselves
  files=$( { grep -oE '(tests|scripts)/[A-Za-z0-9._/-]+\.(sh|py|js|ts|java|go|rb)' "$f04" "$f15" 2>/dev/null || true; } \
    | sed -E 's/^[^:]+://' | sort -u)
  for fp in $files; do
    [[ -f "$repo_root/$fp" ]] || continue
    grep -oE 'TC-[0-9]+' "$repo_root/$fp" 2>/dev/null | sort -u | while IFS= read -r tc; do
      tc_emit "$raw" "$tc" script "-" "$fp"
    done
  done
  # S3: RTVM matrix declares TC rows even when 04 has not caught up yet
  [[ -s "$f15" ]] && awk -F'|' -v mode=15 -v secset="$secset" -v fileset="$fileset" -v out="$raw" "$tc_awk" "$f15" || true
  awk -F'\t' '
    {
      tc=$1; src=$2; sec=$3; sok=$4; fil=$5; fok=$6
      if (!(tc in seen)) { seen[tc]=1; order[++n]=tc }
      srcs[tc]=srcs[tc] (srcs[tc]?" ":"") src
      if (sok=="ok" && sec!="-" && bestsec[tc]=="") bestsec[tc]=sec
      if (fok=="ok" && fil!="-" && bestfil[tc]=="") bestfil[tc]=fil
      if (src=="manual") ok[tc]=1
      if ((sec!="-" && sok=="ok") || (fil!="-" && fok=="ok")) ok[tc]=1
      if ((sec!="-" && sok!="ok") || (fil!="-" && fok!="ok")) dang[tc]=1
    }
    END {
      print "tc\tsource\tsection\tfile\tstatus"
      for (i=1; i<=n; i++) {
        tc=order[i]
        st=(ok[tc]?"ok":(dang[tc]?"dangling":"unresolved"))
        print tc "\t" srcs[tc] "\t" (bestsec[tc]?bestsec[tc]:"-") "\t" (bestfil[tc]?bestfil[tc]:"-") "\t" st
      }
    }' "$raw" > "$agg"
  TC_INDEX_OUT="$agg"
  TC_INDEX_TOTAL=$(awk -F'\t' 'NR>1 {n++} END{print n+0}' "$agg")
  TC_INDEX_OK=$(awk -F'\t' 'NR>1 && $5=="ok" {n++} END{print n+0}' "$agg")
  TC_INDEX_DANGLING=$(awk -F'\t' 'NR>1 && $5=="dangling" {print $1}' "$agg" | tr '\n' ',' | sed 's/,$//')
  rm -f "$raw"
}
tc_index_rate() { # total ok -> integer percent (0 when nothing declared)
  local total="$1" ok="$2"
  [[ "$total" -gt 0 ]] || { printf '0'; return 0; }
  printf '%s' $(( ok * 100 / total ))
}
tc_index_build() { # <id> [--write]
  local id="$1" write="${2:-}" d dest
  d=$(change_dir "$id")
  tc_index_scan "$d"
  dest="$repo_root/tests/tc-index.tsv"
  echo "tc-index: resolved=${TC_INDEX_OK}/${TC_INDEX_TOTAL} rate=$(tc_index_rate "$TC_INDEX_TOTAL" "$TC_INDEX_OK")% dangling=${TC_INDEX_DANGLING:-none}"
  if [[ "$write" == "--write" ]]; then
    mkdir -p "$repo_root/tests" 2>/dev/null || true
    cat "$TC_INDEX_OUT" > "$dest" 2>/dev/null \
      && echo "tc-index: wrote $dest" \
      || echo "agent-gate: WARN — could not write $dest (P1-2)" >&2
  fi
  cat "$TC_INDEX_OUT"
  rm -f "$TC_INDEX_OUT" 2>/dev/null || true
}
plan_changed_csv() { # staged+unstaged+untracked, governance-face only, CSV for run-tests
  # v3.91.2: `diff HEAD` already contains staged content, so `diff --cached` was
  # a redundant third git spawn on the <=1 s plan path.
  { git -C "$repo_root" -c core.quotepath=false diff --name-only HEAD 2>/dev/null || true
    git -C "$repo_root" -c core.quotepath=false ls-files --others --exclude-standard 2>/dev/null || true
  } | sort -u | tr '\n' ',' | sed 's/,$//'
}
plan_sections() { # [changed-csv] — single source: the runner's own -T auto resolver
  local out changed="${1:-}"
  [[ -n "$changed" ]] || changed=$(plan_changed_csv)
  out=$(AGENT_GUARD_SUITE_AUTO_RESOLVE_ONLY=1 AGENT_GUARD_SUITE_AUTO_DIFF="$changed" \
    bash "$repo_root/tests/run-tests.sh" -T auto 2>/dev/null \
    | sed -n 's/^auto-resolve-only:[[:space:]]*//p' | tail -1 || true)
  case "$out" in NONE) printf '' ;; *) printf '%s' "$out" ;; esac
}
plan_run_cost() { # whole-run p50 from FULL runs only (kind=run-full); empty when absent
  local lg="$repo_root/.agent-state/cost-ledger.tsv" vals
  [[ -s "$lg" ]] || return 0
  vals=$(awk -F'\t' '$2=="run-full" && $5 ~ /^[0-9]+$/ {print $5}' "$lg" | tail -5 | sort -n)
  [[ -n "$vals" ]] || return 0
  printf '%s' "$(printf '%s\n' "$vals" | awk '{a[NR]=$1} END{print a[int((NR+1)/2)]}')"
}
# v3.91.2 (CHG-127 self-audit): every section cost used to cost one `awk` spawn
# (12 sections ≈ 0.39 s of the <=1 s budget). One pass now yields "sec=cost;…".
plan_section_costs() { # -> "<节>=<成本>;…" (empty when the ledger is absent)
  local lg="$repo_root/.agent-state/cost-ledger.tsv"
  [[ -s "$lg" ]] || return 0
  awk -F'\t' '
    $2=="sec" && $5 ~ /^[0-9]+$/ { vals[$3]=vals[$3] " " $5 }
    END {
      for (s in vals) {
        n=split(vals[s], a, " "); st=(n>5?n-4:1); m=0
        for (i=st; i<=n; i++) b[++m]=a[i]+0
        for (i=1; i<=m; i++) for (j=i+1; j<=m; j++) if (b[j]<b[i]) { t=b[i]; b[i]=b[j]; b[j]=t }
        printf "%s=%d;", s, b[int((m+1)/2)]
      }
    }' "$lg" 2>/dev/null || true
}
plan_cost_lookup() { # <map> <section> -> cost, empty when not in the map
  local IFS=';' e
  for e in $1; do
    [[ "${e%%=*}" == "$2" ]] && { printf '%s' "${e#*=}"; return 0; }
  done
  return 0
}
plan_section_value() { # <section> -> TC count from tests/tc-index.tsv (empty = unknown)
  local f="$repo_root/tests/tc-index.tsv"
  [[ -s "$f" ]] || return 0
  awk -F'\t' -v s="$1" 'NR>1 && $3==s {n++} END{print n+0}' "$f" 2>/dev/null
}
plan_wasted_sections() { # -> csv of sections whose last 3 ledger rows are all `wasted` (G6)
  # v3.91.1 (CHG-127 self-audit): one awk pass instead of one awk per candidate
  # section (8 sections ≈ 0.22 s of the 1 s plan budget).
  local lg="$repo_root/.agent-state/cost-ledger.tsv"
  [[ -s "$lg" ]] || return 0
  awk -F'\t' '
    $2=="sec" && NF>=11 {
      id=$3
      if (!(id in seen)) { seen[id]=1; order[++n]=id }
      hist[id]=hist[id] "|" $11
    }
    END {
      out=""
      for (i=1;i<=n;i++) {
        id=order[i]; m=split(hist[id], a, "|"); k=0; w=0
        for (j=m; j>=2 && k<3; j--) { k++; if (a[j]=="wasted") w++ }
        if (k==3 && w==3) out=out (out?",":"") id
      }
      print out
    }' "$lg" 2>/dev/null || true
}
plan_resolution_rate() { # <change-dir> — tc=<resolved>/<declared> over the three-source union
  local d="$1" unp=""
  tc_index_scan "$d"
  unp=$(awk -F'\t' 'NR>1 && $5=="unresolved" {print $1}' "$TC_INDEX_OUT" | tr '\n' ',' | sed 's/,$//')
  printf 'tc=%s/%s%s' "$TC_INDEX_OK" "$TC_INDEX_TOTAL" "${unp:+ unresolved:${unp}}"
  rm -f "$TC_INDEX_OUT" 2>/dev/null || true
}
json_arr() { # csv -> ["a","b"] (empty -> [])
  local csv="$1" out="" x
  for x in $(printf '%s' "$csv" | tr ',' ' '); do
    [[ -n "$x" ]] || continue
    out="${out}${out:+,}\"$x\""
  done
  printf '[%s]' "$out"
}
plan_judges_json() { # <change-dir> [changed-csv] -> JSON fragment (no outer braces)
  local d="$1" changed="${2:-}" risk pcode=0 psize="" diffn=0 cp
  local art rev stg mas jsrc="engine" jrev="" jbasis="" aib air
  local ctype path skipped depth cond must masters_fill masters_na rroles="code,test"
  local floor_tok filt sk tok hr gov="" yml="" _v5map _v5beg uni _ud
  aib="${AGENT_GUARD_PLAN_AI_BASIS:-}"; air="${AGENT_GUARD_PLAN_AI_REVIEWER:-}"
  # v3.91.2 (CHG-127 self-audit): one read each instead of three sed|head pipes
  # (each pipe ≈13 ms; the <=1 s plan budget cannot afford six of them).
  [[ -s "$d/00-governance.json" ]] && gov=$(<"$d/00-governance.json") || true
  [[ -s "$repo_root/.agent-governance.yml" ]] && yml=$(<"$repo_root/.agent-governance.yml") || true
  risk=""
  [[ "$gov" =~ \"risk_level\"[[:space:]]*:[[:space:]]*\"(L[0-3])\" ]] && risk="${BASH_REMATCH[1]}" || true
  [[ "$risk" =~ ^L[0-3]$ ]] || risk="L1"
  [[ -n "$changed" ]] || changed=$(plan_changed_csv)
  for cp in $(printf '%s' "$changed" | tr ',' '\n'); do
    [[ -n "$cp" ]] || continue
    diffn=$(( diffn + 1 ))
    is_code_path "$cp" && { pcode=1; break; }
  done
  [[ "$yml" =~ (^|[[:space:]])size:[[:space:]]*([^[:space:]#]*) ]] && psize="${BASH_REMATCH[2]}" || true
  case "$risk:$pcode" in
    L0:0|L1:0)
      art="00-intent.md,00-governance.json,05-test-results.md,09-changelog.md"
      rev="min=1;independent=true"
      stg="staged,stop"
      mas="P10"
      ;;
    L3:*)
      art="00-intent.md,00-governance.json,00.5-communication.md,01-spec.md,01.5-rtvm-matrix.md,02-code-impact-analysis.md,03-modification-plan.md,03.5-tasks.md,04-test-scripts.md,04.5-coding-record.md,05-test-results.md,06-bugs.md,06.5-bug-tasks.md,07-review-report.md,09-changelog.md"
      rev="min=2;independent=true;cross_model=true"
      stg="spec,design,testplan,implement,test,review,staged,stop"
      mas="P00,P01,P02,P03,P04,P05,P06,P07,P08,P09,P10,P11,P12"
      ;;
    *)
      art="00-intent.md,00-governance.json,00.5-communication.md,01-spec.md,01.5-rtvm-matrix.md,02-code-impact-analysis.md,03-modification-plan.md,03.5-tasks.md,04-test-scripts.md,04.5-coding-record.md,05-test-results.md,07-review-report.md,09-changelog.md"
      rev="min=2;independent=true"
      stg="spec,design,testplan,staged,stop"
      mas="P01,P06,P09,P10,P11"
      ;;
  esac
  # v3.91.0 (CHG-127, G13): change.type routing (structural table from §5.4,
  # not business keywords). Unknown type falls back to `feature` (full 8).
  ctype=""
  [[ "$gov" =~ \"change_type\"[[:space:]]*:[[:space:]]*\"([a-z_-]*)\" ]] && ctype="${BASH_REMATCH[1]}" || true
  [[ -n "$ctype" ]] || ctype="feature"
  case "$ctype" in
    fix)       path="intent,diagnosis,testplan,code,test,review,delivery"; skipped="spec,design" ;;
    hotfix)    path="intent,code,test,delivery"; skipped="spec,design,testplan,review" ;;
    refactor)  path="design,code,test,review,delivery"; skipped="intent,spec" ;;
    docs)      path="code,review,delivery"; skipped="intent,spec,design,testplan,test" ;;
    config)    path="design,code,test,review,delivery"; skipped="intent,spec" ;;
    deps)      path="design,code,test,review,delivery"; skipped="intent,spec" ;;
    migration) path="design,testplan,code,test,review,delivery"; skipped="intent,spec" ;;
    security)  path="intent,spec,design,testplan,code,test,review,delivery,disclosure"; skipped="" ;;
    *)         path="intent,spec,design,testplan,code,test,review,delivery"; skipped="" ;;
  esac
  case "$risk:$pcode" in
    L0:0|L1:0) floor_tok="intent,test,delivery" ;;
    *)         floor_tok="intent,spec,design,testplan,code,test,review,delivery" ;;
  esac
  filt=""; sk=""
  for tok in $(printf '%s' "$path" | tr ',' ' '); do
    case "$tok" in
      intent|spec|design|testplan|code|test|review|delivery)
        case ",$floor_tok," in
          *",$tok,"*) filt="${filt}${filt:+,}$tok" ;;
          *) sk="${sk}${sk:+,}$tok" ;;
        esac ;;
      *) filt="${filt}${filt:+,}$tok" ;;
    esac
  done
  path="$filt"
  skipped="${skipped}${skipped:+${sk:+,}}$sk"
  stg="$path"
  # depth: only "how deep", never "whether" (universe stays 15).
  case "$risk" in
    L0|L1) depth='{"00-intent":"standard","00-governance.json":"standard","00.5-communication":"one-line","01-spec":"standard","01.5-rtvm-matrix":"chain","02-code-impact-analysis":"standard","03-modification-plan":"standard","03.5-tasks":"pointer-only","04-test-scripts":"standard","04.5-coding-record":"standard","05-test-results":"standard","06-delivery-summary":"section-declared","06.5-deployment-config":"section-declared","07-review-report":"standard","09-changelog":"standard"}' ;;
    *)    depth='{"00-intent":"standard","00-governance.json":"standard","00.5-communication":"standard","01-spec":"standard","01.5-rtvm-matrix":"chain","02-code-impact-analysis":"standard","03-modification-plan":"standard","03.5-tasks":"standard","04-test-scripts":"standard","04.5-coding-record":"standard","05-test-results":"standard","06-delivery-summary":"standard","06.5-deployment-config":"section-declared","07-review-report":"standard","09-changelog":"standard"}' ;;
  esac
  if is_v5_core_layout "$d"; then
    _v5map='00-intent.md|00.5-communication.md|01-spec.md|01.5-rtvm-matrix.md=01-brief.md;02-code-impact-analysis.md|03-modification-plan.md|03.5-tasks.md=02-design.md;04-test-scripts.md|04.5-coding-record.md|05-test-results.md=03-verify.md;07-review-report.md=04-review.md;06-bugs.md|06.5-bug-tasks.md|06-delivery-summary.md|06.5-deployment-config.md|09-changelog.md=05-delivery.md'
    _v5beg='BEGIN{n=split(m,g,";");for(i=1;i<=n;i++){split(g[i],p,"=");k=split(p[1],q,"|");t=p[2];ts=t;sub(/\.md$/,"",ts);for(j=1;j<=k;j++){r[q[j]]=t;st=q[j];sub(/\.md$/,"",st);r[st]=ts}}}'
    art=$(printf '%s' "$art" | tr ',' '\n' | awk -v m="$_v5map" "$_v5beg"'{t=($0 in r)?r[$0]:$0; if(!seen[t]++){o=(o==""?t:o","t)}} END{printf "%s",o}')
    depth=$(printf '%s' "$depth" | tr -d '{}' | tr ',' '\n' | awk -v m="$_v5map" "$_v5beg"'{split($0,kv,":");k=kv[1];gsub(/"/,"",k);t=(k in r)?r[k]:k; if(!seen[t]++){v=$0;sub(/^"[^"]*":/,"",v);o=(o==""?"":o",")"\""t"\":"v}} END{printf "{%s}",o}')
  fi
  cond='{"03.6-ui-spec":"not-applicable (ui_change=false)","handoff.md":"required (delivery shift)"}'
  must=""
  case ",$changed," in
    *"/agent-gate.sh,"*|*"/run-tests.sh,"*|*",.agent-governance.yml,"*) must="H7" ;;
  esac
  local hr_raw=""
  [[ "$gov" =~ \"hard_rules\"[[:space:]]*:[[:space:]]*\[([^]]*)\] ]] && hr_raw="${BASH_REMATCH[1]}" || true
  hr=$(printf '%s' "$hr_raw" | tr -d '" ' | tr ',' '\n' | grep -E '^H[0-9]+$' || true)
  for hr in $hr; do
    case ",$must," in *",$hr,"*) ;; *) must="${must}${must:+,}$hr" ;; esac
  done
  masters_fill="$mas"; masters_na=""
  for p in P00 P01 P02 P03 P04 P05 P06 P07 P08 P09 P10 P11 P12; do
    case ",$masters_fill," in *",$p,"*) ;; *) masters_na="${masters_na}${masters_na:+,}$p" ;; esac
  done
  jbasis="engine: risk=$risk; type=$ctype; code-change=$pcode; changed-files=$diffn; profile-size=${psize:-unknown}"
  if [[ -n "${AGENT_GUARD_PLAN_AI_ARTIFACTS:-}${AGENT_GUARD_PLAN_AI_STAGES:-}${AGENT_GUARD_PLAN_AI_MASTERS:-}${AGENT_GUARD_PLAN_AI_REVIEWS:-}" ]]; then
    if [[ ${#aib} -ge 20 ]] \
      && grep -Eq '^[^/]+ / [^/]+ / (task|ses)-[A-Za-z0-9._-]+$' <<< "$air"; then
      jsrc="ai"; jrev="$air"; jbasis="$aib"
      [[ -n "${AGENT_GUARD_PLAN_AI_ARTIFACTS:-}" ]] && art="$AGENT_GUARD_PLAN_AI_ARTIFACTS"
      [[ -n "${AGENT_GUARD_PLAN_AI_STAGES:-}" ]] && stg="$AGENT_GUARD_PLAN_AI_STAGES"
      [[ -n "${AGENT_GUARD_PLAN_AI_MASTERS:-}" ]] && mas="$AGENT_GUARD_PLAN_AI_MASTERS"
      [[ -n "${AGENT_GUARD_PLAN_AI_REVIEWS:-}" ]] && rev="$AGENT_GUARD_PLAN_AI_REVIEWS"
    else
      echo "agent-gate: WARN — plan AI override ignored: need AGENT_GUARD_PLAN_AI_BASIS >=20 chars and AGENT_GUARD_PLAN_AI_REVIEWER 'platform / model / task-|ses-…' (P2-1)" >&2
    fi
  fi
  art=$(printf '%s' "$art" | tr -d '\n\r"')
  rev=$(printf '%s' "$rev" | tr -d '\n\r"')
  stg=$(printf '%s' "$stg" | tr -d '\n\r"')
  mas=$(printf '%s' "$mas" | tr -d '\n\r"')
  jrev=$(printf '%s' "$jrev" | tr -d '\n\r"')
  jbasis=$(printf '%s' "$jbasis" | tr -d '\n\r"')
  case "$risk" in L2|L3) rroles="code,test,architecture,business" ;; esac
  uni=$(printf '%s' "$art" | tr ',' '\n' | sed -E 's/\.md$//' | grep -c . || true)
  _ud=$(printf '%s' "$depth" | tr ',' '\n' | sed -E 's/^[[:space:]]*\{?"([^"]*)":.*/\1/; s/\.md$//' | grep -c . || true)
  [[ "${_ud:-0}" -gt "${uni:-0}" ]] && uni="$_ud"
  printf '"artifact_list":"%s","artifacts":{"universe":%s,"depth":%s,"conditional":%s},"reviews":"%s","review_roles":%s,"stage_list":"%s","stages":{"path":%s,"skipped":%s},"masters":"%s","project_masters":{"rows":"P00..P12","fill":%s,"na":%s},"must":%s,"judges_source":"%s","judges_reviewer":"%s","judges_basis":"%s","tc_index":"tests/tc-index.tsv"' \
    "$art" "$uni" "$depth" "$cond" "$rev" "$(json_arr "$rroles")" "$stg" \
    "$(json_arr "$path")" "$(json_arr "$skipped")" "$mas" \
    "$(json_arr "$masters_fill")" "$(json_arr "$masters_na")" "$(json_arr "$must")" \
    "$jsrc" "$jrev" "$jbasis"
}
plan_diff_hash() { # -> sha256 hex (empty on failure)
  {
    git -C "$repo_root" -c core.quotepath=false diff HEAD 2>/dev/null || true
    git -C "$repo_root" -c core.quotepath=false ls-files --others --exclude-standard 2>/dev/null \
      | while IFS= read -r _p; do
          [[ -n "$_p" ]] || continue
          printf '?? %s %s\n' "$_p" "$(git -C "$repo_root" hash-object -- "$_p" 2>/dev/null || echo -)"
        done || true
  } | shasum -a 256 2>/dev/null | awk '{print $1}' || true
}
plan_json() { # <id> -> one-line decision JSON (no writes)
  local id="$1" d secs budget pred src per gap="" rate diffh now judges changed must_csv deferred="" ranked c
  local wasted_csv="" kept s2 v score costmap
  d=$(change_dir "$id")
  changed=$(plan_changed_csv)
  secs=$(plan_sections "$changed")
  # v3.91.0 (CHG-127, G6): a section that wasted the last 3 runs (asserts=0 rc=0)
  # leaves the recommendation — capability is kept, it is just no longer selected.
  if [[ -n "$secs" && "$secs" != "FULL" ]]; then
    wasted_csv=$(plan_wasted_sections)
    kept=""
    for s2 in $secs; do
      case ",$wasted_csv," in
        *",$s2,"*) ;;                                  # kept as capability, no longer recommended
        *) kept="${kept}${kept:+ }$s2" ;;
      esac
    done
    secs="$kept"
  fi
  budget="${AGENT_GUARD_BUDGET_CLOSE_S:-120}"
  [[ "$budget" =~ ^[0-9]+$ ]] || budget=120
  costmap=$(plan_section_costs)
  pred=0; src="prior"
  if [[ "$secs" == "FULL" ]]; then
    pred=$(plan_run_cost)
    if [[ -z "$pred" || "$pred" -lt 60 ]]; then pred=300; src="prior-full"; else src="ledger-full"; fi
  else
    local hit=0
    for per in $secs; do
      local c; c=$(plan_cost_lookup "$costmap" "$per")
      if [[ -n "$c" ]]; then pred=$(( pred + c )); hit=$(( hit + 1 )); else pred=$(( pred + 20 )); fi
    done
    if [[ "$hit" -eq 0 ]]; then src="prior"; elif [[ "$hit" -eq $(printf '%s\n' $secs | grep -c .) ]]; then src="ledger"; else src="mixed"; fi
  fi
  [[ -n "$secs" ]] && [[ "$src" != "prior" ]] || true
  [[ -n "$secs" ]] || src="no-map"
  # v3.91.6: resolution rate is informational; for a FULL decision it cannot
  # change the outcome, so the expensive three-source scan is skipped (N4 <=1 s).
  rate=""
  local judgment="engine" j_reviewer="" j_basis=""
  if [[ -n "${AGENT_GUARD_SUITE_AI_SECTIONS:-}" && -n "${AGENT_GUARD_SUITE_AI_BASIS:-}" \
        && -n "${AGENT_GUARD_SUITE_AI_REVIEWER:-}" ]]; then
    judgment="ai"
    j_reviewer=$(printf '%s' "$AGENT_GUARD_SUITE_AI_REVIEWER" | tr -d '\n\r"')
    j_basis=$(printf '%s' "$AGENT_GUARD_SUITE_AI_BASIS" | tr -d '\n\r"')
  fi
  # 2026-10-27 user ruling ("whether to run the full suite is the AI's call"):
  # when the AI judges the scope, its explicit section list IS the chosen set —
  # the engine stops second-guessing it with the resolver's FULL fallback or CAB.
  if [[ "$judgment" == "ai" ]]; then
    secs=$(printf '%s' "$AGENT_GUARD_SUITE_AI_SECTIONS" | tr ',' ' ' | tr -s ' ' | sed 's/^ //; s/ $//')
    pred=0; src="prior"; local _ai_hit=0 _ai_c
    for per in $secs; do
      _ai_c=$(plan_cost_lookup "$costmap" "$per")
      if [[ -n "$_ai_c" ]]; then pred=$(( pred + _ai_c )); _ai_hit=$(( _ai_hit + 1 )); else pred=$(( pred + 20 )); fi
    done
    if [[ "$_ai_hit" -eq 0 ]]; then src="prior"; elif [[ "$_ai_hit" -eq $(printf '%s\n' $secs | grep -c .) ]]; then src="ledger"; else src="mixed"; fi
  fi
  if [[ -n "$secs" ]]; then
    local dang=""
    if [[ -s "$(dp "$d" 04-test-scripts.md)" ]]; then
      dang=$(grep -oE 'tests/[A-Za-z0-9._/-]+\.sh' "$(dp "$d" 04-test-scripts.md)" 2>/dev/null | sort -u | while IFS= read -r _p; do
        [[ -f "$repo_root/$_p" ]] || printf '%s ' "$_p"
      done)
    fi
    [[ -z "$dang" ]] || gap='[{"id":"tc-dangling","why":"04 references missing script(s): '"${dang% }"'","substitute":"add the script or correct the 落点"}]'
  else
    gap='[{"id":"no-section-map","why":"no tracked governance-face change (docs-only or empty diff)","substitute":"run the full suite before release"}]'
  fi
  judges=$(plan_judges_json "$d" "$changed")
  # v3.91.0 (CHG-127, G2/G12): must-rules override the budget; when the budget
  # cannot hold every section, cheapest-first filling moves the rest to deferred.
  must_csv=$(printf '%s' "$judges" | sed -n 's/.*"must":\[\([^]]*\)\].*/\1/p' | tr -d '"' | tr ',' '\n' | grep -E '^H[0-9]+$' | tr '\n' ',' | sed 's/,$//' || true)
  if [[ -n "$must_csv" && "$secs" != "FULL" && "$judgment" != "ai" ]]; then
    secs="FULL"; pred=$(plan_run_cost); src="ledger-full"
    [[ -n "$pred" && "$pred" -ge 60 ]] || { pred=300; src="prior-full"; }
  fi
  if [[ "$judgment" != "ai" && "$secs" != "FULL" && -n "$secs" && "$pred" -gt "$budget" ]]; then
    ranked=$(for per in $secs; do
      c=$(plan_cost_lookup "$costmap" "$per"); [[ -n "$c" ]] || c=20
      v=$(plan_section_value "$per")
      awk -v c="$c" -v v="${v:--1}" -v p="$per" 'BEGIN{
        if (v < 0) printf "0 %d %s\n", c, p;
        else if (v == 0) printf "-1 %d %s\n", c, p;
        else printf "%.6f %d %s\n", v / c, c, p }'
    done | sort -k1,1nr -k2,2n)
    # If the TC index maps nothing to ANY candidate section, value is unknown for
    # all of them — treat it as unknown (0) instead of starving the whole run.
    if [[ -n "$ranked" ]] && ! grep -qv '^-1 ' <<< "$ranked"; then
      ranked=$(printf '%s\n' "$ranked" | sed 's/^-1 /0 /')
    fi
    secs=""; pred=0
    while read -r score c per; do
      [[ -n "$per" ]] || continue
      if [[ "$score" == "-1" ]]; then
        deferred="${deferred}${deferred:+,}{\"id\":\"$per\",\"cost_s\":$c,\"value\":0,\"why\":\"wasted: no TC coverage\"}"
      elif [[ "$pred" -eq 0 || $(( pred + c )) -le "$budget" ]]; then
        secs="${secs}${secs:+ }$per"; pred=$(( pred + c ))
      else
        deferred="${deferred}${deferred:+,}{\"id\":\"$per\",\"cost_s\":$c,\"why\":\"over budget\"}"
      fi
    done <<< "$ranked"
  fi
  if [[ -n "$deferred" ]]; then deferred="[$deferred]"; else deferred="[]"; fi
  if [[ "$secs" == "FULL" ]]; then rate="skipped(full)"; else rate=$(plan_resolution_rate "$d"); fi
  diffh=$(plan_diff_hash)
  [[ -n "$diffh" ]] || diffh="unavailable"
  now=$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || echo unknown)
  # v3.91.4 (2026-10-27 二次裁定): the user owns the time decision. A narrowed/AI
  # scope is only valid with the user's recorded choice; empty is explicit.
  local scope
  scope=$(printf '%s' "${AGENT_GUARD_SCOPE_CONFIRM:-}" | tr -d '\n\r"')
  local sc_batches sc_core sc_over sc_verdict sb st
  sc_batches=$(grep -cE '^#{3,4}[[:space:]]*第([0-9]|一|二|三|四|五|六|七|八|九|十|百)+批' "$(dp "$d" 09-changelog.md)" 2>/dev/null || true); sc_batches=${sc_batches:-0}
  sc_core=$(core_changed_files | wc -l | tr -d ' '); sc_core=${sc_core:-0}
  sb=${AGENT_GUARD_SCOPE_MAX_BATCHES:-5}; st=${AGENT_GUARD_SCOPE_MAX_CORE_FILES:-10}
  sc_verdict="ok"
  if [[ "$sc_batches" -gt "$sb" ]] || [[ "$sc_core" -gt "$st" ]]; then sc_verdict="over"; fi
  sc_over="{\"batches\":$sc_batches,\"core_files\":$sc_core,\"threshold_batches\":$sb,\"threshold_core_files\":$st,\"verdict\":\"$sc_verdict\"}"
  printf '{"engine_version":"adapt/v0","decided_at":"%s","diff_hash":"sha256:%s","budget_s":%s,"chosen":"%s","predicted_s":%s,"source":"%s","resolution_rate":"%s","gaps":%s,"judgment":"%s","judgment_reviewer":"%s","judgment_basis":"%s","scope_confirmed":"%s","deferred":%s,"wasted":%s,%s,"scope_overrun":%s}' \
    "$now" "$diffh" "$budget" "$secs" "$pred" "$src" "$rate" "${gap:-[]}" "$judgment" "$j_reviewer" "$j_basis" "$scope" "$deferred" "$(json_arr "$wasted_csv")" "$judges" "$sc_over"
}
plan_strip_decision() { # <file> — drop a top-level "decision":{...} key with brace matching
  awk '
  { s = s $0 }
  END {
    k = index(s, "\"decision\"")
    if (k > 0) {
      n = length(s); depth = 0; sv = 0; ev = 0
      for (i = k; i <= n; i++) {
        c = substr(s, i, 1)
        if (c == "{") { if (depth == 0) sv = i; depth++ }
        else if (c == "}") { depth--; if (depth == 0) { ev = i; break } }
      }
      if (sv > 0 && ev > 0) {
        # Remove the KEY NAME as well as its value: keeping `"decision":` would
        # make the next write emit `"decision":,"decision":{…}` (review #1).
        before = substr(s, 1, k - 1); after = substr(s, ev + 1)
        sub(/,[[:space:]]*$/, "", before)
        sub(/^[[:space:]]*,/, "", after)
        s = before after
      }
    }
    print s
  }' "$1"
}
plan_write_json() { # <file> <decision-json> [change-id] — append-only key, JSONL-batch safe
  local f="$1" dec="$2" cid="${3:-}" tmp base
  [[ -s "$f" ]] || return 1
  tmp="$f.$$"
  if [[ -n "$cid" && "$(grep -c '"change_id"' "$f" 2>/dev/null || echo 0)" -gt 1 ]]; then
    local _ln _rec _b; : > "$tmp"
    while IFS= read -r _ln || [[ -n "$_ln" ]]; do
      if grep -qE "\"change_id\"[[:space:]]*:[[:space:]]*\"${cid}\"" <<< "$_ln"; then
        _b=$(plan_strip_decision <(printf '%s\n' "$_ln") | sed 's/[[:space:]]*$//; s/}[[:space:]]*$//')
        printf '%s,"decision":%s}\n' "$_b" "$dec" >> "$tmp"
      else printf '%s\n' "$_ln" >> "$tmp"; fi
    done < "$f"
    if has_real_python3 && ! python3 -c 'import json,sys
for l in open(sys.argv[1]):
 l=l.strip()
 if l: json.loads(l)' "$tmp" >/dev/null 2>&1; then rm -f "$tmp"; return 1; fi
    mv -f "$tmp" "$f"; return 0
  fi
  base=$(plan_strip_decision "$f")
  printf '%s' "$base" | sed 's/[[:space:]]*$//' | sed 's/}[[:space:]]*$//' > "$tmp"
  printf ',%s}\n' "\"decision\":$dec" >> "$tmp"
  local o q qq
  o=$(tr -cd '{' < "$tmp" | wc -c | tr -d ' '); q=$(tr -cd '}' < "$tmp" | wc -c | tr -d ' '); qq=$(tr -cd '"' < "$tmp" | wc -c | tr -d ' ')
  if [[ "$o" != "$q" ]] || [[ $(( qq % 2 )) -ne 0 ]] || ! grep -q '"decision"' "$tmp" || ! grep -q '"change_id"' "$tmp" || [[ "$(grep -o '"decision"' "$tmp" | wc -l | tr -d ' ')" != "1" ]]; then
    rm -f "$tmp"; echo "agent-gate: WARN — decision not written: rebuilt $f failed structural validation (P1-1)" >&2; return 1
  fi
  if has_real_python3 && ! python3 -c 'import json,sys; json.load(open(sys.argv[1]))' "$tmp" >/dev/null 2>&1; then
    rm -f "$tmp"; echo "agent-gate: WARN — decision not written: rebuilt $f is not valid JSON (P1-1)" >&2; return 1
  fi
  mv -f "$tmp" "$f"
}
plan_append_intent() { # <change-dir> <decision-json>
  local f="$(dp "$1" 00-intent.md)" dec="$2" chosen pred src rate budget
  [[ -s "$f" ]] || return 0
  grep -q '^## 自适应判定' "$f" 2>/dev/null && return 0   # append once; JSON is the refreshed copy
  chosen=$(printf '%s' "$dec" | sed -n 's/.*"chosen":"\([^"]*\)".*/\1/p')
  pred=$(printf '%s' "$dec" | sed -n 's/.*"predicted_s":\([0-9]*\).*/\1/p')
  src=$(printf '%s' "$dec" | sed -n 's/.*"source":"\([^"]*\)".*/\1/p')
  rate=$(printf '%s' "$dec" | sed -n 's/.*"resolution_rate":"\([^"]*\)".*/\1/p')
  budget=$(printf '%s' "$dec" | sed -n 's/.*"budget_s":\([0-9]*\).*/\1/p')
  {
    printf '\n## 自适应判定（引擎生成，R2 只建议）\n\n'
    printf -- '- 建议测试：%s\n' "${chosen:-（无映射）}"
    printf -- '- 预计耗时：%s s（预算 %s s，source=%s）\n' "${pred:-0}" "${budget:-120}" "${src:-prior}"
    printf -- '- TC 解析率：%s；gap 见 decision.gaps\n' "${rate:-0/0}"
    if grep -q '"judgment":"ai"' <<< "$dec"; then
      printf -- '- AI 判断：apply（复核：%s；依据：%s）\n' \
        "$(printf '%s' "$dec" | sed -n 's/.*"judgment_reviewer":"\([^"]*\)".*/\1/p')" \
        "$(printf '%s' "$dec" | sed -n 's/.*"judgment_basis":"\([^"]*\)".*/\1/p')"
    fi
    printf -- '- 关闭：`AGENT_GUARD_ADAPT=0`；重算：`scripts/agent-gate plan %s`\n' "$(basename "$1")"
  } >> "$f"
}
plan_log() { # <id> <decision-json>
  local lg="$repo_root/.agent-state/adapt-decisions.tsv" chosen pred budget src id="$1" dec="$2"
  chosen=$(printf '%s' "$dec" | sed -n 's/.*"chosen":"\([^"]*\)".*/\1/p')
  pred=$(printf '%s' "$dec" | sed -n 's/.*"predicted_s":\([0-9]*\).*/\1/p')
  budget=$(printf '%s' "$dec" | sed -n 's/.*"budget_s":\([0-9]*\).*/\1/p')
  src=$(printf '%s' "$dec" | sed -n 's/.*"source":"\([^"]*\)".*/\1/p')
  mkdir -p "$(dirname "$lg")" 2>/dev/null || return 0
  [[ -s "$lg" ]] || printf 'ts\tchange\tchosen\tpredicted_s\tbudget_s\tsource\taccepted\n' > "$lg" 2>/dev/null || return 0
  printf '%s\t%s\t%s\t%s\t%s\t%s\t-\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || echo unknown)" \
    "$id" "${chosen:--}" "${pred:-0}" "${budget:-120}" "${src:-prior}" >> "$lg" 2>/dev/null || true
}
plan_explain() { # <id> <decision-json>
  local id="$1" dec="$2" secs per c rate d fullc cmap
  d=$(change_dir "$id")
  secs=$(plan_sections); rate=$(plan_resolution_rate "$d"); cmap=$(plan_section_costs)
  echo "plan: changed files = $(plan_changed_csv | tr ',' '\n' | grep -c . )"
  if [[ "$secs" == "FULL" ]]; then
    fullc=$(plan_run_cost)
    echo "plan: chosen = FULL suite (runner reported a correctness-sensitive change: runner self-edit or unmapped file)"
    if [[ -n "$fullc" && "$fullc" -ge 60 ]]; then echo "  - whole-run p50: ${fullc}(ledger) s"; else echo "  - whole-run p50: 300(prior) s"; fi
  else
    echo "plan: chosen sections = ${secs:-（none）}"
    for per in $secs; do
      c=$(plan_cost_lookup "$cmap" "$per")
      if [[ -n "$c" ]]; then echo "  - $per: ${c}(ledger) s"; else echo "  - $per: 20(prior) s"; fi
    done
  fi
  echo "plan: resolution_rate=$rate gaps=$(printf '%s' "$dec" | sed -n 's/.*"gaps":\(\[[^]]*\]\).*/\1/p')"
  if grep -q '"judgment":"ai"' <<< "$dec"; then
    echo "plan: judgment=ai reviewer=$(printf '%s' "$dec" | sed -n 's/.*"judgment_reviewer":"\([^"]*\)".*/\1/p') basis=$(printf '%s' "$dec" | sed -n 's/.*"judgment_basis":"\([^"]*\)".*/\1/p')"
  else
    echo "plan: judgment=engine"
  fi
  echo "plan: ledger=${repo_root}/.agent-state/cost-ledger.tsv (absent => prior 20s/section)"
}
last_suite_actual_s() { # <since-iso|empty> -> cost_s of the last real suite run, empty when none
  local since="${1:-}" lg="$repo_root/.agent-state/cost-ledger.tsv" rc="$repo_root/.agent-state/last-suite-receipt.json" v="" kind ga
  if [[ -s "$rc" ]]; then
    kind=$(sed -n 's/.*"kind":"\([^"]*\)".*/\1/p' "$rc" 2>/dev/null | head -1)
    ga=$(sed -n 's/.*"generated_at":"\([^"]*\)".*/\1/p' "$rc" 2>/dev/null | head -1)
    if [[ "$kind" == "full" ]] && { [[ -z "$since" ]] || [[ -z "$ga" ]] || [[ "$ga" > "$since" ]]; }; then
      v=$(sed -n 's/.*"wall_time_s":\([0-9]*\).*/\1/p' "$rc" 2>/dev/null | head -1)
    fi
  fi
  [[ -n "$v" ]] && { printf '%s' "$v"; return 0; }
  [[ -s "$lg" ]] || return 0
  v=$(awk -F'\t' -v s="$since" \
    '($2=="run"||$2=="run-full") && $5 ~ /^[0-9]+$/ && (s=="" || $1>=s) {if($5+0>max) max=$5+0} END{if(max>0) print max}' "$lg" 2>/dev/null || true)
  printf '%s' "$v"
}
record_suite_suggestion() { # <change-id> — R2 advice line + 05 record; never blocks
  local id="$1" d mode reason dec actual actual_src f cpi s_started s_marker
  plan_enabled || return 0
  d=$(change_dir "$id"); [[ -d "$d" ]] || return 0
  mode=$(_gate_opt suite_mode AGENT_GUARD_SUITE_MODE adopt)
  reason="${AGENT_GUARD_SUITE_DOWN_REASON:-}"
  case "$mode" in adopt|up) ;; down)
    if [[ -z "$reason" ]]; then
      echo "agent-gate: WARN — AGENT_GUARD_SUITE_MODE=down without AGENT_GUARD_SUITE_DOWN_REASON; falling back to adopt (P1-3)" >&2
      mode="adopt"
    fi ;;
    *) echo "agent-gate: WARN — unknown AGENT_GUARD_SUITE_MODE='$mode'; falling back to adopt" >&2; mode="adopt" ;;
  esac
  dec=$(plan_json "$id")
  local chosen pred budget
  chosen=$(printf '%s' "$dec" | sed -n 's/.*"chosen":"\([^"]*\)".*/\1/p')
  pred=$(printf '%s' "$dec" | sed -n 's/.*"predicted_s":\([0-9]*\).*/\1/p')
  budget=$(printf '%s' "$dec" | sed -n 's/.*"budget_s":\([0-9]*\).*/\1/p')
  echo "agent-gate: plan 建议 节=${chosen:-（无映射）} predicted_s=${pred:-0} 预算=${budget:-120}s 模式=$mode（采纳/升档/降档：AGENT_GUARD_SUITE_MODE；降档须 AGENT_GUARD_SUITE_DOWN_REASON）"
  f=$(dp "$d" 05-test-results.md)
  s_started=""
  [[ -s "$repo_root/.agent-state/session-started.json" ]] \
    && s_started=$(sed -n 's/.*"started_at":"\([^"]*\)".*/\1/p' "$repo_root/.agent-state/session-started.json" | head -1 || true)
  s_marker="$repo_root/.agent-state/suite-mode.json"
  if [[ -n "$s_started" && -s "$s_marker" ]] \
     && grep -qF "\"change\":\"$id\"" "$s_marker" 2>/dev/null \
     && grep -qF "\"session\":\"$s_started\"" "$s_marker" 2>/dev/null; then
    return 0   # suggestion printed; 05 block already recorded for this session
  fi
  if [[ -s "$f" ]]; then
    actual=$(last_suite_actual_s "${s_started:-}")
    if [[ -n "$actual" ]]; then actual_src="ledger"; else actual="${SECONDS:-0}"; actual_src="elapsed"; fi
    {
      printf '\n## 套件模式（引擎建议，R2）\n\n'
      printf -- '- suite_mode=%s\n' "$mode"
      printf -- '- chosen=%s predicted_s=%s budget_s=%s\n' "${chosen:--}" "${pred:-0}" "${budget:-120}"
      printf -- '- actual_s=%s（来源=%s：ledger=本次会话最近一次套件墙钟，elapsed=本次 stop 调用）\n' "$actual" "$actual_src"
      if [[ "$mode" == "down" ]]; then printf -- '- down_reason=%s\n' "$reason"; fi
    } >> "$f" 2>/dev/null || echo "agent-gate: WARN — cannot append suite mode to $f (P1-3)" >&2
    # v3.91.0 (CHG-127, G18): cost self-feedback — over budget by actual, or
    # CPI = predicted/actual < 0.7 (earned value far below the spend).
    if [[ "${pred:-0}" -gt 0 ]] && { [[ "$actual" -gt $(( pred * 2 )) ]] || [[ $(( pred * 10 )) -lt $(( actual * 7 )) ]]; } \
       && [[ -d "$repo_root/.agent-state" ]]; then
      mkdir -p "$repo_root/.agent-state/retro" 2>/dev/null || true
      cpi=$(awk -v p="$pred" -v a="$actual" 'BEGIN{ if (a>0) printf "%.2f", p/a; else printf "n/a" }')
      {
        printf 'CHG %s :: actual_s=%s predicted_s=%s CPI=%s source=%s :: %s\n' "$id" "$actual" "$pred" "$cpi" "$actual_src" \
          "$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || echo unknown)"
        printf 'FU suggestion :: review why the estimate missed and whether the section set was too wide\n'
      } >> "$repo_root/.agent-state/retro/$id.md" 2>/dev/null || true
      echo "agent-gate: retro note written for $id (actual/predicted off, G18)" >&2
    fi
  fi
  printf '{"change":"%s","session":"%s","mode":"%s"}\n' "$id" "${s_started:-unknown}" "$mode" > "$s_marker" 2>/dev/null || true
  plan_log "$id" "$dec" >/dev/null 2>&1 || true
}
e131_dogfood_check() { # <change-dir> — R3: HARD reject (R2's WARN is over)
  local d="$1" f reason
  [[ "${AGENT_GUARD_ADAPT:-1}" != "0" ]] || return 0
  f=$(dp "$d" 09-changelog.md)
  [[ -s "$f" ]] || return 0
  reason=""
  grep -q '\[dogfood\]' "$f" 2>/dev/null || reason="no [dogfood] line (what last round's capability was verified, with 05 evidence)"
  if [[ -z "$reason" ]]; then
    grep -q '\[dogfood-next\]' "$f" 2>/dev/null || reason="no [dogfood-next] line (capability + command + expected for the next round)"
  fi
  [[ -z "$reason" ]] || die "GATE-E131: $(basename "$(dirname "$f")") — $reason — expected: both self-bootstrap lines in 09; allowed: AGENT_GUARD_ADAPT=0 only when you explicitly abandon self-verification; fix: add the missing line(s) with 05 evidence, then re-run; ref: CHG-125 P2-4 / §18.3"
}
plan_run() { # <id> <dry|write> [explain] — the only side-effecting entry point
  local id="$1" mode="$2" expl="${3:-}" d dec
  d=$(change_dir "$id")
  dec=$(plan_json "$id")
  [[ "$expl" == "explain" ]] && plan_explain "$id" "$dec"
  echo "plan: $dec"
  if [[ "$mode" == "write" ]]; then
    if plan_write_json "$d/00-governance.json" "$dec" "$id"; then
      plan_append_intent "$d" "$dec"
      plan_log "$id" "$dec"
    fi
  fi
}
# Hard floors (required artifacts/stages) reject; soft gaps (masters/reviews)
# only WARN unless AGENT_GUARD_PLAN_STRICT=1. Legacy changes without a decision
# stay WARN-only by default, so存量 is not blocked.
plan_decision_value() { # <d> <key>
  local d="$1" key="$2"
  sed -nE "s/.*\"${key}\"[[:space:]]*:[[:space:]]*\"([^\"]*)\".*/\1/p" \
    "$d/00-governance.json" 2>/dev/null | head -1
}
gate_core_paths() {
  printf '%s' "${AGENT_GUARD_CORE_PATHS:-^(tests/run-tests\.sh|tests/audit-standards-src\.sh|scripts/bootstrap\.sh|scripts/(dev/)?update-assertion-count\.sh|resources/templates/agent-gate\.sh)$}"
}
core_changed_files() { # -> newline list of core files (staged face; HEAD~1 unless staged)
  if [[ "${_AG_CURRENT_STAGE:-}" == "staged" ]]; then
    { git -C "$repo_root" -c core.quotepath=false diff --name-only 2>/dev/null
      git -C "$repo_root" -c core.quotepath=false diff --name-only --cached 2>/dev/null; } \
      | awk 'NF' | sort -u | grep -E "$(gate_core_paths)" 2>/dev/null || true
  else
    { git -C "$repo_root" -c core.quotepath=false diff --name-only 2>/dev/null
      git -C "$repo_root" -c core.quotepath=false diff --name-only --cached 2>/dev/null
      git -C "$repo_root" -c core.quotepath=false diff --name-only HEAD~1 2>/dev/null; } \
      | awk 'NF' | sort -u | grep -E "$(gate_core_paths)" 2>/dev/null || true
  fi
}
tracked_tree_sha() { # -> content hash of the tracked working tree (receipt freshness)
  ( cd "$repo_root" && git ls-files -z | xargs -0 cksum 2>/dev/null | cksum | awk '{print $1}' )
}
core_gate_check() { # <change-id> — E149 receipt / E150 red→green / E151 independence
  local id="$1" d core f
  d=$(change_dir "$id" 2>/dev/null) || return 0
  [[ -d "$d" ]] || return 0
  core=$(core_changed_files)  # staged face (worktree+index) when _AG_CURRENT_STAGE=staged
  [[ -n "$core" ]] || return 0
  local core_list
  core_list=$(printf '%s' "$core" | tr '\n' ' ')
  # E153: fresh-clone receipt (environment equivalence). ONE die site per code.
  if [[ "${AGENT_GUARD_FRESH_CLONE:-1}" == "1" ]]; then
    local r rc_head rc_audit rc_suite rc_tree want_head want_tree e153="" counts
    r="$repo_root/.agent-state/fresh-clone-receipt.json"
    want_head=$(git -C "$repo_root" rev-parse HEAD 2>/dev/null || echo none)
    want_tree=$(tracked_tree_sha)
    if [[ ! -s "$r" ]]; then
      e153="no fresh-clone receipt ($core_list)"
    else
      local rc_cface="" want_cface=""
      rc_head=$(sed -n 's/.*"head":"\([^"]*\)".*/\1/p' "$r" | head -1)
      rc_tree=$(sed -n 's/.*"tree_sha":"\([^"]*\)".*/\1/p' "$r" | head -1)
      rc_cface=$(sed -n 's/.*"code_face_sha":"\([^"]*\)".*/\1/p' "$r" | head -1)
      rc_audit=$(sed -n 's/.*"audit_rc":\([0-9-]*\).*/\1/p' "$r" | head -1)
      rc_suite=$(sed -n 's/.*"suite_rc":\([0-9-]*\).*/\1/p' "$r" | head -1)
      counts=$(sed -n 's/.*"audit_passed":\([0-9]*\).*"audit_failed":\([0-9]*\).*"passed":\([0-9]*\).*"failed":\([0-9]*\).*/\1:\2:\3:\4/p' "$r" | head -1)
      if [[ ! "$counts" =~ ^[1-9][0-9]*:0:[1-9][0-9]*:0$ ]] || grep -q '"sections":"NONE"' "$r"; then
        rc_audit=invalid; rc_suite=invalid
      fi
      if [[ "$rc_tree" == "$want_tree" && "$rc_audit" == "0" && "$rc_suite" == "0" ]]; then
        e153=""
      elif [[ -n "$rc_cface" && "$rc_audit" == "0" && "$rc_suite" == "0" ]]; then
        local _cf_lib=""
        for _cf_lib in "$repo_root/$scripts_dir/lib-suite-tree-fingerprint.sh" "$repo_root/scripts/lib-suite-tree-fingerprint.sh"; do
          if [[ -f "$_cf_lib" ]]; then
            want_cface=$( . "$_cf_lib"; suite_tree_fingerprint "$repo_root" "$change_root" "$bugs_root" "$docs_dir/project" )
            break
          fi
        done
        if [[ -z "$want_cface" ]]; then
          want_cface=$( cd "$repo_root" && git ls-files -z -- . ":!$change_root" ":!$bugs_root" ":!$docs_dir/project" 2>/dev/null | xargs -0 cksum 2>/dev/null | cksum | awk '{print $1}' || true )
        fi
        if [[ -n "$want_cface" && "$rc_cface" == "$want_cface" ]]; then
          echo "agent-gate: NOTE — E153 reused green code-face receipt (code_face_sha=$rc_cface; doc-only tree drift)" >&2
          e153=""
        else
          e153="stale/red receipt (tree=$rc_tree want=$want_tree code_face=$rc_cface want_cf=$want_cface receipt_head=$rc_head head_now=$want_head audit_rc=${rc_audit:-?} suite_rc=${rc_suite:-?})"
        fi
      else
        e153="stale/red receipt (tree=$rc_tree want=$want_tree receipt_head=$rc_head head_now=$want_head audit_rc=${rc_audit:-?} suite_rc=${rc_suite:-?})"
      fi
    fi
    [[ -z "$e153" ]] || gate_soft GATE-E153 "$id $e153 — expected: .agent-state/fresh-clone-receipt.json whose tree_sha matches the current tracked tree, with audit_rc=0, suite_rc=0; allowed: AGENT_GUARD_FRESH_CLONE=0 with the reason recorded in 09「重要上下文」; fix: bash tests/fresh-clone-check.sh --sections <affected list> once, after the content freezes; ref: CHG-128 REQ-1278"
  else
    echo "agent-gate: WARN — fresh-clone gate skipped by AGENT_GUARD_FRESH_CLONE=0 ($id, core: $core_list; record the reason in 09「重要上下文」)" >&2
  fi
  # E150: red→green evidence in 05 (shape only; truth is vouched for by the independent reviewer).
  f=$(dp "$d" 05-test-results.md)
  local e150="" have_red=0 have_green=0 _rrf=""
  _rrf=$(git -C "$repo_root" rev-parse --git-path "agent-governance/red-receipts/${id}.json" 2>/dev/null || true)
  [[ -n "$_rrf" && "$_rrf" != /* ]] && _rrf="$repo_root/$_rrf"
  [[ -n "$_rrf" && -s "$_rrf" ]] && grep -qE '"exit_code":[1-9]' "$_rrf" 2>/dev/null && ! grep -qF '"class":"red-error"' "$_rrf" 2>/dev/null && have_red=1
  grep -qE '^[[:space:]]*red_repro:[[:space:]]*[^[:space:]]' "$f" 2>/dev/null && have_red=1
  grep -qE '^[[:space:]]*green_after:[[:space:]]*[^[:space:]]' "$f" 2>/dev/null && have_green=1
  if [[ "$have_red" -eq 0 || "$have_green" -eq 0 ]]; then
    e150="lacks red_repro:/green_after: evidence"
  elif grep -qE '^[[:space:]]*(red_repro|green_after):.*(FILL|待填|<)' "$f" 2>/dev/null; then
    e150="red→green lines are placeholders"
  fi
  [[ -z "$e150" ]] || die_e150 "$id $e150 in $f — expected: a 'red_repro: <cmd> -> <FAIL/rc>' line AND a 'green_after: <cmd> -> <rc0>' line with real values; allowed: AGENT_GUARD_CORE_PATHS narrowing only if the change truly has no core edit; fix: reproduce the red before fixing and record both lines; ref: CHG-128 REQ-1279"
  # E151: verification owner must differ from the implementer (core changes only).
  local vo io
  vo=$(plan_decision_value "$d" verification_owner)
  io=$(plan_decision_value "$d" implementation_owner)
  if [[ -z "$vo" || "$vo" == "$io" ]]; then
    if [[ "${AGENT_GUARD_ALLOW_SELF_VERIFY:-0}" == "1" ]]; then
      echo "agent-gate: WARN — self-verification allowed by AGENT_GUARD_ALLOW_SELF_VERIFY=1 ($id; record the reason in 09「重要上下文」)" >&2
    else
      die "GATE-E151: $id verification_owner='${vo:-<empty>}' must differ from implementation_owner='${io:-<empty>}' for a core change — expected: an independent verifier name in 00-governance.json; allowed: AGENT_GUARD_ALLOW_SELF_VERIFY=1 with the reason recorded in 09「重要上下文」; fix: assign verification_owner (≠ implementation_owner) or take the exemption; ref: CHG-128 REQ-1280"
    fi
  fi
}
unverified_req_check() { # <id> — E154: unverified RTVM REQs must be declared in 09 (rtvm.json preferred)
  local id="$1" d spec rtvm rj log req row status unverified="" missing="" section e154=""
  d=$(change_dir "$id" 2>/dev/null) || return 0
  [[ -d "$d" ]] || return 0
  spec=$(dp "$d" 01-spec.md); rtvm=$(dp "$d" 01.5-rtvm-matrix.md); rj="$d/rtvm.json"; log=$(dp "$d" 09-changelog.md)
  e154=""
  if [[ -f "$spec" && ! -f "$rtvm" && ! -f "$rj" ]]; then
    e154="cannot judge: 01.5-rtvm-matrix.md is missing while ${spec##*/} exists"
  elif is_v5_core_layout "$d" && [[ ! -s "$rj" ]]; then
    e154="cannot judge: v5 layout has no rtvm.json — the merged ${rtvm##*/} RTVM table carries no 验证状态 column; write $d/rtvm.json (scripts/agent-gate rtvm check $id) or set AGENT_GUARD_RTVM_UNVERIFIED=0 with the reason in ${log##*/}「重要上下文」"
  elif [[ -s "$rj" ]] && command -v rtvm_json_validate >/dev/null 2>&1; then
    if ! rtvm_json_validate "$rj"; then
      e154="rtvm.json has unparsed/malformed rows"
    elif [[ -f "$log" ]]; then
      unverified=$(rtvm_json_unverified "$rj" 2>/dev/null || true)
    fi
  elif [[ -f "$spec" && -f "$rtvm" && -f "$log" ]]; then
    for req in $(grep -oE 'REQ-[0-9]+' "$spec" | sort -u); do
      row=$(grep -m1 -E "^\|[[:space:]]*$req[[:space:]]*\|" "$rtvm" || true)
      [[ -n "$row" ]] || continue
      status=$(printf '%s' "$row" | awk -F'|' '{for(i=NF;i>=2;i--){gsub(/^[ \t]+|[ \t]+$/,"",$i); if($i!=""){print $i; exit}}}')
      case "$status" in *✅*|*PASS*|*Pass*|*pass*|*已验*|*通过*) ;; *) unverified="${unverified}${unverified:+ }$req" ;; esac
    done
  fi
  if [[ -z "$e154" && -f "$spec" && -f "$log" && -n "$unverified" ]]; then
    section=$(awk '/^#{3,4}[[:space:]]*未验证 REQ 清单/{f=1;next} f&&/^#{1,4}[[:space:]]/{exit} f{print}' "$log" 2>/dev/null)
    if [[ -z "$section" ]]; then
      e154="${log##*/} has no 『未验证 REQ 清单』 section (must list: $unverified)"
    else
      for req in $unverified; do
        grep -qF "$req" <<< "$section" || missing="${missing}${missing:+ }$req"
      done
      [[ -z "$missing" ]] || e154="unverified REQ(s) not declared: $missing"
    fi
  fi
  [[ -n "$e154" ]] || return 0
  if [[ "${AGENT_GUARD_RTVM_UNVERIFIED:-1}" != "1" ]]; then
    echo "agent-gate: WARN — $id $e154 (AGENT_GUARD_RTVM_UNVERIFIED=0; record the reason in 09「重要上下文」)" >&2
    return 0
  fi
  die "GATE-E154: $id $e154 — expected: every REQ whose 01.5 验证状态 is not ✅ listed in 09 (write 『无』 when none); allowed: AGENT_GUARD_RTVM_UNVERIFIED=0 with the reason recorded in 09「重要上下文」; fix: add/fix the 『未验证 REQ 清单』 section; ref: CHG-128 REQ-1284"
}
scope_overrun_check() { # <id> — E152 (over-budget scope without the user's recorded choice)
  local id="$1" d verdict
  d=$(change_dir "$id" 2>/dev/null) || return 0
  [[ -d "$d" ]] || return 0
  verdict=$(sed -n 's/.*"scope_overrun":{[^}]*"verdict":"\([^"]*\)".*/\1/p' "$d/00-governance.json" 2>/dev/null | head -1)
  [[ "$verdict" == "over" ]] || return 0
  local scope
  scope=$(plan_decision_value "$d" scope_confirmed)
  [[ -n "$scope" ]] && return 0
  if [[ "${AGENT_GUARD_SCOPE_OVERRUN:-1}" != "1" ]]; then
    echo "agent-gate: WARN — $id is over the change-scope budget and has no user-confirmed scope (AGENT_GUARD_SCOPE_OVERRUN=0; record the reason in 09「重要上下文」)" >&2
    return 0
  fi
  die_e152 "$id is over the change-scope budget (see scope_overrun in 00-governance.json) and has no user-confirmed scope — expected: the user's recorded choice (AGENT_GUARD_SCOPE_CONFIRM='<user>@<ISO>') or a split change; allowed: AGENT_GUARD_SCOPE_OVERRUN=0 (WARN only, recorded in 09); fix: ask the user to confirm or split, then re-run plan; ref: CHG-128 REQ-1281"
}
plan_gap_declared() { # <09> <prefix>
  local log="$1" pfx="$2"
  # v3.91.0 (CHG-127, G4): the final-plan format `- [adapt] <item> :: <reason> ::
  # <substitute>` is accepted alongside the v3.90.5 alias `- decision-gap: …`.
  grep -qE "^- (decision-gap: ${pfx}|\[adapt\][^:]*${pfx})" "$log" 2>/dev/null
}
plan_mark_accepted() { # <id> <yes|no|gap>
  local lg="$repo_root/.agent-state/adapt-decisions.tsv" id="$1" val="$2" tmp
  [[ -s "$lg" ]] || return 0
  tmp="$lg.$$"
  awk -F'\t' -v OFS='\t' -v id="$id" -v val="$val" '
    { line[NR]=$0 }
    END {
      for (i=NR; i>=1; i--) {
        n=split(line[i], a, "\t")
        if (a[2]==id) { a[7]=val; line[i]=a[1]; for (j=2;j<=n;j++) line[i]=line[i] OFS a[j]; break }
      }
      for (i=1; i<=NR; i++) print line[i]
    }' "$lg" > "$tmp" 2>/dev/null && mv -f "$tmp" "$lg" 2>/dev/null || rm -f "$tmp" 2>/dev/null
}
coverage_gap_check() { # <change-id> <change-dir> <chosen>
  local cid="$1" cdir="$2" chosen="$3" diffs="" sec f05
  if [[ "$chosen" == "FULL" ]]; then plan_mark_accepted "$cid" yes; return 0; fi
  [[ -z "$chosen" ]] && return 0
  f05=$(dp "$cdir" 05-test-results.md)
  [[ -s "$f05" ]] || return 0
  for sec in $(printf '%s' "$chosen" | tr ',' ' '); do
    grep -qE "(^|[^A-Za-z0-9_])${sec}([^A-Za-z0-9_]|$)" "$f05" 2>/dev/null || diffs="$diffs $sec"
  done
  [[ -n "$diffs" ]] || { plan_mark_accepted "$cid" yes; return 0; }
  if plan_gap_declared "$(dp "$cdir" 09-changelog.md)" "coverage"; then
    echo "agent-gate: plan coverage gap declared in 09:$diffs (P2-3)" >&2
    plan_mark_accepted "$cid" gap
    return 0
  fi
  echo "agent-gate: WARN — plan coverage gap: decision.chosen=[$chosen] but 05 has no evidence for:$diffs — add '- decision-gap: coverage …' to 09 (P2-3)" >&2
  plan_mark_accepted "$cid" no
  [[ "$(_gate_opt plan_strict AGENT_GUARD_PLAN_STRICT 0)" == "1" ]] \
    && die "GATE-E144: $cid decision.chosen has no 05 evidence for:$diffs — expected: every chosen section appears in 05 (or a declared gap); allowed: '- decision-gap: coverage <sections> — <reason>' in 09; fix: run the sections and record them, or declare the gap; ref: CHG-126 P2-3"
  return 0
}
plan_consume_check() { # <id>
  local id="$1" d dec arts stages masters reviews missing="" soft="" reason="" a s p f pdir _ps
  plan_enabled || return 0
  d=$(change_dir "$id") || return 0
  [[ -d "$d" ]] || return 0
  _ps=$(_gate_opt plan_strict AGENT_GUARD_PLAN_STRICT 0)
  if ! grep -q '"decision"' "$d/00-governance.json" 2>/dev/null; then
    if [[ "$_ps" == "1" ]]; then
      die_e142 "$id has no decision in 00-governance.json — expected: an engine decision recorded at begin (scripts/agent-gate plan $id); allowed: AGENT_GUARD_PLAN_STRICT=0 (WARN only) or AGENT_GUARD_ADAPT=0; fix: run plan, then re-run stop; ref: CHG-126 P2-2"
    fi
    echo "agent-gate: WARN — $id has no engine decision (run: scripts/agent-gate plan $id); continuing in WARN mode (P2-2)" >&2
    return 0
  fi
  local dec_hash cur fresh
  dec_hash=$(plan_decision_value "$d" diff_hash)
  cur="sha256:$(plan_diff_hash)"
  if [[ -n "$dec_hash" && "$cur" != "sha256:" && "$dec_hash" != "$cur" ]]; then
    [[ "$_ps" == "1" ]] \
      && die "GATE-E147: $id decision is stale: diff_hash=$dec_hash, current=$cur — expected: re-run scripts/agent-gate plan $id after the last edit; allowed: PLAN_STRICT=0 (auto-refresh); fix: re-plan, then re-run; ref: CHG-127 G3"
    echo "agent-gate: decision refreshed for $id (stale diff_hash) (P2-2/G3)" >&2
    fresh=$(plan_json "$id")
    plan_write_json "$d/00-governance.json" "$fresh" "$id" >/dev/null 2>&1 || true
    plan_log "$id" "$fresh"
    # measurable staleness (G16): one row per auto-refresh.
    mkdir -p "$repo_root/.agent-state" 2>/dev/null || true
    printf '%s\t%s\t%s\t%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || echo unknown)" \
      "$id" "$dec_hash" "$cur" >> "$repo_root/.agent-state/stale-decisions.tsv" 2>/dev/null || true
  fi
  arts=$(plan_decision_value "$d" artifact_list)
  [[ -n "$arts" ]] || arts=$(plan_decision_value "$d" artifacts)
  stages=$(plan_decision_value "$d" stage_list)
  [[ -n "$stages" ]] || stages=$(plan_decision_value "$d" stages)
  masters=$(plan_decision_value "$d" masters)
  reviews=$(plan_decision_value "$d" reviews)
  # v3.91.0 (CHG-127, G12): a declared hard rule (or H7) must be covered by a
  # FULL run; a narrowed selection with must rules is a contract violation.
  local must_csv chosen_now judgment_now scope_now e148=""
  must_csv=$(sed -n 's/.*"must":\[\([^]]*\)\].*/\1/p' "$d/00-governance.json" 2>/dev/null | tr -d '"' | tr ',' '\n' | grep -E '^H[0-9]+$' | tr '\n' ',' | sed 's/,$//' || true)
  chosen_now=$(plan_decision_value "$d" chosen)
  judgment_now=$(plan_decision_value "$d" judgment)
  scope_now=$(plan_decision_value "$d" scope_confirmed)
  if [[ "$judgment_now" == "ai" && -z "$scope_now" ]]; then
    e148="AI-narrowed scope has no user confirmation (decision.scope_confirmed is empty; set AGENT_GUARD_SCOPE_CONFIRM before plan)"
  fi
  if [[ -n "$must_csv" && "$chosen_now" != "FULL" && "$judgment_now" != "ai" ]]; then
    e148="${e148:+$e148; }hard rule(s) $must_csv require a FULL run but chosen='$chosen_now' and judgment is not AI"
  fi
  if [[ -n "$e148" ]]; then
    [[ "$_ps" == "1" ]] \
      && die "GATE-E148: $id $e148 — expected: chosen=FULL, or an AI judgment WITH user confirmation (AGENT_GUARD_SUITE_AI_* + AGENT_GUARD_SCOPE_CONFIRM); allowed: re-plan after the user chooses (adopt/up/down) or run FULL; fix: ask the user, then re-plan and run the chosen set; ref: CHG-127 G12 / 2026-10-27 rulings"
    echo "agent-gate: WARN — $id $e148 (E148 in strict)" >&2
  fi
  # v3.92.2 (CHG-128, REQ-1281): scope budget is consumed with the same decision.
  scope_overrun_check "$id"
  # Hard floor 1: required artifacts exist.
  if [[ -n "$arts" ]]; then
    for a in $(printf '%s' "$arts" | tr ',' ' '); do
      [[ -f "$d/$a" ]] || missing="$missing $a"
    done
  fi
  # Hard floor 2: required stages have their representative artifact.
  if [[ -n "$stages" ]]; then
    for s in $(printf '%s' "$stages" | tr ',' ' '); do
      case "$s" in
        intent) f="00-intent.md" ;;
        spec) f="01-spec.md" ;;
        design) f="02-code-impact-analysis.md" ;;
        testplan) f="04-test-scripts.md" ;;
        code) f="04.5-coding-record.md" ;;
        test) f="05-test-results.md" ;;
        review) f="07-review-report.md" ;;
        delivery) f="09-changelog.md" ;;
        staged) f="05-test-results.md" ;;
        stop) f="09-changelog.md" ;;
        *) f="" ;;
      esac
      [[ -z "$f" ]] || { f=$(dp "$d" "$f"); [[ -f "$f" ]] || missing="$missing stage:$s(${f##*/})"; }
    done
  fi
  [[ -z "$missing" ]] || reason="hard items absent:$missing"
  # Soft floor: masters/reviews → WARN + require a declared gap.
  if [[ -n "$masters" ]]; then
    for p in $(printf '%s' "$masters" | tr ',' ' '); do
      f=$(find "$docs_dir/project" -maxdepth 1 -type f -name "$p-*.md" 2>/dev/null | head -1)
      if [[ -z "$f" ]] || ! grep -q "变更注记 $id" "$f" 2>/dev/null; then soft="$soft master:$p"; fi
    done
  fi
  if [[ -n "$reviews" ]]; then
    local min n
    min=$(printf '%s' "$reviews" | sed -nE 's/.*min=([0-9]+).*/\1/p')
    [[ "$min" =~ ^[0-9]+$ ]] || min=1
    n=0
    [[ -d "$d/reviews" ]] && n=$(find "$d/reviews" -maxdepth 1 -type f -name 'P*.review.md' -size +0 2>/dev/null | wc -l | tr -d ' ')
    [[ "$n" -ge "$min" ]] || soft="$soft reviews:$n<$min"
  fi
  if [[ -n "$soft" ]]; then
    if plan_gap_declared "$(dp "$d" 09-changelog.md)" "soft"; then
      echo "agent-gate: plan soft gaps declared in 09:$soft (P2-2)" >&2
    else
      echo "agent-gate: WARN — plan soft gaps:$soft — add '- decision-gap: soft <item> — <reason>' to 09 (P2-2)" >&2
      [[ "$_ps" == "1" ]] && reason="${reason:+$reason; }soft items unmet:$soft (no '- decision-gap: soft …' line)"
    fi
  fi
  # ONE die site for E143: hard and strict-soft findings are assembled
  # into $reason instead of duplicating the branch.
  [[ -z "$reason" ]] || die "GATE-E143: $id decision items unmet: $reason — expected: every artifacts/stages item present and soft gaps declared in 09; allowed: fill the item or add '- decision-gap: soft|coverage …'; fix: close the gap, then re-run; ref: CHG-126 P2-2"
  coverage_gap_check "$id" "$d" "$(plan_decision_value "$d" chosen)"
}
validate_mechanism_stop() { # <change-dir>
  local d="$1" comm05 spec scope05 jsec reason157="" reason158="" reason159="" core_diff
  comm05=$(dp "$d" 00.5-communication.md)
  spec=$(dp "$d" 01-spec.md)
  [[ -s "$comm05" ]] || return 0 # begin lane (E03/E83) owns file presence
  if ! grep -q '专业质询三件' "$comm05" 2>/dev/null; then
    is_v5_core_layout "$d" || echo "agent-gate: GATE-E157 legacy 00.5 shape (no 专业质询三件 section) — pass unblocked, new changes must fill it (v3.99.1)" >&2
  else
    scope05=$(awk '/^## .*专业质询三件/{f=1;next} f && /^## /{exit} f{print}' "$comm05" 2>/dev/null | sed -E 's/<!--[^>]*-->//g')
    local _kv_inq _kv_ref _kv_inv _kv_gp _kv_card
    _kv_inq=$(kv_field "$scope05" "inquiry_status")
    _kv_ref=$(kv_field "$scope05" "reference_impl")
    _kv_inv=$(kv_field "$scope05" "action_inventory")
    _kv_gp=$(kv_field "$scope05" "gap_verdicts")
    if grep -qE '<[^>]*>' <<< "$scope05"; then
      reason157="00.5 「专业质询三件」节内仍含未填模板占位符（<...>）— 填实三件或写节内单行未命中豁免（占位符不充当锚点/豁免，E17 同型；v3.99.2）"
    elif [[ "$_kv_inq" == "na" ]] || { [[ -n "$_kv_ref" && -n "$_kv_inv" && -n "$_kv_gp" ]]; }; then
      :
    elif ! grep -qE '未命中|不适用' <<< "$scope05" \
        && ! { grep -q "参照物指认" <<< "$scope05" \
            && grep -q "动作全集初盘" <<< "$scope05" \
            && grep -q "缺口显式裁决" <<< "$scope05"; }; then
      reason157="00.5 「专业质询三件」节内 neither the 未命中 one-line exemption nor all three anchors (参照物指认/动作全集初盘/缺口显式裁决) — 沟通期锚点执法 (standards §0.6, v3.99.1)"
    fi
  fi
  # M6: core face = installed/source gate + suite only (governance prose/yml 不计入，
  # 防反篡改夹具被无关在途 yml 误触发；源层「被测核心」不外溢到 payload)。
  core_diff=$(git -c core.quotepath=false diff --name-only HEAD 2>/dev/null \
    | grep -E '(^|/)(resources/templates/agent-gate\.sh|scripts/agent-gate|scripts/agent-gate\.sh|tests/run-tests\.sh)$' || true)
  _kv_card=$(kv_field "$(cat "$comm05" 2>/dev/null || true)" "suite_scope_decision")
  if [[ -n "$core_diff" ]] && ! grep -qE '判定卡.*未命中，不适用' "$comm05" 2>/dev/null; then
    [[ "$_kv_card" =~ ^(FULL|AUTO|TARGETED|na|未命中)$ ]] \
      || { grep -q "判定卡" "$comm05" 2>/dev/null && grep -q "三选一" "$comm05" 2>/dev/null; } \
      || reason157="${reason157:+$reason157; }diff touches 被测核心 (gate/test 治理件: $core_diff) but 00.5 records no 套件范围判定卡 (三选一裁定) — 套件范围裁定执法 (v3.98.0 修复批验证条款, v3.99.1)"
  fi
  [[ -z "$reason157" ]] \
    || gate_soft GATE-E157 "$reason157"
  # GATE-E158/E159 — ui_change 条件面，落本函数（不被 dimensional 早退跳过）；
  # 同样 E113 范式：整节缺失 legacy 放行，节在位即逐格执法。
  if [[ -s "$spec" ]] && ui_change_true "$spec"; then
    if ! grep -q "动作全集矩阵" "$spec" 2>/dev/null; then
      echo "agent-gate: GATE-E158 legacy 01-spec shape (no 动作全集矩阵 section) — pass unblocked, new changes must fill it (v3.99.1)" >&2
    else
      local _kv_am=""
      msec=$(awk '/^## .*动作全集矩阵/{f=1;next} f && /^## /{exit} f{print}' "$spec" 2>/dev/null | sed -E 's/<!--[^>]*-->//g')
      _kv_am=$(kv_field "$msec" "action_matrix")
      if grep -qE '<[^>]*>' <<< "$msec"; then
        reason158="01-spec 「动作全集矩阵」节内仍含未填模板占位符（<...>）— 填实对象×动作×入口维度或写未命中声明（v3.99.2）"
      elif [[ -n "$_kv_am" && ! "$_kv_am" =~ ^(TBD|FILL)$ ]]; then
        :
      elif ! grep -qE '入口维度|动作全集矩阵.*(未命中|不适用)|未命中.*动作全集矩阵' <<< "$msec"; then
        reason158="01-spec 「动作全集矩阵」 lacks 入口维度 columns or a 未命中 declaration — 沟通期锚点执法 (standards §2.5 stage 1, v3.99.1)"
      fi
    fi
    if [[ ! -s "$d/03.6-ui-spec.md" ]] || ! grep -q "参照界面对照表" "$d/03.6-ui-spec.md" 2>/dev/null; then
      echo "agent-gate: GATE-E159 legacy 03.6 shape (no 参照界面对照表 section) — pass unblocked, new changes must fill it (v3.99.1)" >&2
    else
      local _kv_ru="" _kv_p12=""
      osec=$(awk '/^## .*参照界面对照表/{f=1;next} f && /^## /{exit} f{print}' "$d/03.6-ui-spec.md" 2>/dev/null | sed -E 's/<!--[^>]*-->//g')
      _kv_ru=$(kv_field "$osec" "reference_ui_table")
      _kv_p12=$(kv_field "$osec" "p12_ui_card")
      if grep -qE '<[^>]*>' <<< "$osec"; then
        reason159="03.6 「参照界面对照表」节内仍含未填模板占位符（<...>）— 填实逐控件对照或写无同类界面声明（v3.99.2）"
      elif [[ -n "$_kv_ru" || -n "$_kv_p12" ]]; then
        :
      elif ! grep -qE 'UI 范式卡|范式卡|无同类界面' <<< "$osec"; then
        reason159="03.6 参照界面对照表 references neither the P12 「UI 范式卡」 nor declares 无同类界面 — 参照机制执法 (standards §2.5 stage 3, v3.99.1)"
      fi
    fi
  fi
  [[ -z "$reason158" ]] || gate_soft GATE-E158 "$reason158"
  [[ -z "$reason159" ]] || gate_soft GATE-E159 "$reason159"
}
validate_stop() {
  local id
  if ! working_code_changed; then
    id=$(active_change_quiet)
    if [[ -n "$id" && -d "$(change_dir "$id")" ]]; then
      load_gate_cold
      local d ref delivery _rk=""
      d=$(change_dir "$id")
      ref=$(_cold_review_commit "$id" code)
      delivery=$(dp "$d" 09-changelog.md)
      [[ -s "$d/00-governance.json" ]] && _rk=$(json_field "$(gov_record "$d/00-governance.json" "$id" 2>/dev/null || true)" risk_level 2>/dev/null || true)
      if [[ -n "$ref" ]] || { [[ -s "$delivery" ]] && grep -qE "$(anchor_re "$id")" "$delivery"; } || [[ "$_rk" == "L3" && -n "$(_cold_review_commit "$id")" ]]; then
        validate_delivery "$id"
        if [[ -n "$ref" ]]; then _cold_hol_g6 "$d" "$id" "" ci; else _cold_hol_g6 "$d" "$id" ""; fi
        if [[ -s "$d/00-governance.json" ]]; then
          validate_mechanism_stop "$d"; validate_dimensional_stop "$d"
          [[ -n "$ref" ]] && check_smoke_gate "$(git -c core.quotepath=false diff-tree --root --no-commit-id --name-only -r "$ref" 2>/dev/null || true)"
        fi
      fi
    fi
    return 0
  fi
  validate_active_change
  id=$(active_change)
  if is_change_card "$id"; then
    validate_change_card "$id" stop
  else
    validate_delivery "$id"
    if is_v5_core_layout "$(change_dir "$id")"; then
      load_gate_cold; _cold_hol_g6 "$(change_dir "$id")" "$id" ""
    fi
    # v3.99.1 (CHG-141): 沟通期锚点执法 (E157) — before the dimensional lane so
    # the check survives the spec-missing early return (00.5 is begin-required).
    validate_mechanism_stop "$(change_dir "$id")"
    holistic_gate_check "$id"
    # v3.68.0 (CHG-043): G13/G14 stop lane — three-way reconciliation, replay,
    # per-UJ runtime evidence, review journey, waiver transitivity (E101–E108).
    validate_dimensional_stop "$(change_dir "$id")"
    check_stage_mtime "$id"
    check_prewrite_heartbeat "$id"
  fi
  # v3.28.0: repo-wide six-piece sweep + provenance for this change's bound
  # defect groups (stamp-provenance.sh --bug).
  validate_bug_groups
  validate_bug_ref_provenance
  bug_fingerprint_check "$id"
  # v3.71.0 (CHG-046, REQ-1088): stop-lane smoke gate over the staged + last
  # commit face (the commit lane is covered in validate_diff).
  check_smoke_gate "$( { changed_files staged 2>/dev/null; git show --name-only --format= HEAD 2>/dev/null; } | sort -u )"
  local vcmd="${AGENT_GUARD_VERIFY_COMMAND:-}" vsrc="" vstate="" vreason="" vraw="" vfile=".agent-governance.yml" yml_pending=0 vexit=0
  if git rev-parse --is-inside-work-tree >/dev/null 2>&1 \
     && [[ -n "$(git status --porcelain -- "$vfile" 2>/dev/null)" ]]; then yml_pending=1; fi
  if [[ "${AGENT_GUARD_SKIP_VERIFY:-}" == "1" ]]; then
    vstate="skipped"; vreason="AGENT_GUARD_SKIP_VERIFY=1（会话期软执法；真实交付线不设）"
    # F2（既有存量，当批闭环）：跳过分支持有 env 命令时必须**清空 vcmd**——否则
    # 后面的 `[[ -n "$vcmd" ]]` 仍会执行它，会话期 idle（session-gate 每轮设
    # SKIP_VERIFY=1）就会跑全量回归并在失败时 rc 2，与"软执法不跑"直接矛盾。
    vcmd=""
    echo "agent-gate: verification command skipped (AGENT_GUARD_SKIP_VERIFY=1, session-time soft check) — full bar still enforced at staged/CI"
  elif [[ -n "$vcmd" ]]; then
    vsrc="env"
    if [[ "$yml_pending" == 1 ]]; then
      vstate="tampered+env"
      vreason="在途 yml + env 通道（合法路径，须在 09「重要上下文」登记）"
    else
      vstate="env"
    fi
  elif [[ -f "$vfile" && "$yml_pending" == 1 ]]; then
    vstate="tampered"
    vreason="$vfile 在途（anti-tamper，CHG-015）：设 AGENT_GUARD_VERIFY_COMMAND 并在 09「重要上下文」登记后重跑"
    echo "agent-gate: verification command from $vfile skipped — the file is modified in the pending change (anti-tamper, CHG-015); set AGENT_GUARD_VERIFY_COMMAND to run verification"
  else
    vraw=$(yml_scalar "$vfile" verification_command)
    case "$vraw" in
      absent*)     vstate="absent";     vreason="$vfile 未声明 ci.verification_command（合法态：本仓库未配置验证通道）" ;;
      unparsable*)
        vstate="unparsable"
        case "${vraw#*$'\t'}" in
          misplaced) vreason="$vfile 的 ci.verification_command 位置非法（必须位于 ci: 段内、与其它 ci 子键同缩进；顶层、其它段或其它键块标量正文里的同名行不被接受）" ;;
          multiline) vreason="$vfile 的 ci.verification_command 是多行裸标量（不支持；请写双引号单行，或用块标量 | / >）" ;;
          *)         vreason="$vfile 的 ci.verification_command 无法按声明方言解析（空值 / 未闭合引号 / 非法块标量）" ;;
        esac ;;
      ok*)         vcmd="${vraw#*$'\t'}"; vsrc="$vfile"
                   case "$vcmd" in
                     *"<replace"*) vcmd=""; vsrc=""; vstate="placeholder"
                                   vreason="$vfile 仍为安装占位符（合法态：等待项目填测试命令）" ;;
                     *) vstate="yml" ;;
                   esac ;;
      *)           vstate="unparsable"; vreason="$vfile 的 ci.verification_command 读取异常" ;;
    esac
    if [[ "$vstate" == "unparsable" ]]; then
      write_verify_channel "$vstate" "" "" "null" "$vreason"
      gate_soft GATE-E118 "cannot finish: ${vreason}；修复示例：ci: / verification_command: \"bash tests/run-tests.sh\"（或设 AGENT_GUARD_VERIFY_COMMAND）"
    fi
  fi
  vc_rc_file="$repo_root/.agent-state/gate-verify-cache.json"
  vc_hit=0
  # Non-git repos (empty fingerprint) degrade to always-run.
  vc_fp=""
  vc_cmd_sha=""
  if [[ -n "$vcmd" && "$(_gate_opt verify_cache AGENT_GUARD_VERIFY_CACHE 1)" != "0" ]]; then
    if ! declare -F suite_tree_fingerprint >/dev/null 2>&1; then
      # v3.83.0: the lib ships at scripts/ next to the gate (bootstrap --guard);
      # the BASH_SOURCE fallback covers layouts where repo_root/scripts differs.
      for vc_lib in "$repo_root/scripts/lib-suite-tree-fingerprint.sh" \
                    "$(dirname "${BASH_SOURCE[0]}")/lib-suite-tree-fingerprint.sh"; do
        [[ -f "$vc_lib" ]] && { # shellcheck disable=SC1090
          source "$vc_lib"
          break
        }
      done
    fi
    if declare -F suite_tree_fingerprint >/dev/null 2>&1; then
      vc_fp=$(suite_tree_fingerprint "$repo_root" "docs/changes" ".agent-state")
      if [[ -n "$vc_fp" ]]; then
        if command -v shasum >/dev/null 2>&1; then
          vc_cmd_sha=$(printf '%s' "$vcmd" | shasum -a 256 2>/dev/null | awk '{print $1}')
        elif command -v sha256sum >/dev/null 2>&1; then
          vc_cmd_sha=$(printf '%s' "$vcmd" | sha256sum 2>/dev/null | awk '{print $1}')
        fi
      fi
    fi
  fi
  gate_receipt_json() { # <ver> <sha> <fp> <id> <ts>
    printf '{"gate_version":"%s","vcmd_sha":"%s","fingerprint":"%s","change_id":"%s","rc":0,"finished_at":%s}\n' "$1" "$2" "$3" "$4" "$5"
  }
  vc_gver=""
  for vc_ds_src in "$repo_root/docs/DEVELOPMENT_STANDARDS.md" \
                   "$repo_root/resources/DEVELOPMENT_STANDARDS.md"; do
    [[ -f "$vc_ds_src" ]] || continue
    vc_gver=$(sed -nE 's/.*规范版本：v([0-9]+\.[0-9]+\.[0-9]+).*/\1/p' "$vc_ds_src" 2>/dev/null | head -1)
    [[ -n "$vc_gver" ]] && break
  done
  [[ -n "$vc_gver" ]] || vc_gver="unknown"
  if [[ -n "$vcmd" && -n "$vc_cmd_sha" && -f "$vc_rc_file" ]]; then
    vc_r_ver=$(sed -n 's/.*"gate_version":"\([^"]*\)".*/\1/p' "$vc_rc_file" | head -1)
    vc_r_sha=$(sed -n 's/.*"vcmd_sha":"\([^"]*\)".*/\1/p' "$vc_rc_file" | head -1)
    vc_r_fp=$(sed -n 's/.*"fingerprint":"\([^"]*\)".*/\1/p' "$vc_rc_file" | head -1)
    vc_r_id=$(sed -n 's/.*"change_id":"\([^"]*\)".*/\1/p' "$vc_rc_file" | head -1)
    vc_r_rc=$(sed -n 's/.*"rc":\([0-9][0-9]*\).*/\1/p' "$vc_rc_file" | head -1)
    vc_r_at=$(sed -n 's/.*"finished_at":\([0-9][0-9]*\).*/\1/p' "$vc_rc_file" | head -1)
    vc_ttl=$(_gate_opt verify_cache_ttl AGENT_GUARD_VERIFY_CACHE_TTL 30)
    case "$vc_ttl" in ''|*[!0-9]*) vc_ttl=30 ;; esac
    if [[ "$vc_r_ver" == "$vc_gver" && "$vc_r_sha" == "$vc_cmd_sha" && "$vc_r_fp" == "$vc_fp" \
          && "$vc_r_id" == "$id" && "$vc_r_rc" == "0" && -n "$vc_r_at" ]] \
       && (( $(date +%s) - vc_r_at <= vc_ttl * 60 )); then
      vc_hit=1
      vexit=0
      echo "agent-gate: verification command CACHED (receipt match, age $(( $(date +%s) - vc_r_at ))s) — AGENT_GUARD_VERIFY_CACHE=0 forces a run"
      vreason="${vreason:-} (cached receipt, REQ-1161)"
      append_verify_evidence "- 通道缓存命中（REQ-1161）：键匹配（版本/命令/树指纹/变更号），年龄 $(( $(date +%s) - vc_r_at ))s；未重复执行。"
    fi
    # v3.90.3 (CHG-125, FU-959): a cache hit is a zero-cost verify action — record
    # it so the ledger can tell "reused" from "ran" (columns unchanged).
    if [[ "$vc_hit" == "1" && -d "$repo_root/.agent-state" ]]; then
      _vlg="$repo_root/.agent-state/cost-ledger.tsv"
      _vrk="$(id -un 2>/dev/null || echo user)@$(hostname 2>/dev/null || echo host)/$(basename "$repo_root")"
      # v3.91.0 (CHG-127, G1): in-place migration of the historical 8-column rows.
      if [[ -s "$_vlg" ]] && ! grep -q 'asserts' <(head -1 "$_vlg"); then
        awk -F'\t' -v rk="$_vrk" 'BEGIN{OFS="\t"}
          NR==1 {print "ts","kind","id","suite_key","cost_s","setup_s","cache","exit","asserts","rc","outcome","repo_key","model_id","ctx_window"; next}
          { o=($8=="0"?"green":"red"); if ($6=="0" && $8=="0") o="wasted"; print $0,"-1",$8,o,rk,"","" }' \
          "$_vlg" > "$_vlg.mig" 2>/dev/null && mv -f "$_vlg.mig" "$_vlg"
      fi
      [[ -s "$_vlg" ]] || printf 'ts\tkind\tid\tsuite_key\tcost_s\tsetup_s\tcache\texit\tasserts\trc\toutcome\trepo_key\tmodel_id\tctx_window\n' > "$_vlg" 2>/dev/null || true
      printf '%s\tverify\t%s\t%s\t0\t0\thit\t0\t-1\t0\tgreen\t%s\t\t\n' \
        "$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || echo unknown)" \
        "$(c=$(active_change_quiet); printf '%s' "${c:--}")" \
        "$(git -C "$repo_root" rev-parse --short HEAD 2>/dev/null || true)" "$_vrk" >> "$_vlg" 2>/dev/null || true
    fi
  fi
  if [[ -n "$vcmd" && "$vc_hit" != "1" ]]; then
    echo "agent-gate: verification command from $vsrc: $vcmd"
    if [[ "${AGENT_GUARD_CAFFEINATE:-1}" != "0" ]] \
       && command -v caffeinate >/dev/null 2>&1 \
       && caffeinate -dims true >/dev/null 2>&1; then
      caffeinate -dims bash -lc "$vcmd" || vexit=$?
    else
      if [[ "$(uname -s)" == "Darwin" ]]; then
        echo "agent-gate: WARNING: caffeinate unavailable or disabled — verify runs without the sleep guard (false reds possible; review before re-running)" >&2
      fi
      bash -lc "$vcmd" || vexit=$?
    fi
    # v3.83.0 (CHG-110): successful runs refresh the receipt (rc=0 only).
    if [[ "$vexit" == "0" && -n "$vc_cmd_sha" && "$(_gate_opt verify_cache AGENT_GUARD_VERIFY_CACHE 1)" != "0" ]]; then
      mkdir -p "$repo_root/.agent-state" 2>/dev/null || true
      # v4.4.0 (CHG-148, FU-1012): receipt JSON lives in gate_receipt_json (the
      # derived version is its first argument); values are gate-controlled.
      gate_receipt_json "$vc_gver" "$vc_cmd_sha" "$vc_fp" "$id" "$(date +%s)" > "$vc_rc_file" 2>/dev/null || true
    fi
  fi
  # F8：会话期软执法（skipped）**不落盘**——否则每轮 idle 都用 state=skipped 覆盖
  # 上一次真实判定，`session-gate status` 将长期显示 skipped（REQ-1117 要回答的
  # 正是"到底跑没跑"）。跳过本身仍是显式行为：上面已 echo reason。
  [[ "$vstate" == "skipped" ]] || write_verify_channel "$vstate" "$vsrc" "$vcmd" "$vexit" "$vreason"
  if [[ "$vstate" == "skipped" ]]; then
    : # 会话期软执法不写 05（每轮都会跑到这里，写 05 会刷屏）
  elif [[ -n "$vcmd" ]]; then
    local vcmd1="${vcmd//$'\n'/ }"
    append_verify_evidence "- 通道自检证据：${vcmd1}；退出码 ${vexit}；环境指纹 $(channel_fingerprint)；$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  else
    append_verify_evidence "- 通道未验证（${vstate}：${vreason}）"
  fi
  if [[ "$vexit" != "0" ]]; then
    die_e64 "cannot finish: verification command failed (from $vsrc): $vcmd"
  fi
}

_tc_req_map() { # stdin: rtvm.json / 01.5-rtvm-matrix.md 行 -> "TC-x<TAB>REQ-y"（同行 REQ×TC 全配对；两趟独立扫描，REQ 不因扫描顺序丢失）
  awk '{ rest=$0; nr=0; while (match(rest, /REQ-[0-9]+/)) { rq[++nr]=substr(rest, RSTART, RLENGTH); rest=substr(rest, RSTART+RLENGTH) }
    rest=$0; nt=0; while (match(rest, /TC-[0-9]+/)) { tc[++nt]=substr(rest, RSTART, RLENGTH); rest=substr(rest, RSTART+RLENGTH) }
    for (i=1; i<=nt; i++) for (j=1; j<=nr; j++) print tc[i] "\t" rq[j] }' 2>/dev/null
}
_tc_blocks() { # <tc-file> -> "TC-x<TAB>扁平块"（TC 行起至下一条 TC/标题行；同一 TC 的多处引用合并为一块）
  awk '{ if (match($0, /TC-[0-9]+/)) { id=substr($0, RSTART, RLENGTH)
          if (!(id in buf)) order[++n]=id
          buf[id]=buf[id] " " $0; cur=id; next }
        if ($0 ~ /^#+ /) { cur=""; next }
        if (cur != "") buf[cur]=buf[cur] " " $0 }
    END { for (i=1; i<=n; i++) print order[i] "\t" buf[order[i]] }' "$1" 2>/dev/null
}
_rtvm_behavior_rows() { # stdin: rtvm.json 文本 -> "REQ-x<TAB>true|false|MISSING|INVALID"（逐 row 对象作用域，不跨对象配对）
  awk '{ s=$0
    while ((i = index(s, "}")) > 0) { seg = substr(s, 1, i); s = substr(s, i + 1)
      if (!match(seg, /"req"[[:space:]]*:[[:space:]]*"[^"]*"/)) continue
      r = substr(seg, RSTART, RLENGTH); sub(/^"req"[[:space:]]*:[[:space:]]*"/, "", r); sub(/"$/, "", r)
      b = "MISSING"
      if (match(seg, /"behavior"[[:space:]]*:[[:space:]]*"[^"]*"/)) { b = substr(seg, RSTART, RLENGTH); sub(/^"behavior"[[:space:]]*:[[:space:]]*"/, "", b); sub(/"$/, "", b) }
      else if (match(seg, /"behavior"[[:space:]]*:[[:space:]]*[^,}[:space:]]+/)) b = "INVALID"
      if (b != "true" && b != "false" && b != "MISSING") b = "INVALID"
      print r "\t" b } }' 2>/dev/null
}
_is_behavior_req() { # <meta> <req-id> [rtvm-rows] — 有 rtvm 行的 REQ 只认显式 behavior（权威）；无行回退语义通道（辅助）
  local meta="$1" req="$2" rows="${3:-}" v="" line=""
  if [[ -n "$rows" ]]; then
    v=$(awk -F'\t' -v r="$req" '$1 == r { print $2; exit }' <<< "$rows")
    [[ "$v" == "true" ]] && return 0
    [[ -n "$v" ]] && return 1
  fi
  line=$(printf '%s\n' "$meta" | grep -m1 -E "^#+.*$req([^0-9]|$)" || true)
  [[ -n "$line" ]] || line=$(printf '%s\n' "$meta" | grep -m1 -E "$req" || true)
  [[ -n "$line" ]] && grep -qE '行为|状态变更|权限|缓存失效|计算口径|接口返回|持久化' <<< "$line"
}
_spec_criteria() { # <01-spec> <req-id> -> 该 REQ 的判据段（### 标题或 v5 表格行）
  awk -v r="$2" '$0 ~ "^#{2,4}[[:space:]]*" r "([[:space:]]|$)" { f=1; next }
    $0 ~ "^\\|[[:space:]]*`?" r "`?[[:space:]]*\\|" { print; next }
    f && /^#{2,4}[[:space:]]/ { f=0 }
    f && /^-[[:space:]]*\*\*[^*]*(落点|验收|预算约束)/ { f=0 }
    f { print }' "$1" 2>/dev/null
}
_behavior_gate_errors() { # <change-dir> <rtvm-rows> -> 拒收理由（缺 behavior / 非法取值 / 防低报 fail-closed）
  local d="$1" rows="$2" spec out="" req v
  spec=$(dp "$d" 01-spec.md)
  [[ -n "$rows" ]] || return 0
  while IFS=$'\t' read -r req v; do
    [[ -n "$req" ]] || continue
    case "$v" in true|false) ;; *) out="$out $req(behavior=$v)" ;; esac
    if [[ "$v" == "false" && -s "$spec" ]] && grep -qE '执行|退出码|台账|并发|状态|拦截|阻断' <(_spec_criteria "$spec" "$req"); then
      out="$out $req(判据段含运行态关键词却声明 behavior:false)"
    fi
  done <<< "$rows"
  printf '%s' "$out"
}
_tc_map_check() { # <04-test-scripts.md> -> 空（全成立）或 "TC-x(理由) ..."（恰好一条声明 + 存在性三要件；REQ-1812）
  local f="$1" root="${repo_root:-$PWD}" tc blk decl n rest loc file ln name src first arg out=""
  [[ -s "$f" ]] || return 0
  while IFS=$'\t' read -r tc blk; do
    [[ -n "$tc" ]] || continue
    decl=$(grep -oE '由既有断言[[:space:]]*[^[:space:]]+:[0-9]+[[:space:]]*承担（断言名：[^）]*）|新增断言[[:space:]]*[^[:space:]]+' <<< "$blk" || true)
    n=$(printf '%s\n' "$decl" | awk 'NF { c++ } END { print c + 0 }')
    if [[ "$n" != "1" ]]; then out="$out $tc(映射声明 $n 条，须恰好 1 条)"; continue; fi
    if [[ "$decl" == 由既有断言* ]]; then
      rest="${decl#由既有断言}"; rest="${rest#"${rest%%[![:space:]]*}"}"; loc="${rest%% *}"; loc="${loc//\`/}"; ln="${loc##*:}"; file="${loc%:*}"
      name="${rest#*（断言名：}"; name="${name%）}"
      if [[ ! -f "$root/$file" ]]; then out="$out $tc(文件不存在 $file)"
      elif [[ ! "$ln" =~ ^[0-9]+$ || "$ln" -lt 1 ]] || [[ "$ln" -gt "$(wc -l < "$root/$file")" ]]; then out="$out $tc(行号越界 $file:$ln)"
      else
        local _prev=""; [[ "$ln" -gt 1 ]] && _prev=$(sed -n "$((ln-1))p" "$root/$file")
        src=$(sed -n "${ln}p" "$root/$file"); first=$(awk '{ print $1 }' <<< "$src")
        if [[ "$file" == tests/suites/*.sh || "$file" == tests/audit-*.sh ]]; then
          arg=$(awk '{ if (match($0, /"[^"]*"/)) print substr($0, RSTART + 1, RLENGTH - 2) }' <<< "$src")
          if [[ "$first" != "report" && "$first" != "check_output" ]]; then out="$out $tc($file:$ln 非 report/check_output 断言调用)"
          elif [[ "$arg" != "$name" ]]; then out="$out $tc(断言名不逐字命中 $file:$ln)"; fi
        elif ! grep -qE '^[[:space:]]*((report|check_output|it|test|describe|expect|TEST(_[A-Z]+)?|Check|Should)([^A-Za-z0-9_]|$)|assert[A-Za-z0-9_]*([^A-Za-z0-9_]|$)|def[[:space:]]+test_|func[[:space:]]+Test|@Test([^A-Za-z0-9_]|$)|#\[test\])' <<< "$src" && ! grep -qE '^[[:space:]]*(@Test([^A-Za-z0-9_]|$)|#\[test\])' <<< "$_prev"; then
          out="$out $tc($file:$ln 非测试/断言调用)"
        elif [[ -z "$name" ]] || ! grep -qF -- "$name" <<< "$src"; then
          out="$out $tc(断言名不逐字命中 $file:$ln)"
        fi
      fi
    else
      file="${decl#新增断言}"; file="${file#"${file%%[![:space:]]*}"}"; file="${file%%[[:space:]（(]*}"; file="${file//\`/}"
      [[ -s "$root/$file" ]] || out="$out $tc(新增断言文件不存在或为空 $file)"
    fi
  done < <(awk '
    { d = ($0 ~ /由既有断言[[:space:]]*[^[:space:]]+:[0-9]+[[:space:]]*承担（断言名：[^）]*）|新增断言[[:space:]]*[^[:space:]]+/)
      # v5.2.0 (CHG-180)：含声明的行不再跳过编号登记——「编号与声明同行」曾让该 TC 整条
      # 逃逸机检（fail-open）。声明行自带编号时同样登记并归入该编号自己的块。
      if (match($0, /TC-[0-9]+/)) { id = substr($0, RSTART, RLENGTH); if (!(id in seen)) { order[++n] = id; seen[id] = 1 }
        if (d) buf[id] = buf[id] " " $0
        cur = id; next }
      if ($0 ~ /^#+ /) { cur = ""; next }
      if (cur != "") buf[cur] = buf[cur] " " $0 }
    END { for (i = 1; i <= n; i++) print order[i] "\t" buf[order[i]] }' "$f" 2>/dev/null)
  printf '%s' "$out"
}
rtvm_tc_map_backfill() { # <change-dir> — 映射机检全绿后把 rtvm.json 命中行 status 机器回填 verified（不新增键）
  local d="$1" err tcs f
  f=$(dp "$d" 04-test-scripts.md); err=$(_tc_map_check "$f")
  if [[ -n "${err// /}" ]]; then printf 'agent-gate: tc-map backfill refused —%s\n' "$err" >&2; return 1; fi
  declare -F rtvm_json_backfill_status >/dev/null 2>&1 || { echo "agent-gate: rtvm_json_backfill_status missing (source lib-json.sh)" >&2; return 2; }
  tcs=$(grep -oE 'TC-[0-9]+' "$f" 2>/dev/null | sort -u | tr '\n' ' ')
  [[ -n "${tcs// /}" && -s "$d/rtvm.json" ]] || return 0
  rtvm_json_backfill_status "$d/rtvm.json" $tcs
}
validate_anti_fake_tests() { # <change-dir> — 逐 TC 机校（REQ-1798）+ behavior 权威/防低报（REQ-1811）+ TC→断言映射（REQ-1812）
  local d="$1" tf="" meta="" map="" tc blk layer cmd assoc hits n bad="" breqs="" req rows="" err="" hint=""
  local runf="$(dp "$d" 05-test-results.md)"
  if [[ -s "$d/rtvm.json" ]]; then rows=$(_rtvm_behavior_rows < "$d/rtvm.json"); fi
  local _aft_risk="" _aft_id="${2:-$(basename "$d")}"; [[ -z "${2:-}" ]] && is_batch_dir "$d" && _aft_id=$(change_ids_in_dir "${d%/}" 2>/dev/null | head -n 1 || true)
  [[ -s "$d/00-governance.json" ]] && _aft_risk=$(json_field "$(gov_record "$d/00-governance.json" "$_aft_id" 2>/dev/null || true)" risk_level)
  err="$(_behavior_gate_errors "$d" "$rows")"
  if ! { is_v5_core_layout "$d" && [[ "$_aft_risk" == L0 || "$_aft_risk" == L1 ]]; }; then
    err="${err}$(_tc_map_check "$(dp "$d" 04-test-scripts.md)")"
  fi
  if [[ -s "$d/03-verify.md" ]]; then tf="$d/03-verify.md"
  elif [[ -s "$d/04-test-scripts.md" ]]; then tf="$d/04-test-scripts.md"; fi
  if [[ -n "$tf" ]] && grep -qE 'TC-[0-9]+' "$tf" 2>/dev/null; then
    meta=$(cat "$(dp "$d" 01-spec.md)" "$d/rtvm.json" "$tf" 2>/dev/null || true)
    map=$(cat "$d/rtvm.json" "$(dp "$d" 01.5-rtvm-matrix.md)" 2>/dev/null | _tc_req_map || true)
    for req in $( { printf '%s\n' "$map" | grep -oE 'REQ-[0-9]+'; grep -oE 'REQ-[0-9]+' "$tf" 2>/dev/null; } | sort -u || true); do
      _is_behavior_req "$meta" "$req" "$rows" && breqs="$breqs $req"
    done
    while IFS=$'\t' read -r tc blk; do
      [[ -n "$tc" ]] || continue
      assoc=$( { printf '%s' "$blk" | grep -oE 'REQ-[0-9]+'; printf '%s\n' "$map" | awk -F'\t' -v t="$tc" '$1==t{print $2}'; } | sort -u || true)
      hits=""
      for req in $breqs; do grep -qx -- "$req" <<< "$assoc" && hits="$hits $req"; done
      [[ -n "${hits// /}" ]] || continue
      # 显式环境豁免须同时写明原因与 owner（REQ-1798 判据 4）
      if grep -qE 'L0豁免|静态检查豁免' <<< "$blk" && grep -qE '原因|理由|reason' <<< "$blk" \
         && grep -qE 'owner|负责人|责任人' <<< "$blk"; then continue; fi
      cmd=$(printf '%s' "$blk" | grep -oE 'cmd:[^`|]*' | head -1 | sed -E 's/^cmd:[[:space:]]*//' || true)
      layer="L0"
      if [[ -n "$cmd" ]] && grep -qE 'expect:|rc0|rc=0|-> FAIL|退出码' <<< "$blk" \
         && ! grep -qE '^[[:space:]]*(grep|rg|egrep|fgrep|test -[fed]|ls|wc|diff|find|true|false|:)([[:space:]]|$)|存在性|字符串匹配|bash[[:space:]]+-c.*(grep|rg|egrep|fgrep|test -[fed]|ls|wc|diff|find)' <<< "$cmd"; then
        n=$(grep -cF -- "$cmd" "$tf" 2>/dev/null || true); n=${n:-0}
        # CHG-179（评审 B F-B02）：v5 下 dp 把 05-test-results.md 解析为 03-verify.md，与 tf 同一文件，
        # 「TC id 出现在 runf」因此恒真。runf == tf 时该分支必须失效，改由块内实跑关键词或 cmd 复现承担。
        if { [[ -s "$runf" ]] && [[ "$runf" != "$tf" ]] && grep -qF -- "$tc" "$runf" 2>/dev/null; } \
           || grep -qE '实跑|原始输出|输出片段|实际输出' <<< "$blk" \
           || [[ "$n" -ge 2 ]]; then
          layer="L1"; grep -qE 'L2|跨边界' <<< "$blk" && layer="L2"
        fi
      fi
      [[ "$layer" == "L0" ]] && bad="$bad $tc(L0;$hits)"
    done < <(_tc_blocks "$tf")
  fi
  [[ -z "${bad// /}${err// /}" ]] && return 0
  # REQ-1820：单行多组只补可诊断性提示，配对语义不变。
  if [[ -s "$d/rtvm.json" ]] && [[ "$(awk '{ n = gsub(/"req"[[:space:]]*:/, "&"); if (n >= 2) c++ } END { print c + 0 }' "$d/rtvm.json" 2>/dev/null || echo 0)" -gt 0 ]]; then
    hint="；提示：rtvm.json 为单行多组，建议 scripts/agent-gate rtvm import <CHG> 重写为一行一 row"
  fi
  die_e150 "anti-fake-test gate — ${tf:-$d}: behavior-class REQ TC items judged L0 (no cmd:+expect: executable assertion, a static grep/existence command, or no run record):$bad$err$hint — add a runtime assertion (cmd: + expect: + run record) or register an explicit L0豁免 with reason and owner; 拒收项修法：rtvm.json 该行补 \"behavior\":\"true\"|\"false\"；判据段含运行态关键词则改声明为 true 并补运行态断言，或把判据改写为不含运行态关键词；04 每条 TC 补恰好一条 由既有断言 <file:line> 承担（断言名：<逐字原文>）或 新增断言 <file>；standards §2.5 stage 7"
}
