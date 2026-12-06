# Codex's hooks (see agents/README.md). Sourced by cbox.sh.
# shellcheck shell=bash disable=SC2154  # args: cbox's

# Its folder (home in agent.conf) holds the login, shared by all normal
# containers like Claude's: one sign-in covers every project, as Claude's
# helper and as `cbox codex`. The label gives Claude its instructions for
# asking Codex (note below).
_cbox_agent_codex_create() {
  local mode="$2"
  [[ "$mode" == "normal" ]] || return 0
  args+=(--label "cbox.codex=on")
}

# Session start: Codex's own sign-in calls back to 127.0.0.1 in the container,
# which the Mac's browser cannot reach. Not signed in yet: sign in with a
# device code first (a link and a code), then Codex starts as usual.
_cbox_agent_codex_start() {
  local command="$3"
  [[ "$command" == "codex" ]] || return 0
  _run='codex login status >/dev/null 2>&1 || { print "ℹ  Sign in to Codex once: open the link below and enter the code."; codex login --device-auth || print "✘  Not signed in. If OpenAI refused the code, turn on device code sign-in for Codex in your ChatGPT security settings, then: cbox codex"; }; '"$_run"
  return 0
}

# After the session: the image has Codex, but this container was made before.
_cbox_agent_codex_after() {
  local name="$1" mode="$2"
  [[ "$mode" == "normal" ]] && _cbox_image_has codex || return 0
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
