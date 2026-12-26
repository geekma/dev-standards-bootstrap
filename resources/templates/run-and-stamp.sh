#!/usr/bin/env bash
# run-and-stamp.sh — P2-4 runtime evidence auto-signing & CI linking
# Executes a verification command, redacts secrets, binds exit_code + UTC +
# git HEAD/tree + optional CI Run ID/Commit SHA into a signed JSON receipt.
# Compatible with Bash 3.2+ (macOS, Linux, Windows Git Bash / MSYS2).
set -euo pipefail
case "${AGENT_GUARD_FORCE_OS:-$(uname -s 2>/dev/null || echo unknown)}" in
  MINGW*|MSYS*|CYGWIN*) export MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*' ;;
esac

_CALL_PWD="$(pwd -P)"
_RS_SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ -n "$_RS_SELF_DIR" && "$(basename "$(dirname "$_RS_SELF_DIR")")/$(basename "$_RS_SELF_DIR")" == "resources/templates" ]]; then
  ROOT=$( (cd "$_CALL_PWD" && git rev-parse --show-toplevel 2>/dev/null) || (cd "$_RS_SELF_DIR/../.." 2>/dev/null && pwd) || echo "" )
elif [[ -n "$_RS_SELF_DIR" ]]; then
  ROOT=$(cd "$_RS_SELF_DIR/.." 2>/dev/null && pwd || echo "")
else
  ROOT=""
fi
[[ -n "$ROOT" ]] || ROOT="$_CALL_PWD"

for _gp in "$_RS_SELF_DIR/lib-gov-paths.sh" "$_RS_SELF_DIR/../../resources/templates/lib-gov-paths.sh" "$ROOT/scripts/lib-gov-paths.sh"; do
  [[ -f "$_gp" ]] && { . "$_gp"; break; }
done
for _fp in "$_RS_SELF_DIR/lib-suite-tree-fingerprint.sh" "$ROOT/scripts/lib-suite-tree-fingerprint.sh"; do
  [[ -f "$_fp" ]] && { . "$_fp"; break; }
done

usage() {
  cat <<'EOF'
Usage:
  scripts/run-and-stamp.sh [--change <CHG>] [--out <file>] [--ci-run-id <id>] [--ci-commit-sha <sha>] [--append-md <file>] -- <test-cmd...>
  scripts/run-and-stamp.sh --verify <receipt.json> [--expect-tree <sha>] [--require-ci]
EOF
}

_sha256_file() {
  local f="$1"
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$f" | awk '{print $1}'
  elif command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$f" | awk '{print $1}'
  elif command -v openssl >/dev/null 2>&1; then
    openssl dgst -sha256 "$f" | awk '{print $NF}'
  else
    echo "run-and-stamp: no sha256 tool (sha256sum/shasum/openssl)" >&2
    return 1
  fi
}

_sha256_str() {
  if command -v sha256sum >/dev/null 2>&1; then
    printf '%s' "$1" | sha256sum | awk '{print $1}'
  elif command -v shasum >/dev/null 2>&1; then
    printf '%s' "$1" | shasum -a 256 | awk '{print $1}'
  elif command -v openssl >/dev/null 2>&1; then
    printf '%s' "$1" | openssl dgst -sha256 | awk '{print $NF}'
  else
    echo "run-and-stamp: no sha256 tool (sha256sum/shasum/openssl)" >&2
    return 1
  fi
}

_redact_stream() {
  LC_ALL=C awk '
    { gsub(/\033\[[0-9;?]*[A-Za-z]/, "") }
    /-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----/ { in_key=1; print "[REDACTED_PRIVATE_KEY]"; next }
    in_key { if (/-----END [A-Z0-9 ]*PRIVATE KEY-----/) in_key=0; next }
    { print }
  ' | LC_ALL=C tr -d '\000-\010\013\014\016-\037' | sed -E \
    -e 's/AKIA[0-9A-Z]{16}/[REDACTED]/g' \
    -e 's/(ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9_]{10,}/[REDACTED]/g' \
    -e 's/sk-[A-Za-z0-9_-]{12,}/[REDACTED]/g' \
    -e 's/xox[baprs]-[A-Za-z0-9-]{10,}/[REDACTED]/g' \
    -e 's/([Bb]earer[[:space:]]+)[A-Za-z0-9._~+\/=-]{8,}/\1[REDACTED]/g' \
    -e 's/(([Pp]ass(word|wd)?|[Ss]ecret|[Tt]oken|[Aa]pi[_-]?[Kk]ey)[[:space:]]*[:=][[:space:]]*["'\'']?)[^[:space:]"'\'',;]+/\1[REDACTED]/g'
}

_json_escape_str() {
  printf '%s' "$1" | tr -d '\r' | awk '
    BEGIN { ORS=""; first=1 }
    {
      if (!first) printf "\\n"
      first=0
      gsub(/\\/, "\\\\")
      gsub(/"/, "\\\"")
      gsub(/\t/, "\\t")
      printf "%s", $0
    }
  '
}

_json_get_str() { # <file> <key>
  awk -v k="$2" '
    {
      pat = "\"" k "\"[[:space:]]*:[[:space:]]*\"[^\"]*\""
      if (match($0, pat)) {
        s = substr($0, RSTART, RLENGTH)
        sub(/^"[^"]+"[[:space:]]*:[[:space:]]*"/, "", s)
        sub(/"$/, "", s)
        print s
        exit
      }
    }
  ' "$1"
}

_json_get_int() { # <file> <key>
  awk -v k="$2" '
    {
      pat = "\"" k "\"[[:space:]]*:[[:space:]]*-?[0-9]+"
      if (match($0, pat)) {
        s = substr($0, RSTART, RLENGTH)
        sub(/^"[^"]+"[[:space:]]*:[[:space:]]*/, "", s)
        print s
        exit
      }
    }
  ' "$1"
}

_verify_receipt() {
  local rcpt="$1" expect_tree="$2" require_ci="$3"
  [[ -f "$rcpt" ]] || { echo "run-and-stamp: missing receipt: $rcpt" >&2; return 2; }

  # Replace redacted Bearer/token placeholders cleanly before scanning for unredacted secret material
  if sed -E 's/[Bb]earer[[:space:]]+\[REDACTED\]/Bearer OK/g; s/\[REDACTED\]/OK/g' "$rcpt" | grep -qE 'AKIA[0-9A-Z]{16}|(ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9_]{10,}|sk-[A-Za-z0-9_-]{12,}|xox[baprs]-[A-Za-z0-9-]{10,}|[Bb]earer[[:space:]]+[A-Za-z0-9._~+/=-]{8,}|-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----'; then
    echo "run-and-stamp: FAIL unredacted secret detected in $rcpt" >&2
    return 1
  fi

  local chg rc_val ts head tree ci_run ci_sha log_h sig expected_sig
  chg=$(_json_get_str "$rcpt" "change_id")
  rc_val=$(_json_get_int "$rcpt" "exit_code")
  ts=$(_json_get_str "$rcpt" "executed_at")
  head=$(_json_get_str "$rcpt" "head_sha")
  tree=$(_json_get_str "$rcpt" "tree_sha")
  ci_run=$(_json_get_str "$rcpt" "ci_run_id")
  ci_sha=$(_json_get_str "$rcpt" "ci_commit_sha")
  log_h=$(_json_get_str "$rcpt" "log_sha256")
  sig=$(_json_get_str "$rcpt" "signature")

  if [[ -z "$chg" || -z "$rc_val" || -z "$ts" || -z "$head" || -z "$tree" || -z "$ci_run" || -z "$ci_sha" || -z "$log_h" || -z "$sig" ]]; then
    echo "run-and-stamp: FAIL malformed or incomplete receipt: $rcpt" >&2
    return 1
  fi

  expected_sig=$(_sha256_str "v1|${chg}|${rc_val}|${ts}|${head}|${tree}|${ci_run}|${ci_sha}|${log_h}")
  if [[ "$sig" != "$expected_sig" ]]; then
    echo "run-and-stamp: FAIL signature mismatch in $rcpt (tampered receipt)" >&2
    return 1
  fi

  if [[ "$rc_val" != "0" ]]; then
    echo "run-and-stamp: FAIL receipt exit_code=$rc_val (non-zero)" >&2
    return 1
  fi

  if [[ -n "$expect_tree" && "$tree" != "$expect_tree" ]]; then
    echo "run-and-stamp: FAIL tree_sha mismatch (got $tree, expected $expect_tree)" >&2
    return 1
  fi

  if [[ "$require_ci" -eq 1 ]]; then
    if [[ "$ci_run" == "none" || -z "$ci_run" || "$ci_sha" == "unknown" || -z "$ci_sha" ]]; then
      echo "run-and-stamp: FAIL --require-ci set but CI metadata missing (ci_run_id=$ci_run ci_commit_sha=$ci_sha)" >&2
      return 1
    fi
  fi

  echo "run-and-stamp: VERIFIED change=$chg tree=$tree ci_run=$ci_run sig=${sig:0:12}"
  return 0
}

change_id="${AGENT_GUARD_CHANGE_ID:-}"
out_file=""
ci_run_id="${GITHUB_RUN_ID:-}"
ci_commit_sha="${GITHUB_SHA:-}"
append_md=""
verify_file=""
expect_tree=""
require_ci=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --change) shift; [[ $# -gt 0 ]] || { usage >&2; exit 2; }; change_id="$1" ;;
    --change=*) change_id="${1#*=}" ;;
    --out) shift; [[ $# -gt 0 ]] || { usage >&2; exit 2; }; out_file="$1" ;;
    --out=*) out_file="${1#*=}" ;;
    --ci-run-id) shift; [[ $# -gt 0 ]] || { usage >&2; exit 2; }; ci_run_id="$1" ;;
    --ci-run-id=*) ci_run_id="${1#*=}" ;;
    --ci-commit-sha) shift; [[ $# -gt 0 ]] || { usage >&2; exit 2; }; ci_commit_sha="$1" ;;
    --ci-commit-sha=*) ci_commit_sha="${1#*=}" ;;
    --append-md) shift; [[ $# -gt 0 ]] || { usage >&2; exit 2; }; append_md="$1" ;;
    --append-md=*) append_md="${1#*=}" ;;
    --verify) shift; [[ $# -gt 0 ]] || { usage >&2; exit 2; }; verify_file="$1" ;;
    --verify=*) verify_file="${1#*=}" ;;
    --expect-tree) shift; [[ $# -gt 0 ]] || { usage >&2; exit 2; }; expect_tree="$1" ;;
    --expect-tree=*) expect_tree="${1#*=}" ;;
    --require-ci) require_ci=1 ;;
    --) shift; break ;;
    *) echo "run-and-stamp: unknown option '$1' (expected -- <cmd>)" >&2; usage >&2; exit 2 ;;
  esac
  shift
done

if [[ -n "$verify_file" ]]; then
  _verify_receipt "$verify_file" "$expect_tree" "$require_ci"
  exit $?
fi

[[ $# -gt 0 ]] || { echo "run-and-stamp: missing command after --" >&2; usage >&2; exit 2; }

if [[ -z "$change_id" ]]; then
  _af=$( (cd "$ROOT" && git rev-parse --git-path agent-governance/active-change 2>/dev/null) || true )
  if [[ -n "$_af" ]]; then
    [[ "$_af" == /* ]] || _af="$ROOT/$_af"
    [[ -s "$_af" ]] && change_id=$(tr -d '[:space:]' < "$_af" 2>/dev/null || true)
  fi
fi
[[ -n "$change_id" ]] || change_id="none"

[[ -n "$out_file" ]] || out_file="$ROOT/.agent-state/evidence/${change_id}-receipt.json"
[[ "$out_file" == /* ]] || out_file="$_CALL_PWD/$out_file"
mkdir -p "$(dirname "$out_file")"

tmpdir=$(mktemp -d "${TMPDIR:-/tmp}/run-and-stamp.XXXXXX")
trap 'rm -rf "$tmpdir"' EXIT
raw_log="$tmpdir/raw.log"
red_log="$tmpdir/redacted.log"

set +e
"$@" >"$raw_log" 2>&1
cmd_rc=$?
set -e

_redact_stream < "$raw_log" > "$red_log"
cat "$red_log"

executed_at=$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || echo unknown)
head_sha=$( (cd "$ROOT" && git rev-parse HEAD 2>/dev/null) || echo unknown )
tree_sha=""
if command -v suite_tree_fingerprint >/dev/null 2>&1; then
  tree_sha=$(suite_tree_fingerprint "$ROOT" 2>/dev/null || true)
fi
[[ -n "$tree_sha" ]] || tree_sha=$( (cd "$ROOT" && git write-tree 2>/dev/null) || echo unknown )
[[ -n "$tree_sha" ]] || tree_sha="unknown"
[[ -n "$ci_run_id" ]] || ci_run_id="none"
[[ -n "$ci_commit_sha" ]] || ci_commit_sha="$head_sha"

log_sha256=$(_sha256_file "$red_log")
excerpt_raw=$(tail -n 15 "$red_log" 2>/dev/null | head -c 1024 || true)
cmd_str=$(printf '%s\n' "$*" | _redact_stream)

signature=$(_sha256_str "v1|${change_id}|${cmd_rc}|${executed_at}|${head_sha}|${tree_sha}|${ci_run_id}|${ci_commit_sha}|${log_sha256}")

esc_chg=$(_json_escape_str "$change_id")
esc_cmd=$(_json_escape_str "$cmd_str")
esc_ts=$(_json_escape_str "$executed_at")
esc_head=$(_json_escape_str "$head_sha")
esc_tree=$(_json_escape_str "$tree_sha")
esc_cirun=$(_json_escape_str "$ci_run_id")
esc_cisha=$(_json_escape_str "$ci_commit_sha")
esc_excerpt=$(_json_escape_str "$excerpt_raw")

cat > "$out_file" <<EOF
{
  "schema": "run-and-stamp/v1",
  "change_id": "$esc_chg",
  "command": "$esc_cmd",
  "exit_code": $cmd_rc,
  "executed_at": "$esc_ts",
  "head_sha": "$esc_head",
  "tree_sha": "$esc_tree",
  "ci_run_id": "$esc_cirun",
  "ci_commit_sha": "$esc_cisha",
  "log_sha256": "$log_sha256",
  "signature": "$signature",
  "excerpt": "$esc_excerpt"
}
EOF

if [[ -n "$append_md" ]]; then
  [[ "$append_md" == /* ]] || append_md="$_CALL_PWD/$append_md"
  mkdir -p "$(dirname "$append_md")"
  printf '\n- **Signed Receipt** (`%s`): `exit_code=%s` `tree=%s` `ci_run=%s` `sig=%s`\n' \
    "$out_file" "$cmd_rc" "$tree_sha" "$ci_run_id" "${signature:0:16}" >> "$append_md"
fi

exit "$cmd_rc"
