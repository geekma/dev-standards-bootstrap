#!/usr/bin/env bash
# lib-gate-review.sh — pure structural sub-lib sourced by lib-gate-staged.sh (P3-3b, CHG-173)
[[ "${_LIB_GATE_REVIEW_LOADED:-0}" == "1" ]] && return 0
_LIB_GATE_REVIEW_LOADED=1
# --- review convergence & finding disposition (v3.74.0, CHG-098) ------------
# Review rounds are DERIVED from disk, never self-reported: the ledger keeps one
# row per distinct content revision of a change's 07-review-report.md observed
# at gate time, so begin/staged/stop/ci runs on unchanged content add nothing
# (idempotent). A missing .agent-state is fail-open — no counting, no E116;
# E114/E115 depend only on the report text, never on the ledger.
review_round_limit() { # AGENT_GUARD_REVIEW_ROUND_LIMIT / overrides.review_round_limit, invalid => 3
  local l; l=$(_gate_opt review_round_limit AGENT_GUARD_REVIEW_ROUND_LIMIT 3)
  [[ "$l" =~ ^[0-9]+$ ]] || l=3
  printf '%s' "$l"
}
review_round_hash() { # <file> — shasum (macOS) then sha256sum (Linux), cksum last
  if [[ ! -s "$1" ]]; then printf ''; return 0; fi
  if command -v shasum >/dev/null 2>&1; then shasum -a 256 "$1" | awk '{print $1}'
  elif command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | awk '{print $1}'
  else cksum "$1" | awk '{print $1"-"$2}'
  fi
}
review_rounds_of() { # <change-id> — distinct recorded hashes (0 when absent)
  local id="$1"
  [[ -f ".agent-state/review-rounds.tsv" ]] || { printf '0'; return 0; }
  awk -F'\t' -v k="$id" '$1==k && $2!="" {c++} END{print c+0}' \
    .agent-state/review-rounds.tsv 2>/dev/null || printf '0'
}
track_review_round() { # <dir> <change-id> <report-file>
  local d="$1" id="$2" f="$3" hash rounds limit
  [[ -s "$f" ]] || return 0
  hash=$(review_round_hash "$f")
  [[ -n "$hash" ]] || return 0
  if [[ -d ".agent-state" ]]; then
    # grep -F on the id+hash pair: a row for THIS revision already recorded
    # means no new round — the ledger is append-only, never rewritten.
    if ! grep -qF -- "$(printf '%s\t%s' "$id" "$hash")" ".agent-state/review-rounds.tsv" 2>/dev/null; then
      printf '%s\t%s\t%s\n' "$id" "$hash" "$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || echo unknown)" \
        >> ".agent-state/review-rounds.tsv" 2>/dev/null || true
    fi
  fi
  rounds=$(review_rounds_of "$id")
  limit=$(review_round_limit)
  if [[ "${rounds:-0}" -gt "$limit" ]]; then
    echo "agent-gate: YELLOW: $id review rounds $rounds exceed the cap $limit (standards §2.2 convergence; raise AGENT_GUARD_REVIEW_ROUND_LIMIT only with a recorded reason)" >&2
    # Conditional shape requirement, not a ban on reviewing: past the cap the
    # author must record what "step back and reconsider the approach" produced.
    # The predicate is a FILLED line, not a bare substring: the shape template
    # itself carries the words 「超限处置」 in its guidance comment and in a
    # placeholder line, so a literal grep would be short-circuited by any
    # template-derived report (found in independent review of CHG-098, F3).
    grep -qE '^[[:space:]]*-[[:space:]]*\*\*超限处置\*\*(：|:)[[:space:]]*[^[:space:]<]' "$f" \
      || gate_soft GATE-E116 "$f exceeded the review-round cap ($rounds > $limit) without a filled 「超限处置」 line — review must converge by re-considering the approach, not by another pass (standards §2.2 review convergence, v3.74.0 CHG-098)"
  fi
  return 0
}
assert_finding_disposition() { # <dir> <report-file>
  local d="$1" f="$2" bad rows dhead ddecl e115
  [[ -s "$f" ]] || return 0
  # Stage 1 — structural guard (E115): the disposition lane is part of the
  # stage-8 review-report shape. Two accepted forms: a 「发现处置」 section
  # carrying at least one REAL finding row, or the single-line declaration
  # (mirrors §1.1) for a review with nothing to dispose of. Angle-bracket
  # placeholder rows and header/separator/short rows are not data rows —
  # otherwise the shape template itself would satisfy the guard (v3.74.0
  # independent review of CHG-098, same short-circuit class as F3).
  dhead='^#{1,6}[[:space:]]*发现处置'
  ddecl='^[[:space:]]*-[[:space:]]*\*\*发现处置\*\*(：|:)[[:space:]]*未命中，不适用（.+）'
  e115=""
  if ! grep -qE "$dhead" "$f" && ! grep -qE "$ddecl" "$f"; then
    e115="missing the 「发现处置」 section (declare 未命中 when there is nothing to dispose of)"
  fi
  rows=$(awk -F'|' '
    /^#{1,6}[[:space:]]*发现处置/ { sec=1; next }
    sec && /^#{1,6}[[:space:]]/ { sec=0 }
    !sec { next }
    /^[[:space:]]*\|/ {
      if (NF < 6) next
      id=$2
      gsub(/<!--[^>]*-->/,"",id); gsub(/[[:space:]]/,"",id)
      if (id == "" || id == "编号" || id ~ /^-+$/ || id ~ /^<.*>$/) next
      n++
    }
    END { print n+0 }' "$f" 2>/dev/null || true)
  if [[ -z "$e115" ]] && grep -qE "$dhead" "$f" && [[ "${rows:-0}" -eq 0 ]] && ! grep -qE "$ddecl" "$f"; then
    e115="「发现处置」 section carries no real finding row and no 未命中 declaration"
  fi
  if [[ -z "$e115" && "${rows:-0}" -gt 0 ]]; then
    local proc_rows
    proc_rows=$(awk -F'|' '
      /^#{1,6}[[:space:]]*发现处置/ { sec=1; next }
      sec && /^#{1,6}[[:space:]]/ { sec=0 }
      !sec { next }
      /^[[:space:]]*\|/ {
        if (NF < 6) next
        id=$2; desc=$3
        gsub(/<!--[^>]*-->/,"",id); gsub(/[[:space:]]/,"",id)
        if (id == "" || id == "编号" || id ~ /^-+$/ || id ~ /^<.*>$/) next
        if (desc ~ /(文档编号|盖章|provenance|模板措辞|表格对齐|编号跳号|少戳|文档缺节|排版格式|拼写|格式对齐)/ && desc !~ /(逻辑|崩溃|并发|缓存|安全|越权|性能|契约|边界|空值|注入|异常|等值|断言|回归|状态|sql|xss|idor|crash|leak|race|bug|500)/) p++
      }
      END { print p+0 }' "$f" 2>/dev/null || true)
    if [[ "${proc_rows:-0}" -eq "${rows:-0}" ]]; then
      e115="only process-ceremony findings ($proc_rows/$rows) with zero engineering defects — process compliance belongs to automated gates, not B-layer code review (review-intelligence §0.7)"
    fi
  fi
  if [[ -n "$e115" ]]; then
    die "GATE-E115: $f $e115 — every finding must be fixed or dismissed with a reason (standards §2.5 stage 8, v3.74.0 CHG-098)"
  fi
  grep -qE "$dhead" "$f" || return 0
  # Stage 2 — assertion (E114) by column position: an empty / 待处置
  # disposition on any real row, or a 严重 row or a security-nature finding
  # marked 「不处理」. HTML comments are stripped first so a leftover
  # `<!-- 待填 -->` cell is read as empty, not as content.
  bad=$(awk -F'|' '
    /^#{1,6}[[:space:]]*发现处置/ { sec=1; next }
    sec && /^#{1,6}[[:space:]]/ { sec=0 }
    !sec { next }
    /^[[:space:]]*\|/ {
      if (NF < 6) next
      id=$2; sev=$4; dis=$5
      gsub(/<!--[^>]*-->/,"",id); gsub(/<!--[^>]*-->/,"",sev); gsub(/<!--[^>]*-->/,"",dis)
      gsub(/[[:space:]]/,"",id); gsub(/[[:space:]]/,"",sev); gsub(/[[:space:]]/,"",dis)
      if (id == "" || id == "编号" || id ~ /^-+$/ || id ~ /^<.*>$/) next
      if (dis == "" || dis ~ /^(待处置|未处置|PENDING|TODO|待定)$/) { print; next }
      if (sev ~ /^严重/ && dis ~ /^不处理/) print
      if ($3 ~ /安全|security/ && dis ~ /^不处理/) print
    }' "$f" 2>/dev/null || true)
  [[ -z "$bad" ]] || die "GATE-E114: $f has an undisposed finding — an empty / 待处置 disposition, or a 严重 or security-nature finding marked 「不处理」; fix it or dismiss it with a reason (standards §2.5 stage 8, v3.74.0 CHG-098)"
  return 0
}
finding_source_counts() { # <report-file> — prints "<introduced> <pre_existing> <none>" (none=1 when no 来源 column)
  local f=$1 has col
  has=$(awk -F'|' '
    /^#{1,6}[[:space:]]*发现处置/ { sec=1; next }
    sec && /^#{1,6}[[:space:]]/ { exit }
    !sec { next }
    /^[[:space:]]*\|/ {
      for (i = 1; i <= NF; i++) {
        t = $i; gsub(/<!--[^>]*-->/, "", t); gsub(/[[:space:]]/, "", t)
        if (t == "来源") { print 1; exit }
      }
    }' "$f" 2>/dev/null || true)
  [[ "$has" = 1 ]] || { printf '0 0 1'; return 0; }
  awk -F'|' '
    /^#{1,6}[[:space:]]*发现处置/ { sec=1; next }
    sec && /^#{1,6}[[:space:]]/ { sec=0 }
    !sec { next }
    /^[[:space:]]*\|/ {
      if (NF < 6) next
      id = $2; src = $(NF - 1)
      for (i = 1; i <= NF; i++) gsub(/<!--[^>]*-->/, "", $i)
      id = $2; src = $(NF - 1)
      gsub(/[[:space:]]/, "", id); gsub(/[[:space:]]/, "", src)
      if (id == "" || id == "编号" || id ~ /^-+$/ || id ~ /^<.*>$/) next
      if (src == "本次引入") a++
      else if (src == "既有存量") b++
    } END { printf "%d %d 0", a + 0, b + 0 }' "$f" 2>/dev/null || printf '0 0 0'
}
assert_finding_source() { # <dir> <report-file> — v3.75.0 (CHG-099, REQ-1111, GATE-E117)
  local d=$1 f=$2 counts bad
  [[ -s "$f" ]] || return 0
  grep -qE '^#{1,6}[[:space:]]*发现处置' "$f" || return 0
  counts=$(finding_source_counts "$f")
  if [[ "${counts##* }" = 1 ]]; then
    # Backward-compatible upgrade path (user-adjudicated): pre-v3.75.0 report
    # shapes carry a five-column table — a soft notice, never a hard stop.
    printf 'agent-gate: notice: %s 发现处置表缺「来源」列（v3.75.0 CHG-099 新增；存量形状放行，新变更请补列）\n' "$f" >&2
    return 0
  fi
  bad=$(awk -F'|' '
    /^#{1,6}[[:space:]]*发现处置/ { sec=1; next }
    sec && /^#{1,6}[[:space:]]/ { sec=0 }
    !sec { next }
    /^[[:space:]]*\|/ {
      if (NF < 6) next
      id = $2
      for (i = 1; i <= NF; i++) gsub(/<!--[^>]*-->/, "", $i)
      id = $2; src = $(NF - 1)
      gsub(/[[:space:]]/, "", id); gsub(/[[:space:]]/, "", src)
      if (id == "" || id == "编号" || id ~ /^-+$/ || id ~ /^<.*>$/) next
      if (src != "本次引入" && src != "既有存量") print
    }' "$f" 2>/dev/null || true)
  [[ -z "$bad" ]] || gate_soft GATE-E117 "$f 发现处置表「来源」列取值非法（须为 本次引入 | 既有存量）— 存量问题与本次引入必须可分，否则归责信号失真 (standards §2.5 stage 8, v3.75.0 CHG-099)"
  return 0
}
# v3.90.4 (review intelligence): runtime-aware review plan + cost consent.
# The gate NEVER picks an expensive model for the user: it lists candidates,
# labels cost tiers, and refuses to let a `deep`/approval-required model reach
# the review gate until the user records consent. Detection reuses the adapter
# (single source for runtime/family/layers) instead of a fourth client map.
review_models_file() { printf '%s' "${AGENT_GUARD_REVIEW_MODELS:-$repo_root/.agent-review-models.json}"; }
review_adapter_path() {
  local p
  for p in "$repo_root/scripts/install-hook-adapter" "$repo_root/scripts/install-hook-adapter.sh" "$repo_root/resources/templates/install-hook-adapter.sh"; do
    [[ -f "$p" ]] && { printf '%s' "$p"; return 0; }
  done
  return 1
}
review_runtime_raw() { # adapter --detect run INSIDE the target repo (never the source-repo CWD)
  local ad
  ad=$(review_adapter_path) || return 0
  ( cd "$repo_root" && bash "$ad" --detect 2>/dev/null ) || true
}
review_roles_for() { # <change-dir> <id> -> space-separated role names
  local d="$1" id="$2" rec risk roles="code handoff" bug_ref
  rec=$(gov_record "$d/00-governance.json" "$id")
  risk=$(json_field "$rec" risk_level)
  case "$risk" in L2|L3) roles="$roles architecture business" ;; esac
  review_ui_change "$d" && roles="$roles ui business"
  bug_ref=$(json_field_values "$rec" bug_ref 2>/dev/null | head -n 1 || true)
  [[ -n "$bug_ref" ]] && roles="$roles bug"
  printf '%s' "$(printf '%s\n' $roles | awk '!seen[$0]++' | tr '\n' ' ' | sed 's/ $//')"
}
review_plan_json() { # <id> -> one-line plan JSON; no writes, never exits 2
  local id="$1" d roles raw rt fam clients layers cfg
  d=$(change_dir "$id")
  roles=$(review_roles_for "$d" "$id")
  raw=$(review_runtime_raw)
  rt=$(printf '%s\n' "$raw" | sed -n 's/^  runtime: *\([^ ]*\).*/\1/p' | head -1 || true)
  fam=$(printf '%s\n' "$raw" | sed -n 's/^  runtime: .*(family: *\([^)]*\)).*/\1/p' | head -1 || true)
  clients=$(printf '%s\n' "$raw" | sed -n 's/^  - \([A-Za-z0-9_-]*\) (.*/\1/p' | tr '\n' ',' | sed 's/,$//' || true)
  layers=$(printf '%s\n' "$raw" | sed -n 's/^  effective layers: *//p' | head -1 || true)
  [[ -n "$rt" ]] || rt="unknown"
  [[ -n "$fam" ]] || fam="unknown"
  cfg=$(review_models_file)
  local _rp_files _rp_loc _rp_wloc
  _rp_files=$(git diff --cached --name-only 2>/dev/null || true)
  _rp_loc=$(git diff --cached --numstat 2>/dev/null | awk '$1~/^[0-9]+$/{s+=$1+($2~/^[0-9]+$/?$2:0)} END{print s+0}')   # added+deleted lines (churn)
  # v5.1.0（CHG-179，REQ-1804）：stop/ci 的规模熔断按 staged+unstaged（git diff HEAD）计量，
  # 逃生口必须能对上该口径，否则 review-plan 永远无法放行 stop/ci。故同时记录两种口径。
  _rp_wloc=$(git diff HEAD --numstat 2>/dev/null | awk '$1~/^[0-9]+$/{s+=$1+($2~/^[0-9]+$/?$2:0)} END{print s+0}')
  if has_real_python3; then
    python3 - "$cfg" "$(printf '%s' "$roles" | tr ' ' ',')" "$id" "$rt" "$fam" "$clients" "$layers" "${_rp_loc:-0}" "$(printf '%s' "$_rp_files" | tr '
' ',')" "${_rp_wloc:-0}" <<'PY'
import json, os, sys, datetime
cfg, roles_s, cid, rt, fam, clients, layers, loc_s, files_s, wloc_s = sys.argv[1:11]
staged_files = [f for f in files_s.split(',') if f]
staged_loc = int(loc_s) if loc_s.isdigit() else 0
worktree_loc = int(wloc_s) if wloc_s.isdigit() else 0
sharded_review = (len(staged_files) > 8) or (staged_loc > 800)
shards = []
if sharded_review:
    buckets = {'core-auth-cache-config': [], 'write-tx-security': [], 'read-report-logic': [], 'cross-boundary-contract': []}
    for f in staged_files:
        fl = f.lower()
        if any(k in fl for k in ('auth', 'security', 'cache', 'config', 'session', 'token', 'middleware', 'schema', 'migration')):
            buckets['core-auth-cache-config'].append(f)
        elif any(k in fl for k in ('write', 'create', 'update', 'delete', 'mutate', 'post', 'tx', 'service', 'handler', 'controller')):
            buckets['write-tx-security'].append(f)
        elif any(k in fl for k in ('ui', 'view', 'page', 'component', 'route', 'api', 'export', 'contract', 'drill')):
            buckets['cross-boundary-contract'].append(f)
        else:
            buckets['read-report-logic'].append(f)
    shards = [{'name': k, 'files': v} for k, v in buckets.items() if v]
now = datetime.datetime.now(datetime.timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ')
if fam in ('json-hooks', 'plugin-api'):
    scheme = 'in-session-independent-subagent'
elif fam == 'git+ci':
    scheme = 'external-cli-or-human-ci'
else:
    scheme = 'blocked-no-independent-executor'
clients_list = [c for c in clients.split(',') if c]
if len(clients_list) > 1:
    scheme = 'multi-runtime-choose-one'
roles = [r for r in roles_s.split(',') if r]
models = []
if cfg and os.path.exists(cfg):
    try:
        data = json.load(open(cfg, encoding='utf-8'))
    except Exception:
        data = {}
    for m in data.get('models', []) or []:
        if not isinstance(m, dict):
            continue
        strengths = []
        for k in ('strengths', 'roles'):
            v = m.get(k) or []
            if isinstance(v, list):
                strengths += [str(x) for x in v]
        models.append({
            'id': str(m.get('id', '')),
            'provider': str(m.get('provider', '')),
            'cli': str(m.get('cli', '')),
            'tier': str(m.get('tier', 'standard')),
            'approval': bool(m.get('requires_user_approval', m.get('approval', False))),
            'strengths': strengths,
            'note': str(m.get('note', '')),
        })
    models = [m for m in models if m['id']]
selected = {}
for r in roles:
    cand = [m for m in models if (not m['strengths']) or (r in m['strengths'])]
    if cand:
        selected[r] = cand[0]['id']
chosen = [m for m in models if m['id'] in selected.values()]
order = {'fast': 0, 'economy': 0, 'standard': 1, 'deep': 2}
tier = 'economy'
for m in chosen:
    if order.get(m['tier'], 1) > order.get(tier, 0):
        tier = m['tier']
approval_required = any(m['tier'] == 'deep' or m['approval'] for m in chosen)
out = {
    'change': cid, 'created_at': now,
    'runtime': rt, 'runtime_family': fam, 'runtime_clients': [c for c in clients.split(',') if c],
    'effective_layers': layers, 'scheme': scheme, 'roles': roles, 'models': models,
    'selected': selected, 'tier': tier, 'approval_required': approval_required,
    'approved': False, 'approved_by': '', 'approved_at': '',
    'staged_files': len(staged_files), 'staged_loc': staged_loc, 'worktree_loc': worktree_loc, 'sharded_review': sharded_review, 'shards': shards,
    'role_evidence': {r: {'code': 'git diff + 05 test evidence', 'handoff': 'handoffs/stage-*.brief.md ack', 'architecture': '02 affected_files + 03 pre-mortem', 'business': '01-spec + P12 context', 'ui': 'evidence/ui-probe.json', 'bug': 'record-red/record-green receipts'}.get(r, '') for r in roles},
}
print(json.dumps(out, ensure_ascii=False, separators=(',', ':')))
PY
  else
    printf '{"change":"%s","created_at":"%s","runtime":"%s","runtime_family":"%s","runtime_clients":[],"effective_layers":"","scheme":"blocked-no-independent-executor","roles":%s,"models":[],"selected":{},"tier":"economy","approval_required":false,"approved":false,"approved_by":"","approved_at":"","staged_files":%d,"staged_loc":%d,"sharded_review":false,"shards":[],"role_evidence":%s}\n' \
      "$id" "$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || echo unknown)" "$rt" "$fam" \
      "$(printf '%s' "$roles" | awk '{printf "["; for(i=1;i<=NF;i++) printf "%s\"%s\"", (i>1?",":""), $i; printf "]"}')" \
      "$(printf '%s\n' "$_rp_files" | awk 'NF{n++} END{print n+0}')" "${_rp_loc:-0}" \
      "$(printf '%s' "$roles" | awk 'BEGIN{m["code"]="git diff + 05 test evidence";m["handoff"]="handoffs/stage-*.brief.md ack";m["architecture"]="02 affected_files + 03 pre-mortem";m["business"]="01-spec + P12 context";m["ui"]="evidence/ui-probe.json";m["bug"]="record-red/record-green receipts"} {printf "{"; for(i=1;i<=NF;i++) printf "%s\"%s\":\"%s\"", (i>1?",":""), $i, (m[$i]?m[$i]:""); printf "}"}')"
  fi
}
review_plan_write() { # <id> [approved-model] — write the runtime plan; no die
  local id="$1" am="${2:-}" f js
  f="$repo_root/.agent-state/review-plan.json"
  js=$(review_plan_json "$id") || return 0
  [[ -n "$js" ]] || return 0
  if [[ -n "$am" ]]; then
    js=$(printf '%s' "$js" | sed "s/\"approved\":false/\"approved\":true/; s/\"approved_by\":\"\"/\"approved_by\":\"user\"/; s/\"approved_at\":\"\"/\"approved_at\":\"$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || echo unknown)\"/")
    # record which model the user approved (replace the selected map's targets)
    js=$(printf '%s' "$js" | sed "s/\"selected\":{[^}]*}/\"selected\":{\"approved\":\"$am\"}/")
  fi
  mkdir -p "$(dirname "$f")" 2>/dev/null || true
  printf '%s\n' "$js" > "$f" 2>/dev/null || { echo "agent-gate: WARN — cannot write $f (review plan)" >&2; return 0; }
  printf '%s\n' "$js"
}
review_plan_seed() { # <id> — begin-time seed; economy default when no config
  local id="$1" f ch
  f="$repo_root/.agent-state/review-plan.json"
  if [[ -s "$f" ]]; then
    ch=$(json_field "$(tr -d '\n\r' < "$f" 2>/dev/null || true)" change)
    [[ "$ch" == "$id" ]] && return 0
  fi
  review_plan_write "$id" >/dev/null 2>&1 || true
}

review_consent_check() { # <id> — E137: a deep/approval model needs user consent
  local id="$1" f line ch
  f="$repo_root/.agent-state/review-plan.json"
  [[ -s "$f" ]] || return 0
  line=$(tr -d '\n\r' < "$f" 2>/dev/null || true)
  ch=$(json_field "$line" change)
  [[ -z "$ch" || "$ch" == "$id" ]] || return 0
  grep -q '"approval_required":true' <<< "$line" || return 0
  grep -q '"approved":true' <<< "$line" && return 0
  die_e137 "$id review plan requires a high-cost model but has no user consent — expected: scripts/agent-gate review-plan $id (list candidates + cost tiers), then the USER sets AGENT_REVIEW_USER_APPROVED=1 and runs review-plan $id --approve <model>; allowed: economy/standard tiers need no consent; fix: obtain user consent (AI must not self-approve), then re-run; ref: standards §2.1 rule 11 / v3.90.4"
}

reviews_pair_check() { # <id> — E128: a dedicated 阶段复核 CLAIM needs its review artifact
  local id="$1" d n
  d=$(change_dir "$id")
  # Only a dedicated heading counts as a claim; prose mentions ("复核成对") must
  # not self-trigger (review CHG-125 #2).
  grep -qE '^####[[:space:]]*阶段复核' "$(dp "$d" 09-changelog.md)" 2>/dev/null || return 0
  n=0
  [[ -d "$d/reviews" ]] && n=$(find "$d/reviews" -maxdepth 1 -type f -name 'P*.review.md' -size +0 2>/dev/null | wc -l | tr -d ' ')
  [[ "$n" -ge 1 ]] || gate_soft GATE-E128 "$id claims 阶段复核 but $d/reviews/ has no non-empty P*.review.md — expected: one review artifact per claimed stage batch; allowed: reviews/P01.review.md …; fix: write the review file (or remove the claim), then re-run; ref: CHG-125 P2-2"
}

