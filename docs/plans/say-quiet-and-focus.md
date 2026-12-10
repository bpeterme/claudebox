# Plan: a key that stops the reading, and reading only where you look

Status: part A built and Mac-verified 2026-12-10; part B built 2026-12-10 (claudebox + cmux-safe-mcp), Mac-verified for workspaces; the pane check was dropped (see below). Builds on [say.md](say.md) (spoken replies) and the voice-input stop (a new recording stops the reading).

## Goals

- **One key stops the reply being read**, without starting a Claude turn and without touching the replies that come after it.
- **Parallel sessions don't talk over your work.** A reply is read only when you look at the session it came from (its cmux workspace, or its window or tab in another terminal). Until then it waits, and it is read when you come back.
- **claudebox stays terminal-neutral.** It never asks cmux (or any terminal) directly; it runs a program you name. The cmux program ships with cmux-safe-mcp.

Not in this plan: a key that works outside Claude Code (the Shortcuts app or Karabiner do that, see the warden docs); "sending a message stops the reading" (parked; a new reply already cuts off the old one).

## Part A: `/quiet` and a key for it (claudebox)

What Claude Code offers: a keybinding can run a built-in action or a slash command (`"command:<name>"`), never a shell command. A `UserPromptSubmit` hook sees a slash command as typed (`"prompt": "/quiet"`) and can block it, so it never reaches the model (checked 2026-12-10 with `claude -p`).

1. **The command.** When spoken replies are on, cbox starts Claude Code with `--plugin-dir` pointing at a small plugin in the container holding `commands/quiet.md` ("Stop reading the current reply aloud"). That gives `/quiet` autocomplete and a name a keybinding can use: plugin commands are named `/cbox:quiet` (plain `/quiet` is not expanded, checked 2026-12-10), so the binding is `"command:cbox:quiet"`. No file is written to the shared `~/.claude`.
2. **The hook.** `cbox-say quiet` runs at `UserPromptSubmit` (added by `_cbox_hooks_json` next to the mail one). For `/quiet` (and `/cbox:quiet`) it sends `DELETE` to warden and answers `{"decision": "block", "reason": "Reading stopped."}`; for any other prompt it prints nothing.
3. **The key.** The user adds one line to their Claude Code keybindings (`~/.claude/keybindings.json`, context `Chat`): `"<key>": "command:quiet"`. The docs show it. fn + Esc cannot work: terminals never send fn, so Claude Code would see plain Esc, which cancels the turn.
4. **`/cbox:mute` and `/cbox:unmute`** (added 2026-12-10, user: per session): mute stops the reading and writes `/tmp/cbox-say-off-<session_id>`, which the Stop hook checks; unmute removes it. "Stop reading aloud" told to Claude still mutes the whole container.
5. **What it stops.** Only the reply being read now. Replies waiting for focus (part B) stay waiting.

Tests: the hook blocks `/quiet` and `/cbox:quiet` and sends DELETE to a fake warden; other prompts pass with no output; the plugin folder holds the command; the hooks JSON has the quiet hook only when say is on. Mac check: the key runs `/quiet` in an interactive session, the reading stops, no turn starts.

## Part B: read only where you look (claudebox + cmux-safe-mcp)

### claudebox: `when` on the say resource

```ini
[say]
type = say
when = cmux-safe-mcp focused   # optional; a host program that answers "is this session in front?"
```

- **Which session.** `cbox-say` sends the session's terminal identity with each text: `CBOX_SESSION_TERM`, which the container already has (base64 JSON of `TERM_PROGRAM`, `CMUX_WORKSPACE_ID`, `CMUX_SURFACE_ID`, …, the same names the MCP relay uses). warden checks its shape (known names, plain values) and drops anything else.
- **The question.** warden runs the `when` program with those values in its environment and nothing on stdin. Exit 0: the session is in front, speak now. Exit 1: not in front, ask again in a second. Anything else, or no answer within 2 seconds: log one line and speak (a broken helper must not silence everything).
- **Waiting.** One waiting text per session; a newer reply from the same session replaces it (newest wins, as today). Texts from different sessions wait side by side. A waiting text is dropped after 1 hour (built without the container-stop drop: the hour covers it). `/quiet` and `/mute` drop their session's waiting text.
- **Speaking.** Unchanged: one voice on the Mac, a new text cuts off the one being read, voice input stops it, `/quiet` stops it.
- **Without `when`:** exactly today's behavior.
- The program path comes from the resources file only (never from a container or a project's `.cbox`), like `say` itself.

### cmux-safe-mcp: `cmux-safe-mcp focused`

A subcommand, not an MCP tool: reads `CMUX_WORKSPACE_ID` from its environment and exits 0 only when

1. cmux is the frontmost app, and
2. that workspace is the one shown.

The first build also required the session's surface to have the keyboard focus. On the Mac (cmux 0.65.2, 2026-12-10) no value follows a click between panes: identify's `focused` block named the same pane wherever you clicked, and `list-panes`' `focused` flag never moved either. So in a workspace with several panes only one arbitrary pane was ever read. The check now stops at the workspace; a pane check can come back once cmux reports pane focus.

It exits 1 otherwise, and 2 when it cannot tell (cmux not reachable, ids missing). Checked on the Mac 2026-12-10: `cmux identify --json --id-format both --no-caller` has a `focused` block (its workspace compared by ref or UUID); `lsappinfo front` + `lsappinfo info -only bundleid` gives the app in front, compared with identify's `bundle_identifier`. It must answer well under a second, since warden asks every second while a text waits.

Tests: claudebox, with a fake `when` program: waits while it says 1, speaks when it says 0, speaks on an error, newest per session wins, two sessions wait side by side, identity shape checked. cmux-safe-mcp, with a fake cmux: each condition, and exit 2 when cmux is missing.

## Order and size

1. Part A (claudebox): about 1.5 hours, then a dev branch test of the key.
2. Mac check of cmux's focus information (one host command block).
3. Part B in claudebox, then cmux-safe-mcp `focused`: about half a day together, then one dev branch test with both.

## Decided

- Key for `/quiet`: fn + Backspace (terminals send it as `delete`), chosen by the user 2026-12-10.
