# Plan: voice input without PulseAudio

Status: planned 2026-12-11; phase 1 (Mac) built 2026-12-11 on dev, not Mac-verified. User docs today: [Voice Mode](../voice-and-screenshots.md#voice-mode).

## Goals

- **Nothing to install for voice input.** Today `/voice` needs `brew install pulseaudio` on the Mac and a PulseAudio daemon that cbox starts and stops. After this plan, the Mac records with its own audio framework and Linux with the sound server it already runs.
- **The container gets the microphone, nothing more.** Today the container talks to a whole sound server through the tunnel. After this plan it gets one thing: mic audio, while it records. warden decides when the mic is open, like it decides everything else a container gets.
- **Same switch as today.** `CBOX_AUDIO=1` in `cbox.env` stays the only setting. Users change nothing; PulseAudio just stops being used.
- **Linux and WSL get voice input,** which is Mac-only today.

Not in this plan: opencode and Codex (no voice input there), safe mode (stays without voice, like today), voice output (that is [say.md](say.md), unchanged).

## How Claude Code records

Claude Code (Linux build, checked on 2026-12-11) tries three recorders in order:

1. Its native audio module, only if `/proc/asound/cards` lists a sound card. A container has none, so this is skipped.
2. `arecord`, if installed and a 150 ms probe works. The image has no `arecord`.
3. `rec` (SoX): `rec -q --buffer 1024 -t raw -r 16000 -e signed -b 16 -c 1 - [silence 1 0.1 3% 1 2.0 3%]`. It reads raw audio from stdout and stops when `rec` exits or when it sends `SIGTERM`.

So the container needs a `rec` that writes 16 kHz, mono, signed 16-bit raw audio to stdout. Where the audio comes from does not matter to Claude Code.

These options are not documented and can change with any Claude Code update. The fake `rec` accepts exactly this set (with or without the `silence` part) and refuses anything else with one clear line: "Voice input: Claude Code records differently since its last update; update claudebox." Never guess, never send garbage audio.

## Design

### 1. In the container: `cbox-rec` as `rec`

- cbox installs `cbox-rec` with the other helpers and links it as `rec` ahead of SoX in `PATH`, only in sessions with voice input. The SoX package leaves the image once PulseAudio is gone (it was only there for its PulseAudio backend).
- `cbox-rec` checks its arguments (see above), opens the tunnel channel `mic`, and copies the audio to stdout.
- **Silence:** when Claude Code passes the `silence` part, `cbox-rec` applies it itself: start once the level goes above 3% for 0.1 s, end after 2.0 s below 3%. A small RMS check on 16-bit samples; no SoX needed.
- `SIGTERM` or a closed stdout ends the channel, which stops the recording on the host at once.

### 2. The tunnel: channel `mic` instead of `pulse`

- One new channel in the existing tunnel (`cbox-tunnel serve`, one `container exec -i`, connections multiplexed). The host decides per connection, like for `ssh` and `egress`: no grant, closed at once.
- Grant: sessions started with `CBOX_AUDIO` set, not in safe mode, with an agent that can do voice (`_cbox_agent_can … voice`). Same rule as today's PulseAudio grant.
- One recording at a time per Mac: a second `mic` connection while one runs is refused, so two containers can't both listen.
- The `pulse` channel, `PULSE_SERVER`, the `default.pa` cleanup and the PulseAudio start and stop code go away in phase 3.

### 3. On the Mac: `cbox-mic`, a small Swift helper

- About 100 lines: `AVAudioEngine` input tap, converted to 16 kHz mono signed 16-bit, written raw to stdout. Ends on `SIGTERM` or when stdout closes.
- warden runs it with a fixed argv, no shell, no options from the container, like `say`. A fake helper for tests via `CBOX_MIC_CMD` (like `CBOX_SAY_CMD`).
- Built from source by the Homebrew formula with `swiftc` (Homebrew already requires Xcode's command line tools). No prebuilt binary, so no signing or notarization step.
- **Microphone permission:** macOS asks once for the app warden runs under; today that is the terminal app, the same as with PulseAudio. To check in phase 1: who macOS names in the prompt when warden runs detached.

### 4. On Linux and WSL: the system's own recorder

- warden runs `pw-record --rate 16000 --channels 1 --format s16 -` (PipeWire) or, if that is missing, `parec --rate=16000 --channels=1 --format=s16le --raw` (PulseAudio or WSLg). Both ship with the sound server; nothing to install.
- Neither found: one line at session start: "Voice input needs PipeWire or PulseAudio on this computer."
- Until phase 2 is done, `CBOX_AUDIO` on Linux says "Voice input is Mac-only for now" instead of starting PulseAudio. Today's code runs the Mac steps there: it suggests `brew install pulseaudio` and starts a second sound server next to PipeWire.

### 5. Spoken replies stop when you dictate

Today warden watches PulseAudio with `pactl` for a new recording. After this plan, warden opens the mic itself: a new `mic` connection stops the current speech directly. `PACTL_BIN` and `CBOX_PACTL_CMD` go away in phase 3.

### 6. `cbox doctor`

- Mac: checks that `cbox-mic` is there and runs (a 0.2 s test recording, level shown, no audio kept).
- Linux: names the recorder it found (`pw-record` or `parec`) or says none was found.
- Still installed `pulseaudio` after phase 3: one line, "PulseAudio is no longer needed: brew uninstall pulseaudio". Printed at session end, not at start.

## Phases

1. **Mac** (about 1 day): `cbox-mic`, channel `mic`, `cbox-rec`, speech stop, doctor, formula. PulseAudio stays as a fallback with `CBOX_AUDIO=pulse` for one release. Dev branch test on the Mac: dictation, hold-to-talk and silence stop, mic permission prompt, speech stops when dictating.
2. **Linux and WSL** (about half a day): `pw-record` / `parec` in warden. Tested on CI (fake recorder), the Ubuntu VM and WSL2.
3. **Remove PulseAudio** (after 2027-01-31, like the other compat code): `pulse` channel, `CBOX_AUDIO=pulse`, PulseAudio start/stop, `default.pa` cleanup, `pactl`, SoX in the image. Docs: [Voice Mode](../voice-and-screenshots.md#voice-mode) loses its setup steps.

## Phase 1 as built

- **Grant:** one file per session, `$CBOX_DATA_DIR/.tunnel-<name>.mic-<cbox pid>`; the tunnel serves `mic` while one of them belongs to a live cbox process, so a crashed session grants nothing.
- **One recording per Mac:** the tunnel holds a lock (`<warden dir>/mic.lock`) while it records. warden's speech checks that lock every 0.2 s while it reads: a held lock stops the reading, also one that was held before the reading started (it would end up in the recording).
- **Claude Code's check before `/voice`:** it runs `sox --version` and `rec --version` and needs exit 0 from both (else "SoX couldn't open" a microphone). `cbox-rec` answers `--version`. Phase 3 removes SoX from the image: a `sox` that answers `--version` has to stay.
- **`rec` stays in the container** (`~/.local/bin/rec` → `cbox-rec`) after the session. A session on PulseAudio (`PULSE_SERVER` set) runs SoX's `/usr/bin/rec` through it; one without a grant gets no audio and a line in `/tmp/cbox-rec.log` (Claude Code ignores `rec`'s stderr).
- **Clones:** without Homebrew's `libexec/cbox-mic`, cbox builds it once into `$CBOX_DATA_DIR` with `swiftc`. CI builds it on the macOS runner.

## Tests

- `cbox-rec`: accepted and refused argument sets, silence start and end on recorded sample files, `SIGTERM` ends the channel.
- Tunnel: `mic` refused without a grant, refused in safe mode, refused while another recording runs.
- warden: fake helper via `CBOX_MIC_CMD`; a new recording stops a running fake `say`.
- Linux: recorder choice (`pw-record`, then `parec`, then the "needs" line).

## Open questions

- **Unused forwarded-audio fields.** Claude Code 2.1.337 declares a port and token file under `~/.cache/coder-audio` and two empty fields for a forwarded audio socket; nothing in that build uses them. Purpose unknown (maybe Coder). Check again before phase 3: if a documented way to feed audio in appears, `cbox-rec` could become a bridge to it.
- **Permission when detached.** Which app macOS names in the mic prompt when warden runs without a terminal (phase 1 check).
