# Voice mode and screenshots (macOS)

## macOS: Screenshot Script
[`macos/screenshot.sh`](../macos/screenshot.sh) captures an interactive screenshot (drag to select a region, same as ⇧⌘4) and saves it directly to the container's `~/share/` folder. It reads `~/.config/claudebox/cbox.env` automatically so no path configuration is needed. See [`macos/README.md`](../macos/README.md) for how to assign a keyboard shortcut via Automator, Hammerspoon, or Raycast.

## Spoken replies
Your Mac can read Claude's replies aloud with its built-in `say`: see [Spoken replies](warden.md#spoken-replies).

## Voice Mode
> [!NOTE]
> Voice mode is Claude Code only. It has no equivalent in opencode and is not activated for `cbox oc` sessions.

Claude Code's `/voice` command lets you dictate prompts using your microphone. Inside a container there is no direct audio device, so claudebox bridges your Mac's microphone through PulseAudio. The container reaches it through a private socket that only cbox relays — PulseAudio opens no network port.

### Setup (one time)

**1. Install PulseAudio on your Mac:**

```bash
brew install pulseaudio
```

**2. Enable audio in your claudebox config:**

```bash
# ~/.config/claudebox/cbox.env
CBOX_AUDIO=1
```

**3. Rebuild the container image** to include the SoX PulseAudio backend:

```bash
cbox rebuild
```

That's it. claudebox starts PulseAudio with the first `cbox` session and stops it when the last one closes (only if it started it). Inside the container, run `/voice` to activate dictation.

Older claudebox versions opened PulseAudio on TCP port 4713 for every private network. claudebox now removes that line from `~/.config/pulse/default.pa` and closes a listener that is still open.

### Requirements

- Claude.ai account (voice dictation is not available with a raw API key or third-party providers)
- macOS with Apple Container or Docker Desktop; not available in `cbox safe` mode

### Troubleshooting

Run `cbox doctor` to check PulseAudio status. If voice fails inside the container:

```bash
# Test PulseAudio connectivity from inside the container
pactl info
```

If `pactl` cannot connect, check on the host that PulseAudio runs (`pulseaudio --check`) and look at the tunnel's log: `$CBOX_DATA_DIR/.tunnel-<project>.log`.
