# Codex as Claude's helper

Claude can ask Codex, OpenAI's coding agent, for a second opinion: a review of a change, another view on a bug, a check of a plan. A different model catches different mistakes. You keep working with Claude only; Claude asks Codex when you tell it to ("ask Codex to review this diff") and reports back.

## Turn it on

1. Add `CBOX_CODEX=1` to `~/.config/claudebox/cbox.env`.
2. Start `cbox` in a project. The first start installs Codex (about 400 MB, once per machine).
3. A container created before step 1 has no Codex yet: after the session, cbox says so. Recreate it with `cbox reset`.
4. Sign in once: ask Claude to sign Codex in. It runs `codex login --device-auth` and shows you a link and a code. Open the link, sign in to your ChatGPT account and enter the code. A free ChatGPT account works, with a small usage allowance.

The login is kept in `$CBOX_DATA_DIR/codex/login` and shared by all your containers, so one sign-in covers every project and survives `cbox reset`.

## What Codex can do

- **Read only.** Codex reads your project and runs commands that change nothing. It cannot edit files: it suggests, and Claude decides what to apply. So only one agent ever writes to your project.
- **Follow-up questions.** Claude can continue a conversation with Codex, which remembers what it already read.
- **Normal mode only** for now. Safe containers do not get Codex.

## Updates

cbox updates Codex once a day at the first session start, like Claude Code; `cbox update` updates both now. Codex is installed in `$CBOX_DATA_DIR/codex/pkg` and every container sees it read-only, so no container can change the program the others run.

## Turn it off

Remove `CBOX_CODEX=1` (or set it to `0`). Containers created with Codex keep it until `cbox reset`. To also delete the program and the login, remove `$CBOX_DATA_DIR/codex` on your computer (`cbox doctor` shows where `CBOX_DATA_DIR` is).
