# Codex's hooks (see agents/README.md). Sourced by cbox.sh.
# shellcheck shell=bash disable=SC2154  # args: cbox's

# Its folder (home in agent.conf) is shared by all normal containers like
# Claude's: one sign-in covers every project, as Claude's helper and as
# `cbox codex`. A safe container gets a folder of its own instead (cbox
# mounts it, see safe-share in agent.conf: its sessions stay there, as
# Claude's do) plus the shared login only: login/, where auth.json lives
# alone. The label gives Claude its instructions for asking Codex (note below).
_cbox_agent_codex_create() {
  local name="$1" mode="$2" safe
  args+=(--label "cbox.codex=on")
  [[ "$mode" == "safe" ]] || return 0
  # The mount points exist first: the runtime would make them root-owned.
  safe=$(_cbox_codex_safe_dir "$name")
  mkdir -p "$safe/login"
  if _cbox_codex_login_shared; then
    mkdir -p "$(_cbox_codex_dir)/login"
    args+=(-v "$(_cbox_codex_dir)/login:/home/claude/.codex/login")
  fi
}

# Codex's shared folder on this computer (home in agent.conf), and a safe
# container's own.
_cbox_codex_dir() { _cbox_agent_homes codex 2>/dev/null | head -n 1 | sed 's/:[^:]*$//'; }
_cbox_codex_safe_dir() { _cbox_safe_agent_dir codex "$1"; }

# True when the shared folder may hold the login for safe containers too: not
# when it is (part of) the Codex folder of your Mac, which cbox leaves alone.
_cbox_codex_login_shared() {
  local dir
  dir=$(_cbox_codex_dir)
  [[ -n "$dir" ]] && ! _cbox_mac_owner "$dir" "$(_cbox_mac_agent_paths)" >/dev/null
}

# Before every session in a container with Codex: its auth.json becomes a link
# to login/auth.json, in the shared folder and in a safe container's own.
# Codex replaces the file when it saves a login (it refuses a hard link, the
# way safe mode shares Claude's) but follows a link, so a refresh in any
# container reaches all of them. A safe container's config.toml is a copy of
# the shared one (see _cbox_codex_safe_config).
_cbox_agent_codex_before() {
  local name="$1" mode="$2" dirs=() safe
  [[ "$(_cbox_rt_label "$name" cbox.codex)" == "on" ]] || return 0
  dirs=("$(_cbox_codex_dir)")
  if [[ "$mode" == "safe" ]]; then
    safe=$(_cbox_codex_safe_dir "$name")
    [[ -d "$safe" ]] || return 0
    dirs+=("$safe")
    _cbox_codex_safe_config "${dirs[0]}" "$safe" "$name"
  fi
  _cbox_codex_login_shared || return 0
  _cbox_codex_login_link "${dirs[@]}"
}

# Makes auth.json in each folder given a link to login/ of the first one. A
# plain auth.json is a login made since (Codex writes one after a logout and
# a new sign-in): the newest of them and login/auth.json is kept there, the
# others go. login/ is writable from safe containers, so only a plain file
# counts there; anything else in its place is removed.
_cbox_codex_login_link() {
  local login="$1/login" d f newest=""
  mkdir -p "$login"
  chmod 700 "$login"
  f="$login/auth.json"
  if [[ -L "$f" || ( -e "$f" && ! -f "$f" ) ]]; then
    rm -rf "${f:?}"
  fi
  [[ -f "$f" ]] && newest="$f"
  for d in "$@"; do
    f="$d/auth.json"
    [[ -f "$f" && ! -L "$f" ]] || continue
    [[ -z "$newest" || "$f" -nt "$newest" ]] && newest="$f"
  done
  [[ -n "$newest" && "$newest" != "$login/auth.json" ]] && mv -f "$newest" "$login/auth.json"
  for d in "$@"; do
    f="$d/auth.json"
    [[ -L "$f" && "$(readlink "$f")" == "login/auth.json" ]] && continue
    rm -rf "${f:?}"
    ln -s login/auth.json "$f"
  done
}

# A safe container's config.toml: a copy of the shared one, renewed when that
# (or what cbox adds) changes. Analytics, plugins and Codex's own update check
# go off unless your config says otherwise: their hosts (ab.chatgpt.com; the
# plugin download from *.oaiusercontent.com; api.github.com or npm) are not on
# safe mode's allow list, so every session would ask about them. Safe mode has
# no MCP servers, which plugins bring too.
_CBOX_CODEX_SAFE_CONFIG_VERSION=3
_cbox_codex_safe_config() {
  local src="$1/config.toml" dst="$2/config.toml" stamp="$CBOX_DATA_DIR/.safe-codex-config-$3" sum
  sum=$({ cat "$src" 2>/dev/null || true; echo "cbox $_CBOX_CODEX_SAFE_CONFIG_VERSION"; } | cksum)
  [[ -f "$dst" && ! -L "$dst" && "$(cat "$stamp" 2>/dev/null)" == "$sum" ]] && return 0
  rm -rf "${dst:?}"
  {
    # A top-level key: before any table.
    grep -qE '^[[:space:]]*check_for_update_on_startup[[:space:]]*=' "$src" 2>/dev/null ||
      echo "check_for_update_on_startup = false  # cbox: updates come from cbox"
    # plugins = false: at the top, or in your [features] table (TOML allows a table once).
    if grep -qE '^[[:space:]]*(features[[:space:]]*\.[[:space:]]*)?plugins[[:space:]]*=' "$src" 2>/dev/null; then
      cat "$src"
    elif grep -qE '^[[:space:]]*\[features\]' "$src" 2>/dev/null; then
      awk '{ print } /^[[:space:]]*\[features\]/ && !done { print "plugins = false  # cbox: safe mode has no plugins"; done = 1 }' "$src"
    else
      echo "features.plugins = false  # cbox: safe mode has no plugins"
      if [[ -f "$src" ]]; then cat "$src"; fi
    fi
    grep -qE '^[[:space:]]*(\[analytics\]|analytics[[:space:]]*[.=])' "$src" 2>/dev/null ||
      printf '\n# cbox: safe mode sends no usage data\n[analytics]\nenabled = false\n'
  } > "$dst"
  echo "$sum" > "$stamp"
}

# Codex's own sign-in sends the browser back to http://127.0.0.1:1455 —
# on the Mac, while Codex listens in the container. While a Codex session
# runs, cbox listens there on the Mac and hands each connection into the
# container (one `exec -i` per connection), to Codex's listener. Only that
# port, only from the Mac itself, and it ends with the session.
_CBOX_CODEX_LOGIN_PORT=1455

_cbox_agent_codex_start() {
  local name="$1" mode="$2" command="$3" _i
  [[ "$command" == "codex" ]] || return 0
  # Safe mode has no MCP servers, as for Claude Code.
  [[ "$mode" == "safe" ]] || _cbox_codex_mcp "$name"
  local pidfile="$CBOX_DATA_DIR/.codex-login-$name.pid"
  local logfile="$CBOX_DATA_DIR/.codex-login-$name.log"
  _cbox_codex_login_stop "$name"
  mkdir -p "$CBOX_DATA_DIR"
  : > "$logfile"
  ( python3 -c "$(_cbox_codex_login_py)" "$_CBOX_CMD" "$name" "$$" "$_CBOX_CODEX_LOGIN_PORT" \
      </dev/null >"$logfile" 2>&1 &
    echo $! > "$pidfile" )
  # Wait until it listens, or has given up (the port is taken).
  for ((_i = 0; _i < 25; _i++)); do
    grep -q '^listening' "$logfile" 2>/dev/null && return 0
    kill -0 "$(cat "$pidfile" 2>/dev/null)" 2>/dev/null || break
    sleep 0.2
  done
  if grep -q '^port in use' "$logfile" 2>/dev/null; then
    echo "ℹ  Codex's browser sign-in is busy (another Codex session holds port $_CBOX_CODEX_LOGIN_PORT). Signed in already? Then ignore this."
  else
    echo "⚠  Codex's browser sign-in is unavailable this session — see $logfile"
  fi
  rm -f "$pidfile"
  return 0
}

# The host's MCP servers and warden's MCP resources, as -c overrides on
# Codex's command line (one argument per line, base64 for the shell).
_cbox_codex_mcp() {
  local name="$1" _cx
  _cbox_mcp_relay_start "$name"
  _cx=$(python3 -c "$(_cbox_mcp_py)" codex-config "$CBOX_MCP_CONFIG" "$_CBOX_MCP_RELAY" "$_warden_mcp" | base64 | tr -d '\n')
  [[ -n "$_cx" ]] || return 0
  _run="_cbox_cx=(\${(f)\"\$(print -rn -- '$_cx' | base64 -d)\"}); $_run \"\${_cbox_cx[@]}\""
}

_cbox_codex_login_stop() {
  local pidfile="$CBOX_DATA_DIR/.codex-login-$1.pid" pid
  pid=$(cat "$pidfile" 2>/dev/null) || return 0
  # Gone already (it ends with the cbox that started it, or a restart of the
  # Mac): a failed kill must not end cbox under set -e before its teardown.
  [[ -n "$pid" ]] && { kill "$pid" 2>/dev/null || true; }
  rm -f "$pidfile"
  return 0
}

# The bridge: runs on the Mac (python3), ends when the cbox that started it
# ends. Each connection gets a relay in the container that connects to
# Codex's listener there and copies bytes both ways.
_cbox_codex_login_py() {
  cat <<'PY'
import os, socket, subprocess, sys, threading

runtime, name, owner, port = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4])

RELAY = f"""
import socket, sys, threading
c = socket.create_connection(("127.0.0.1", {port}))
def up():
    while True:
        b = sys.stdin.buffer.read1(65536)
        if not b:
            break
        c.sendall(b)
    try:
        c.shutdown(socket.SHUT_WR)
    except OSError:
        pass
threading.Thread(target=up, daemon=True).start()
while True:
    b = c.recv(65536)
    if not b:
        break
    sys.stdout.buffer.write(b)
    sys.stdout.buffer.flush()
"""

def alive():
    try:
        os.kill(owner, 0)
        return True
    except ProcessLookupError:
        return False
    except PermissionError:
        return True

def serve(conn):
    p = subprocess.Popen([runtime, "exec", "-i", name, "python3", "-c", RELAY],
                         stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                         stderr=subprocess.DEVNULL)
    def up():
        try:
            while True:
                b = conn.recv(65536)
                if not b:
                    break
                p.stdin.write(b)
                p.stdin.flush()
        except OSError:
            pass
        try:
            p.stdin.close()
        except OSError:
            pass
    threading.Thread(target=up, daemon=True).start()
    try:
        while True:
            b = p.stdout.read1(65536)
            if not b:
                break
            conn.sendall(b)
    except OSError:
        pass
    conn.close()
    p.wait()

s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
try:
    s.bind(("127.0.0.1", port))
except OSError:
    print("port in use", flush=True)
    sys.exit(3)
s.listen(8)
s.settimeout(1)
print("listening", flush=True)
while alive():
    try:
        conn, _ = s.accept()
    except socket.timeout:
        continue
    threading.Thread(target=serve, args=(conn,), daemon=True).start()
PY
}

# After the session: the image has Codex, but this container was made before.
_cbox_agent_codex_after() {
  local name="$1"
  _cbox_codex_login_stop "$name"
  _cbox_image_has codex || return 0
  [[ "$(_cbox_rt_label "$name" cbox.codex)" == "on" ]] && return 0
  echo "ℹ  Your image has Codex, this container not yet. Recreate it when convenient: cbox reset"
}

# Added to Claude's managed instructions in containers with Codex.
_cbox_agent_codex_note() {
  [[ "$(_cbox_rt_label "$1" cbox.codex)" == "on" ]] || return 0
  cat <<'NOTE'

# Codex

Codex, the coding agent from OpenAI, is installed here for a second opinion
from a different model. Ask it when the user wants that ("ask Codex", "let
Codex review this"), not on your own. It always runs read-only: it reads and
suggests, you decide and apply.

    timeout 600 codex exec --json --skip-git-repo-check -s read-only -c approval_policy="never" "<task>"
    timeout 600 codex exec --json --skip-git-repo-check -s read-only -c approval_policy="never" resume <thread_id> "<follow-up>"

- The `thread.started` line has the thread id; `item.completed` lines of
  type `agent_message` have its answers. `resume` keeps the thread's context.
- It starts knowing nothing: name the files, the diff or the question.
- Not signed in: run `codex login --device-auth` in the background and give
  the user the link and the code it prints.
- Quota used up or an error: tell the user, do not retry.
NOTE
}
