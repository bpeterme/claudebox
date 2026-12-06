# Codex's hooks (see agents/README.md). Sourced by cbox.sh.
# shellcheck shell=bash disable=SC2154  # args: cbox's

# Its login, shared by all normal containers like Claude's: one sign-in covers
# every project, as Claude's helper and as `cbox codex`, and survives cbox reset.
_cbox_codex_login_dir() { echo "$CBOX_DATA_DIR/codex"; }

# The label gives Claude its instructions for asking Codex (note below).
_cbox_agent_codex_create() {
  local mode="$2"
  [[ "$mode" == "normal" ]] || return 0
  mkdir -p "$(_cbox_codex_login_dir)"
  args+=(--label "cbox.codex=on" -v "$(_cbox_codex_login_dir):/home/claude/.codex")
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
