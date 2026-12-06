# Claude Code's hooks (see agents/README.md). Sourced by cbox.sh.
# shellcheck shell=bash disable=SC2154  # args, _run, _exec_args, _warden_*: cbox's

# Every container has Claude Code: its settings file, the shared Claude folder
# and the account .cbox pins (afterwards a change asks).
_cbox_agent_claude_create() {
  local name="$1" mode="$2"
  _cbox_generate_claude_json "$name" "$mode"
  _cbox_seed_claude_dir
  mkdir -p "$CBOX_CLAUDE_DIR/projects"
  _cbox_account_pin_set "$name" "$(_cbox_project_account)"
  args+=(-v "$CBOX_DATA_DIR/.claude-$name.json:/home/claude/.claude.json")
}

# The saved account this session uses (cbox account).
_cbox_agent_claude_prepare() {
  _cbox_account_start "$1" "$3"
}

_cbox_agent_claude_start() {
  local name="$1" mode="$2" command="$3"
  # The account's token (cbox account). Docker takes the value from its
  # environment, not from its arguments, which other users can read on
  # Linux; macOS shows a process's arguments only to its own user.
  if [[ -n "${_CBOX_ACCOUNT_TOKEN:-}" ]]; then
    if [[ "$_CBOX_RUNTIME" == "docker" ]]; then
      _exec_args+=(-e CLAUDE_CODE_OAUTH_TOKEN)
    else
      _exec_args+=(-e "CLAUDE_CODE_OAUTH_TOKEN=$_CBOX_ACCOUNT_TOKEN")
    fi
    # The account's name (not secret), e.g. for a statusline.
    _exec_args+=(-e "CBOX_ACCOUNT=$_CBOX_ACCOUNT_ALIAS")
    # Account names are [A-Za-z0-9._-] (_cbox_account_valid_name).
    _run="mkdir -p ${_CBOX_ACCOUNT_MARK%/*} && print -r -- '$_CBOX_ACCOUNT_ALIAS' >| $_CBOX_ACCOUNT_MARK; $_run"
  else
    _run="rm -f $_CBOX_ACCOUNT_MARK; $_run"
  fi
  [[ "$mode" != "safe" ]] && _cbox_mcp_relay_start "$name"
  _cbox_generate_claude_json "$name" "$mode" "$_warden_mcp"
  # Safe sessions: WebFetch without Claude Code's question; a host not on the
  # allow list is asked about on the host instead. Safe sessions have no mail,
  # so this is the only --settings then.
  if [[ "$mode" == "safe" && "$command" == "claude" ]]; then
    local _safe_settings
    _safe_settings=$(_cbox_safe_settings_json | base64 | tr -d '\n')
    _run="mkdir -p ${_CBOX_SAFE_SETTINGS%/*} && print -rn -- '$_safe_settings' | base64 -d >| $_CBOX_SAFE_SETTINGS; $_run --settings $_CBOX_SAFE_SETTINGS"
  fi
  # Mail wakes the idle agent: hooks of cbox's own settings file, next to
  # (not in) the user's settings.json.
  if [[ -n "$_warden_mail" && "$command" == "claude" ]]; then
    local _hooks
    _hooks=$(_cbox_mail_hooks_json | base64 | tr -d '\n')
    _run="mkdir -p ${_CBOX_MAIL_HOOKS%/*} && print -rn -- '$_hooks' | base64 -d >| $_CBOX_MAIL_HOOKS; $_run --settings $_CBOX_MAIL_HOOKS"
  fi
  return 0
}

_cbox_agent_claude_ready() {
  _cbox_claude_wrapper_install "$1"
}

# Claude's config and, outside safe mode, the project's history through cdot.
_cbox_agent_claude_pull() {
  local name="$1" mode="$2"
  if [[ "${CBOX_VERBOSE:-0}" == "1" ]]; then
    _cbox_cdot _pull
    [[ "$mode" != "safe" ]] && _cbox_cdot _pull-history "$name"
  else
    _cbox_cdot _pull >/dev/null 2>&1
    [[ "$mode" != "safe" ]] && _cbox_cdot _pull-history "$name" >/dev/null 2>&1
  fi
  return 0
}

_cbox_agent_claude_push() {
  _cbox_cdot_push _push
  _cbox_cdot_push _push-history "$1"
}

_cbox_agent_claude_doctor() {
  [[ -d "$CBOX_CLAUDE_DIR" ]] \
    && echo "✔ Claude config dir exists ($CBOX_CLAUDE_DIR)" \
    || echo "✘ Claude config dir missing ($CBOX_CLAUDE_DIR)"
}
