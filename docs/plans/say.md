# Plan: Claude reads its replies aloud (macOS `say`)

Status: plan, 2026-12-10. Not built.

## Goals

- **Hear the answer without looking.** After each reply, the Mac speaks its first one or two sentences with the built-in `say`: offline, no third-party speech service, the voices the user already has (including Premium and Enhanced ones).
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
max          = 300        # optional; characters per reply (default 300)
```

- No secret: `cbox warden secret` is not needed.
- `cbox warden test say` speaks a short test line and reports a voice that `say -v '?'` doesn't list, with the closest names. Siri voices don't work with `say`; the test says so.
- Not available in safe mode, like the other non-credential resources (WhatsApp, mail).

### 2. warden's side

`POST $WARDEN_URL/say` with the text as the body (`text/plain`, UTF-8).

- **Runs a fixed argv, never a shell:** `/usr/bin/say -v <voice> -r <rate> -f -`, the text on stdin. Voice and rate come only from the resources file, never from the request. Never `-o` (no files written), never `-a`/`--network-send`.
- **Cleans the text first:** control characters out, `say`'s embedded commands (`[[ … ]]`) out, cut to `max` characters at the last sentence or word end.
- **One voice at a time:** a new request stops the speech still running (newest wins, also across containers). No queue: an old answer is not worth hearing after a new one.
- **A slow-down:** at most one request per second per container; extra ones get `429`.
- `DELETE $WARDEN_URL/say` stops the current speech ("be quiet" now).
- Answers `204` at once; speaking runs in the background, so nothing in the container waits for it.

### 3. The container's side

- **A Stop hook, only when the resource is there.** cbox adds it the way it adds the mail hooks: a settings file passed with `claude --settings`, written at session start (`_cbox_say_hooks_json`, next to `_cbox_mail_hooks_json`). Without the resource, the session has no hook.
- **`cbox-say`**, a small script cbox installs with the other helpers (`cbox-mail-watch` pattern): reads the hook's JSON (`transcript_path`), takes the last assistant text, drops code blocks, inline code, tables, links (keeps their text), headings and list markers, keeps the first one or two sentences, and posts them. Async with a short timeout: a slow or absent warden never delays Claude.
- **Muting in a session:** while `/tmp/cbox-say-off` exists, `cbox-say` stays silent. The `note` hook tells Claude so; "stop reading aloud" makes Claude create the file, "read aloud again" removes it. It lasts until the container stops.
- **The hook never speaks tool output or thinking**: only the final text of the reply.

### 4. Where it shows

- `cbox doctor`: the resource, its voice check, and whether `say` exists (macOS only).
- `cbox warden list`: `say` like any other resource.
- Docs: a "Spoken replies" section in `docs/warden.md`, a line in `docs/voice-and-screenshots.md` pointing there.

## Security

- The only effect a container can cause is speech of at most `max` characters, at most once a second. It cannot pick the program, the voice, a file or a network target.
- Text that a prompt injection put into a reply can be spoken. That is the accepted risk of the feature, and the reason safe mode doesn't get it.
- Embedded speech commands are removed so a reply can't change the volume or voice, or add long silences.

## Tests

- warden (unit, fake `say`): argv exactly as configured; stdin only; embedded commands, control characters and length cut; newest stops the running one; `429` past the rate; `DELETE` stops; safe containers get no route.
- `cbox-say` (unit): transcripts with code blocks, tables, links, lists, an empty reply, a reply that is only code (nothing spoken); the mute file; warden absent (silent, exit 0, fast).
- Settings: the Stop hook is there only with the resource, and never in safe mode.
- Mac check: a reply is spoken; a second reply cuts off the first; "stop reading aloud" mutes; the Premium voice works; a session without the resource stays silent.

## Open questions

- Speak after every reply, or only after replies that end a task (no tool call pending)?
- Two or three sentences, or a fixed character count?
- Later: opencode and Codex, if they get a hook after a reply.
