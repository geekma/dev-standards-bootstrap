#!/usr/bin/env bash
# uninstall-standards — 一键卸载 dev-standards-bootstrap 落地物（v3.41.0，CHG-049）
#
# 用法: scripts/uninstall-standards [--dry-run] [--force]
#
# 三层分类（防误删是第一设计目标）：
#   Tier1 安装器运行时件 —— 直接删。重跑 bootstrap --core/--guard 即完整还原。
#   Tier2 安装器模板件 —— 头标记核验通过才删（agent-gate / 门禁 / __CHANGE_ID__ /
#        独立完整声明 / dev-standards-gate）；被用户改动或无标记 → 保留并报告。
#   Tier3 共享知识资产 —— AGENTS.md、CLAUDE.md、规范/方法论/总册/变更与缺陷历史、
#        合并型接线（.claude/.cursor/.gemini 配置）等可能承载他人内容的文件：
#        默认保留并清单报告；--force 也只是移动到 .uninstall-backup-<UTCts>/
#        （可整目录搬回），永不 rm。
#
# 零依赖：bash 3.2+、git。路径根遵循 .agent-governance.yml（与安装器同源）。
set -u

usage() { echo "usage: scripts/uninstall-standards [--dry-run] [--force] [-h|--help]"; exit "${1:-2}"; }
DRY=0; FORCE=0
for a in "$@"; do
  case "$a" in
    --dry-run) DRY=1 ;;
    --force)   FORCE=1 ;;
    -h|--help) usage 0 ;;
    *) usage 2 ;;
  esac
done

repo_root=$(git rev-parse --show-toplevel 2>/dev/null) || { echo "uninstall-standards: run inside a Git repository" >&2; exit 2; }
cd "$repo_root"

_US_SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
for _gp in "$_US_SELF_DIR/lib-gov-paths.sh" "$_US_SELF_DIR/../resources/templates/lib-gov-paths.sh"; do
  [[ -f "$_gp" ]] && { . "$_gp"; break; }
done
cfg_path() {
  if command -v gov_path_yml >/dev/null 2>&1; then
    local v; v=$(gov_path_yml ".agent-governance.yml" "$1")
    [[ -n "$v" ]] && printf '%s' "$v" || printf '%s' "$2"
  else
    printf '%s' "$2"
  fi
}
DOCS_DIR="${AGENT_GUARD_DOCS_DIR:-$(cfg_path docs docs)}"
SCRIPTS_DIR="${AGENT_GUARD_SCRIPTS_DIR:-$(cfg_path scripts scripts)}"
TESTS_DIR="${AGENT_GUARD_TESTS_DIR:-$(cfg_path tests tests)}"
GITHOOKS_DIR="${AGENT_GUARD_GITHOOKS_DIR:-$(cfg_path githooks .githooks)}"

REMOVED=0; KEPT=0; MOVED=0
BACKUP_DIR=".uninstall-backup-$(date -u +%Y%m%dT%H%M%SZ)"

note()  { printf '  %s\n' "$1"; }
act_rm() { # <path>
  [[ -e "$1" || -L "$1" ]] || return 0
  if [[ "$DRY" == 1 ]]; then note "would remove  $1"; else rm -rf "$1" 2>/dev/null || { note "WARN failed   $1 (remove manually)"; return 0; }; fi
  REMOVED=$((REMOVED+1))
}
act_mv() { # <path>  (Tier3 --force: backup-move, never rm)
  [[ -e "$1" || -L "$1" ]] || return 0
  local dest="$BACKUP_DIR/$(printf '%s' "$1" | sed 's#^\./##')"
  if [[ "$DRY" == 1 ]]; then note "would backup  $1 -> $dest"; else mkdir -p "$(dirname "$dest")" && mv "$1" "$dest" 2>/dev/null || { note "WARN failed   $1 (move manually)"; return 0; }; fi
  MOVED=$((MOVED+1))
}
has_marker() { # <file> <ERE>
  [[ -f "$1" ]] && grep -qE "$2" "$1" 2>/dev/null
}

echo "uninstall-standards: repo=$repo_root docs=$DOCS_DIR$([[ "$DRY" == 1 ]] && echo ' (DRY-RUN — nothing written)')"
if [[ "$FORCE" == 1 ]]; then echo "uninstall-standards: --force ON — Tier3 assets are BACKUP-MOVED to $BACKUP_DIR (never deleted)"; fi

# ---- Tier1: installer runtime (safe to delete; reinstall restores) ----------
# NOTE: tests/run-tests.sh and tests/audit-docs-consistency.sh are deliberately
# NOT here — run-tests is a MERGED extension point (user projects append their
# own T-sections), so both live in Tier3 (keep & report; --force backup-moves).
for f in "$SCRIPTS_DIR/agent-gate" "$SCRIPTS_DIR/gate-policy.tsv" "$SCRIPTS_DIR/lib-json.sh" "$SCRIPTS_DIR/lib-fastpath.py" "$SCRIPTS_DIR/lib-gov-paths.sh" "$SCRIPTS_DIR/lib-gate-staged.sh" "$SCRIPTS_DIR/lib-gate-docs.sh" "$SCRIPTS_DIR/lib-gate-evidence.sh" "$SCRIPTS_DIR/lib-gate-review.sh" "$SCRIPTS_DIR/lib-gate-ui.sh" "$SCRIPTS_DIR/lib-gate-cold.sh" "$SCRIPTS_DIR/stamp-provenance.sh" "$SCRIPTS_DIR/run-and-stamp.sh" "$SCRIPTS_DIR/new-change" \
         "$SCRIPTS_DIR/session-gate.sh" "$SCRIPTS_DIR/install-hook-adapter" "$SCRIPTS_DIR/install-ci-adapter" \
         "$SCRIPTS_DIR/bug-autointent" "$SCRIPTS_DIR/generate-reading-pack.sh" "$SCRIPTS_DIR/behavior-extract.sh" "$SCRIPTS_DIR/ui-probe.sh" \
         "$SCRIPTS_DIR/eval-cases" "$SCRIPTS_DIR/eval-rescore" "$SCRIPTS_DIR/mcp-governance-server.sh" \
         "$SCRIPTS_DIR/lib-suite-tree-fingerprint.sh" "$SCRIPTS_DIR/lib-suite-lock.sh" "$SCRIPTS_DIR/shard-sum.sh" "$SCRIPTS_DIR/evidence-round.sh" \
         "$SCRIPTS_DIR/check-standards-compliance.sh"; do
  act_rm "$f"
done
act_rm "$TESTS_DIR/governance-smoke.sh"
act_rm "$TESTS_DIR/fresh-clone-check.sh"
for f in "$TESTS_DIR/lib/test-harness.sh" \
         "$TESTS_DIR/suites/suite-01-core.sh" "$TESTS_DIR/suites/suite-02-install.sh" \
         "$TESTS_DIR/suites/suite-03-session.sh" "$TESTS_DIR/suites/suite-04-gates.sh" \
         "$TESTS_DIR/suites/suite-05-adapter.sh" "$TESTS_DIR/suites/suite-06-runner.sh" \
         "$TESTS_DIR/suites/suite-07-adapt.sh" "$TESTS_DIR/suites/suite-08-infra.sh"; do
  act_rm "$f"
done
# Remove managed dynamic client entry bridges & rule slices BEFORE deleting .agent-state (Tier2 marker-verified)
if [[ -f ".agent-state/entry-bridges.list" ]]; then
  while IFS= read -r _eb; do
    _eb="${_eb%$'\r'}"
    [[ -z "$_eb" || "$_eb" == /* || "$_eb" == *".."* ]] && continue
    [[ -e "$_eb" ]] || continue
    if grep -qE "dev-standards-bootstrap:entry-bridge" "$_eb" 2>/dev/null; then
      act_rm "$_eb"
    else
      note "keep          $_eb (marker 'entry-bridge' not found — modified or user-authored; remove manually if certain)"
      KEPT=$((KEPT+1))
    fi
  done < ".agent-state/entry-bridges.list"
fi
if [[ -f ".agent-state/rule-slices.list" ]]; then
  while IFS=$'\t' read -r _rs _rs_rest; do
    _rs="${_rs%$'\r'}"
    [[ -z "$_rs" || "$_rs" == /* || "$_rs" == *".."* ]] && continue
    [[ -e "$_rs" ]] || continue
    if grep -qF "dev-standards-bootstrap:managed" "$_rs" 2>/dev/null; then
      act_rm "$_rs"
      [[ "$DRY" != 1 ]] && rmdir "$(dirname "$_rs")" 2>/dev/null || true
    else
      note "keep          $_rs (marker 'managed' not found — modified or user-authored; remove manually if certain)"
      KEPT=$((KEPT+1))
    fi
  done < ".agent-state/rule-slices.list"
fi
if [[ -f ".agent-state/packs.list" ]]; then
  while IFS= read -r _pk; do
    _pk="${_pk%$'\r'}"
    [[ -z "$_pk" || "$_pk" == "enterprise-masters" || "$_pk" == /* || "$_pk" == *".."* ]] && continue
    if [[ -d "$DOCS_DIR/$_pk" ]]; then
      while IFS= read -r _pf; do
        if grep -qF "dev-standards-bootstrap:standards-module" "$_pf" 2>/dev/null; then
          act_rm "$_pf"
        else
          note "keep          $_pf (marker 'standards-module' not found — user-authored)"
          KEPT=$((KEPT+1))
        fi
      done < <(find "$DOCS_DIR/$_pk" -type f 2>/dev/null)
      [[ "$DRY" != 1 ]] && find "$DOCS_DIR/$_pk" -depth -type d -empty -delete 2>/dev/null || true
    fi
  done < ".agent-state/packs.list"
elif [[ -d "$DOCS_DIR/standards-modules" ]]; then
  while IFS= read -r _pf; do
    if grep -qF "dev-standards-bootstrap:standards-module" "$_pf" 2>/dev/null; then act_rm "$_pf"; fi
  done < <(find "$DOCS_DIR/standards-modules" -type f 2>/dev/null)
  [[ "$DRY" != 1 ]] && find "$DOCS_DIR/standards-modules" -depth -type d -empty -delete 2>/dev/null || true
fi
act_rm ".agent-state"
act_rm ".dev-standards-manifest"   # v3.51.0 install baseline ledger (runtime artifact)
act_rm "governance.manifest.json"  # P3-2 unified governance manifest (runtime artifact)
_ag_git_state=$(git rev-parse --git-path agent-governance 2>/dev/null || echo ".git/agent-governance")
act_rm "$_ag_git_state"
hp=$(git config core.hooksPath 2>/dev/null || true)
if [[ "$hp" == "$GITHOOKS_DIR" || "$hp" == "$repo_root/$GITHOOKS_DIR" ]]; then
  if [[ "$DRY" == 1 ]]; then note "would unset    core.hooksPath ($hp)"; else git config --unset core.hooksPath; fi
  REMOVED=$((REMOVED+1))
elif [[ -n "$hp" ]]; then
  note "keep          core.hooksPath=$hp (not $GITHOOKS_DIR — not ours to touch)"; KEPT=$((KEPT+1))
fi
# adapter full-file output (generated, owned)
[[ -f ".opencode/plugins/dev-standards-gate.js" ]] && { act_rm ".opencode/plugins/dev-standards-gate.js"; }
[[ -f ".opencode/command/gate-check.md" ]] && grep -q 'agent-gate' ".opencode/command/gate-check.md" 2>/dev/null && { act_rm ".opencode/command/gate-check.md"; }

# ---- Tier2: installer templates — delete ONLY on marker match ---------------
tier2() { # <path> <marker-ERE> <label>
  if [[ ! -e "$1" ]]; then return 0; fi
  if has_marker "$1" "$2"; then
    act_rm "$1"
  else
    note "keep          $1 (marker '${3}' not found — modified or foreign; remove manually if certain)"
    KEPT=$((KEPT+1))
  fi
}
tier2 "$GITHOOKS_DIR/pre-commit" "agent-gate" "pre-commit hook"
tier2 "$GITHOOKS_DIR/pre-push"   "agent-gate" "pre-push hook"
tier2 "$GITHOOKS_DIR/commit-msg" "agent-gate" "commit-msg hook"
tier2 ".github/PULL_REQUEST_TEMPLATE.md" "门禁[1-5]|agent-gate" "PR template"
tier2 ".github/PULL_REQUEST_SUMMARY_LITE.md" "PR 精简摘要|风险等级" "lite PR template"
tier2 ".github/workflows/agent-governance.yml"  "agent-gate|audit-docs-consistency" "workflow"
tier2 ".github/workflows/artifact-pipeline.yml" "agent-gate|audit-docs-consistency|artifact-pipeline|01-spec|01-brief" "workflow"
tier2 ".github/workflows/incident-to-intent.yml" "agent-gate|incident" "workflow"
tier2 ".github/workflows/regression-to-bug.yml" "bug-autointent|regression" "workflow"
tier2 ".github/workflows/github-reviewer-rescore.yml" "eval-rescore|schedule" "workflow"
# scaffold trees: each file must carry its installer marker; foreign files stay
if [[ -d "$DOCS_DIR/templates" ]]; then
  while IFS= read -r f; do
    case "$f" in
      */entry/*)   tier2 "$f" "__CHANGE_ID__|RTVM|轻量变更卡" "entry scaffold" ;;
      */project/*) tier2 "$f" "独立完整声明|总册编号" "project scaffold" ;;
      *)           tier2 "$f" "agent-gate|stamp-provenance|audit-docs-consistency|__CHANGE_ID__|独立完整声明|总册编号|dev-standards-bootstrap" "template" ;;
    esac
  done < <(find "$DOCS_DIR/templates" -type f 2>/dev/null)
  [[ "$DRY" != 1 ]] && find "$DOCS_DIR/templates" -depth -type d -empty -delete 2>/dev/null
fi
if [[ -d "$DOCS_DIR/bugs/_templates" ]]; then
  while IFS= read -r f; do
    tier2 "$f" "缺陷文档组六件套|BUG-xxx" "bug scaffold"
  done < <(find "$DOCS_DIR/bugs/_templates" -type f 2>/dev/null)
  [[ "$DRY" != 1 ]] && find "$DOCS_DIR/bugs/_templates" -depth -type d -empty -delete 2>/dev/null
fi
[[ -d "$GITHOOKS_DIR" && "$DRY" != 1 ]] && find "$GITHOOKS_DIR" -depth -type d -empty -delete 2>/dev/null

# ---- Tier3: shared knowledge assets — keep (report); --force = backup-move ---
# These may carry user/project content that did not come from the installer.
while IFS= read -r p; do
  [[ -n "$p" ]] || continue
  if [[ "$FORCE" == 1 ]]; then act_mv "$p"; else
    if [[ -e "$p" ]]; then note "keep          $p (shared asset — remove manually if truly unwanted)"; KEPT=$((KEPT+1)); fi
  fi
done <<EOF
AGENTS.md
AGENTS.lite.md
CLAUDE.md
$DOCS_DIR/DEVELOPMENT_STANDARDS.md
$DOCS_DIR/CLAUSE_REGISTRY.md
$DOCS_DIR/STANDARDS_CHANGELOG.md
$DOCS_DIR/METHODOLOGY.md
$DOCS_DIR/STAGE_PLAYBOOK.md
$DOCS_DIR/README.md
$DOCS_DIR/bugfix-log.md
$DOCS_DIR/06.5-deployment-config.md
$DOCS_DIR/06-delivery-summary.md
$TESTS_DIR/audit-docs-consistency.sh
$TESTS_DIR/run-tests.sh
$DOCS_DIR/methodologies
$DOCS_DIR/project
$DOCS_DIR/changes
$DOCS_DIR/bugs
.agent-governance.yml
.agent-review-models.example.json
.agents/hooks.json
.claude/settings.json
.codex/hooks.json
.cursor/hooks.json
.gemini/settings.json
EOF

act_rm "$SCRIPTS_DIR/uninstall-standards"   # self — removed last below
# ---- summary ----------------------------------------------------------------
echo
echo "uninstall-standards: removed=$REMOVED backup_moved=$MOVED kept=$KEPT"
if [[ "$MOVED" -gt 0 ]]; then echo "  backup location: $BACKUP_DIR (move files back to restore)"; fi
echo "  manual follow-ups (merged/derived, not file-level):"
echo "    - .agents/.claude/.codex/.cursor hook settings may retain our entries — remove the dev-standards blocks while preserving other settings (Gemini settings are kept for user content)"
echo "    - README badges/sections mentioning dev-standards were not edited"
echo "  reinstall anytime: re-run bootstrap --core/--guard"
echo "  note: this uninstaller self-removes on a real (non-dry) run — rerun needs a reinstall first"
exit 0
