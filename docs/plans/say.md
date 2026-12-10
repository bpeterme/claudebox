# Plan: Claude reads its replies aloud (macOS `say`)

Status: built 2026-12-10 on dev; Mac check pending. User docs: [Spoken replies](../warden.md#spoken-replies).

## Goals

- **Hear the answer without looking.** After each turn, the Mac speaks Claude's closing message, the text after its last tool call, in full, with the built-in `say`: offline, no third-party speech service, the voices the user already has (including Premium and Enhanced ones). What Claude wrote between tool calls during the turn is not spoken.
- **A warden resource, nothing new on the host.** warden already runs on the Mac, is reachable from every container (`$WARDEN_URL`), and decides per project and per mode what a container gets. Speech is one more resource type there: no new tunnel, relay or daemon, no new `cbox.env` setting.
- **On for all projects or for some**, with the switch warden already has: `availability = global`, or `project` plus `[warden "<name>"]` in a project's `.cbox`.
- **Never more than speech.** The container sends text; the Mac only ever speaks it.

Not in this plan: Linux hosts (no `say`; the resource stays off there with one line saying so), opencode and Codex (Claude Code first; both lack a matching hook today), reading whole replies, speech input (that is `/voice`, already there).

## Design

### 1. The resource

```ini
# cbox warden edit
[say]
type         = say
availability = global     # or project: only projects with [warden "say"] in .cbox
voice        = Ava (Premium)   # optional; default: the Mac's system voice
rate         = 200        # optional; words per minute
max          = 4000       # optional; characters per message (default 4000, about 3 minutes)
speak        = closing    # optional; what is read aloud (see below)
```

`speak` picks what is read aloud:

| `speak =` | Read aloud |
|---|---|
| `closing` (default) | the turn's closing message, in full: the text after the last tool call |
| `first` | the first paragraph of the closing message |
| `all` | every message of the turn, including the ones between tool calls |
| a path, e.g. `~/.claude/say-pick` | the text your own program returns (see 3.) |

A project can choose its own in its tracked `.cbox` (`[warden "say"]` with `speak = first`), like `prefix` for storage; a change there needs the usual approval at the next session start.

- No secret: `cbox warden secret` is not needed.
- `cbox warden test say` speaks a short test line and reports a voice that `say -v '?'` doesn't list, with the closest names. Siri voices don't work with `say`; the test says so.
- Not available in safe mode, like the other non-credential resources (WhatsApp, mail).

### 2. warden's side

`POST $WARDEN_URL/<resource>` (e.g. `$WARDEN_URL/say`) with the text as the body (`text/plain`, UTF-8).

- **Runs a fixed argv, never a shell:** `/usr/bin/say -v <voice> -r <rate> -f -`, the text on stdin. Voice and rate come only from the resources file, never from the request. Never `-o` (no files written), never `-a`/`--network-send`.
- **Cleans the text first:** control characters out, `say`'s embedded commands (`[[ … ]]`) out, cut to `max` characters at the last sentence end. A cut message ends with "The rest is on screen."
- **One voice at a time:** a new request stops the speech still running (newest wins, also across containers). No queue: an old answer is not worth hearing after a new one.
- **A slow-down:** at most one request per second per container; extra ones get `429`.
- `DELETE $WARDEN_URL/<resource>` stops the current speech ("be quiet" now).
- Answers `204` at once; speaking runs in the background, so nothing in the container waits for it.

### 3. The container's side

- **A Stop hook, only when the resource is there.** cbox adds it the way it adds the mail hooks: a settings file passed with `claude --settings`, written at session start (`_cbox_say_hooks_json`, next to `_cbox_mail_hooks_json`). Without the resource, the session has no hook.
- **`cbox-say`**, a small script cbox installs with the other helpers (`cbox-mail-watch` pattern): reads the hook's JSON (`transcript_path`) and picks the text as `speak` says; by default the turn's closing message: the assistant text after the last tool call (the whole reply when the turn had none). It turns the Markdown into plain sentences and posts the result. Async with a short timeout: a slow or absent warden never delays Claude.
- **Where `speak` comes from:** warden's session hands out `WARDEN_SAY=<resource>` and `WARDEN_SAY_SPEAK=<value>` (with the project's `.cbox` override) as container env, like `WARDEN_MAIL`. The container never reads the resources file.
- **Your own program (`speak = <path>`):** a path inside the container. `cbox-say` runs it with the hook's JSON on stdin; what it prints to stdout is read aloud, after the same Markdown-to-speech step and `max` cut. Empty output, a non-zero exit, or more than 5 seconds: nothing is spoken, and a missing or non-executable program gets one line in the session log, not on screen. It runs in the container, so it can only choose text: warden still decides how that text is spoken.
- **Markdown to speech:**

  | In the message | Spoken |
  |---|---|
  | Headings | as a sentence of their own |
  | List items, numbered steps | one sentence each, numbers kept ("1. Open …") |
  | Tables | one sentence per row, cells joined with commas; the separator row dropped |
  | Code blocks | skipped |
  | Inline code (paths, hashes, commands) | dropped, with a colon or brackets left empty by it |
  | Links | their text only |
  | Bold, italics, emoji, `✔`/`✘` | markers dropped, words kept |
  | The yes/no question at the end | spoken like any sentence |

- **Long messages:** a new turn's message cuts off the one still speaking, and "stop reading aloud" (`DELETE`) ends it at once, so a long message is never in the way.
- **Muting in a session:** while `/tmp/cbox-say-off` exists, `cbox-say` stays silent. A SessionStart hook (`cbox-say note`) tells Claude so; "stop reading aloud" makes Claude create the file, "read aloud again" removes it. It lasts until the container stops.
- **The hook never speaks tool output, thinking, or the messages between tool calls**: only the turn's closing message. What the terminal shows (e.g. Claude Code's `/focus` view) doesn't change it: the hook reads the transcript.

### 4. Where it shows

- `cbox doctor`: the resource, its voice check, and whether `say` exists (macOS only).
- `cbox warden list`: `say` like any other resource.
- Docs: a "Spoken replies" section in `docs/warden.md`, a line in `docs/voice-and-screenshots.md` pointing there.

## Security

- The only effect a container can cause is speech of at most `max` characters, at most once a second, cut off by the next. It cannot pick the program, the voice, a file or a network target.
- Text that a prompt injection put into a reply can be spoken. That is the accepted risk of the feature, and the reason safe mode doesn't get it.
- Embedded speech commands are removed so a reply can't change the volume or voice, or add long silences.

## Tests

- warden (unit, fake `say`): argv exactly as configured; stdin only; embedded commands, control characters and length cut; newest stops the running one; `429` past the rate; `DELETE` stops; safe containers get no route.
- `cbox-say` (unit): `speak = closing` takes only the closing message of a turn with several tool calls, the whole reply of a turn without any; `first` its first paragraph; `all` every message of the turn; a program's output is spoken, its empty output, error exit or timeout is not; a project's `.cbox` value wins over the resource's; each row of the Markdown table above; an empty reply, a reply that is only code (nothing spoken); the cut at `max` with its closing sentence; the mute file; warden absent (silent, exit 0, fast).
- Settings: the Stop hook is there only with the resource, and never in safe mode.
- Mac check: a closing message with a list and a table is spoken in full and sounds natural; the messages between tool calls are not; a second reply cuts off the first; "stop reading aloud" mutes; the Premium voice works; a session without the resource stays silent.

## Decided

- What is spoken: by default the turn's whole closing message (user, 2026-12-10), not its first sentences.
- Not hard-coded: `speak =` with `closing`, `first`, `all`, or the user's own program (user, 2026-12-10).
- Build starts in a new session.

## Open questions

- Later: opencode and Codex, if they get a hook after a reply.
