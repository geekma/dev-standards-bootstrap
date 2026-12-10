#!/usr/bin/env bash
# recall-eval.sh — historical-defect recall replay runner (source layer, not shipped).
#
# Purpose: build the desensitized evaluation set + the real review corpus, then delegate the
# scoring to the single-source scorer `extras/eval-rescore.sh --recall-eval`. No scoring logic
# is re-implemented here.
#
# Evaluation set (all real, in-repo history; nothing is fabricated):
#   severe  = P0/P1 defects: docs/bugs/**/01-diagnosis.md identities + docs/bugfix-log.md `### BUG-xxx` entries
#   full    = severe + the CHG-178 thirteen-round review findings F-01..F-73
# Each case becomes <corpus>/<case>/01-diagnosis.md carrying only `anchor:` + `severity:` + `source:`
# (desensitized: no defect body is copied into the corpus).
#
# Review corpus = the repository's real review artifacts (docs/changes/*/07-review-report.md and
# 04-review.md). The CHG-178 review report is the origin of the F-xx tokens, so it is excluded by
# default to avoid trivial self-recall; pass --include-self to keep it (reported separately).
#
# Usage: scripts/dev/recall-eval.sh [--min-cases <N>] [--work <dir>] [--include-self] [--keep]
# Exit:  0 = ran (read the JSON `status` / `recall`); 2 = usage / input missing
set -euo pipefail
export LC_ALL=C

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
MIN="${AGENT_GUARD_EVAL_MIN_CASES:-10}"
WORK="${TMPDIR:-/tmp}/chg179-recall-eval"
INCLUDE_SELF=0
KEEP=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --min-cases) shift; [[ $# -gt 0 && "$1" =~ ^[0-9]+$ ]] || { echo "recall-eval: --min-cases needs an integer" >&2; exit 2; }; MIN="$1" ;;
    --work)      shift; [[ $# -gt 0 ]] || { echo "recall-eval: --work needs a dir" >&2; exit 2; }; WORK="$1" ;;
    --include-self) INCLUDE_SELF=1 ;;
    --keep)      KEEP=1 ;;
    -h|--help)   sed -n '2,22p' "$0"; exit 0 ;;
    *) echo "recall-eval: unknown option '$1'" >&2; exit 2 ;;
  esac
  shift
done

DOCS="$ROOT/docs"
[[ -d "$DOCS/bugs" || -s "$DOCS/bugfix-log.md" ]] || { echo "recall-eval: no defect source under $DOCS" >&2; exit 2; }

rm -rf "$WORK"
mkdir -p "$WORK/corpus-severe" "$WORK/corpus-full" "$WORK/reviews"

add_case() { # <corpus dir> <case id> <anchor> <severity> <source>
  local cd="$1" id="$2" anc="$3" sev="$4" src="$5" d
  d="$cd/$id"
  mkdir -p "$d"
  printf 'anchor: %s\nseverity: %s\nsource: %s\n' "$anc" "$sev" "$src" > "$d/01-diagnosis.md"
}

# --- severe set: P0/P1 defect identities -------------------------------------------------
SEVERE=0
while IFS= read -r f; do
  [[ -f "$f" ]] || continue
  id=$(basename "$(dirname "$f")")
  if [[ "$id" == BATCH-* ]]; then
    while IFS= read -r bid; do
      [[ -n "$bid" ]] || continue
      add_case "$WORK/corpus-severe" "$bid" "$bid" "P1" "${f#$ROOT/}"
      add_case "$WORK/corpus-full" "$bid" "$bid" "P1" "${f#$ROOT/}"
      SEVERE=$((SEVERE + 1))
    done < <(grep -oE '^##[[:space:]]+BUG-[A-Za-z0-9._-]+' "$f" 2>/dev/null | awk '{print $2}' | LC_ALL=C sort -u)
  else
    add_case "$WORK/corpus-severe" "$id" "$id" "P1" "${f#$ROOT/}"
    add_case "$WORK/corpus-full" "$id" "$id" "P1" "${f#$ROOT/}"
    SEVERE=$((SEVERE + 1))
  fi
done < <(find "$DOCS/bugs" -name '01-diagnosis.md' -type f 2>/dev/null | LC_ALL=C sort)

while IFS= read -r bid; do
  [[ -n "$bid" ]] || continue
  [[ -d "$WORK/corpus-severe/$bid" ]] && continue
  add_case "$WORK/corpus-severe" "$bid" "$bid" "P1" "docs/bugfix-log.md"
  add_case "$WORK/corpus-full" "$bid" "$bid" "P1" "docs/bugfix-log.md"
  SEVERE=$((SEVERE + 1))
done < <(grep -oE '^###[[:space:]]+BUG-[A-Za-z0-9._-]+' "$DOCS/bugfix-log.md" 2>/dev/null | awk '{print $2}' | LC_ALL=C sort -u)

# --- extended set: CHG-178 review findings F-01..F-73 -----------------------------------
EXT=0
if [[ -d "$DOCS/changes/CHG-178" ]]; then
  while IFS= read -r tok; do
    [[ -n "$tok" ]] || continue
    [[ -d "$WORK/corpus-full/$tok" ]] && continue
    add_case "$WORK/corpus-full" "$tok" "$tok" "review-finding" "docs/changes/CHG-178 (thirteen review rounds)"
    EXT=$((EXT + 1))
  done < <(grep -ohE '\bF-[0-9]{2}\b' "$DOCS"/changes/CHG-178/*.md 2>/dev/null | LC_ALL=C sort -u)
fi

# --- real review corpus -----------------------------------------------------------------
REVIEWS=0
while IFS= read -r f; do
  [[ -f "$f" ]] || continue
  if [[ "$INCLUDE_SELF" -eq 0 && "$f" == *"/CHG-178/"* ]]; then continue; fi
  cp "$f" "$WORK/reviews/$(basename "$(dirname "$f")")-$(basename "$f")"
  REVIEWS=$((REVIEWS + 1))
done < <(find "$DOCS/changes" -maxdepth 2 \( -name '07-review-report.md' -o -name '04-review.md' \) -type f 2>/dev/null | LC_ALL=C sort)
[[ "$REVIEWS" -gt 0 ]] || { echo "recall-eval: no real review artifacts found" >&2; exit 2; }

SEVERE=$(find "$WORK/corpus-severe" -name '01-diagnosis.md' -type f 2>/dev/null | wc -l | tr -d '[:space:]')
FULL=$(find "$WORK/corpus-full" -name '01-diagnosis.md' -type f 2>/dev/null | wc -l | tr -d '[:space:]')
EXT=$(( FULL - SEVERE ))

echo "recall-eval: work=$WORK reviews=$REVIEWS severe_cases=$SEVERE extended_cases=$EXT min_cases=$MIN self_included=$INCLUDE_SELF"
printf 'severe: '
bash "$ROOT/extras/eval-rescore.sh" --recall-eval "$WORK/reviews" --recall-corpus "$WORK/corpus-severe" --min-cases "$MIN"
printf 'full:   '
bash "$ROOT/extras/eval-rescore.sh" --recall-eval "$WORK/reviews" --recall-corpus "$WORK/corpus-full" --min-cases "$MIN"

cat <<EOF
口径（recall）：
  分母 = 评测集条目数（每条带唯一 anchor；严重集 = P0/P1 历史缺陷身份，扩展集另加 CHG-178 十三轮评审 F-01..F-73）
  分子 = <reviews dir> 下任一真实评审件文本命中该 anchor 的条目数（同一缺陷多评审件命中只计一次）
  判定 = recall >= 0.85 且 status != insufficient；cases_total < min_cases 时 status=insufficient（不得声称达成）
  评审件来源 = docs/changes/*/07-review-report.md 与 04-review.md（真实评审产物，非构造件）
  自命中规避 = 默认排除 CHG-178 自身评审件（F-xx token 的来源）；--include-self 可放开并单独报告
EOF

[[ "$KEEP" -eq 1 ]] || rm -rf "$WORK"
exit 0
