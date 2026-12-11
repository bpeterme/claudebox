# Voice mode and screenshots (macOS)

## macOS: Screenshot Script
[`macos/screenshot.sh`](../macos/screenshot.sh) captures an interactive screenshot (drag to select a region, same as ⇧⌘4) and saves it directly to the container's `~/share/` folder. It reads `~/.config/claudebox/cbox.env` automatically so no path configuration is needed. See [`macos/README.md`](../macos/README.md) for how to assign a keyboard shortcut via Automator, Hammerspoon, or Raycast.

## Spoken replies
Your Mac can read Claude's replies aloud with its built-in `say`: see [Spoken replies](warden.md#spoken-replies).

## Voice Mode
> [!NOTE]
> Voice mode is Claude Code only. It has no equivalent in opencode and is not activated for `cbox oc` sessions.

Claude Code's `/voice` command lets you dictate prompts using your microphone. A container has no microphone of its own, so cbox records on your Mac and hands the container the audio, and only while you dictate. Nothing to install: the recorder (`cbox-mic`) comes with claudebox.

### Setup (one time)

**1. Turn on voice input in your claudebox config:**

```bash
# ~/.config/claudebox/cbox.env
CBOX_AUDIO=1
```

**2. Allow the microphone:** run `cbox doctor`. The first time, macOS asks whether your terminal app may use the microphone: allow it. `cbox doctor` then shows "microphone works".

That's it. In a new `cbox` session, run `/voice` to dictate. While you dictate, a reply being read aloud stops (see [Spoken replies](warden.md#spoken-replies)).

### Requirements

- A Mac. Linux and WSL follow later.
- Claude.ai account (voice dictation is not available with a raw API key or third-party providers)
- Not in `cbox safe` mode
- One recording at a time: while one session dictates, another session's `/voice` gets no audio.
- On a [cbox account](accounts.md), the token stays on your Mac for dictation too: see "Voice input" under [Switching during a session](accounts.md#switching-during-a-session).

### Troubleshooting

Run `cbox doctor`. It records 0.2 seconds (nothing is kept) and shows the level it heard.

- **"microphone access is off for this terminal app":** System Settings → Privacy & Security → Microphone, turn on your terminal app, then start a new `cbox` session.
- **`/voice` hears nothing:** in the container, `cat /tmp/cbox-rec.log` shows why; on the Mac, the tunnel's log has a line for every recording: `$CBOX_DATA_DIR/.tunnel-<project>.log`.

### PulseAudio (until 2027-01-31)

Earlier claudebox versions used PulseAudio for voice input (`brew install pulseaudio`). Should the new way not work for you, `CBOX_AUDIO=pulse` keeps the old one for now; please report why. Otherwise, PulseAudio is no longer needed: `brew uninstall pulseaudio`.
