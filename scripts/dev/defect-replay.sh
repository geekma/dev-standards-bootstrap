#!/usr/bin/env bash
# defect-replay.sh — severe real-defect replay: does an executable machine gate intercept it?
# (source layer; not shipped; not counted by any complexity budget metric)
#
# Why this exists
# ---------------
# The corpus metric (`extras/eval-rescore.sh --recall-eval`) scores "does a review
# artifact mention this anchor". When the corpus is derived from that same review
# artifact it is a self-hit loop, and in every case it measures review mention, not
# enforcement. This runner measures the enforcement question on real historical
# defects:
#
#   Rebuild D's defect state against the tree under test and ask the tree's own gate
#   whether it intercepts it; then prove the interception is real by re-introducing
#   the defect (reverting the production fix, or injecting the defect state) and
#   requiring a tree assertion to turn red.
#
# Verdict classes (exactly three)
#   recalled               the gate intercepts the defect state AND a tree assertion
#                          turns red once the defect is re-introduced (counter-example
#                          executed in this run)
#   gate-without-assertion the gate intercepts the defect state, but no tree assertion
#                          turns red under the counter-example
#   missed                 no executable machine gate intercepts the defect state
#
# Defect set (real, traceable; nothing is fabricated)
#   docs/bugs/**/01-diagnosis.md              standalone BUG-xxx and BATCH-*/BUG-xxx
#   docs/bugfix-log.md                        `### BUG-xxx` headings carrying P0/P1
#   docs/changes/CHG-178/07-review-report.md  `| F-xx | <sev> |` rows whose severity cell
#                                             marks 高 / 严重 / 阻断 (a cell that says
#                                             不判阻断 is excluded)
#   A BUG-1xx whose own 01-diagnosis.md names an F-xx IS that F-xx: the F row is folded
#   away and the BUG row keeps F-xx as its registry key, so the defect counts once.
#
# Usage: scripts/dev/defect-replay.sh [--base <rev>] [--only <id[,id]]] [--no-baseline]
#                                     [--no-mutation] [--work <dir>] [--keep] [--json]
#                                     [--corpus <dir>] [--reviews <dir>]
#   --corpus <dir>   defect corpus root (default $ROOT/docs)
#   --reviews <dir>  directory holding 07-review-report.md (default <corpus>/changes/CHG-178);
#                    an explicitly named directory whose report is missing/empty is a hard error,
#                    while the default path keeps the historical behaviour and only flags the
#                    drift in the JSON output (reviews_missing)
# Exit:  0 = ran (read the JSON / table); 2 = usage / input missing
set -uo pipefail
export LC_ALL=C

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
BASE_REV="${AGENT_GUARD_REPLAY_BASE:-31c84aa}"
WORK=""; WORK_EXPLICIT=0; DOCS=""; REVIEWS=""; REVIEWS_EXPLICIT=0
ONLY=""; DO_BASE=1; DO_MUT=1; KEEP=0; JSON=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --base)        shift; [[ $# -gt 0 ]] || { echo "defect-replay: --base needs a rev" >&2; exit 2; }; BASE_REV="$1" ;;
    --only)        shift; [[ $# -gt 0 ]] || { echo "defect-replay: --only needs an id list" >&2; exit 2; }; ONLY="$1" ;;
    --work)        shift; [[ $# -gt 0 && -n "$1" ]] || { echo "defect-replay: --work needs a dir" >&2; exit 2; }; WORK="$1"; WORK_EXPLICIT=1 ;;
    --corpus)      shift; [[ $# -gt 0 && -n "$1" ]] || { echo "defect-replay: --corpus needs a dir" >&2; exit 2; }; DOCS="$1" ;;
    --reviews)     shift; [[ $# -gt 0 && -n "$1" ]] || { echo "defect-replay: --reviews needs a dir" >&2; exit 2; }; REVIEWS="$1"; REVIEWS_EXPLICIT=1 ;;
    --no-baseline) DO_BASE=0 ;;
    --no-mutation) DO_MUT=0 ;;
    --keep)        KEEP=1 ;;
    --json)        JSON=1 ;;
    -h|--help)     sed -n '2,43p' "$0"; exit 0 ;;
    *) echo "defect-replay: unknown option '$1'" >&2; exit 2 ;;
  esac
  shift
done

[[ -n "$DOCS" ]] || DOCS="$ROOT/docs"
[[ -n "$REVIEWS" ]] || REVIEWS="$DOCS/changes/CHG-178"
REPORT="$REVIEWS/07-review-report.md"
[[ -d "$DOCS/bugs" || -s "$DOCS/bugfix-log.md" ]] || { echo "defect-replay: no defect source under $DOCS" >&2; exit 2; }
# A missing review report silently dropped 17 F rows (cases_total 36 -> 19) and
# moved the recall denominator with nobody noticing. An explicitly named
# --reviews is therefore a hard error; the default path keeps its behaviour and
# only makes the drift visible in the JSON output.
REVIEWS_MISSING=0
if [[ ! -s "$REPORT" ]]; then
  [[ "$REVIEWS_EXPLICIT" -eq 0 ]] || { echo "defect-replay: no non-empty 07-review-report.md under $REVIEWS" >&2; exit 2; }
  REVIEWS_MISSING=1
fi

# Concurrent runs used to share one fixed work dir and destroy each other's
# scratch state; --work still means "this exact dir" for existing callers.
if [[ "$WORK_EXPLICIT" -eq 1 ]]; then
  rm -rf "$WORK"; mkdir -p "$WORK"
else
  WORK=$(mktemp -d "${TMPDIR:-/tmp}/defect-replay.XXXXXX") || { echo "defect-replay: cannot create a work dir" >&2; exit 2; }
fi
DEFECTS="$WORK/defects.tsv"   # id <TAB> key <TAB> source
: > "$DEFECTS"

# ---------------------------------------------------------------- defect set
add_defect() { # <id> <key> <source>
  local id="$1" key="$2" src="$3"
  [[ -n "$id" ]] || return 0
  awk -F'\t' -v i="$id" '$1==i {found=1} END{exit !found}' "$DEFECTS" && return 0
  printf '%s\t%s\t%s\n' "$id" "$key" "$src" >> "$DEFECTS"
}

while IFS= read -r f; do
  [[ -f "$f" ]] || continue
  parent=$(basename "$(dirname "$f")")
  case "$parent" in BUG-*) add_defect "$parent" "$parent" "${f#$ROOT/}:1" ;; esac
done < <(find "$DOCS/bugs" -name '01-diagnosis.md' -type f 2>/dev/null | LC_ALL=C sort)

if [[ -s "$DOCS/bugfix-log.md" ]]; then
  while IFS=: read -r ln rest; do
    [[ -n "$ln" ]] || continue
    id=$(printf '%s' "$rest" | sed -nE 's/^###[[:space:]]+(BUG-[A-Za-z0-9._-]+).*/\1/p')
    [[ -n "$id" ]] || continue
    printf '%s' "$rest" | grep -qE '严重度[[:space:]]*P[01]|P[01]）|\(P[01]\)' || continue
    add_defect "$id" "$id" "docs/bugfix-log.md:$ln"
  done < <(grep -nE '^###[[:space:]]+BUG-' "$DOCS/bugfix-log.md" 2>/dev/null)
fi

if [[ -s "$REPORT" ]]; then
  while IFS=: read -r ln row; do
    [[ -n "$ln" ]] || continue
    id=$(printf '%s' "$row" | sed -nE 's/^\|[[:space:]]*\*{0,2}(F-[0-9]{2})\*{0,2}[[:space:]]*\|.*/\1/p')
    [[ -n "$id" ]] || continue
    sev=$(printf '%s' "$row" | awk -F'|' '{print $3}')
    printf '%s' "$sev" | grep -qE '高|严重|阻断' || continue
    printf '%s' "$sev" | grep -q '不判阻断' && continue
    add_defect "$id" "$id" "docs/changes/CHG-178/07-review-report.md:$ln"
  done < <(grep -nE '^\|[[:space:]]*\*{0,2}F-[0-9]{2}\*{0,2}[[:space:]]*\|' "$REPORT" 2>/dev/null)
fi

FOLD="$WORK/fold.tsv"; : > "$FOLD"
while IFS=$'\t' read -r id key src; do
  [[ "$id" == BUG-* ]] || continue
  f="$ROOT/${src%%:*}"
  [[ -f "$f" ]] || continue
  fid=$(sed -nE 's/.*(F-[0-9]{2}).*/\1/p' "$f" 2>/dev/null | head -1)
  [[ -n "$fid" ]] && printf '%s\t%s\n' "$id" "$fid" >> "$FOLD"
done < "$DEFECTS"

if [[ -s "$FOLD" ]]; then
  awk -F'\t' 'NR==FNR{fold[$2]=$1;next}{ if ($1 in fold) next; print }' "$FOLD" "$DEFECTS" > "$DEFECTS.tmp"
  awk -F'\t' 'NR==FNR{k[$1]=$2;next}{ print $1"\t"(($1 in k)?k[$1]:$2)"\t"$3 }' "$FOLD" "$DEFECTS.tmp" > "$DEFECTS"
  rm -f "$DEFECTS.tmp"
fi

LC_ALL=C sort -t"$(printf '\t')" -k1,1 "$DEFECTS" -o "$DEFECTS"
if [[ -n "$ONLY" ]]; then
  awk -F'\t' -v o=",$ONLY," 'index(o, ","$1",")>0 || index(o, ","$2",")>0' "$DEFECTS" > "$DEFECTS.tmp" && mv "$DEFECTS.tmp" "$DEFECTS"
fi

# ---------------------------------------------------------------- registry
# key | kind | section | assertion-name | probe-note
#   kind gate   -> fixture gate probe against the tree under test
#        inject -> re-introduce the defect in a scratch tree copy; the named
#                  assertion must be green before and red after
#        alock  -> the defect IS a missing/vacuous regression assertion; the
#                  counter-example is the production-fix revert
#        none   -> the defect has no machine-gate surface
REG="$WORK/registry.tsv"; : > "$REG"
reg() { printf '%s\t%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4" "$5" >> "$REG"; }

reg BUG-001 inject audit 'A3 README assertion-count claims are a single consistent number' 'second README assertion count'
reg BUG-002 inject audit 'methodology layer footer coverage == file count'                 'methodology file loses its version footer'
reg BUG-003 gate   T48   'TC-1795 BUG-003 refusal names NC-E08'                          'new-change on an existing id must refuse'
reg BUG-004 inject audit 'A6c CHG numbering continuous'                                   'CHG numbering gap'
reg BUG-005 gate   T48   'TC-1795 BUG-005 day-batched defect group missing pieces is flagged' 'BATCH-*/BUG-* group missing pieces must be flagged'
reg F-01    none   -     -                                                                'metric formula has no gate surface'
reg F-02    gate   T48   'TC-1795 F-02 emit_metrics hands lib-fastpath an accepted arg arity' 'fastpath arg-count contract'
reg F-03    gate   T48   'TC-1795 F-03 on_staged outside static_checks is not a block key'  'on_staged outside static_checks must not block'
reg F-05    gate   T48   'TC-1786 unquoted cmd keeps a quoted #'                          'quoted # inside an unquoted cmd value'
reg F-06    none   -     -                                                                'review-signature shape has no machine surface'
reg F-07    gate   T48   'TC-1795 F-07 v5 dir with a self-declared L1 risk is not a silent pass' 'self-declared risk on a v5 dir'
reg F-08    gate   T48   'TC-1795 F-08 a single trailing slash on change_root still appends the P10 row' 'trailing slash on change_root and the P10 append'
reg F-11    inject T48   'TC-1792 payload carries no __pycache__ dir'                     'stray __pycache__ under resources/templates'
reg F-13    none   -     -                                                                'evidence fidelity in a test-results doc'
reg F-17    gate   T48   'TC-1791 sv=0.0.0 arms holistic'                                 '0.0.0 anchor must keep the cold holistic lane armed'
reg F-18    gate   T48   'TC-1791 sv=0.0.0 arms UI baseline'                              '0.0.0 anchor must keep the UI baseline lane armed'
reg F-20    gate   T48   'TC-1795 F-20 guard and review-plan staged_loc share one source' 'guard loc vs plan staged_loc must share a source'
reg F-21    none   -     -                                                                'unreproducible evidence in a delivery doc'
reg F-27    gate   T48   'TC-1791 non-semver env override falls back'                     'non-semver env anchor must fall back to 0.0.0'
reg F-28    gate   T48   'TC-1795 F-28 review-plan write clears E142 on the same staged diff' 'review-plan --write must satisfy E142'
reg F-35    gate   T48   'TC-1785 staged deletion of a committed change dir is not blocked' 'deleting an unclosed non-active change dir'
reg F-36    gate   T48   'TC-1795 F-36 the CI lane still blocks a deletion-only commit'   'branch/CI lane on a deletion-only commit'
reg F-41    gate   T48   'TC-1785 deleting a CLOSED change dir trips the immutability lock' 'deleting the ACTIVE change dir'
reg F-45    gate   T48   'TC-1785 deleting a BATCH dir with a closed member trips E71'     'deleting a BATCH dir holding a closed member'
reg F-46    gate   T48   'TC-1785 a trailing slash on docs_dir keeps the change-dir lane alive' 'trailing slash on change_root'
reg F-50    gate   T48   'TC-1785 a trailing slash on docs_dir keeps the change-dir lane alive' 'double slash in docs_dir'
reg F-51    gate   T48   'TC-1785 deleting a BATCH dir closed via 05-delivery.md trips E71' 'BATCH dir closed via 05-delivery.md'
reg F-52    gate   T48   'TC-1785 deleting the BATCH dir that holds the ACTIVE change is blocked' 'deleting the BATCH dir that holds the ACTIVE change'
reg F-54    alock  T48   'TC-1785 deleting a BATCH dir with a closed member trips E71'     'regression assertions for the BATCH deletion lane'
reg F-57    gate   T48   'TC-1785 a DOUBLE trailing slash on docs_dir keeps the lane alive' 'multi trailing slash on docs_dir'
reg F-58    gate   T48   'TC-1785 no active change: deleting an unclosed BATCH dir is not blocked' 'empty active pointer and a BATCH roster'
reg F-63    gate   T48   'TC-1785 deleting the ACTIVE change dir is not masked by an anchoring batch dir' 'BASH_REMATCH clobbering in the deletion lane'
reg F-64    gate   T48   'TC-1785 deleting the ACTIVE change dir is not masked by an anchoring batch dir' 'change_dir re-resolution in the deletion lane'
reg F-65    gate   T48   'TC-1792 audit --fix appends with a double-slash change_root'     'audit --fix ledger append with a double slash'
reg F-66    alock  T48   'TC-1785 deleting the ACTIVE change dir is not masked by an anchoring batch dir' 'anchoring-batch fixture in the assertion'
reg F-67    alock  T48   'TC-1785 static_checks failure echoes command output'             'marker must not be reachable from the cmd echo'

# counter-example specs: lines of  <file> <TAB> <exact from> <TAB> <exact to>
mut_spec() { # <key>
  local T; T=$(printf '\t')
  case "$1" in
    F-17) printf 'resources/templates/lib-gate-docs.sh%sif [[ "$sv" == "0.0.0" ]]; then _act=1; fi%s:\n' "$T" "$T" ;;
    F-18) printf 'resources/templates/lib-gate-ui.sh%sif [[ "$sv" == "0.0.0" ]]; then _active=1; fi%s:\n' "$T" "$T" ;;
    F-27) printf 'resources/templates/new-change.sh%s[[ "$sver" =~ ^[0-9]+\\.[0-9]+\\.[0-9]+$ ]] || sver="0.0.0"%s:\n' "$T" "$T" ;;
    F-46) printf 'resources/templates/agent-gate.sh%s; change_root="${change_root%%"${change_root##*[!/]}"}"%s\n' "$T" "$T" ;;
    F-50|F-57) printf 'resources/templates/agent-gate.sh%s; docs_dir="${docs_dir%%"${docs_dir##*[!/]}"}"%s\nresources/templates/agent-gate.sh%s; change_root="${change_root%%"${change_root##*[!/]}"}"%s\n' "$T" "$T" "$T" "$T" ;;
    F-65) printf 'resources/templates/audit-docs-consistency.sh%s_cr="${_cr%%"${_cr##*[!/]}"}"%s_cr="${_cr%%/}"\n' "$T" "$T" ;;
    F-45|F-54) printf 'resources/templates/lib-gate-staged.sh%selse seen_ids="$seen_ids $dir_id"; continue; fi%selse continue; fi\n' "$T" "$T" ;;
    F-35) printf 'resources/templates/lib-gate-staged.sh%selse seen_ids="$seen_ids $dir_id"; continue; fi%selse validate_governance_state "$dir_id"; fi\n' "$T" "$T" ;;
    F-51) printf 'resources/templates/lib-gate-staged.sh%s || { git cat-file -e "HEAD:$d/05-delivery.md" 2>/dev/null && { grep -qE "$(anchor_re "$cid")" <(git show "HEAD:$d/05-delivery.md" 2>/dev/null) || [[ "$(basename "$d")" == "$cid" ]]; }; }%s\n' "$T" "$T" ;;
    F-52) printf 'resources/templates/lib-gate-staged.sh%s || { [[ "$dir_id" == BATCH-* ]] && [[ -n "$(active_change_quiet)" ]] && grep -qF "\\"$(active_change_quiet)\\"" <(git show "HEAD:$(dirname "$f")/00-governance.json" 2>/dev/null); }%s\n' "$T" "$T" ;;
    F-58) printf 'resources/templates/lib-gate-staged.sh%s[[ "$dir_id" == BATCH-* ]] && [[ -n "$(active_change_quiet)" ]] && grep -qF%s[[ "$dir_id" == BATCH-* ]] && grep -qF\n' "$T" "$T" ;;
    F-41|F-63|F-64|F-66) printf 'resources/templates/lib-gate-staged.sh%sthen validate_governance_state "$dir_id"; else seen_ids="$seen_ids $dir_id"; continue; fi%sthen seen_ids="$seen_ids $dir_id"; continue; fi\n' "$T" "$T" ;;
    F-05) printf 'resources/templates/lib-gate-staged.sh%sif(c=="#"&&q==""&&o~/[[:space:]]$/)break;%sif(c=="#")break;\n' "$T" "$T" ;;
    F-67) printf 'resources/templates/lib-gate-staged.sh%sout=$(timeout "$tsec" bash -c "$cmd" 2>&1) || rc=$?%sout=$(timeout "$tsec" bash -c "$cmd" >/dev/null 2>&1) || rc=$?\n' "$T" "$T" ;;
    # CHG-179: the counter-examples paired with the TC-1795 regression assertions
    BUG-003) printf 'resources/templates/new-change.sh%s[[ ! -e "$d" ]] || die "NC-E08: $d already exists — open a new change id"%s:\n' "$T" "$T" ;;
    BUG-005) printf 'resources/templates/lib-gate-docs.sh%sfor group in "$bugs_root"/BUG-*/ "$bugs_root"/BATCH-*/BUG-*/; do%sfor group in "$bugs_root"/BUG-*/; do\n' "$T" "$T" ;;
    F-02)    printf 'resources/templates/lib-gate-cold.sh%s"$_bm_base" "$_bm_hard" <<< "$_raw" && return 0%s"$_bm_base" <<< "$_raw" && return 0\n' "$T" "$T" ;;
    F-03)    printf 'resources/templates/lib-gate-staged.sh%sf && /^[^[:space:]#]/{f=0} f && /^[[:space:]]*-[[:space:]]/%sf && /^[^[:space:]#]/{f=0} /^[^[:space:]#]/{f=1;li=-1} f && /^[[:space:]]*-[[:space:]]/\n' "$T" "$T" ;;
    F-07)    printf 'resources/templates/lib-gate-docs.sh%s[[ -s "$d/03-verify.md" ]] || die_e48 "cannot finish: missing $d/03-verify.md (v5 layout)"%s:\n' "$T" "$T" ;;
    F-08)    printf 'resources/templates/audit-docs-consistency.sh%s_cr="${_cr%%"${_cr##*[!/]}"}"%s:\n' "$T" "$T" ;;
    F-20)    printf 'resources/templates/lib-gate-review.sh%s$(git diff --cached --numstat 2>/dev/null | awk %s$(git diff --cached --shortstat 2>/dev/null | awk \n' "$T" "$T" ;;
    F-28)    printf 'resources/templates/lib-gate-review.sh%sf="$repo_root/.agent-state/review-plan.json"%sf="/dev/null/review-plan.json"\n' "$T" "$T" ;;
    F-36)    printf 'resources/templates/lib-gate-staged.sh%sgit diff --name-only --diff-filter=ACMRDT "$base"...HEAD%sgit diff --name-only --diff-filter=ACMRT "$base"...HEAD\n' "$T" "$T" ;;
    *) printf '@@NONE@@\n' ;;
  esac
}

# ---------------------------------------------------------------- fixtures
TREE="$ROOT"; FX=""

mkfx() { # <dest> — throwaway git repo wired to $TREE's gate
  local d="$1" t="$TREE" f p
  rm -rf "$d"; mkdir -p "$d"
  (
    cd "$d" || exit 1
    git init -q .
    git config user.email t@t; git config user.name t
    mkdir -p scripts docs/changes src .agent-state docs/project/reviews docs/templates/entry
    for f in gate-policy.tsv lib-json.sh lib-fastpath.py lib-gov-paths.sh lib-gate-staged.sh \
             lib-gate-docs.sh lib-gate-evidence.sh lib-gate-review.sh lib-gate-ui.sh \
             lib-gate-cold.sh run-and-stamp.sh ui-probe.sh new-change.sh audit-docs-consistency.sh; do
      [[ -f "$t/resources/templates/$f" ]] && cp "$t/resources/templates/$f" "scripts/$f"
    done
    cp "$t/resources/templates/agent-gate.sh" scripts/agent-gate
    chmod +x scripts/agent-gate 2>/dev/null || true
    [[ -f "$t/scripts/lib-suite-tree-fingerprint.sh" ]] && cp "$t/scripts/lib-suite-tree-fingerprint.sh" scripts/
    cp "$t"/resources/templates/entry/* docs/templates/entry/ 2>/dev/null || true
    [[ -f "$t/resources/DEVELOPMENT_STANDARDS.md" ]] && cp "$t/resources/DEVELOPMENT_STANDARDS.md" docs/DEVELOPMENT_STANDARDS.md
    for p in P00-project-charter P01-requirements-master P02-architecture-master P03-interface-registry \
             P04-data-dictionary P05-task-plan P06-test-master P07-test-verdicts P08-deployment-master \
             P09-risk-register P10-change-ledger P11-decision-log P12-product-context; do
      printf '# master\n总册编号：%s\n独立完整声明：fixture\n' "${p%%-*}" > "docs/project/$p.md"
      printf '# review R-%s\n' "${p%%-*}" > "docs/project/reviews/$p.md.review.md"
    done
    printf 'init\n' > README.md
    git add -A >/dev/null 2>&1; git commit -qm init >/dev/null 2>&1
  ) >/dev/null 2>&1
}
fx_commit() { ( cd "$FX" && git add -A >/dev/null 2>&1 && git -c user.email=t@t -c user.name=t commit -qm "$1" >/dev/null 2>&1 ); }
fx_active() { local p; p=$( cd "$FX" && git rev-parse --git-path agent-governance/active-change 2>/dev/null ); mkdir -p "$FX/$(dirname "$p")" 2>/dev/null || true; printf '%s\n' "$1" > "$FX/$p"; }
fx_libs() { # <body> — source the gate libs with the harness the tree's own suite uses
  ( cd "$FX" && bash -c "change_root=docs/changes; is_code_path() { return 0; }; die() { printf '%s\n' \"\$*\" >&2; exit 1; }; active_change_quiet() { tr -d '[:space:]' < \"\$(git rev-parse --git-path agent-governance/active-change)\" 2>/dev/null; }; repo_root=\"\$(git rev-parse --show-toplevel)\"; . scripts/lib-json.sh; . scripts/lib-gov-paths.sh; . scripts/lib-gate-staged.sh; $1" 2>&1 )
}
gate_staged() { # [env assignments...]
  local out
  out=$( cd "$FX" && env "$@" AGENT_GUARD_ALLOW_UNACCOUNTED=1 bash scripts/agent-gate --stage staged 2>&1 )
  case "$out" in *"No such file or directory"*|*"command not found"*) printf '__NOGATE__' ;; *) printf '%s' "$out" ;; esac
}

probe_gate() { # <key>
  local id="$1" out
  FX="$WORK/fx-$id"; mkfx "$FX"
  case "$id" in
    BUG-003)
      ( cd "$FX" && AGENT_GUARD_DOCS_DIR=docs AGENT_GUARD_TEMPLATES_DIR="$FX/docs/templates/entry" bash scripts/new-change.sh CHG-900 --risk L1 >/dev/null 2>&1 )
      out=$( cd "$FX" && AGENT_GUARD_DOCS_DIR=docs AGENT_GUARD_TEMPLATES_DIR="$FX/docs/templates/entry" bash scripts/new-change.sh CHG-900 --risk L1 2>&1 )
      printf '%s' "$out" | grep -q 'NC-E08' && echo HANDLED || echo UNHANDLED ;;
    BUG-005)
      mkdir -p "$FX/docs/bugs/BATCH-20260101/BUG-900"; printf '# diag\n' > "$FX/docs/bugs/BATCH-20260101/BUG-900/01-diagnosis.md"
      printf 'x\n' > "$FX/src/f.py"; ( cd "$FX" && git add -A >/dev/null 2>&1 )
      out=$(gate_staged)
      printf '%s' "$out" | grep -qE 'GATE-E5[67]|is missing:' && echo HANDLED || echo UNHANDLED ;;
    F-02)
      out=$( cd "$FX" && AGENT_GUARD_FORCE_BASH=0 bash scripts/agent-gate metrics --summary --json 2>&1 )
      printf '%s' "$out" | grep -q 'expects 11 args' && echo UNHANDLED || echo HANDLED ;;
    F-03)
      printf 'metrics:\n  on_staged: false\nstatic_checks:\n  commands:\n    - name: t\n      cmd: "true"\n' > "$FX/.agent-governance.yml"
      out=$(fx_libs 'run_static_checks')
      printf '%s' "$out" | grep -q 'on_staged' && echo UNHANDLED || echo HANDLED ;;
    F-05)
      printf 'static_checks:\n  commands:\n    - name: t\n      cmd: echo "a # b" > out5.txt\n' > "$FX/.agent-governance.yml"
      fx_libs 'run_static_checks' >/dev/null 2>&1
      grep -q 'a # b' "$FX/out5.txt" 2>/dev/null && echo HANDLED || echo UNHANDLED ;;
    F-07)
      mkdir -p "$FX/docs/changes/CHG-907"
      printf '# brief\n' > "$FX/docs/changes/CHG-907/01-brief.md"
      printf '{"change_id":"CHG-907","risk_level":"L1","standards_version_at_begin":"5.0.0"}\n' > "$FX/docs/changes/CHG-907/00-governance.json"
      out=$(fx_libs 'validate_delivery_shape_front CHG-907; echo "rc=$?"')
      printf '%s' "$out" | grep -q 'rc=0' && echo UNHANDLED || echo HANDLED ;;
    F-08)
      mkdir -p "$FX/docs/project"; printf '| CHG-000 | x |\n' > "$FX/docs/project/P10-change-ledger.md"
      printf 'paths:\n  change_root: docs/changes/\n' > "$FX/.agent-governance.yml"; fx_active CHG-908
      ( cd "$FX" && bash scripts/audit-docs-consistency.sh --fix "$FX" >/dev/null 2>&1 )
      grep -q 'CHG-908' "$FX/docs/project/P10-change-ledger.md" 2>/dev/null && echo HANDLED || echo UNHANDLED ;;
    F-17)
      mkdir -p "$FX/docs/changes/CHG-917"
      printf '{"change_id":"CHG-917","risk_level":"L2","standards_version_at_begin":"0.0.0"}\n' > "$FX/docs/changes/CHG-917/00-governance.json"
      out=$(fx_libs '. scripts/lib-gate-docs.sh; load_gate_cold() { :; }; _cold_holistic_verify() { echo ARMED; }; holistic_gate_check CHG-917')
      printf '%s' "$out" | grep -q '^ARMED' && echo HANDLED || echo UNHANDLED ;;
    F-18)
      mkdir -p "$FX/docs/changes/CHG-918"
      printf '{"change_id":"CHG-918","risk_level":"L2","standards_version_at_begin":"0.0.0"}\n' > "$FX/docs/changes/CHG-918/00-governance.json"
      out=$(fx_libs 'active_change_quiet() { echo CHG-918; }; . scripts/lib-gate-ui.sh; load_gate_cold() { :; }; _cold_ui_baseline_verify() { echo ARMED; }; ui_baseline_gate_check docs/changes/CHG-918 docs/changes/CHG-918/01-spec.md docs/changes/CHG-918/05-test-results.md docs/changes/CHG-918/07-review-report.md')
      printf '%s' "$out" | grep -q '^ARMED' && echo HANDLED || echo UNHANDLED ;;
    F-20)
      local i gl pl
      for i in $(seq 1 16); do printf 'a\nb\n' > "$FX/src/f$i.py"; done
      fx_commit c920; for i in $(seq 1 16); do printf 'a\nb\nc\n' > "$FX/src/f$i.py"; done
      ( cd "$FX" && git add -A >/dev/null 2>&1 ); printf 'z\n' > "$FX/src/w.py"
      gl=$(fx_libs 'check_staged_diff_guard "$(for i in $(seq 16); do echo src/f$i.py; done)"' | sed -nE 's/.*staged_loc=([0-9]+).*/\1/p' | head -1)
      pl=$(fx_libs 'has_real_python3() { return 1; }; review_plan_json CHG-920' | sed -nE 's/.*"staged_loc":([0-9]+).*/\1/p' | head -1)
      [[ -n "$gl" && "$gl" == "$pl" ]] && echo HANDLED || echo UNHANDLED ;;
    F-27)
      mkdir -p "$FX/iso/scripts" "$FX/iso/docs"; cp "$TREE/resources/templates/new-change.sh" "$FX/iso/scripts/"
      ( cd "$FX/iso" && AGENT_GUARD_DOCS_DIR=docs AGENT_GUARD_TEMPLATES_DIR="$TREE/resources/templates/entry" AGENT_GUARD_STANDARDS_VERSION=abc bash scripts/new-change.sh CHG-927 --risk L1 >/dev/null 2>&1 )
      grep -q '"standards_version_at_begin": "0.0.0"' "$FX/iso/docs/changes/CHG-927/00-governance.json" 2>/dev/null && echo HANDLED || echo UNHANDLED ;;
    F-28)
      local i
      for i in $(seq 1 16); do printf 'a\nb\n' > "$FX/src/g$i.py"; done
      fx_commit c928; for i in $(seq 1 16); do printf 'a\nb\nc\n' > "$FX/src/g$i.py"; done
      ( cd "$FX" && git add -A >/dev/null 2>&1 ); fx_active CHG-928
      fx_libs 'review_plan_json CHG-928' > "$FX/.agent-state/review-plan.json" 2>/dev/null
      out=$(gate_staged)
      printf '%s' "$out" | grep -q 'GATE-E142' && echo UNHANDLED || echo HANDLED ;;
    F-35)
      mkdir -p "$FX/docs/changes/CHG-935"; printf 'x\n' > "$FX/docs/changes/CHG-935/00-intent.md"
      fx_commit c935; ( cd "$FX" && git rm -q -r docs/changes/CHG-935 >/dev/null 2>&1 ); fx_active ""
      out=$(gate_staged)
      printf '%s' "$out" | grep -q 'GATE-E24' && echo UNHANDLED || echo HANDLED ;;
    F-36)
      printf 'x\n' > "$FX/src/del36.py"; printf 'static_checks:\n  commands:\n    - name: t\n      cmd: "touch ran36.txt; exit 7"\n' > "$FX/.agent-governance.yml"
      fx_commit c36a
      ( cd "$FX" && git rm -q src/del36.py >/dev/null 2>&1 && git -c user.email=t@t -c user.name=t commit -qm del36 >/dev/null 2>&1 )
      out=$( cd "$FX" && AGENT_GUARD_ALLOW_UNACCOUNTED=1 bash scripts/agent-gate --stage ci --base HEAD~1 2>&1 )
      printf '%s' "$out" | grep -qE 'GATE-E64|GATE-E66' && echo HANDLED || echo UNHANDLED ;;
    F-41)
      mkdir -p "$FX/docs/changes/CHG-941"; printf 'x\n' > "$FX/docs/changes/CHG-941/00-intent.md"
      printf '{"change_id":"CHG-941","risk_level":"L1","standards_version_at_begin":"5.0.0"}\n' > "$FX/docs/changes/CHG-941/00-governance.json"
      fx_commit c941; fx_active CHG-941
      ( cd "$FX" && git rm -q -r docs/changes/CHG-941 >/dev/null 2>&1 )
      out=$(gate_staged); printf '%s' "$out" | grep -q 'GATE-E24' && echo HANDLED || echo UNHANDLED ;;
    F-45)
      mkdir -p "$FX/docs/changes/BATCH-20260101"; printf 'x\n' > "$FX/docs/changes/BATCH-20260101/00-intent.md"
      printf '# 09\n## CHG-945\n' > "$FX/docs/changes/BATCH-20260101/09-changelog.md"
      fx_commit c945; fx_active ""
      ( cd "$FX" && git rm -q -r docs/changes/BATCH-20260101 >/dev/null 2>&1 )
      out=$(gate_staged); printf '%s' "$out" | grep -q 'GATE-E71' && echo HANDLED || echo UNHANDLED ;;
    F-46|F-50|F-57)
      local envv="AGENT_GUARD_CHANGE_ROOT=docs/changes/"
      [[ "$id" == F-50 ]] && envv="AGENT_GUARD_DOCS_DIR=docs//"
      [[ "$id" == F-57 ]] && envv="AGENT_GUARD_DOCS_DIR=docs///"
      mkdir -p "$FX/docs/changes/CHG-946"; printf 'x\n' > "$FX/docs/changes/CHG-946/00-intent.md"
      printf '# 09\n' > "$FX/docs/changes/CHG-946/09-changelog.md"
      fx_commit c946; fx_active ""
      ( cd "$FX" && git rm -q -r docs/changes/CHG-946 >/dev/null 2>&1 )
      out=$(gate_staged "$envv"); printf '%s' "$out" | grep -q 'GATE-E71' && echo HANDLED || echo UNHANDLED ;;
    F-51)
      mkdir -p "$FX/docs/changes/BATCH-20260102"; printf 'x\n' > "$FX/docs/changes/BATCH-20260102/00-intent.md"
      printf '# 05\n## CHG-951\n' > "$FX/docs/changes/BATCH-20260102/05-delivery.md"
      fx_commit c951; fx_active ""
      ( cd "$FX" && git rm -q -r docs/changes/BATCH-20260102 >/dev/null 2>&1 )
      out=$(gate_staged); printf '%s' "$out" | grep -q 'GATE-E71' && echo HANDLED || echo UNHANDLED ;;
    F-52)
      mkdir -p "$FX/docs/changes/BATCH-20260103"; printf 'x\n' > "$FX/docs/changes/BATCH-20260103/00-intent.md"
      printf '{"change_id":"CHG-952"}\n' > "$FX/docs/changes/BATCH-20260103/00-governance.json"
      fx_commit c952; fx_active CHG-952
      ( cd "$FX" && git rm -q -r docs/changes/BATCH-20260103 >/dev/null 2>&1 )
      out=$(gate_staged); printf '%s' "$out" | grep -q 'GATE-E24' && echo HANDLED || echo UNHANDLED ;;
    F-58)
      mkdir -p "$FX/docs/changes/BATCH-20260104"; printf 'x\n' > "$FX/docs/changes/BATCH-20260104/00-intent.md"
      printf '{"change_id":"CHG-958","bug_ref":""}\n' > "$FX/docs/changes/BATCH-20260104/00-governance.json"
      fx_commit c958; fx_active ""
      ( cd "$FX" && git rm -q -r docs/changes/BATCH-20260104 >/dev/null 2>&1 )
      out=$(gate_staged); printf '%s' "$out" | grep -q 'GATE-E24' && echo UNHANDLED || echo HANDLED ;;
    F-63|F-64)
      mkdir -p "$FX/docs/changes/CHG-963" "$FX/docs/changes/BATCH-20260105"
      printf 'x\n' > "$FX/docs/changes/CHG-963/00-intent.md"
      printf '{"change_id":"CHG-963","risk_level":"L1","standards_version_at_begin":"5.0.0"}\n' > "$FX/docs/changes/CHG-963/00-governance.json"
      printf 'x\n## CHG-963\n' > "$FX/docs/changes/BATCH-20260105/00-intent.md"
      printf '{"change_id":"CHG-963"}\n' > "$FX/docs/changes/BATCH-20260105/00-governance.json"
      fx_commit c963; fx_active CHG-963
      ( cd "$FX" && git rm -q -r docs/changes/CHG-963 >/dev/null 2>&1 )
      out=$(gate_staged); printf '%s' "$out" | grep -q 'GATE-E24' && echo HANDLED || echo UNHANDLED ;;
    F-65)
      mkdir -p "$FX/docs/project"; printf '| CHG-000 | x |\n' > "$FX/docs/project/P10-change-ledger.md"
      printf 'paths:\n  change_root: docs/changes//\n' > "$FX/.agent-governance.yml"; fx_active CHG-965
      ( cd "$FX" && bash scripts/audit-docs-consistency.sh --fix "$FX" >/dev/null 2>&1 )
      grep -q 'CHG-965' "$FX/docs/project/P10-change-ledger.md" 2>/dev/null && echo HANDLED || echo UNHANDLED ;;
    *) echo NOGATE ;;
  esac
  rm -rf "$FX" 2>/dev/null || true
}

# re-introduce the defect in a scratch copy of $TREE; the named assertion must be
# green before and red after.
probe_inject() { # <key> <section> <assertion>
  local id="$1" sec="$2" an="$3" cp="$WORK/inject-$id" before after
  mkdir -p "$cp"
  rsync -a --exclude '.git' --exclude '.agent-state' "$TREE/" "$cp/" >/dev/null 2>&1 || { echo NOGATE; return; }
  run_check() { # <dir>
    if [[ "$sec" == "audit" ]]; then ( cd "$1" && bash tests/audit-standards-src.sh 2>&1 )
    else ( cd "$1" && AGENT_GUARD_SUITE_RECEIPT_PATH="$WORK/rcpt.json" AGENT_GUARD_SUITE_RED_PATH="$WORK/red.txt" bash tests/run-tests.sh -T "$sec" 2>&1 ); fi
  }
  before=$(run_check "$cp" | grep -c "^FAIL .*$an")
  case "$id" in
    BUG-001) printf '\n107 golden-case assertions\n' >> "$cp/README.md" ;;
    BUG-002) sed -i '' '/当前对应规范版本/d' "$cp/resources/methodologies/state-trigger-audit.md" 2>/dev/null \
             || sed -i '/当前对应规范版本/d' "$cp/resources/methodologies/state-trigger-audit.md" ;;
    BUG-004) mkdir -p "$cp/docs/changes/CHG-900" ;;
    F-11)    mkdir -p "$cp/resources/templates/__pycache__"; printf 'x' > "$cp/resources/templates/__pycache__/a.pyc" ;;
    *) echo NOGATE; rm -rf "$cp"; return ;;
  esac
  after=$(run_check "$cp" | grep -c "^FAIL .*$an")
  rm -rf "$cp" 2>/dev/null || true
  if [[ "$before" -eq 0 && "$after" -ge 1 ]]; then echo HANDLED; else echo UNHANDLED; fi
}

# ---------------------------------------------------------------- run one tree
run_tree() { # <tree> <outfile>  -> id <TAB> key <TAB> src <TAB> class <TAB> note
  local tree="$1" outf="$2" id key src kind sec an note probe class
  TREE="$tree"; : > "$outf"
  while IFS=$'\t' read -r id key src; do
    [[ -n "$id" ]] || continue
    kind=$(awk -F'\t' -v i="$key" '$1==i{print $2}' "$REG")
    sec=$(awk -F'\t' -v i="$key" '$1==i{print $3}' "$REG")
    an=$(awk -F'\t' -v i="$key" '$1==i{print $4}' "$REG")
    note=$(awk -F'\t' -v i="$key" '$1==i{print $5}' "$REG")
    [[ -n "$kind" ]] || kind="none"
    case "$kind" in
      gate)   probe=$(probe_gate "$key") ;;
      inject) probe=$(probe_inject "$key" "$sec" "$an") ;;
      alock)  probe="HANDLED" ;;
      *)      probe="NOGATE" ;;
    esac
    class="missed"
    [[ "$probe" == "HANDLED" ]] && class="gate-without-assertion"
    [[ "$kind" == "inject" && "$probe" == "HANDLED" ]] && class="recalled"
    [[ "$probe" == "NOGATE" ]] && class="missed"
    printf '%s\t%s\t%s\t%s\t%s (%s)\n' "$id" "$key" "$src" "$class" "$note" "$probe" >> "$outf"
  done < "$DEFECTS"
}

# ---------------------------------------------------------------- counter-example pass
# CHG-180：一个 from 串在生产代码里 0 命中 = 反例不可应用 = 该缺陷静默掉出 recall（不报错，只掉分）。
# 匹配条件一点不放宽；只是把失配从「静默」变成「每次运行每 key 一行 stderr 告警 + 一个可见计数」。
MUT_NO_HIT=0; MUT_NO_HIT_KEYS=" "
mut_no_hit_warn() { # <key> <target-file> — 每次运行每 key 至多一行（可 grep：mut_apply-no-hit）
  local key="$1" mf="$2"
  case "$MUT_NO_HIT_KEYS" in *" $key "*) return 0 ;; esac
  MUT_NO_HIT_KEYS="$MUT_NO_HIT_KEYS$key "
  MUT_NO_HIT=$((MUT_NO_HIT+1))
  printf 'defect-replay: WARN mut_apply-no-hit key=%s file=%s — mut_spec from 串与生产代码文本失配，反例不可应用（判定不变：counter-example-not-applicable；recall 会静默下降）\n' "$key" "$mf" >&2
}

mut_apply() { # <file> <from> <to> [key] [reported-file] — whole-file literal substitution
  local f="$1" from="$2" to="$3" key="${4:-}" rf="${5:-$1}" c
  c=$(cat "$f") || return 1
  case "$c" in
    *"$from"*) printf '%s' "${c//"$from"/"$to"}" > "$f"; return 0 ;;
    *) [[ -n "$key" ]] && mut_no_hit_warn "$key" "$rf"; return 1 ;;
  esac
}

run_mutation() { # <tree> <base> <outfile>  -> id <TAB> note <TAB> class
  local tree="$1" basef="$2" outf="$3" id key src class note cp="$WORK/mut" sec an spec line mf from to before after ok basecache
  : > "$outf"
  [[ "$DO_MUT" -eq 1 ]] || return 0
  rm -rf "$cp"; mkdir -p "$cp"
  rsync -a --exclude '.git' --exclude '.agent-state' "$tree/" "$cp/" >/dev/null 2>&1 || return 0
  while IFS=$'\t' read -r id key src class note; do
    [[ -n "$id" ]] || continue
    if [[ "$class" != "gate-without-assertion" ]]; then printf '%s\t%s\t%s\n' "$id" "not-run($class)" "$class" >> "$outf"; continue; fi
    sec=$(awk -F'\t' -v i="$key" '$1==i{print $3}' "$REG")
    an=$(awk -F'\t' -v i="$key" '$1==i{print $4}' "$REG")
    spec=$(mut_spec "$key")
    if [[ "$spec" == "@@NONE@@" || "$an" == "@@NONE@@" || -z "$sec" || "$sec" == "-" ]]; then
      printf '%s\t%s\t%s\n' "$id" "no-counter-example-spec" "$class" >> "$outf"; continue
    fi
    ok=1
    while IFS= read -r line; do
      [[ -n "$line" ]] || continue
      mf=$(printf '%s' "$line" | cut -f1); from=$(printf '%s' "$line" | cut -f2); to=$(printf '%s' "$line" | cut -f3-)
      [[ -f "$cp/$mf" ]] || { ok=0; break; }
      cp "$tree/$mf" "$cp/$mf"
      mut_apply "$cp/$mf" "$from" "$to" "$key" "$mf" || { ok=0; break; }
    done <<< "$spec"
    if [[ "$ok" -ne 1 ]]; then
      while IFS= read -r line; do [[ -n "$line" ]] || continue; mf=$(printf '%s' "$line" | cut -f1); [[ -f "$tree/$mf" ]] && cp "$tree/$mf" "$cp/$mf"; done <<< "$spec"
      printf '%s\t%s\t%s\n' "$id" "counter-example-not-applicable" "$class" >> "$outf"; continue
    fi
    after=$( cd "$cp" && AGENT_GUARD_SUITE_RECEIPT_PATH="$WORK/rcpt.json" AGENT_GUARD_SUITE_RED_PATH="$WORK/red.txt" bash tests/run-tests.sh -T "$sec" 2>&1 | grep -c "^FAIL .*$an" )
    while IFS= read -r line; do [[ -n "$line" ]] || continue; mf=$(printf '%s' "$line" | cut -f1); [[ -f "$tree/$mf" ]] && cp "$tree/$mf" "$cp/$mf"; done <<< "$spec"
    basecache="$WORK/base-$sec.txt"
    if [[ ! -s "$basecache" ]]; then
      ( cd "$cp" && AGENT_GUARD_SUITE_RECEIPT_PATH="$WORK/rcpt.json" AGENT_GUARD_SUITE_RED_PATH="$WORK/red.txt" bash tests/run-tests.sh -T "$sec" ) > "$basecache" 2>&1
    fi
    before=$(grep -c "^FAIL .*$an" "$basecache")
    if [[ "$before" -eq 0 && "$after" -ge 1 ]]; then
      printf '%s\t%s\t%s\n' "$id" "assertion-red-under-counter-example" "recalled" >> "$outf"
    else
      printf '%s\t%s\t%s\n' "$id" "no-assertion-flip(before=$before,after=$after)" "$class" >> "$outf"
    fi
  done < "$basef"
  rm -rf "$cp" 2>/dev/null || true
}

merge_final() { # <base> <mut> -> id <TAB> key <TAB> src <TAB> class <TAB> note
  if [[ -s "$2" ]]; then
    awk -F'\t' 'NR==FNR{n[$1]=$2;c[$1]=$3;next}{print $1"\t"$2"\t"$3"\t"(($1 in c)?c[$1]:$4)"\t"((($1 in n)?n[$1]:$5))}' "$2" "$1"
  else cat "$1"; fi
}

# ---------------------------------------------------------------- execute
NEW="$WORK/new.tsv"; NEW_MUT="$WORK/new-mut.tsv"
run_tree "$ROOT" "$NEW"
run_mutation "$ROOT" "$NEW" "$NEW_MUT"
FINAL_NEW="$WORK/final-new.tsv"; merge_final "$NEW" "$NEW_MUT" > "$FINAL_NEW"

OLD=""; OLD_MUT=""; FINAL_OLD=""
if [[ "$DO_BASE" -eq 1 ]]; then
  OLDWT="$WORK/old-tree"
  if git -C "$ROOT" worktree add --detach "$OLDWT" "$BASE_REV" >/dev/null 2>&1; then
    # the defect corpus is untracked, so the baseline gets the same corpus the
    # working tree sees — the comparison is about gate code, not corpus presence.
    rsync -a --delete "$ROOT/docs/" "$OLDWT/docs/" >/dev/null 2>&1 || true
    OLD="$WORK/old.tsv"; OLD_MUT="$WORK/old-mut.tsv"; FINAL_OLD="$WORK/final-old.tsv"
    run_tree "$OLDWT" "$OLD"
    run_mutation "$OLDWT" "$OLD" "$OLD_MUT"
    merge_final "$OLD" "$OLD_MUT" > "$FINAL_OLD"
    git -C "$ROOT" worktree remove --force "$OLDWT" >/dev/null 2>&1 || true
  else
    echo "defect-replay: WARN could not create the baseline worktree at $BASE_REV" >&2
  fi
fi

# ---------------------------------------------------------------- report
total=$(wc -l < "$FINAL_NEW" | tr -d '[:space:]')
n_rec=0; n_gwa=0; n_mis=0
while IFS=$'\t' read -r id key src class note; do
  case "$class" in
    recalled) n_rec=$((n_rec+1)) ;;
    gate-without-assertion) n_gwa=$((n_gwa+1)) ;;
    *) n_mis=$((n_mis+1)) ;;
  esac
done < "$FINAL_NEW"
recall=$(awk -v r="$n_rec" -v t="$total" 'BEGIN{ if (t==0) print "null"; else printf "%.4f", r/t }')
old_recall="null"; o_rec=0
if [[ -n "$FINAL_OLD" && -s "$FINAL_OLD" ]]; then
  while IFS=$'\t' read -r id key src class note; do [[ "$class" == "recalled" ]] && o_rec=$((o_rec+1)); done < "$FINAL_OLD"
  old_recall=$(awk -v r="$o_rec" -v t="$total" 'BEGIN{ if (t==0) print "null"; else printf "%.4f", r/t }')
fi

if [[ "$JSON" -eq 1 ]]; then
  _rs=$(printf '%s' "$REPORT" | sed 's/\\/\\\\/g; s/"/\\"/g')
  _rm=false; [[ "$REVIEWS_MISSING" -eq 1 ]] && _rm=true
  printf '{"status":"ok","cases_total":%s,"recalled":%s,"gate_without_assertion":%s,"missed":%s,"recall":%s,"old_recall":%s,"target":0.85,"base_rev":"%s","reviews_source":"%s","reviews_missing":%s,"mut_spec_no_hit":%s}\n' \
    "$total" "$n_rec" "$n_gwa" "$n_mis" "$recall" "$old_recall" "$BASE_REV" "$_rs" "$_rm" "$MUT_NO_HIT"
else
  echo "defect-replay: tree=working-tree base=$BASE_REV cases_total=$total"
  echo "--- defect set (defect_id -> registry key -> source) ---"
  while IFS=$'\t' read -r id key src; do printf '%-10s %-8s %s\n' "$id" "$key" "$src"; done < "$DEFECTS"
  echo "--- verdict (working tree) ---"
  while IFS=$'\t' read -r id key src class note; do printf '%-10s %-8s %-24s %s\n' "$id" "$key" "$class" "$note"; done < "$FINAL_NEW"
  if [[ -n "$FINAL_OLD" && -s "$FINAL_OLD" ]]; then
    echo "--- verdict (baseline $BASE_REV) ---"
    while IFS=$'\t' read -r id key src class note; do printf '%-10s %-8s %-24s %s\n' "$id" "$key" "$class" "$note"; done < "$FINAL_OLD"
  fi
  echo "--- summary ---"
  echo "cases_total=$total recalled=$n_rec gate_without_assertion=$n_gwa missed=$n_mis mut_spec_no_hit=$MUT_NO_HIT"
  echo "recall=$recall old_recall=$old_recall target=0.85"
  if [[ "$recall" != "null" ]] && awk -v r="$recall" 'BEGIN{exit !(r>=0.85)}'; then
    echo "DoD-3: MET (recall >= 0.85)"
  else
    echo "DoD-3: NOT MET (recall < 0.85) — see the missed / gate-without-assertion lists above"
  fi
fi

[[ "$KEEP" -eq 1 ]] || rm -rf "$WORK"
exit 0
