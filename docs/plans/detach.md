# Plan: detachable sessions (leave Claude running, come back from any terminal)

Status: built 2026-12-20 on dev; waits for the Mac check (dev branch test). Follows the SSH fix of the same day (cbox now sees a running container system from an SSH login).

## Goals

- **Leaving a session doesn't end it.** Close the window, drop the SSH connection or type `/cbox:detach`: Claude keeps working in the container.
- **Come back from any terminal.** `cbox attach` connects to the running session from the Mac, over SSH, or from a second tab. Nothing restarts, no reply is lost.
- **Ending stays explicit.** `/exit` in Claude, or `cbox stop`.

Not in this plan: sharing one session between two people; reattaching after the container stopped (that stays `cbox resume`).

## Decided

- Every session is detachable, no flag (user, 2026-12-20).
- A detached session runs until Claude exits or `cbox stop`; no time limit (user, 2026-12-20). `cbox list` shows it as detached.
- Detaching is a slash command, `/cbox:detach`, not a dtach key (user, 2026-12-20). dtach's own key is off (`-E`), so no key is taken from Claude Code. Whoever wants a key binds `"command:cbox:detach"` in `~/.claude/keybindings.json`, as for `/cbox:quiet`.

## Built differently from the first draft

- **The keeper is cbox itself.** No separate process at start: when the agent outlives its terminal, the session's `cbox` process hands its part (marker, keep-awake, mic grant, teardown) to a background copy of itself (`_cbox_session_detach`) and returns. Nothing changes for sessions that end in their terminal.
- **`cbox attach` takes over.** A session another terminal still shows is detached from there first, so two terminals never share one screen size.
- **Safe sessions** detach by closing the terminal; `/cbox:detach` is for normal sessions (safe ones get no cbox hooks or plugin).
- **SSH logins on a Mac** use the desktop's per-user temp folder for session markers (`getconf DARWIN_USER_TEMP_DIR`), so both see each other's sessions.
- **A closed cmux pane sends TERM, not HUP** (Mac test 2026-12-20): both detach.
- **Mac checks still open:** that Apple's runtime keeps dtach's master when the exec that started it ends, and whether a `/cbox:detach` typed while Claude works waits for the turn.

## How it works

1. **Image.** `dtach` (Ubuntu package, ~30 KB) in `dockerfile`.
2. **Start.** Where cbox now runs the agent directly (`$_CBOX_CMD exec … zsh -ic "$_run"`), it starts it under dtach instead: `dtach -c /tmp/cbox-session-<sid>.sock -E -r winch zsh -ic "$_run"`. The master holds the agent; the exec'd `dtach` is only a client.
3. **Detach.** Closing the terminal ends the client, not the master: Claude keeps running. `/cbox:detach` does the same on purpose (see below). The host side prints one line: `Detached: Claude keeps running. Back: cbox attach <name>`.
4. **Attach.** `cbox attach [<name>]` (default: the current project's container) runs `$_CBOX_CMD exec -it <name> dtach -a /tmp/cbox-session-<sid>.sock -E -z -r ctrl_l` (Ctrl+L makes Claude Code redraw its whole screen; `-r winch` left it half drawn, Mac test 2026-12-20). One detached session: it attaches; several: it lists them to pick from. None: it says so and points to `cbox resume`.
5. **End.** Claude exits → the master exits → its socket goes → the session's host side tears down as today (last session stops the container).

## `/cbox:detach`

Same pattern as `/cbox:quiet` ([say-quiet-and-focus.md](say-quiet-and-focus.md), part A): the cbox plugin folder gets `commands/detach.md` (autocomplete, and a name a key can bind), and a `UserPromptSubmit` hook catches `/detach` and `/cbox:detach`, blocks it (`{"decision": "block", "reason": "Detached."}`, no model turn) and ends the dtach clients of this session's socket. The master and Claude are untouched.

Limits: it detaches every terminal attached to that session (dtach cannot tell which client typed it). To check before building: whether a prompt typed while Claude is busy reaches the hook right away or only after the turn (queued prompts); if only after, the docs say so.

## The hard part: the host side outlives the terminal

Today the `cbox` process in the terminal owns the session's host side: MCP relay, warden tunnel, keep-awake, git guard, account live check, and the teardown at the end (cdot push, container stop, share folder). With detach, that terminal can close while Claude keeps running.

- **A session keeper.** At start, cbox forks a small background process per session (no terminal, output to the session's log). It owns the session marker, the helpers and the teardown, and waits until the master's socket is gone. The terminal's `cbox` only runs the dtach client and prints the detach line.
- **Markers.** The marker's PID becomes the keeper's, so `_cbox_session_end` and `_cbox_any_session_active` keep working unchanged.
- **Hangup.** `_cbox_session_hangup` (end the agent when the terminal closes) goes: closing the terminal now detaches. Its pidfile stays for `cbox stop`.
- **`cbox stop`** ends detached sessions too (HUP to the master's session, as the hangup does today); the keeper then tears down.
- **Keeper gone** (Mac restart, killed): the container stops with the Mac anyway; on the next start cbox removes stale sockets and markers, as it does for markers today.

## Known rough edges

- Two terminals attached at once share one screen size: the last to attach sets it; the other looks wrong until it is resized.
- cmux pane tools keep pointing at the terminal that started the session (its `CMUX_TUI_TERMINAL_ID`), also after attaching from elsewhere.
- Spoken replies are read on the Mac, also while you work over SSH.

## Tests

With a stubbed `container`: the session starts under dtach with `-E -r winch`; `cbox attach` with zero, one and two detached sessions; the hook blocks `/detach` and `/cbox:detach` and ends only clients of its own socket; the keeper tears down after the socket goes and not before; `cbox stop` ends a detached session; `cbox list` marks it detached.

Mac check (dev branch test): start a session, close the window, `cbox list` shows it detached; `cbox attach` over SSH shows the same conversation; `/cbox:detach` returns to the SSH shell; `/exit` ends it and the container stops.

## Order and size

1. Check the busy-prompt question (above) with `claude -p`: 15 minutes.
2. Image + start under dtach + `cbox attach`: about 2 hours.
3. Session keeper and teardown move: about half a day, most of the risk.
4. `/cbox:detach` (command + hook): about 1 hour.
5. Docs (`commands.md`, `how-it-works.md`), CHANGELOG, then one dev branch test of everything.
