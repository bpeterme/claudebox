# opencode's hooks (see agents/README.md). Sourced by cbox.sh.
# shellcheck shell=bash disable=SC2154  # _run, _exec_args, _warden_*: cbox's

# Compat, remove after 2027-01-31: opencode's config lived in the container's
# ~/.config (~/.config/claudebox/.config/opencode); it moves to its own folder
# once. Not a folder shared from the Mac (CBOX_SHARE_CONFIG): that one stays.
_cbox_agent_opencode_create() {
  local old="$CBOX_HOST_CONFIG_DIR/opencode" new="$_CBOX_CONFIG_DIR/.opencode/config"
  [[ -e "$old" || -L "$old" ]] && [[ ! -e "$new" ]] || return 0
  _cbox_shared_config_names | grep -qx opencode && return 0
  if [[ -d "$old" && ! -L "$old" && -z "$(ls -A "$old")" ]]; then
    rmdir "$old" 2>/dev/null || true
    return 0
  fi
  mkdir -p "${new%/*}"
  if mv "$old" "$new"; then
    echo "ℹ  opencode's config moved to $(_cbox_shown "$new")"
  else
    echo "⚠  Could not move $(_cbox_shown "$old") to $(_cbox_shown "$new"): move it yourself"
  fi
  return 0
}

# Outside safe mode: the host's MCP servers and warden's providers, as an
# extra config file over the user's own opencode.json.
_cbox_agent_opencode_start() {
  local name="$1" mode="$2"
  [[ "$mode" != "safe" ]] || return 0
  _cbox_mcp_relay_start "$name"
  local _oc
  _oc=$(python3 -c "$(_cbox_mcp_py)" opencode-config "$CBOX_MCP_CONFIG" "$_CBOX_MCP_RELAY" \
    "$_warden_mcp" "$_warden_oc" | base64 | tr -d '\n')
  if [[ -n "$_oc" ]]; then
    _exec_args+=(-e "OPENCODE_CONFIG=$_CBOX_OPENCODE_CONFIG")
    _run="mkdir -p ${_CBOX_OPENCODE_CONFIG%/*} && print -rn -- '$_oc' | base64 -d >| $_CBOX_OPENCODE_CONFIG; $_run"
  fi
  return 0
}

_cbox_agent_opencode_pull() {
  if [[ "${CBOX_VERBOSE:-0}" == "1" ]]; then
    _cbox_cdot _pull-opencode
  else
    _cbox_cdot _pull-opencode >/dev/null 2>&1
  fi
  return 0
}

_cbox_agent_opencode_push() {
  _cbox_cdot_push _push-opencode
}

_cbox_agent_opencode_doctor() {
  local cfg="$_CBOX_CONFIG_DIR/.opencode/config"
  _cbox_shared_config_names | grep -qx opencode && cfg="${XDG_CONFIG_HOME:-$HOME/.config}/opencode"
  [[ -d "$cfg" ]] \
    && echo "✔ opencode config dir exists ($cfg)" \
    || echo "ℹ opencode config dir absent ($cfg) — created on first run"
}
