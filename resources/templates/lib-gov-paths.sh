#!/usr/bin/env bash
# lib-gov-paths.sh — single source of truth for .agent-governance.yml path & scalar resolution (P1-1, Bash 3.2+)
if [[ "${_LIB_GOV_PATHS_LOADED:-0}" != "1" ]]; then
_LIB_GOV_PATHS_LOADED=1

_gov_clean_val() {
  local s="${1:-}"
  s="${s%%#*}"
  s="${s//$'\r'/}"
  s="${s//$'\t'/}"
  s="${s//\"/}"
  s="${s//\'/}"
  s="${s#"${s%%[![:space:]]*}"}"
  s="${s%"${s##*[![:space:]]}"}"
  _GOV_CLEAN_VAL="$s"
}

_gov_load_all() { # <yml_file> -> sets _GOV_Y_DOCS _GOV_Y_SCRIPTS _GOV_Y_TESTS _GOV_Y_GITHOOKS
  local yf="${1:-}" line sec="" lk
  _GOV_Y_DOCS=""; _GOV_Y_SCRIPTS=""; _GOV_Y_TESTS=""; _GOV_Y_GITHOOKS=""
  [[ -n "$yf" && -f "$yf" ]] || return 0
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    case "$line" in
      paths:*)
        _gov_clean_val "${line#paths:}"
        [[ -z "$_GOV_CLEAN_VAL" ]] && sec="paths" || sec=""
        continue ;;
      ''|'#'*|' '*|$'\t'*) ;;
      *) sec="" ;;
    esac
    [[ "$sec" == "paths" && "$line" == *:* ]] || continue
    lk="${line%%:*}"
    lk="${lk// /}"; lk="${lk//$'\t'/}"
    case "$lk" in
      docs)     [[ -z "$_GOV_Y_DOCS" ]] && { _gov_clean_val "${line#*:}"; _GOV_Y_DOCS="$_GOV_CLEAN_VAL"; } ;;
      scripts)  [[ -z "$_GOV_Y_SCRIPTS" ]] && { _gov_clean_val "${line#*:}"; _GOV_Y_SCRIPTS="$_GOV_CLEAN_VAL"; } ;;
      tests)    [[ -z "$_GOV_Y_TESTS" ]] && { _gov_clean_val "${line#*:}"; _GOV_Y_TESTS="$_GOV_CLEAN_VAL"; } ;;
      githooks) [[ -z "$_GOV_Y_GITHOOKS" ]] && { _gov_clean_val "${line#*:}"; _GOV_Y_GITHOOKS="$_GOV_CLEAN_VAL"; } ;;
    esac
  done < "$yf"
}

gov_path_yml() { # <yml_file> <key> -> value (paths.* only for docs|scripts|tests|githooks)
  local yf="${1:-}" k="${2:-}" line lk
  [[ -n "$yf" && -f "$yf" ]] || return 0
  case "$k" in
    docs|scripts|tests|githooks)
      _gov_load_all "$yf"
      case "$k" in
        docs) printf '%s' "$_GOV_Y_DOCS" ;;
        scripts) printf '%s' "$_GOV_Y_SCRIPTS" ;;
        tests) printf '%s' "$_GOV_Y_TESTS" ;;
        githooks) printf '%s' "$_GOV_Y_GITHOOKS" ;;
      esac ;;
    *)
      while IFS= read -r line || [[ -n "$line" ]]; do
        line="${line%$'\r'}"
        [[ "$line" == *:* ]] || continue
        lk="${line%%:*}"
        lk="${lk// /}"; lk="${lk//$'\t'/}"
        if [[ "$lk" == "$k" ]]; then
          _gov_clean_val "${line#*:}"
          printf '%s' "$_GOV_CLEAN_VAL"
          return 0
        fi
      done < "$yf" ;;
  esac
}

gov_path_resolve() { # <key> <default> [yml_file] -> resolved value (env > yml > default)
  local k="${1:-}" d="${2:-}" yf="${3:-.agent-governance.yml}" env_v="" yml_v=""
  case "$k" in
    docs) env_v="${AGENT_GUARD_DOCS_DIR:-}" ;;
    scripts) env_v="${AGENT_GUARD_SCRIPTS_DIR:-}" ;;
    tests) env_v="${AGENT_GUARD_TESTS_DIR:-}" ;;
    githooks) env_v="${AGENT_GUARD_GITHOOKS_DIR:-}" ;;
    change_root) env_v="${AGENT_GUARD_CHANGE_ROOT:-}" ;;
    bugs_root) env_v="${AGENT_GUARD_BUGS_ROOT:-}" ;;
    include_email) env_v="${AGENT_GUARD_PROVENANCE_EMAIL:-}" ;;
  esac
  if [[ -n "$env_v" ]]; then printf '%s' "$env_v"; return 0; fi
  yml_v=$(gov_path_yml "$yf" "$k")
  [[ -n "$yml_v" ]] && printf '%s' "$yml_v" || printf '%s' "$d"
}

gov_load_paths() { # [repo_root] -> sets GOV_DOCS_DIR, GOV_SCRIPTS_DIR, GOV_TESTS_DIR, GOV_GITHOOKS_DIR
  local r="${1:-.}" yf
  yf="${r%/}/.agent-governance.yml"
  _gov_load_all "$yf"
  GOV_DOCS_DIR="${AGENT_GUARD_DOCS_DIR:-${_GOV_Y_DOCS:-docs}}"
  GOV_SCRIPTS_DIR="${AGENT_GUARD_SCRIPTS_DIR:-${_GOV_Y_SCRIPTS:-scripts}}"
  GOV_TESTS_DIR="${AGENT_GUARD_TESTS_DIR:-${_GOV_Y_TESTS:-tests}}"
  GOV_GITHOOKS_DIR="${AGENT_GUARD_GITHOOKS_DIR:-${_GOV_Y_GITHOOKS:-.githooks}}"
}

gov_override_get() { # <yaml_key> <env_var_name> <default> [yml_file] -> env > overrides:<key> > default
  local k="${1:-}" ev="${2:-}" d="${3:-}" yf="${4:-${repo_root:-.}/.agent-governance.yml}" env_v="" line sec="" lk
  if [[ "$ev" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]]; then env_v="${!ev:-}"; fi
  if [[ -n "$env_v" ]]; then printf '%s' "$env_v"; return 0; fi
  if [[ -n "$yf" && -f "$yf" ]]; then
    while IFS= read -r line || [[ -n "$line" ]]; do
      line="${line%$'\r'}"
      case "$line" in
        overrides:*) _gov_clean_val "${line#overrides:}"; [[ -z "$_GOV_CLEAN_VAL" ]] && sec="overrides" || sec=""; continue ;;
        ''|'#'*|' '*|$'\t'*) ;;
        *) sec="" ;;
      esac
      [[ "$sec" == "overrides" && "$line" == *:* ]] || continue
      lk="${line%%:*}"; lk="${lk// /}"; lk="${lk//$'\t'/}"
      if [[ "$lk" == "$k" ]]; then _gov_clean_val "${line#*:}"; printf '%s' "${_GOV_CLEAN_VAL:-$d}"; return 0; fi
    done < "$yf"
  fi
  printf '%s' "$d"
}

gov_non_code_regex() { # <docs_re> <scripts_re> <tests_re> <githooks_re> -> single-source governance exclusion ERE
  local d="$1" s="$2" t="$3" g="$4"
  printf '%s' "^(${d}/|\\.github/|\\.agent-governance/|README|AGENTS\\.md|AGENTS\\.lite\\.md|CLAUDE\\.md|GEMINI\\.md|${g}/|\\.agents/|\\.claude/|\\.cursor/|\\.gemini/|\\.opencode/|\\.agent-state/|\\.agent-governance\\.yml$|${s}/agent-gate$|${s}/gate-policy\\.tsv$|${s}/lib-json\\.sh$|${s}/lib-fastpath\\.py$|${s}/lib-gov-paths\\.sh$|${s}/lib-gate-staged\\.sh$|${s}/lib-gate-docs\\.sh$|${s}/lib-gate-evidence\\.sh$|${s}/lib-gate-review\\.sh$|${s}/lib-gate-ui\\.sh$|${s}/lib-gate-cold\\.sh$|${s}/session-gate\\.sh$|${s}/install-hook-adapter$|${s}/install-ci-adapter$|${s}/check-standards-compliance\\.sh$|${s}/stamp-provenance\\.sh$|${s}/run-and-stamp\\.sh$|${s}/generate-reading-pack\\.sh$|${s}/behavior-extract\\.sh$|${s}/ui-probe\\.sh$|${s}/mcp-governance-server\\.sh$|${s}/lib-suite-tree-fingerprint\\.sh$|${s}/lib-suite-lock\\.sh$|${s}/shard-sum\\.sh$|${s}/evidence-round\\.sh$|${t}/run-tests\\.sh$|${t}/governance-smoke\\.sh$|${t}/audit-docs-consistency\\.sh$|${t}/fresh-clone-check\\.sh$|${t}/lib/test-harness\\.sh$|${t}/suites/suite-01-core\\.sh$|${t}/suites/suite-02-install\\.sh$|${t}/suites/suite-03-session\\.sh$|${t}/suites/suite-04-gates\\.sh$|${t}/suites/suite-05-adapter\\.sh$|${t}/suites/suite-06-runner\\.sh$|${t}/suites/suite-07-adapt\\.sh$|${t}/suites/suite-08-infra\\.sh$)"
}

gov_is_non_code_path() { # <path> <docs_re> <scripts_re> <tests_re> <githooks_re> -> 0 if governance/non-code
  local _re
  _re=$(gov_non_code_regex "$2" "$3" "$4" "$5")
  [[ "$1" =~ $_re ]]
}

fi
