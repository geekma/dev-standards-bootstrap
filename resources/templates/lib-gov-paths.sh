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

fi
