#!/usr/bin/env bash
# install-ci-adapter — dynamic capability-driven CI/CD & branch-protection adapter (v4.7.0, CHG-152).
#
# Design contract (ITEM-14 / ITEM-16, REQ-1418 / REQ-1420):
#   Only GitHub Actions templates ship statically in resources/templates/github-*.yml.
#   For ALL other CI platforms (GitLab CI, Gitea Actions, Woodpecker CI, Jenkins,
#   Bitbucket Pipelines, Alibaba Cloud Yunxiao, Azure DevOps, or custom runners),
#   the active AI runtime runs:
#     1) scripts/install-ci-adapter --detect [repo_root]
#     2) scripts/install-ci-adapter --print-contract [platform]
#     3) scripts/install-ci-adapter --print-branch-protection-contract [platform]
#     4) Author native platform CI config from the emitted contract
#     5) scripts/install-ci-adapter --verify-wiring <ci-config-path>
#
# Zero dependencies: bash 3.2+, grep, sed, awk, git.
# Usage:
#   install-ci-adapter --detect [repo_root]
#   install-ci-adapter --print-contract [platform] [--repo <dir>]
#   install-ci-adapter --print-branch-protection-contract [platform] [--repo <dir>]
#   install-ci-adapter --verify-wiring <ci-config-path> [--repo <dir>]
#   install-ci-adapter --diagnose-github [--repo <dir>] [--json]
#   install-ci-adapter --fix-pr [--repo <dir>] [--out-dir <dir>] [--dry-run] [--json]
set -uo pipefail
case "${AGENT_GUARD_FORCE_OS:-$(uname -s 2>/dev/null || echo unknown)}" in
  MINGW*|MSYS*|CYGWIN*) export MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*' ;;
esac

_CI_SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
for _lj in "$_CI_SELF_DIR/lib-json.sh" "$_CI_SELF_DIR/../resources/templates/lib-json.sh"; do
  if [[ -f "$_lj" ]]; then . "$_lj"; break; fi
done
for _gp in "$_CI_SELF_DIR/lib-gov-paths.sh" "$_CI_SELF_DIR/../resources/templates/lib-gov-paths.sh"; do
  if [[ -f "$_gp" ]]; then . "$_gp"; break; fi
done

ci_cfg_path() { # <repo_root> <key> <default>
  if command -v gov_path_yml >/dev/null 2>&1; then
    local v; v=$(gov_path_yml "$1/.agent-governance.yml" "$2")
    [[ -n "$v" ]] && printf '%s' "$v" || printf '%s' "$3"
  else
    printf '%s' "$3"
  fi
}

ci_detect_default_branch() { # <repo_root>
  local root="$1" b=""
  if (cd "$root" && git rev-parse --git-dir >/dev/null 2>&1); then
    b=$( (cd "$root" && git symbolic-ref -q --short refs/remotes/origin/HEAD 2>/dev/null) | sed 's|^origin/||' || true )
    [[ -n "$b" ]] || b=$( (cd "$root" && git symbolic-ref -q --short HEAD 2>/dev/null) || true )
  fi
  [[ -n "$b" ]] || b="main"
  printf '%s' "$b"
}

ci_has_glob() { # <dir> <glob>
  local d="$1" g="$2" f
  [[ -d "$d" ]] || return 1
  for f in "$d"/$g; do
    [[ -e "$f" ]] && return 0
  done
  return 1
}

ci_detect_platform() { # <repo_root> -> "<platform>|<evidence>|<remote_url>|<candidates>"
  local root="$1" plat="" ev="" remote_url="" cands=""
  if [[ -f "$root/.gitlab-ci.yml" ]]; then
    [[ -n "$plat" ]] || { plat="gitlab"; ev=".gitlab-ci.yml"; }
    cands="${cands:+${cands},}gitlab"
  fi
  if ci_has_glob "$root/.gitea/workflows" "*.yml" || ci_has_glob "$root/.gitea/workflows" "*.yaml"; then
    [[ -n "$plat" ]] || { plat="gitea"; ev=".gitea/workflows/*"; }
    cands="${cands:+${cands},}gitea"
  fi
  if [[ -f "$root/.woodpecker.yml" ]] || ci_has_glob "$root/.woodpecker" "*.yml" || ci_has_glob "$root/.woodpecker" "*.yaml"; then
    [[ -n "$plat" ]] || { plat="woodpecker"; ev=".woodpecker"; }
    cands="${cands:+${cands},}woodpecker"
  fi
  if [[ -f "$root/Jenkinsfile" ]]; then
    [[ -n "$plat" ]] || { plat="jenkins"; ev="Jenkinsfile"; }
    cands="${cands:+${cands},}jenkins"
  fi
  if [[ -f "$root/bitbucket-pipelines.yml" ]]; then
    [[ -n "$plat" ]] || { plat="bitbucket"; ev="bitbucket-pipelines.yml"; }
    cands="${cands:+${cands},}bitbucket"
  fi
  if [[ -f "$root/.flow.yml" ]] || ci_has_glob "$root/.yunxiao" "*.yml"; then
    [[ -n "$plat" ]] || { plat="yunxiao"; ev="yunxiao/.flow.yml"; }
    cands="${cands:+${cands},}yunxiao"
  fi
  if [[ -f "$root/azure-pipelines.yml" ]]; then
    [[ -n "$plat" ]] || { plat="azure-devops"; ev="azure-pipelines.yml"; }
    cands="${cands:+${cands},}azure-devops"
  fi
  if ci_has_glob "$root/.github/workflows" "*.yml" || ci_has_glob "$root/.github/workflows" "*.yaml"; then
    [[ -n "$plat" ]] || { plat="github"; ev=".github/workflows/*"; }
    cands="${cands:+${cands},}github"
  fi

  if (cd "$root" && git rev-parse --git-dir >/dev/null 2>&1); then
    remote_url=$( (cd "$root" && git remote get-url origin 2>/dev/null) || true )
  fi
  if [[ -z "$plat" && -n "$remote_url" ]]; then
    case "$remote_url" in
      *gitlab*) plat="gitlab"; ev="git-remote" ;;
      *gitea*|*forgejo*) plat="gitea"; ev="git-remote" ;;
      *bitbucket*) plat="bitbucket"; ev="git-remote" ;;
      *codeup*|*aliyun*) plat="yunxiao"; ev="git-remote" ;;
      *dev.azure.com*|*visualstudio.com*) plat="azure-devops"; ev="git-remote" ;;
      *github.com*) plat="github"; ev="git-remote" ;;
    esac
  fi
  [[ -n "$plat" ]] || { plat="unknown"; ev="none"; }
  printf '%s|%s|%s|%s' "$plat" "$ev" "${remote_url:-none}" "${cands:-$plat}"
}

ci_branch_protection_guidance() { # <platform> <branch>
  local plat="$1" br="$2"
  case "$plat" in
    github)
      printf 'Settings -> Branches -> Rule (%s): require status check agent-governance; restrict direct pushes; require >=1 PR review (L3 >=2).' "$br" ;;
    gitlab)
      printf 'Settings -> Repository -> Protected branches (%s): Allowed to merge=Maintainers, Allowed to push=No one; require pipeline agent-governance to succeed; L3 approval rule >=2.' "$br" ;;
    gitea)
      printf 'Repository Settings -> Branches -> Add Branch Protection Rule (%s): Enable Status Check agent-governance; block direct push; require approvals >=1 (L3 >=2).' "$br" ;;
    bitbucket)
      printf 'Repository Settings -> Branch restrictions (%s): Prevent changes without PR, require minimum passing check agent-governance, require >=1 approval (L3 >=2).' "$br" ;;
    yunxiao)
      printf '仓库设置 -> 分支设置 -> 保护分支 (%s): 禁止直接推送、启用合并卡点 agent-governance 与 Flow 流水线通过、L3 须双人评审。' "$br" ;;
    azure-devops)
      printf 'Repos -> Branches -> Branch Policies (%s): Build Validation requiring agent-governance pipeline; minimum reviewers >=1 (L3 >=2); block direct push.' "$br" ;;
    *)
      printf 'Configure branch protection on %s: require passing check agent-governance, forbid direct pushes to default branch, enforce human+independent approval for L3.' "$br" ;;
  esac
}

ci_cmd_detect() {
  local root="${1:-$PWD}" info plat ev rurl cands docs scripts tests br
  [[ -d "$root" ]] || { echo "install-ci-adapter: directory not found: $root" >&2; exit 2; }
  info=$(ci_detect_platform "$root")
  plat="${info%%|*}"; info="${info#*|}"
  ev="${info%%|*}"; info="${info#*|}"
  rurl="${info%%|*}"; cands="${info#*|}"
  br=$(ci_detect_default_branch "$root")
  docs=$(ci_cfg_path "$root" docs docs)
  scripts=$(ci_cfg_path "$root" scripts scripts)
  tests=$(ci_cfg_path "$root" tests tests)
  cat <<EOF
install-ci-adapter detect:
  repo: $root
  platform: $plat (evidence: $ev)
  candidates: $cands
  default_branch: $br
  remote: $rurl
  paths: docs=$docs scripts=$scripts tests=$tests
EOF
}

ci_cmd_print_branch_protection() {
  local plat="${1:-}" root="${2:-$PWD}" br info guidance
  [[ -d "$root" ]] || { echo "install-ci-adapter: directory not found: $root" >&2; exit 2; }
  if [[ -z "$plat" ]]; then
    info=$(ci_detect_platform "$root")
    plat="${info%%|*}"
    [[ "$plat" != "unknown" ]] || plat="github"
  fi
  br=$(ci_detect_default_branch "$root")
  guidance=$(ci_branch_protection_guidance "$plat" "$br")
  cat <<EOF
{
  "contract_version": "1",
  "platform": "$(json_escape "$plat")",
  "protected_branch": "$(json_escape "$br")",
  "required_check": "agent-governance",
  "forbid_direct_push": true,
  "l3_approval_required": true,
  "platform_guidance": "$(json_escape "$guidance")"
}
EOF
}

ci_cmd_print_contract() {
  local plat="${1:-}" root="${2:-$PWD}" br info docs scripts tests guidance target_hint
  [[ -d "$root" ]] || { echo "install-ci-adapter: directory not found: $root" >&2; exit 2; }
  if [[ -z "$plat" ]]; then
    info=$(ci_detect_platform "$root")
    plat="${info%%|*}"
    [[ "$plat" != "unknown" ]] || plat="github"
  fi
  br=$(ci_detect_default_branch "$root")
  docs=$(ci_cfg_path "$root" docs docs)
  scripts=$(ci_cfg_path "$root" scripts scripts)
  tests=$(ci_cfg_path "$root" tests tests)
  guidance=$(ci_branch_protection_guidance "$plat" "$br")
  case "$plat" in
    github) target_hint=".github/workflows/agent-governance.yml" ;;
    gitlab) target_hint=".gitlab-ci.yml" ;;
    gitea) target_hint=".gitea/workflows/agent-governance.yml" ;;
    woodpecker) target_hint=".woodpecker.yml" ;;
    jenkins) target_hint="Jenkinsfile" ;;
    bitbucket) target_hint="bitbucket-pipelines.yml" ;;
    yunxiao) target_hint=".flow.yml" ;;
    azure-devops) target_hint="azure-pipelines.yml" ;;
    *) target_hint="<platform-ci-config>" ;;
  esac
  cat <<EOF
{
  "contract_version": "1",
  "platform": "$(json_escape "$plat")",
  "target_file_hint": "$(json_escape "$target_hint")",
  "default_branch": "$(json_escape "$br")",
  "principle": "Static templates ship for GitHub Actions only; non-GitHub CI pipelines are generated dynamically by the runtime AI from this contract and self-verified via --verify-wiring.",
  "paths": {
    "docs": "$(json_escape "$docs")",
    "scripts": "$(json_escape "$scripts")",
    "tests": "$(json_escape "$tests")"
  },
  "required_jobs": {
    "agent-governance": {
      "triggers": ["pull_request -> $br", "push -> $br"],
      "fetch_depth": 0,
      "commands": [
        "bash $(json_escape "$scripts")/agent-gate --stage ci --base \"\$CI_BASE_REF\"",
        "bash $(json_escape "$scripts")/check-standards-compliance.sh \"\$CI_BASE_REF\"",
        "bash $(json_escape "$tests")/audit-docs-consistency.sh --only-fail"
      ]
    },
    "verify": {
      "description": "Read AGENT_GUARD_VERIFY_COMMAND or base-branch .agent-governance.yml ci.verification_command fallback; skip gracefully if placeholder."
    }
  },
  "branch_protection": {
    "protected_branch": "$(json_escape "$br")",
    "required_check": "agent-governance",
    "forbid_direct_push": true,
    "l3_approval_required": true,
    "platform_guidance": "$(json_escape "$guidance")"
  }
}
EOF
}

ci_cmd_verify_wiring() {
  local cfg="${1:-}" root="${2:-$PWD}" sdir gate_path _nc
  [[ -n "$cfg" ]] || { echo "install-ci-adapter: --verify-wiring requires <ci-config-path>" >&2; exit 2; }
  [[ -d "$root" ]] || { echo "install-ci-adapter: directory not found: $root" >&2; exit 2; }
  case "$cfg" in
    /*) ;;
    *) cfg="$root/$cfg" ;;
  esac
  [[ -f "$cfg" && -s "$cfg" ]] || { echo "install-ci-adapter: CI config missing or empty: $cfg" >&2; exit 2; }
  case "$cfg" in
    *.yml|*.yaml)
      if grep -qn $'^\t' "$cfg" 2>/dev/null; then
        echo "install-ci-adapter: invalid YAML tab indentation in $cfg" >&2
        exit 2
      fi
      ;;
  esac
  # Review F7: strip pure comment lines so commented-out wiring never passes.
  _nc=$(grep -vE '^[[:space:]]*#' "$cfg" 2>/dev/null || true)
  if ! grep -q 'agent-gate' <<< "$_nc" 2>/dev/null || ! grep -qE -- '--stage[[:space:]]+ci' <<< "$_nc" 2>/dev/null; then
    echo "install-ci-adapter: CI config missing required 'agent-gate --stage ci' step: $cfg" >&2
    exit 2
  fi
  if ! grep -qE 'check-standards-compliance|audit-docs-consistency|AGENT_GUARD_VERIFY_COMMAND|verification_command' <<< "$_nc" 2>/dev/null; then
    echo "install-ci-adapter: CI config missing check-standards-compliance.sh, audit-docs-consistency.sh, or verify command: $cfg" >&2
    exit 2
  fi
  sdir=$(ci_cfg_path "$root" scripts scripts)
  gate_path="$root/$sdir/agent-gate"
  [[ -f "$gate_path" ]] || { echo "install-ci-adapter: wired script not found: $gate_path" >&2; exit 2; }
  echo "install-ci-adapter: CI wiring verified ($cfg)"
}

ci_diag_gh_collect() { # <root> -> sets _GH_PASS _GH_WARN _GH_FAIL _GH_CHECKS_JSON _GH_CHECKS_TXT _GH_NEED_WF _GH_NEED_CO _GH_NEED_RS _GH_BR _GH_SCRIPTS _GH_TESTS
  local root="$1" wf_dir="$1/.github/workflows" wf_wired=0 wf_perm=0 wf_depth=0 f _nc co_f="" rs_ok=0
  local sigs="" wf_st="fail" wf_msg="" wf_fix="" co_st="fail" co_msg="" co_fix="" rs_st="fail" rs_msg="" rs_fix="" sg_st="warn" sg_msg="" sg_fix="" ec_st="ok" ec_msg=""
  _GH_PASS=0; _GH_WARN=0; _GH_FAIL=0; _GH_NEED_WF=0; _GH_NEED_CO=0; _GH_NEED_RS=0
  _GH_BR=$(ci_detect_default_branch "$root")
  _GH_SCRIPTS=$(ci_cfg_path "$root" scripts scripts)
  _GH_TESTS=$(ci_cfg_path "$root" tests tests)
  if [[ -d "$wf_dir" ]]; then
    for f in "$wf_dir"/*.yml "$wf_dir"/*.yaml; do
      [[ -f "$f" ]] || continue
      _nc=$(grep -vE '^[[:space:]]*#' "$f" 2>/dev/null || true)
      if grep -q 'agent-gate' <<< "$_nc" 2>/dev/null && grep -qE -- '--stage[[:space:]]+ci' <<< "$_nc" 2>/dev/null; then
        wf_wired=1
        grep -qE 'fetch-depth:[[:space:]]*0' <<< "$_nc" 2>/dev/null && wf_depth=1
        grep -qE '^[[:space:]]*permissions:' <<< "$_nc" 2>/dev/null && wf_perm=1
      fi
      grep -qiE 'sbom|cyclonedx|spdx|syft|dependency-submission' "$f" 2>/dev/null && sigs="${sigs:+$sigs,}sbom"
      grep -qiE 'gitleaks|trufflehog|secret-scan|GATE-E164' "$f" 2>/dev/null && sigs="${sigs:+$sigs,}secret"
      grep -qiE 'codeql|semgrep|bandit|sarif|sast' "$f" 2>/dev/null && sigs="${sigs:+$sigs,}sast"
    done
  fi
  if [[ "$wf_wired" -eq 0 ]]; then
    wf_st="fail"; wf_msg="missing .github/workflows/*.yml wiring agent-gate --stage ci"; wf_fix="install-ci-adapter --fix-pr --repo $root"; _GH_FAIL=$((_GH_FAIL+1)); _GH_NEED_WF=1
  elif [[ "$wf_depth" -eq 1 && "$wf_perm" -eq 1 ]]; then
    wf_st="ok"; wf_msg="Actions workflow wired with fetch-depth: 0 and permissions"; _GH_PASS=$((_GH_PASS+1))
  else
    wf_st="warn"; wf_msg="Actions workflow wired but missing fetch-depth: 0 or minimal permissions"; wf_fix="set fetch-depth: 0 and permissions: contents: read"; _GH_WARN=$((_GH_WARN+1))
  fi
  for f in "$root/.github/CODEOWNERS" "$root/CODEOWNERS" "$root/docs/CODEOWNERS"; do
    [[ -s "$f" ]] && { co_f="$f"; break; }
  done
  if [[ -z "$co_f" ]]; then
    co_st="fail"; co_msg="missing CODEOWNERS"; co_fix="install-ci-adapter --fix-pr --repo $root"; _GH_FAIL=$((_GH_FAIL+1)); _GH_NEED_CO=1
  elif grep -qE '(\.github|agent-gate|\.agent-governance\.yml|AGENTS\.md|\*)' "$co_f" 2>/dev/null; then
    co_st="ok"; co_msg="CODEOWNERS protects governance paths (${co_f#"$root/"})"; _GH_PASS=$((_GH_PASS+1))
  else
    co_st="warn"; co_msg="CODEOWNERS lacks governance path ownership (${co_f#"$root/"})"; co_fix="protect /.github/ /$_GH_SCRIPTS/agent-gate /.agent-governance.yml"; _GH_WARN=$((_GH_WARN+1))
  fi
  for f in "$root/.github/rulesets"/*.json "$root/governance.ruleset.json"; do
    [[ -f "$f" ]] || continue
    if grep -q 'agent-governance' "$f" 2>/dev/null && grep -qE 'pull_request|non_fast_forward' "$f" 2>/dev/null; then
      rs_ok=1; break
    fi
  done
  if [[ "$rs_ok" -eq 1 ]]; then
    rs_st="ok"; rs_msg="GitHub ruleset requires agent-governance and PR/force-push protection"; _GH_PASS=$((_GH_PASS+1))
  else
    rs_st="fail"; rs_msg="missing GitHub ruleset JSON requiring agent-governance"; rs_fix="install-ci-adapter --fix-pr --repo $root"; _GH_FAIL=$((_GH_FAIL+1)); _GH_NEED_RS=1
  fi
  [[ -f "$root/.gitleaks.toml" || -f "$root/.agent-state/signals/secret.json" ]] && sigs="${sigs:+$sigs,}secret"
  [[ -f "$root/.agent-state/signals/sbom.json" ]] && sigs="${sigs:+$sigs,}sbom"
  [[ -f "$root/.agent-state/signals/sast.sarif" || -f "$root/.agent-state/signals/sast.json" ]] && sigs="${sigs:+$sigs,}sast"
  if [[ -n "$sigs" ]]; then
    sg_st="ok"; sg_msg="security signals detected ($sigs)"; _GH_PASS=$((_GH_PASS+1))
  else
    sg_st="warn"; sg_msg="no SBOM/Secret/SAST signal detected (advisory)"; sg_fix="wire CI security scans and pass to agent-gate export"; _GH_WARN=$((_GH_WARN+1))
  fi
  local _gh_chgs; _gh_chgs=$(ci_cfg_path "$root" change_root "$(ci_cfg_path "$root" docs docs)/changes")
  if [[ -d "$root/.bmad-core" || -d "$root/.specify" || -d "$root/$_gh_chgs" ]]; then
    ec_msg="ecosystem boundary aligned (spec/task upstream -> dev-standards-bootstrap gates/evidence)"
  else
    ec_msg="standalone governance boundary ready (BMAD/Spec Kit -> Superpowers -> dev-standards-bootstrap)"
  fi
  _GH_PASS=$((_GH_PASS+1))
  _GH_CHECKS_JSON=$(printf '{"name":"actions_workflow","status":"%s","detail":"%s","fix":"%s"},{"name":"codeowners","status":"%s","detail":"%s","fix":"%s"},{"name":"ruleset","status":"%s","detail":"%s","fix":"%s"},{"name":"security_signals","status":"%s","detail":"%s","fix":"%s"},{"name":"ecosystem_boundary","status":"%s","detail":"%s","fix":""}' \
    "$wf_st" "$(json_escape "$wf_msg")" "$(json_escape "$wf_fix")" \
    "$co_st" "$(json_escape "$co_msg")" "$(json_escape "$co_fix")" \
    "$rs_st" "$(json_escape "$rs_msg")" "$(json_escape "$rs_fix")" \
    "$sg_st" "$(json_escape "$sg_msg")" "$(json_escape "$sg_fix")" \
    "$ec_st" "$(json_escape "$ec_msg")")
  _GH_CHECKS_TXT=$(printf '  [%s] actions_workflow: %s\n  [%s] codeowners: %s\n  [%s] ruleset: %s\n  [%s] security_signals: %s\n  [%s] ecosystem_boundary: %s' \
    "$wf_st" "$wf_msg" "$co_st" "$co_msg" "$rs_st" "$rs_msg" "$sg_st" "$sg_msg" "$ec_st" "$ec_msg")
}

ci_cmd_diagnose_github() { # <root> <jmode>
  local root="${1:-$PWD}" jmode="${2:-0}"
  [[ -d "$root" ]] || { echo "install-ci-adapter: directory not found: $root" >&2; exit 2; }
  ci_diag_gh_collect "$root"
  if [[ "$jmode" -eq 1 ]]; then
    printf '{"repo":"%s","passed":%d,"warned":%d,"failed":%d,"checks":[%s],"remediation_cmd":"scripts/install-ci-adapter --fix-pr --repo %s"}\n' \
      "$(json_escape "$root")" "$_GH_PASS" "$_GH_WARN" "$_GH_FAIL" "$_GH_CHECKS_JSON" "$(json_escape "$root")"
  else
    echo "install-ci-adapter diagnose-github ($root): passed=$_GH_PASS warned=$_GH_WARN failed=$_GH_FAIL"
    printf '%s\n' "$_GH_CHECKS_TXT"
  fi
  [[ "$_GH_FAIL" -eq 0 ]]
}

ci_cmd_fix_pr() { # <root> <out_dir> <dry> <jmode>
  local root="${1:-$PWD}" out_dir="${2:-}" dry="${3:-0}" jmode="${4:-0}" f planned="" pf_json="" first=1
  [[ -d "$root" ]] || { echo "install-ci-adapter: directory not found: $root" >&2; exit 2; }
  [[ -n "$out_dir" ]] || out_dir="$root/.agent-state/github-remediation-pr"
  ci_diag_gh_collect "$root"
  [[ "$_GH_NEED_CO" -eq 1 ]] && planned="${planned:+$planned }CODEOWNERS"
  [[ "$_GH_NEED_RS" -eq 1 ]] && planned="${planned:+$planned }ruleset-main.json"
  [[ "$_GH_NEED_WF" -eq 1 ]] && planned="${planned:+$planned }agent-governance.yml"
  planned="${planned:+$planned }PR_BODY.md"
  for f in $planned; do
    [[ "$first" -eq 1 ]] && first=0 || pf_json="${pf_json},"
    pf_json="${pf_json}\"$(json_escape "$out_dir/$f")\""
  done
  if [[ "$dry" -eq 1 ]]; then
    if [[ "$jmode" -eq 1 ]]; then
      printf '{"dry_run":true,"out_dir":"%s","planned_files":[%s]}\n' "$(json_escape "$out_dir")" "$pf_json"
    else
      echo "install-ci-adapter --fix-pr [dry-run] out_dir=$out_dir"
      for f in $planned; do echo "  [dry-run] would write $out_dir/$f"; done
    fi
    return 0
  fi
  mkdir -p "$out_dir"
  if [[ "$_GH_NEED_CO" -eq 1 ]]; then
    cat > "$out_dir/CODEOWNERS" <<EOF
# Managed governance ownership (copy to .github/CODEOWNERS)
/.github/ @replace-with-maintainers
/${_GH_SCRIPTS}/agent-gate @replace-with-maintainers
/.agent-governance.yml @replace-with-maintainers
/AGENTS.md @replace-with-maintainers
EOF
  fi
  if [[ "$_GH_NEED_RS" -eq 1 ]]; then
    cat > "$out_dir/ruleset-main.json" <<EOF
{
  "name": "dev-standards-main-protection",
  "target": "branch",
  "enforcement": "active",
  "conditions": { "ref_name": { "include": ["refs/heads/${_GH_BR}"], "exclude": [] } },
  "rules": [
    { "type": "deletion" },
    { "type": "non_fast_forward" },
    { "type": "pull_request", "parameters": { "required_approving_review_count": 1, "require_code_owner_review": true } },
    { "type": "required_status_checks", "parameters": { "strict_required_status_checks_policy": true, "required_status_checks": [{ "context": "agent-governance" }] } }
  ]
}
EOF
  fi
  if [[ "$_GH_NEED_WF" -eq 1 ]]; then
    cat > "$out_dir/agent-governance.yml" <<EOF
name: agent-governance
on:
  pull_request:
    branches: [${_GH_BR}]
  push:
    branches: [${_GH_BR}]
permissions:
  contents: read
jobs:
  agent-governance:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
        with:
          fetch-depth: 0
      - name: Run governance gates
        env:
          PR_BASE_REF: \${{ github.base_ref }}
          PUSH_BEFORE_SHA: \${{ github.event.before }}
        run: |
          if [[ -n "\$PR_BASE_REF" ]]; then
            BASE_REF="origin/\$PR_BASE_REF"
          elif [[ -n "\$PUSH_BEFORE_SHA" && "\$PUSH_BEFORE_SHA" != "0000000000000000000000000000000000000000" ]] && git cat-file -e "\${PUSH_BEFORE_SHA}^{commit}" 2>/dev/null; then
            BASE_REF="\$PUSH_BEFORE_SHA"
          else
            echo "agent-governance: cannot determine a diff baseline; refusing to run a no-op gate." >&2; exit 2
          fi
          bash ${_GH_SCRIPTS}/agent-gate --stage ci --base "\$BASE_REF"
          bash ${_GH_SCRIPTS}/check-standards-compliance.sh "\$BASE_REF"
          bash ${_GH_TESTS}/audit-docs-consistency.sh --only-fail
EOF
  fi
  cat > "$out_dir/PR_BODY.md" <<EOF
# Governance Boundary Remediation

## Detected Gaps
${_GH_CHECKS_TXT}

## Apply Commands
- Copy \`CODEOWNERS\` -> \`.github/CODEOWNERS\`, \`ruleset-main.json\` -> \`.github/rulesets/ruleset-main.json\`, \`agent-governance.yml\` -> \`.github/workflows/agent-governance.yml\`.
- Optional API apply: \`gh api repos/<owner>/<repo>/rulesets --method POST --input .github/rulesets/ruleset-main.json\`
- Open PR: \`gh pr create --title "chore(governance): harden GitHub rulesets and CODEOWNERS" --body-file PR_BODY.md\`
EOF
  if [[ "$jmode" -eq 1 ]]; then
    printf '{"dry_run":false,"out_dir":"%s","written_files":[%s]}\n' "$(json_escape "$out_dir")" "$pf_json"
  else
    echo "install-ci-adapter --fix-pr: wrote remediation bundle to $out_dir"
    for f in $planned; do echo "  wrote $out_dir/$f"; done
  fi
}

mode="" arg1="" repo_opt="$PWD" gh_json=0 gh_dry=0 gh_out=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --detect) mode="detect"; shift ;;
    --print-contract) mode="contract"; shift ;;
    --print-branch-protection-contract) mode="bp"; shift ;;
    --verify-wiring) mode="verify"; shift ;;
    --diagnose-github) mode="diag_gh"; shift ;;
    --fix-pr) mode="fix_pr"; shift ;;
    --json) gh_json=1; shift ;;
    --dry-run) gh_dry=1; shift ;;
    --out-dir)
      [[ $# -ge 2 ]] || { echo "install-ci-adapter: --out-dir requires a path" >&2; exit 2; }
      gh_out="$2"; shift 2 ;;
    --out-dir=*) gh_out="${1#*=}"; shift ;;
    --repo)
      [[ $# -ge 2 ]] || { echo "install-ci-adapter: --repo requires a path" >&2; exit 2; }
      repo_opt="$2"; shift 2 ;;
    --repo=*) repo_opt="${1#*=}"; shift ;;
    -h|--help)
      sed -n '2,23p' "$0"
      exit 0 ;;
    -*)
      echo "install-ci-adapter: unknown option '$1'" >&2
      exit 2 ;;
    *)
      if [[ -z "$arg1" ]]; then arg1="$1"; shift
      else echo "install-ci-adapter: unexpected argument '$1'" >&2; exit 2
      fi ;;
  esac
done

case "$mode" in
  detect) ci_cmd_detect "${arg1:-$repo_opt}" ;;
  contract) ci_cmd_print_contract "$arg1" "$repo_opt" ;;
  bp) ci_cmd_print_branch_protection "$arg1" "$repo_opt" ;;
  verify) ci_cmd_verify_wiring "$arg1" "$repo_opt" ;;
  diag_gh) ci_cmd_diagnose_github "${arg1:-$repo_opt}" "$gh_json" ;;
  fix_pr) ci_cmd_fix_pr "${arg1:-$repo_opt}" "$gh_out" "$gh_dry" "$gh_json" ;;
  *) ci_cmd_detect "${arg1:-$repo_opt}" ;;
esac
