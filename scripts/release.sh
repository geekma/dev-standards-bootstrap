#!/usr/bin/env bash
# release.sh — source-layer release consistency (NOT shipped with the Skill).
#
#   release.sh check              # all carriers == DS footer; non-zero on drift
#   release.sh bump <X.Y.Z>       # rewrite carriers to X.Y.Z, then check
#   release.sh tag [<X.Y.Z>]      # check, then create annotated tag v<X.Y.Z>
#   release.sh checksums [--check]# write or verify SHA256SUMS
#
# Why: v3.37.1 shipped four versions with plugin.json/marketplace.json drifting
# (A24 existence checks could not see it), and v3.85.0 still required hand-editing
# SKILL (4 sites), DS footer, AGENTS footer, README x2 (3 sites each), manifests x2,
# methodology footers, gate_version, and test pins. One missed carrier = a lying
# "latest version" badge. `bump` is deliberately mechanical; the CHANGELOG top row
# is NOT generated (its prose is human-authored) — `bump` refuses unless the row
# for the new version already exists, so the release note is written first.
#
# Zero deps: bash 3.2+, grep, sed. No network, no git mutation except local tag.
set -uo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT" || exit 2

CARRIERS=(
  SKILL.md
  README.md
  README.zh-CN.md
  resources/DEVELOPMENT_STANDARDS.md
  resources/AGENTS.md
  resources/METHODOLOGY.md
  .claude-plugin/plugin.json
  .claude-plugin/marketplace.json
  resources/templates/agent-gate.sh
  resources/templates/lib-gate-staged.sh
  resources/templates/lib-gate-docs.sh
  resources/templates/lib-gate-evidence.sh
  resources/templates/lib-gate-review.sh
  resources/templates/lib-gate-ui.sh
  resources/templates/lib-gate-cold.sh
)

fail=0
pass=0
ok()   { pass=$((pass+1)); printf 'ok   %s\n' "$1"; }
bad()  { fail=$((fail+1)); printf 'FAIL %s\n' "$1" >&2; }
eq()   { if [[ "$2" == "$3" ]]; then ok "$1"; else bad "$1 (expected $3, got $2)"; fi; }
count(){ grep -cF -- "$2" "$1" 2>/dev/null || true; }

footer_version() {
  sed -nE 's/.*规范版本：v([0-9]+\.[0-9]+\.[0-9]+).*/\1/p' "$1" 2>/dev/null | head -1
}

sed_i() { # file args...
  local f="$1"; shift
  if sed --version >/dev/null 2>&1; then sed -i "$@" "$f"; else sed -i '' "$@" "$f"; fi
}

check() {
  local v; v=$(footer_version resources/DEVELOPMENT_STANDARDS.md)
  [[ -n "$v" ]] || { bad "cannot read DS footer version"; return 1; }
  echo "release: checking carriers for v$v"
  eq "SKILL frontmatter version" "$(sed -nE 's/^version: ([0-9.]+)$/\1/p' SKILL.md | head -1)" "$v"
  eq "SKILL current-version occurrences" "$(count SKILL.md "v$v")" "3"
  eq "AGENTS footer version" "$(sed -nE 's/.*当前对应规范版本：v([0-9.]+).*/\1/p' resources/AGENTS.md | head -1)" "$v"
  eq "README en current-version occurrences" "$(count README.md "$v")" "3"
  eq "README zh current-version occurrences" "$(count README.zh-CN.md "$v")" "3"
  eq "plugin.json version" "$(grep -m1 -oE '"version": "[0-9.]+"' .claude-plugin/plugin.json | grep -oE '[0-9.]+' || true)" "$v"
  eq "marketplace.json version" "$(grep -m1 -oE '"version": "[0-9.]+"' .claude-plugin/marketplace.json | grep -oE '[0-9.]+' || true)" "$v"
  local top; top=$(grep -m1 -oE '^\| v[0-9.]+' resources/STANDARDS_CHANGELOG.md | grep -oE '[0-9.]+' || true)
  eq "CHANGELOG top row" "$top" "$v"
  eq "METHODOLOGY footer" "$(footer_version resources/METHODOLOGY.md)" "$v"
  # CHG-179: QUICK-REFERENCE.md is a shipped payload doc that carries version
  # literals, but neither check() nor bump() covered it — a bump left it stale
  # with nobody able to see the drift. Contract: the card states the CURRENT
  # version only (no historical provenance rows), so every version literal in
  # it must equal the DS footer, and at least one must exist.
  local _qr_n _qr_stale _qr_state
  _qr_n=$(grep -oE 'v[0-9]+\.[0-9]+\.[0-9]+' QUICK-REFERENCE.md 2>/dev/null | wc -l | tr -d '[:space:]')
  _qr_stale=$(grep -oE 'v[0-9]+\.[0-9]+\.[0-9]+' QUICK-REFERENCE.md 2>/dev/null | grep -cvxF "v$v" || true)
  _qr_state="ok"; [[ "${_qr_n:-0}" -ge 1 && "${_qr_stale:-0}" -eq 0 ]] || _qr_state="literals=$_qr_n stale=$_qr_stale"
  eq "QUICK-REFERENCE version literals match DS footer" "$_qr_state" "ok"
  local m bad_m=0; for m in resources/methodologies/*.md; do
    [[ -e "$m" ]] || continue
    [[ "$(footer_version "$m")" == "$v" ]] || { bad_m=$((bad_m+1)); bad "methodology footer $m"; }
  done
  eq "methodology footer coverage" "$bad_m" "0"
  # v4.4.0 (CHG-148, FU-1012): the receipt version derives from the DS footer
  # inside the gate — assert the derivation is wired, not a (now forbidden)
  # hardcoded literal. A version bump no longer edits the gate.
  # v4.13.0 (CHG-158) / P3-3b (CHG-173): validate_stop() lives in lib-gate-evidence.sh.
  eq "gate receipt version derives from DS footer (template)" "$(grep -hcF 'gate_receipt_json "$vc_gver"' resources/templates/lib-gate-*.sh 2>/dev/null | awk '{s+=$1} END{print s+0}')" "1"
  eq "gate receipt version compares derived (template)" "$(grep -hcF '"$vc_r_ver" == "$vc_gver"' resources/templates/lib-gate-*.sh 2>/dev/null | awk '{s+=$1} END{print s+0}')" "1"
  # scripts/agent-gate is a gitignored local mirror or single-source exec wrapper
  # (ITEM-43), so absence is legal on a fresh clone; when present it must either
  # be byte-identical OR wrap resources/templates/agent-gate.sh directly.
  if [[ -f scripts/agent-gate ]]; then
    local _ag_ok="no"
    if cmp -s scripts/agent-gate resources/templates/agent-gate.sh; then
      _ag_ok="yes"
    elif grep -qF '# single-source wrapper -> resources/templates/agent-gate.sh' scripts/agent-gate \
      && grep -qF 'exec bash' scripts/agent-gate; then
      _ag_ok="yes"
    fi
    eq "gate mirror byte-identical or single-source wrapper" "$_ag_ok" "yes"
  fi
  if [[ -f scripts/lib-gate-evidence.sh ]]; then
    eq "gate receipt version derives from DS footer (staged mirror)" "$(grep -cF 'gate_receipt_json "$vc_gver"' scripts/lib-gate-evidence.sh || true)" "1"
    eq "gate receipt version compares derived (staged mirror)" "$(grep -cF '"$vc_r_ver" == "$vc_gver"' scripts/lib-gate-evidence.sh || true)" "1"
  fi
  # tracked-carrier check: a carrier outside git can never ship with a tag.
  if git rev-parse --git-dir >/dev/null 2>&1; then
    local f; for f in "${CARRIERS[@]}"; do
      git ls-files --error-unmatch "$f" >/dev/null 2>&1 || bad "carrier not tracked by git: $f"
    done
    ok "all carriers tracked by git"
  fi
  echo "release: $pass passed, $fail failed"
  [[ "$fail" -eq 0 ]]
}

# REQ-1814 (CHG-180): the declared carrier sites — the same sites check()
# asserts and bump() rewrites. Each site reports the version it actually
# carries, so one hand-edited carrier can no longer make bump() early-exit
# while the rest of the version chain silently drifts. A file that exists but
# carries no version at a declared site reports an empty version, so bump
# refuses instead of guessing an `old`. A missing file emits nothing (check()
# reports it at the end, exactly as before).
_site() { # <file> <sed -E script> -> "<file><TAB><version>"
  local f="$1" expr="$2" v
  [[ -f "$f" ]] || return 0
  v=$(sed -nE "$expr" "$f" 2>/dev/null | head -1)
  printf '%s\t%s\n' "$f" "$v"
}

carrier_sites() { # -> one "<file><TAB><version>" line per declared site
  local f
  _site SKILL.md 's/^version: ([0-9]+\.[0-9]+\.[0-9]+)$/\1/p'
  _site SKILL.md 's/.*当前携带规范版本 v([0-9]+\.[0-9]+\.[0-9]+).*/\1/p'
  _site SKILL.md 's/.*当前携带版本：v([0-9]+\.[0-9]+\.[0-9]+).*/\1/p'
  _site SKILL.md 's/.*当前携带版本 v([0-9]+\.[0-9]+\.[0-9]+).*/\1/p'
  _site README.md 's|.*badge/Standards-v([0-9]+\.[0-9]+\.[0-9]+)-green\.svg.*|\1|p'
  _site README.md 's/.*Full standards document v([0-9]+\.[0-9]+\.[0-9]+).*/\1/p'
  _site README.md 's/.*\*\*Standards Version:\*\* v([0-9]+\.[0-9]+\.[0-9]+).*/\1/p'
  _site README.zh-CN.md 's|.*badge/规范版本-v([0-9]+\.[0-9]+\.[0-9]+)-green\.svg.*|\1|p'
  _site README.zh-CN.md 's/.*完整规范文档 v([0-9]+\.[0-9]+\.[0-9]+).*/\1/p'
  _site README.zh-CN.md 's/.*\*\*规范版本：\*\* v([0-9]+\.[0-9]+\.[0-9]+).*/\1/p'
  _site resources/AGENTS.md 's/.*当前对应规范版本：v([0-9]+\.[0-9]+\.[0-9]+).*/\1/p'
  _site resources/DEVELOPMENT_STANDARDS.md 's/.*规范版本：v([0-9]+\.[0-9]+\.[0-9]+).*/\1/p'
  _site resources/METHODOLOGY.md 's/.*规范版本：v([0-9]+\.[0-9]+\.[0-9]+).*/\1/p'
  for f in resources/methodologies/*.md; do
    [[ -e "$f" ]] || continue
    _site "$f" 's/.*规范版本：v([0-9]+\.[0-9]+\.[0-9]+).*/\1/p'
  done
  for f in .claude-plugin/plugin.json .claude-plugin/marketplace.json; do
    _site "$f" 's/.*"version": "([0-9]+\.[0-9]+\.[0-9]+)".*/\1/p'
  done
  # QUICK-REFERENCE.md states the current version only, so EVERY literal in it
  # is a carrier site (bump rewrites them all) — report each one.
  if [[ -f QUICK-REFERENCE.md ]]; then
    local n=0 v
    while IFS= read -r v; do
      n=$((n+1)); printf 'QUICK-REFERENCE.md\t%s\n' "$v"
    done < <(grep -oE 'v[0-9]+\.[0-9]+\.[0-9]+' QUICK-REFERENCE.md 2>/dev/null | sed 's/^v//')
    [[ "$n" -gt 0 ]] || printf 'QUICK-REFERENCE.md\t\n'
  fi
}

bump() {
  local old new; new="${1:-}"
  [[ "$new" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "usage: release.sh bump <X.Y.Z>" >&2; exit 2; }
  # `old` comes from the carriers themselves, not from the DS footer alone: a
  # hand-edited DS footer used to satisfy the early-exit and leave every other
  # carrier on the previous version (check() was never reached).
  local _f _v _sites=0 _stale=0 _distinct=0 _seen=" " _report=""
  while IFS=$'\t' read -r _f _v; do
    _sites=$((_sites+1))
    if [[ -z "$_v" ]]; then
      echo "release: cannot read a version from carrier $_f" >&2; exit 2
    fi
    if [[ "$_v" == "$new" ]]; then continue; fi
    _stale=$((_stale+1))
    case "$_report" in *"  $_f = v$_v"$'\n'*) ;; *) _report="${_report}  $_f = v$_v"$'\n' ;; esac
    case "$_seen" in *" $_v "*) ;; *) _seen="$_seen$_v "; _distinct=$((_distinct+1)) ;; esac
  done < <(carrier_sites)
  [[ "$_sites" -gt 0 ]] || { echo "release: no carrier sites found — refusing to rewrite" >&2; exit 2; }
  if [[ "$_stale" -eq 0 ]]; then echo "release: already at v$new" >&2; exit 0; fi
  if [[ "$_distinct" -gt 1 ]]; then
    echo "release: carriers disagree on the current version — refusing to rewrite:" >&2
    printf '%s' "$_report" >&2
    exit 2
  fi
  old="${_seen# }"; old="${old% }"
  # The changelog row is authored, not generated. Require it before touching carriers.
  if ! grep -qE "^\| v${new//./\\.} " resources/STANDARDS_CHANGELOG.md; then
    echo "release: add the v$new row to resources/STANDARDS_CHANGELOG.md first (prose is human-authored)" >&2
    exit 2
  fi
  local f
  # Update only declared carrier sites. A blanket s/vOLD/vNEW/ would rewrite
  # historical provenance (e.g. "added in v3.85.0, CHG-112"), violating the
  # append-only history rule and inflating the occurrence counts check enforces.
  sed_i SKILL.md \
    -e "s/^version: $old$/version: $new/" \
    -e "s/当前携带规范版本 v$old/当前携带规范版本 v$new/" \
    -e "s/当前携带版本：v$old/当前携带版本：v$new/" \
    -e "s/当前携带版本 v$old/当前携带版本 v$new/"
  sed_i README.md \
    -e "s|badge/Standards-v$old-green.svg|badge/Standards-v$new-green.svg|" \
    -e "s|Full standards document v$old|Full standards document v$new|" \
    -e "s/\*\*Standards Version:\*\* v$old/**Standards Version:** v$new/"
  sed_i README.zh-CN.md \
    -e "s|badge/规范版本-v$old-green.svg|badge/规范版本-v$new-green.svg|" \
    -e "s|完整规范文档 v$old|完整规范文档 v$new|" \
    -e "s/\*\*规范版本：\*\* v$old/**规范版本：** v$new/"
  sed_i resources/AGENTS.md -e "s/当前对应规范版本：v$old/当前对应规范版本：v$new/"
  # CHG-179: QUICK-REFERENCE.md states the current version only (no history
  # rows), so every literal of the old version is a carrier site — the same
  # contract check() enforces ("no stale literal"). Left out of bump, a release
  # would ship a card claiming the previous version.
  sed_i QUICK-REFERENCE.md -e "s/v$old/v$new/g"
  sed_i resources/DEVELOPMENT_STANDARDS.md -e "s/规范版本：v$old/规范版本：v$new/"
  for f in resources/METHODOLOGY.md resources/methodologies/*.md; do
    sed_i "$f" -e "s/当前对应规范版本：v$old/当前对应规范版本：v$new/"
  done
  for f in .claude-plugin/plugin.json .claude-plugin/marketplace.json; do
    sed_i "$f" -e "s/\"version\": \"$old\"/\"version\": \"$new\"/"
  done
  # v4.4.0 (CHG-148, FU-1012): the gate no longer carries version literals —
  # its receipt version derives from the DS footer at runtime, so a bump has
  # nothing to rewrite there (the old gate seds became dead code and were removed).
  echo "release: bumped v$old -> v$new"
  check
}

tag() {
  local v; v="${1:-$(footer_version resources/DEVELOPMENT_STANDARDS.md)}"
  check || exit 2
  git rev-parse --git-dir >/dev/null 2>&1 || { echo "release: not a git repository" >&2; exit 2; }
  if [[ -n "$(git status --porcelain)" ]]; then
    echo "release: working tree is dirty — commit the release before tagging (the tag would point at pre-bump content)" >&2
    exit 2
  fi
  if git rev-parse -q --verify "refs/tags/v$v" >/dev/null 2>&1; then
    echo "release: tag v$v already exists" >&2; exit 2
  fi
  git tag -a "v$v" -m "dev-standards-bootstrap v$v"
  echo "release: created annotated tag v$v (not pushed)"
}

checksum_files() {
  (
    cd "$ROOT"
    {
      printf '%s\n' SKILL.md \
        scripts/bootstrap.sh scripts/install.sh scripts/release.sh \
        scripts/friction-report.sh scripts/dev/sync-local-wrappers.sh \
        scripts/lib-suite-tree-fingerprint.sh scripts/lib-suite-lock.sh scripts/shard-sum.sh scripts/evidence-round.sh \
        tests/run-tests.sh tests/fresh-clone-check.sh tests/lib/test-harness.sh \
        resources/DEVELOPMENT_STANDARDS.md resources/AGENTS.md resources/CLAUSE_REGISTRY.md \
        resources/METHODOLOGY.md resources/STAGE_PLAYBOOK.md resources/STANDARDS_CHANGELOG.md \
        resources/templates/pre-commit resources/templates/pre-push resources/templates/commit-msg \
        resources/templates/agent-governance.yml resources/templates/gate-policy.tsv
      # Payload completeness (CHG-179): the explicit list above only named the
      # carriers, so `install.sh --verify-sha256` silently skipped every entry
      # template and every methodology (0 coverage). Globs below enumerate the
      # whole shipped payload — resources/** (all 85 files), the root docs
      # SKILL.md links, and the plugin manifests. Source-layer-only files
      # (scripts/dev/, MAINTAINER.md, docs/) stay out on purpose.
      for _cf in resources/*.md resources/methodologies/*.md \
                 resources/templates/*.sh resources/templates/*.py resources/templates/*.md \
                 resources/templates/*.json resources/templates/*.yml resources/templates/*.tsv \
                 resources/templates/entry/* resources/templates/project/*.md \
                 resources/templates/project/reviews/*.md \
                 extras/*.sh extras/*.yml packs/*/*.md tests/suites/suite-*.sh \
                 README.md README.zh-CN.md LITE_START.md QUICK-REFERENCE.md \
                 .claude-plugin/plugin.json .claude-plugin/marketplace.json; do
        [[ -f "$_cf" && "$_cf" != *.DS_Store ]] && printf '%s\n' "$_cf"
      done
    } | LC_ALL=C sort -u
  )
}

sha256_file() {
  if command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$1" | awk '{print $1}'
  elif command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | awk '{print $1}'
  else
    echo "release: neither shasum nor sha256sum found" >&2
    return 2
  fi
}

checksums() {
  local mode="write" f h sums="$ROOT/SHA256SUMS"
  [[ "${1:-}" == "--check" ]] && mode="check"
  if [[ -n "${1:-}" && "${1:-}" != "--check" ]]; then
    echo "usage: release.sh checksums [--check]" >&2; exit 2
  fi
  if [[ "$mode" == "write" ]]; then
    local tmp; tmp=$(mktemp) || exit 2
    while IFS= read -r f; do
      [[ -f "$ROOT/$f" ]] || { echo "release: missing checksum target $f" >&2; rm -f "$tmp"; exit 2; }
      h=$(sha256_file "$ROOT/$f") || { rm -f "$tmp"; exit 2; }
      printf '%s  %s\n' "$h" "$f" >> "$tmp"
    done < <(checksum_files)
    chmod 0644 "$tmp" && mv "$tmp" "$sums"
    echo "release: wrote $(wc -l < "$sums" | tr -d ' ') checksums to SHA256SUMS"
    return 0
  fi
  [[ -s "$sums" ]] || { echo "FAIL SHA256SUMS missing or empty" >&2; return 1; }
  local bad=0 line exp rel got
  while IFS= read -r line; do
    line="${line%$'\r'}"
    [[ -n "$line" ]] || continue
    exp="${line%% *}"
    rel="${line#*  }"
    if [[ ! -f "$ROOT/$rel" ]]; then
      echo "FAIL checksum missing file: $rel" >&2; bad=1; continue
    fi
    got=$(sha256_file "$ROOT/$rel") || return 2
    if [[ "$got" != "$exp" ]]; then
      echo "FAIL checksum mismatch: $rel" >&2; bad=1
    fi
  done < "$sums"
  while IFS= read -r f; do
    if ! awk -v tgt="$f" '{sub(/\r$/, "")} length($1)==64 && $1 ~ /^[0-9a-f]+$/ && substr($0,67)==tgt {ok=1; exit} END{exit !ok}' "$sums" 2>/dev/null; then
      echo "FAIL SHA256SUMS missing tracked entry: $f" >&2; bad=1
    fi
  done < <(checksum_files)
  if [[ "$bad" -eq 0 ]]; then
    echo "release: checksums PASS ($(wc -l < "$sums" | tr -d ' ') files verified)"
    return 0
  fi
  return 1
}

case "${1:-check}" in
  check) check ;;
  bump) shift; bump "${1:-}" ;;
  tag) shift; tag "${1:-}" ;;
  checksums) shift; checksums "${1:-}" ;;
  -h|--help) echo "usage: release.sh check|bump <X.Y.Z>|tag [<X.Y.Z>]|checksums [--check]"; exit 0 ;;
  *) echo "usage: release.sh check|bump <X.Y.Z>|tag [<X.Y.Z>]|checksums [--check]" >&2; exit 2 ;;
esac
