#!/usr/bin/env bash
# mutation-check.sh — prove the fast checkers actually go red (checker self-test).
#
#   mutation-check.sh                 # control + every fixed mutation
#   mutation-check.sh --list          # enumerate mutation names
#   mutation-check.sh --only NAME     # run one mutation (NAME from --list)
#   mutation-check.sh --root DIR      # mutate a copy of another checkout
#
# Each mutation gets a throwaway copy of the tracked working tree (plus untracked
# source-layer files), is mutated THERE, and the relevant fast checker must exit
# non-zero. Live files are never written: the whole git-visible face is content-
# hashed before and after the sweep, and the un-mutated control run of both
# checkers must stay green before and after (auto re-green).
#
# Fixed mutations: version-drift (DS footer), gate-version-drift (gate template),
# baseline-missing (tests/.suite-baseline), readme-count-drift (README claim),
# hot-e156-removed (agent-gate.sh loses its freeze-window call; caught by the source audit).
# TMPDIR is redirected per run so the generator's audit-last scratch file cannot
# leak between copies. Zero deps: bash 3.2+, git, sed, cp, cmp, cksum, cut, diff.
#
# Source-layer only (NOT shipped with the Skill).
set -uo pipefail
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
ONLY=""
REPLAY=""
LIST=0
while [ $# -gt 0 ]; do
  case "$1" in
    --root) { [ $# -ge 2 ] && [ -n "$2" ]; } || { echo "mutation-check: --root needs a value" >&2; exit 2; }; ROOT="$2"; shift 2 ;;
    --only) { [ $# -ge 2 ] && [ -n "$2" ]; } || { echo "mutation-check: --only needs a value" >&2; exit 2; }; ONLY="$2"; shift 2 ;;
    --replay) { [ $# -ge 2 ] && [ -n "$2" ]; } || { echo "mutation-check: --replay needs a value" >&2; exit 2; }; REPLAY="$2"; shift 2 ;;
    --list) LIST=1; shift ;;
    -h|--help) awk 'NR>1 && /^#/{sub(/^# ?/,"");print;next} NR>1{exit}' "$0"; exit 0 ;;
    *) echo "mutation-check: unknown argument '$1'" >&2; exit 2 ;;
  esac
done
[ -d "$ROOT" ] || { echo "mutation-check: root not found: $ROOT" >&2; exit 2; }
ROOT=$(cd "$ROOT" && pwd)
# The header already advertised this file as a lib consumer; make it true. One
# baseline-number parser instead of two (v3.87.0 R4, finding #9).
[ -f "$ROOT/scripts/dev/lib-source-facts.sh" ] \
  || { echo "mutation-check: scripts/dev/lib-source-facts.sh is required under $ROOT" >&2; exit 2; }
source "$ROOT/scripts/dev/lib-source-facts.sh"

NAMES=(version-drift gate-version-drift baseline-missing readme-count-drift hot-e156-removed)
# the file each mutation is expected to change inside the copy
case "$LIST" in
  1) printf '%s\n' "${NAMES[@]}"; exit 0 ;;
esac

DS_VERSION=$(sed -nE 's/.*规范版本：v([0-9]+\.[0-9]+\.[0-9]+).*/\1/p' "$ROOT/resources/DEVELOPMENT_STANDARDS.md" 2>/dev/null | head -n 1)
[ -n "$DS_VERSION" ] || { echo "mutation-check: cannot read the DS footer version" >&2; exit 2; }
SUITE_N=$(sf_baseline_num "$ROOT/tests/.suite-baseline")
[ -n "$SUITE_N" ] || { echo "mutation-check: tests/.suite-baseline must hold a number" >&2; exit 2; }

WORK_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/mutation-check.XXXXXX") || { echo "mutation-check: mktemp failed" >&2; exit 2; }
cleanup() { rm -rf "$WORK_ROOT" 2>/dev/null || true; }
trap cleanup EXIT INT TERM

# --- the two fast checkers under test ---
CHECK_RELEASE="bash scripts/release.sh check"
CHECK_BASELINE="bash scripts/dev/update-assertion-count.sh --check --from-baseline"
# CHG-159 REQ-1473: the hot-path freeze check (GATE-E156) lives in agent-gate.sh, which neither
# fast checker above reads; the source audit (A66) is the one that pins its call site.
CHECK_AUDIT="bash tests/audit-standards-src.sh"

copy_tree() { # dest
  local dest="$1" paths p
  mkdir -p "$dest" || return 1
  # CHG-159: core.quotepath=false, otherwise non-ASCII names (能力对比分析.md) come back as quoted
  # octal escapes, fail the -f test below and are silently left out of the fixture copy.
  paths=$( { git -c core.quotepath=false -C "$ROOT" ls-files 2>/dev/null; git -c core.quotepath=false -C "$ROOT" status --porcelain 2>/dev/null | sed -e 's/^...//' -e 's/^.* -> //'; } | sort -u )
  # CHG-180 M-1858: the snapshot banner's target is gitignored, so git ls-files cannot see it.
  [ -f "$ROOT/docs/changes/CHG-179/hard-gate-set.md" ] && paths=$(printf '%s\ndocs/changes/CHG-179/hard-gate-set.md' "$paths")
  while IFS= read -r p; do
    [ -n "$p" ] || continue
    [ -f "$ROOT/$p" ] || continue
    mkdir -p "$dest/$(dirname "$p")" || return 1
    cp "$ROOT/$p" "$dest/$p" || return 1
  done <<EOF
$paths
EOF
  ( cd "$dest" && git init -q && git config user.email mutation@example.invalid \
      && git config user.name mutation && git add -A >/dev/null 2>&1 \
      && git commit -qm "mutation fixture" >/dev/null 2>&1 ) || return 1
  return 0
}

run_checker() { # dest command -> rc
  local dest="$1" cmd="$2"
  ( cd "$dest" && TMPDIR="$dest/.tmp" bash -c "$cmd" ) >/dev/null 2>&1
  echo $?
}

FAILED=0

# Whole-face live proof (v3.87.0 R4, finding #12): the earlier guard cmp'd five
# hand-picked files, so a mutation leaking into any other live file went
# unreported. Every path git can see — tracked plus untracked-but-not-ignored —
# is hashed by content, so a content change, an added file and a deletion all
# show up. gitignored paths (.agent-state, docs/) are excluded by construction,
# which is what keeps the fixture's own scratch writes out of the comparison.
live_state() {
  local p
  { git -c core.quotepath=false -C "$ROOT" ls-files 2>/dev/null; git -c core.quotepath=false -C "$ROOT" ls-files --others --exclude-standard 2>/dev/null; } \
  | sort -u | while IFS= read -r p; do
      [ -f "$ROOT/$p" ] || continue
      printf '%s %s\n' "$(cksum < "$ROOT/$p" | cut -d' ' -f1,2)" "$p"
    done
}
SNAP_BEFORE="$WORK_ROOT/live-before.lst"
SNAP_AFTER="$WORK_ROOT/live-after.lst"

verify_live_untouched() { # label
  local label="$1"
  live_state > "$SNAP_AFTER" || { printf 'FAIL %s: cannot re-hash the working tree\n' "$label" >&2; return 1; }
  cmp -s "$SNAP_BEFORE" "$SNAP_AFTER" && return 0
  printf 'FAIL %s: the live tree changed during the sweep\n' "$label" >&2
  diff "$SNAP_BEFORE" "$SNAP_AFTER" | head -n 20 >&2
  return 1
}

# --- control: the un-mutated copy must keep both checkers green ---
control_run() { # label
  local label="$1" rc_rel rc_base
  local dest="$WORK_ROOT/$label"
  mkdir -p "$dest/.tmp" || return 1
  copy_tree "$dest" || { echo "FAIL $label: cannot build the fixture copy" >&2; return 1; }
  rc_rel=$(run_checker "$dest" "$CHECK_RELEASE")
  rc_base=$(run_checker "$dest" "$CHECK_BASELINE")
  if [ "$rc_rel" -eq 0 ] && [ "$rc_base" -eq 0 ]; then
    printf 'ok   %-22s control green (release=%s baseline=%s)\n' "$label" "$rc_rel" "$rc_base"
    return 0
  fi
  printf 'FAIL %-22s control is not green (release=%s baseline=%s) — fix the checker before mutating\n' "$label" "$rc_rel" "$rc_base" >&2
  return 1
}

mutate() { # name dest
  local name="$1" dest="$2" f tmp
  case "$name" in
    version-drift)
      f="$dest/resources/DEVELOPMENT_STANDARDS.md"
      tmp="$f.mut"
      printf '规范版本：v0.0.0\n' > "$tmp" && cat "$f" >> "$tmp" && mv "$tmp" "$f"
      ;;
    gate-version-drift)
      f="$dest/resources/templates/lib-gate-evidence.sh"
      tmp="$f.mut"
      # v4.4.0 (CHG-148, FU-1012): the receipt version derives from the DS
      # footer, so the mutation target moved from the (removed) hardcoded
      # literal to the derived emitter call — release check must still go red.
      sed 's/gate_receipt_json "\$vc_gver"/gate_receipt_json "0.0.0"/' "$f" > "$tmp" && mv "$tmp" "$f"
      ;;
    baseline-missing)
      rm -f "$dest/tests/.suite-baseline"
      ;;
    readme-count-drift)
      f="$dest/README.md"
      tmp="$f.mut"
      sed "s/($SUITE_N golden-case assertions)/(9999 golden-case assertions)/" "$f" > "$tmp" && mv "$tmp" "$f"
      ;;
    hot-e156-removed)
      # CHG-159 REQ-1473: drop the hot-path freeze-window call so GATE-E156 silently stops firing.
      f="$dest/resources/templates/agent-gate.sh"
      tmp="$f.mut"
      sed '/^      validate_freeze_window "\$file"$/d' "$f" > "$tmp" && mv "$tmp" "$f"
      ;;
    *) echo "mutation-check: unknown mutation '$name'" >&2; return 2 ;;
  esac
}

# which checker each mutation is responsible for
checker_for() { # name
  case "$1" in
    version-drift|gate-version-drift) printf '%s\n' "$CHECK_RELEASE" ;;
    baseline-missing|readme-count-drift) printf '%s\n' "$CHECK_BASELINE" ;;
    hot-e156-removed) printf '%s\n' "$CHECK_AUDIT" ;;
  esac
}

# the file each mutation is expected to change in the copy
target_for() { # name
  case "$1" in
    version-drift) printf 'resources/DEVELOPMENT_STANDARDS.md\n' ;;
    gate-version-drift) printf 'resources/templates/lib-gate-evidence.sh\n' ;;
    baseline-missing) printf 'tests/.suite-baseline\n' ;;
    readme-count-drift) printf 'README.md\n' ;;
    hot-e156-removed) printf 'resources/templates/agent-gate.sh\n' ;;
  esac
}

# did the mutation actually land in the copy (and only as intended)?
mutation_applied() { # name dest
  local name="$1" dest="$2" target
  target=$(target_for "$name")
  if [ "$name" = "baseline-missing" ]; then
    [ ! -f "$dest/$target" ]
  else
    [ -f "$dest/$target" ] && ! cmp -s "$ROOT/$target" "$dest/$target"
  fi
}

live_state > "$SNAP_BEFORE" || { echo "mutation-check: cannot hash the live tree" >&2; exit 2; }
# An empty listing means git could not see this root at all — comparing two empty
# files would be green without proving anything.
[ -s "$SNAP_BEFORE" ] || { echo "mutation-check: the live tree has no git-visible files to hash: $ROOT" >&2; exit 2; }

control_run control-before || FAILED=1

# --- CHG-179 counter-examples (opt-in: --replay <section>) ---------------------
# defect-replay.sh only scores a defect "recalled" when a tree assertion turns red
# once the production fix is broken. These are those counter-examples: each one
# breaks a named production fix inside a throwaway copy and requires the paired
# T48 assertion to flip from green to red, so no new assertion can stay vacuous
# (CHG-178 F-66/F-67). Source-layer only; the live tree is never written.
REPLAY_MUTS="bug-003-nc-e08 bug-005-bug-groups f-02-fastpath-args f-03-on-staged-scope f-07-v5-narrowing f-08-p10-single-slash f-20-loc-source f-28-review-plan-write f-36-ci-deletion tier3-warn-silent tier3-tier-check-dropped f-p01-v5-begin f-p02-v5-lock f-p02c-anchor-re f-p03-v5-confirm f-p04-v5-debt f-p02-legacy-lock f-p02-legacy-begin f-p03-legacy-confirm f-p04-debt-miss"
# CHG-180: one counter-example per TC-1841..TC-1862 assertion face. Each entry reverts ONE
# production fix, so the paired assertion must flip green -> red (never vacuous, CHG-178 F-66/F-67).
REPLAY_MUTS="$REPLAY_MUTS m-1841-behavior-authority m-1842-row-scope m-1843-underreport m-1844-roundtrip-behavior m-1845-backfill-status m-1846-map-three-proofs m-1847-unverified-status m-1848-v5-comm05 m-1849-dp-layout m-1850-v5-skip m-1851-bump-early-exit m-1852-bump-idempotent m-1853-carrier-disagree m-1854-dp-existence m-1855-md-header-cols m-1856-e01-hard m-1856-e01-tier m-1857-fix-empty-guard m-1859-nearest-pair m-1860-reviews-failclosed m-1861-dedup m-1862-piped-predicate"
# M-1858's target lives under gitignored docs/ (source-repo working tree only): it joins the
# replay set only when the file is present, and copy_tree carries it into the fixture copy.
if [ -s "$ROOT/docs/changes/CHG-179/hard-gate-set.md" ]; then
  REPLAY_MUTS="$REPLAY_MUTS m-1858-snapshot-banner"
fi

replay_spec() { # <name> -> "<file>\t<exact from>\t<exact to>"
  case "$1" in
    bug-003-nc-e08)        printf '%s\t%s\t%s\n' 'resources/templates/new-change.sh' '[[ ! -e "$d" ]] || die "NC-E08: $d already exists — open a new change id"' ':' ;;
    bug-005-bug-groups)    printf '%s\t%s\t%s\n' 'resources/templates/lib-gate-docs.sh' 'for group in "$bugs_root"/BUG-*/ "$bugs_root"/BATCH-*/BUG-*/; do' 'for group in "$bugs_root"/BUG-*/; do' ;;
    f-02-fastpath-args)    printf '%s\t%s\t%s\n' 'resources/templates/lib-gate-cold.sh' '"$_bm_base" "$_bm_hard" <<< "$_raw" && return 0' '"$_bm_base" <<< "$_raw" && return 0' ;;
    f-03-on-staged-scope)  printf '%s\t%s\t%s\n' 'resources/templates/lib-gate-staged.sh' 'f && /^[^[:space:]#]/{f=0} f && /^[[:space:]]*-[[:space:]]/' 'f && /^[^[:space:]#]/{f=0} /^[^[:space:]#]/{f=1;li=-1} f && /^[[:space:]]*-[[:space:]]/' ;;
    f-07-v5-narrowing)     printf '%s\t%s\t%s\n' 'resources/templates/lib-gate-docs.sh' '[[ -s "$d/03-verify.md" ]] || die_e48 "cannot finish: missing $d/03-verify.md (v5 layout)"' ':' ;;
    f-08-p10-single-slash) printf '%s\t%s\t%s\n' 'resources/templates/audit-docs-consistency.sh' '_cr="${_cr%"${_cr##*[!/]}"}"' ':' ;;
    f-20-loc-source)       printf '%s\t%s\t%s\n' 'resources/templates/lib-gate-review.sh' '$(git diff --cached --numstat 2>/dev/null | awk ' '$(git diff --cached --shortstat 2>/dev/null | awk ' ;;
    f-28-review-plan-write) printf '%s\t%s\t%s\n' 'resources/templates/lib-gate-review.sh' 'f="$repo_root/.agent-state/review-plan.json"' 'f="/dev/null/review-plan.json"' ;;
    f-36-ci-deletion)      printf '%s\t%s\t%s\n' 'resources/templates/lib-gate-staged.sh' 'git diff --name-only --diff-filter=ACMRDT "$base"...HEAD' 'git diff --name-only --diff-filter=ACMRT "$base"...HEAD' ;;
    # CHG-179 REQ-1795: the two halves every downgrade assertion pins.
    tier3-warn-silent)     printf '%s\t%s\t%s\n' 'resources/templates/lib-gate-staged.sh' 'echo "agent-gate: WARN [Tier3-Retire @ $site] ${c#GATE-}: $m" >&2' ':' ;;
    tier3-tier-check-dropped) printf '%s\t%s\t%s\n' 'resources/templates/lib-gate-staged.sh' '[[ "$tier" == Tier3-Retire ]] || { die "$c: $m"; return 2; }' ':' ;;
    # CHG-179 F-P01/P02/P03/P04 — the v5 default-layout closure semantics. Each entry
    # reverts ONE production fix back to its existence-level form, so the paired
    # end-to-end T48 assertion must flip from green to red.
    f-p01-v5-begin)        printf '%s\t%s\t%s\n' 'resources/templates/lib-gate-staged.sh' '&& grep -qE "$(anchor_re "$id")" "$d/05-delivery.md" 2>/dev/null; }' '; }' ;;
    f-p02-v5-lock)         printf '%s\t%s\t%s\n' 'resources/templates/lib-gate-staged.sh' '&& _cc=$(git show "HEAD:$d/05-delivery.md" 2>/dev/null) && grep -qE "$(anchor_re "$cid")" <<< "$_cc"; }' '; }' ;;
    f-p02c-anchor-re)      printf '%s\t%s\t%s\n' 'resources/templates/lib-gate-staged.sh' '^##[[:space:]]+%s([[:space:]]|$)' '^##[[:space:]]+ZZZNEVER%s' ;;
    f-p03-v5-confirm)      printf '%s\t%s\t%s\n' 'resources/templates/lib-gate-docs.sh' '    validate_entry_confirmation "$id" "$d"' '    :' ;;
    f-p04-v5-debt)         printf '%s\t%s\t%s\n' 'resources/templates/lib-gate-staged.sh' '[[ -e "$d/05-delivery.md" ]] && grep -qE "$(anchor_re "$id")" "$d/05-delivery.md" 2>/dev/null && continue' '[[ -e "$d/05-delivery.md" ]] && continue' ;;
    # CHG-179 legacy parity — the legacy lanes must keep their pre-existing semantics,
    # so each legacy assertion gets its own counter-example (never vacuous).
    f-p02-legacy-lock)     printf '%s\t%s\t%s\n' 'resources/templates/lib-gate-staged.sh' 'elif git cat-file -e "HEAD:$d/09-changelog.md" 2>/dev/null' 'elif false' ;;
    f-p02-legacy-begin)    printf '%s\t%s\t%s\n' 'resources/templates/lib-gate-staged.sh' 'elif [[ -e "$d/09-changelog.md" || -L "$d/09-changelog.md" ]]' 'elif false' ;;
    f-p03-legacy-confirm)  printf '%s\t%s\t%s\n' 'resources/templates/lib-gate-docs.sh' '  validate_entry_confirmation "$id" "$d"' '  :' ;;
    f-p04-debt-miss)       printf '%s\t%s\t%s\n' 'resources/templates/lib-gate-staged.sh' ']] || miss=1' ']] || miss=0' ;;
    # ---- CHG-180 counter-examples (TC-1841..TC-1862) ----
    m-1841-behavior-authority) printf '%s\t%s\t%s\n' 'resources/templates/lib-gate-evidence.sh' '  if [[ -n "$rows" ]]; then' '  if false; then' ;;
    m-1842-row-scope)      printf '%s\t%s\t%s\n' 'resources/templates/lib-gate-evidence.sh' 'seg = substr(s, 1, i); s = substr(s, i + 1)' 'seg = s; s = ""' ;;
    m-1843-underreport)    printf '%s\t%s\t%s\n' 'resources/templates/lib-gate-evidence.sh' 'grep -qE '"'"'执行|退出码|台账|并发|状态|拦截|阻断'"'"' <(_spec_criteria "$spec" "$req")' 'false' ;;
    m-1844-roundtrip-behavior) printf '%s\t%s\t%s\n' 'resources/templates/lib-json.sh' 'st = jf(seg, "status"); bh = jf(seg, "behavior")' 'st = jf(seg, "status"); bh = ""' ;;
    m-1845-backfill-status) printf '%s\t%s\t%s\n' 'resources/templates/lib-gate-evidence.sh' 'rtvm_json_backfill_status "$d/rtvm.json" $tcs' ':' ;;
    m-1846-map-three-proofs) printf '%s\t%s\t%s\n' 'resources/templates/lib-gate-evidence.sh' 'elif [[ "$arg" != "$name" ]]; then out="$out $tc(断言名不逐字命中 $file:$ln)"; fi' 'elif false; then :; fi' ;;
    m-1847-unverified-status) printf '%s\t%s\t%s\n' 'resources/templates/lib-json.sh' '$5!="verified" && $5!="waived" { print $1 }' '{ print $1 }' ;;
    m-1848-v5-comm05)      printf '%s\t%s\t%s\n' 'resources/templates/lib-gate-docs.sh' 'local comm05="$d/00.5-communication.md" scope05; is_v5_core_layout "$d" && comm05="$d/01-brief.md"' 'local comm05="$d/00.5-communication.md" scope05' ;;
    m-1849-dp-layout)      printf '%s\t%s\t%s\n' 'resources/templates/lib-gate-docs.sh' '[[ -n "$v" && -s "$d/01-brief.md" && ! -e "$d/00-intent.md" ]] && { printf '"'"'%s'"'"' "$d/$v"; return 0; }' '[[ -n "$v" ]] && { printf '"'"'%s'"'"' "$d/$v"; return 0; }' ;;
    m-1850-v5-skip)        printf '%s\t%s\t%s\n' 'resources/templates/lib-gate-docs.sh' '  local intent_f; intent_f=$(dp "$d" 00-intent.md)' '  local intent_f; intent_f=$(dp "$d" 00-intent.md); is_v5_core_layout "$d" && return 0' ;;
    m-1851-bump-early-exit) printf '%s\t%s\t%s\n' 'scripts/release.sh' '  if [[ "$_stale" -eq 0 ]]; then echo "release: already at v$new" >&2; exit 0; fi' '  if [[ "$(footer_version resources/DEVELOPMENT_STANDARDS.md)" == "$new" ]]; then echo "release: already at v$new" >&2; exit 0; fi' ;;
    m-1852-bump-idempotent) printf '%s\t%s\t%s\n' 'scripts/release.sh' '  if [[ "$_stale" -eq 0 ]]; then echo "release: already at v$new" >&2; exit 0; fi' '  if false; then echo "release: already at v$new" >&2; exit 0; fi' ;;
    m-1853-carrier-disagree) printf '%s\t%s\t%s\n' 'scripts/release.sh' '  if [[ "$_distinct" -gt 1 ]]; then' '  if false; then' ;;
    m-1854-dp-existence)   printf '%s\t%s\t%s\n' 'resources/templates/lib-gate-docs.sh' '[[ -n "$v" && -s "$d/01-brief.md" && ! -e "$d/00-intent.md" ]] && { printf '"'"'%s'"'"' "$d/$v"; return 0; }' '[[ -n "$v" && -e "$d/$v" ]] && { printf '"'"'%s'"'"' "$d/$v"; return 0; }' ;;
    m-1855-md-header-cols) printf '%s\t%s\t%s\n' 'resources/templates/lib-json.sh' 'c1=trim($reqcol); c2=trim($descol); c3=trim($tcol); c4=trim($tccol); c5=(stcol>0 ? trim($stcol) : "")' 'c1=trim($2); c2=trim($3); c3=trim($4); c4=trim($5); c5=trim($6)' ;;
    m-1856-e01-hard)       printf '%s\t%s\t%s\n' 'resources/templates/agent-gate.sh' '_ag_git_info=$(git rev-parse --show-toplevel --git-path agent-governance/active-change 2>/dev/null) || die "GATE-E01: run inside a Git repository"' '_ag_git_info=$(git rev-parse --show-toplevel --git-path agent-governance/active-change 2>/dev/null) || true' ;;
    m-1856-e01-tier)       printf '%s\t%s\t%s\n' 'resources/templates/gate-policy.tsv' $'cd to your git repository root (or run git init) and re-run\tstandards §2.17.1\tTier0-Usage' $'cd to your git repository root (or run git init) and re-run\tstandards §2.17.1\tTier3-Retire' ;;
    m-1857-fix-empty-guard) printf '%s\t%s\t%s\n' 'resources/templates/lib-gate-cold.sh' '[[ -s "$d/01-brief.md" || -e "$d/00-intent.md" ]] || { echo "agent-gate: fix cannot infer a layout for $d' 'true || { echo "agent-gate: fix cannot infer a layout for $d' ;;
    m-1858-snapshot-banner) printf '%s\t%s\t%s\n' 'docs/changes/CHG-179/hard-gate-set.md' 'W6-b 时点快照，非活文档' 'W6-b 快照' ;;
    m-1859-nearest-pair)   printf '%s\t%s\t%s\n' 'resources/templates/lib-gate-evidence.sh' 'for (i=1; i<=nt; i++) for (j=1; j<=nr; j++) print tc[i] "\t" rq[j] }' 'for (i=1; i<=nt; i++) { j=1; print tc[i] "\t" rq[j] } }' ;;
    m-1860-reviews-failclosed) printf '%s\t%s\t%s\n' 'scripts/dev/defect-replay.sh' '[[ "$REVIEWS_EXPLICIT" -eq 0 ]] || { echo "defect-replay: no non-empty 07-review-report.md under $REVIEWS" >&2; exit 2; }' '[[ "$REVIEWS_EXPLICIT" -eq 0 ]] || REVIEWS_MISSING=1' ;;
    m-1861-dedup)          printf '%s\t%s\t%s\n' 'resources/templates/lib-json.sh' '| sort -u | tr '"'"'\n'"'"' '"'"' '"'"' | sed -e '"'"'s/[[:space:]]*$//'"'"'' '| tr '"'"'\n'"'"' '"'"' '"'"' | sed -e '"'"'s/[[:space:]]*$//'"'"'' ;;
    m-1862-piped-predicate) printf '%s\t%s\t%s\n' 'resources/templates/lib-gate-docs.sh' 'grep -q "既有范式关系" <(sed '"'"'s/<!--[^>]*-->//g'"'"' "$(dp "$d" 03-modification-plan.md)" 2>/dev/null)' 'sed '"'"'s/<!--[^>]*-->//g'"'"' "$(dp "$d" 03-modification-plan.md)" 2>/dev/null | grep -q "既有范式关系"' ;;
    *) return 1 ;;
  esac
}

replay_assertion() { # <name> -> the assertion that must turn red
  case "$1" in
    bug-003-nc-e08)        printf 'TC-1795 BUG-003 refusal names NC-E08\n' ;;
    bug-005-bug-groups)    printf 'TC-1795 BUG-005 day-batched defect group missing pieces is flagged\n' ;;
    f-02-fastpath-args)    printf 'TC-1795 F-02 emit_metrics hands lib-fastpath an accepted arg arity\n' ;;
    f-03-on-staged-scope)  printf 'TC-1795 F-03 on_staged outside static_checks is not a block key\n' ;;
    f-07-v5-narrowing)     printf 'TC-1795 F-07 v5 dir with a self-declared L1 risk is not a silent pass\n' ;;
    f-08-p10-single-slash) printf 'TC-1795 F-08 a single trailing slash on change_root still appends the P10 row\n' ;;
    f-20-loc-source)       printf 'TC-1795 F-20 guard and review-plan staged_loc share one source\n' ;;
    f-28-review-plan-write) printf 'TC-1795 F-28 review-plan write clears E142 on the same staged diff\n' ;;
    f-36-ci-deletion)      printf 'TC-1795 F-36 the CI lane still blocks a deletion-only commit\n' ;;
    tier3-warn-silent)     printf 'T52 E90 downgrades ui_change:true without a UJ\n' ;;
    tier3-tier-check-dropped) printf 'T52 E96 rejects a review without usability sign-off\n' ;;
    f-p01-v5-begin)        printf 'T48 TC-1796 F-P01 a v5 L2 skeleton with an anchor-less 05-delivery begins\n' ;;
    f-p02-v5-lock)         printf 'T48 TC-1796 F-P02 a committed v5 skeleton does not trip the E71 lock\n' ;;
    f-p02c-anchor-re)      printf 'T48 TC-1796 F-P02 a v5 dir closed by a 05-delivery anchor stays E71-frozen\n' ;;
    f-p03-v5-confirm)      printf 'T48 TC-1796 F-P03 a v5 L1 brief left at 待确认 is blocked by E83\n' ;;
    f-p04-v5-debt)         printf 'T48 TC-1796 F-P04 an unclosed v5 L2 debt blocks an unrelated business commit\n' ;;
    f-p02-legacy-lock)     printf 'T48 TC-1796 legacy: a committed legacy 09-changelog dir stays E71-frozen\n' ;;
    f-p02-legacy-begin)    printf 'T48 TC-1796 legacy: the same legacy dir cannot be begun again (E72)\n' ;;
    f-p03-legacy-confirm)  printf 'T48 TC-1796 legacy: an unconfirmed 00.5 is still blocked by E83\n' ;;
    f-p04-debt-miss)       printf 'T48 TC-1796 legacy: an unclosed legacy L2 debt still blocks an unrelated commit\n' ;;
    m-1841-behavior-authority) printf 'T48 TC-1841 explicit behavior is authoritative over the semantic channel\n' ;;
    m-1842-row-scope)      printf 'T48 TC-1842 a minified single-line rtvm.json yields the same per-row behavior as its multi-line twin\n' ;;
    m-1843-underreport)    printf 'T48 TC-1843 a runtime keyword in the criteria section refuses a behavior:false declaration\n' ;;
    m-1844-roundtrip-behavior) printf 'T48 TC-1844 the render/import round-trip keeps behavior and a missing field stays MISSING\n' ;;
    m-1845-backfill-status) printf 'T48 TC-1845 a valid mapping backfills status to verified without inventing a verified key\n' ;;
    m-1846-map-three-proofs) printf 'T48 TC-1846 weak mappings (absent file / out-of-range line / wrong name / file-only) are all refused and status stays pending\n' ;;
    m-1847-unverified-status) printf 'T48 TC-1847 a backfilled twin empties the unverified list while the pending twin still lists its REQ\n' ;;
    m-1848-v5-comm05)      printf 'T44 TC-1848 v5 check-confirm confirms without stderr noise\n' ;;
    m-1849-dp-layout)      printf 'T44 TC-1849 legacy dp resolves 00-intent.md\n' ;;
    m-1850-v5-skip)        printf 'T44 TC-1850 v5 anchor narrowing refuses and the message names the resolved piece only\n' ;;
    m-1851-bump-early-exit) printf 'T88 TC-1851 bump no longer early-exits when only the DS footer is ahead\n' ;;
    m-1852-bump-idempotent) printf 'T88 TC-1852 bump exits 0 with already-at and rewrites nothing when every carrier is at target\n' ;;
    m-1853-carrier-disagree) printf 'T88 TC-1853 inconsistent carriers exit 2, name the carriers and rewrite nothing\n' ;;
    m-1854-dp-existence)   printf 'T48 TC-1854 dp resolves v5/legacy/mixed by layout and only one dual-name map remains\n' ;;
    m-1855-md-header-cols) printf 'T48 TC-1855 RTVM md columns resolve by header name and a header without 行为类 fails closed\n' ;;
    m-1856-e01-hard)       printf 'T48 TC-1856 E01 still hard-blocks outside a git repo\n' ;;
    m-1856-e01-tier)       printf 'T48 TC-1856 no hard x Tier3-Retire row remains and every env-cli code is Tier0-Usage\n' ;;
    m-1857-fix-empty-guard) printf 'T48 TC-1857 fix on an empty dir fails explicitly\n' ;;
    m-1858-snapshot-banner) printf 'T88 TC-1858 the snapshot banner, the authority pointer and the original figures are all in place\n' ;;
    m-1859-nearest-pair)   printf 'T48 TC-1859 the pairing stays a same-line cartesian product in all four shapes\n' ;;
    m-1860-reviews-failclosed) printf 'T88 TC-1860 an explicit missing --reviews path fails closed\n' ;;
    m-1861-dedup)          printf 'T48 TC-1861 the unverified list is deduplicated into one space-separated line\n' ;;
    m-1862-piped-predicate) printf 'T87 TC-1862 zero piped grep -q predicates remain in the gate libs\n' ;;
    *) return 1 ;;
  esac
}

# which section each counter-example's paired assertion lives in (default: the
# section given on the command line)
replay_section() { # <name> <fallback>
  case "$1" in
    tier3-warn-silent|tier3-tier-check-dropped) printf 'T52\n' ;;
    # CHG-180: each counter-example runs the section its paired assertion lives in.
    m-1848-v5-comm05|m-1849-dp-layout|m-1850-v5-skip) printf 'T44\n' ;;
    m-1851-bump-early-exit|m-1852-bump-idempotent|m-1853-carrier-disagree|m-1858-snapshot-banner|m-1860-reviews-failclosed) printf 'T88\n' ;;
    m-1862-piped-predicate) printf 'T87\n' ;;
    m-18*) printf 'T48\n' ;;
    *) printf '%s\n' "$2" ;;
  esac
}

mut_apply() { # <file> <exact from> <exact to> — whole-file literal substitution
  local f="$1" from="$2" to="$3" c
  c=$(cat "$f") || return 1
  case "$c" in *"$from"*) printf '%s\n' "${c//"$from"/"$to"}" > "$f"; return 0 ;; *) return 1 ;; esac
}

run_replay() { # <section>
  local sec="$1" dest="$WORK_ROOT/replay" name spec mf from to an base_out before after msec
  mkdir -p "$dest/.tmp" || return 1
  copy_tree "$dest" || { echo "FAIL replay: cannot build the fixture copy" >&2; return 1; }
  for name in $REPLAY_MUTS; do
    an=$(replay_assertion "$name") || { echo "FAIL $name: no assertion registered" >&2; FAILED=1; continue; }
    spec=$(replay_spec "$name") || { echo "FAIL $name: no counter-example registered" >&2; FAILED=1; continue; }
    msec=$(replay_section "$name" "$sec")
    base_out=$( cd "$dest" && TMPDIR="$dest/.tmp" bash tests/run-tests.sh -T "$msec" 2>&1 )
    mf=$(printf '%s' "$spec" | cut -f1); from=$(printf '%s' "$spec" | cut -f2); to=$(printf '%s' "$spec" | cut -f3-)
    before=$(printf '%s\n' "$base_out" | grep -c "^FAIL .*$an")
    [[ -f "$dest/$mf" ]] || { echo "FAIL $name: counter-example target $mf is absent" >&2; FAILED=1; continue; }
    cp "$ROOT/$mf" "$dest/$mf"
    if ! mut_apply "$dest/$mf" "$from" "$to"; then
      echo "FAIL $name: the counter-example did not apply to $mf" >&2; cp "$ROOT/$mf" "$dest/$mf"; FAILED=1; continue
    fi
    after=$( cd "$dest" && TMPDIR="$dest/.tmp" bash tests/run-tests.sh -T "$msec" 2>&1 | grep -c "^FAIL .*$an" )
    cp "$ROOT/$mf" "$dest/$mf"
    if [ "$before" -eq 0 ] && [ "$after" -ge 1 ]; then
      printf 'ok   %-24s counter-example turns the assertion red (section=%s before=%s after=%s)\n' "$name" "$msec" "$before" "$after"
    else
      printf 'FAIL %-24s the assertion did not flip (section=%s before=%s after=%s)\n' "$name" "$msec" "$before" "$after" >&2
      FAILED=1
    fi
  done
  return 0
}

if [ -n "$REPLAY" ]; then
  run_replay "$REPLAY" || FAILED=1
  verify_live_untouched live-tree || FAILED=1
  printf '\nmutation-check: %s\n' "$([ "$FAILED" -eq 0 ] && echo PASS || echo FAIL)"
  [ "$FAILED" -eq 0 ]
  exit $?
fi

SELECTED=""
if [ -n "$ONLY" ]; then
  found=0
  for n in "${NAMES[@]}"; do [ "$n" = "$ONLY" ] && found=1; done
  [ "$found" -eq 1 ] || { echo "mutation-check: unknown mutation '$ONLY' (see --list)" >&2; exit 2; }
  SELECTED="$ONLY"
else
  SELECTED="${NAMES[*]}"
fi

for name in $SELECTED; do
  dest="$WORK_ROOT/$name"
  mkdir -p "$dest/.tmp" || { FAILED=1; continue; }
  copy_tree "$dest" || { echo "FAIL $name: cannot build the fixture copy" >&2; FAILED=1; continue; }
  before_rc=$(run_checker "$dest" "$(checker_for "$name")")
  if [ "$before_rc" -ne 0 ]; then
    printf 'FAIL %-22s the checker was already red before mutating — nothing to prove\n' "$name" >&2
    FAILED=1
    continue
  fi
  mutate "$name" "$dest" || { printf 'FAIL %-22s mutation could not be applied\n' "$name" >&2; FAILED=1; continue; }
  if ! mutation_applied "$name" "$dest"; then
    printf 'FAIL %-22s mutation did not change the copy (no-op mutation)\n' "$name" >&2
    FAILED=1
    continue
  fi
  after_rc=$(run_checker "$dest" "$(checker_for "$name")")
  if [ "$after_rc" -eq 0 ]; then
    printf 'FAIL %-22s checker stayed green under the mutation — it cannot catch this drift\n' "$name" >&2
    FAILED=1
  else
    printf 'ok   %-22s caught by the checker (rc=%s)\n' "$name" "$after_rc"
  fi
done

control_run control-after || FAILED=1
verify_live_untouched live-tree || FAILED=1

printf '\nmutation-check: %s\n' "$([ "$FAILED" -eq 0 ] && echo PASS || echo FAIL)"
[ "$FAILED" -eq 0 ]
