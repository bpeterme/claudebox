# claudebox

Runs AI coding agents ([Claude Code](https://github.com/anthropics/claude-code), and [opencode](https://github.com/opencode-ai/opencode) or Codex if you add them to the image) in a container that sees only your current project. Uses [Apple Container](https://github.com/apple/container) on macOS and Docker on Linux, including WSL2 on Windows.

Each project gets its own container, named after its folder. Two modes: **normal** for trusted work, and **safe** for code you don't trust (sandboxed, internet only to hosts you allow).

## Install

macOS (needs macOS 26 on Apple Silicon and [Apple Container](https://github.com/apple/container) 1.0.0+):

```bash
brew tap bpeterme/claudebox
brew install bpeterme/claudebox/claudebox
cbox rebuild      # builds the image once, about 5–10 minutes
```

Linux and WSL: see [docs/install.md](docs/install.md).

## Start

```bash
cd ~/my-project
cbox              # Claude Code in this project's container
cbox safe         # the same, sandboxed
cbox shell        # a zsh shell instead of the agent
cbox safe shell   # the words combine, in any order
cbox oc           # opencode instead of Claude Code (once it is in your image)
cbox doctor       # what is set up, and where
cbox help         # all commands
```

All commands: [docs/commands.md](docs/commands.md).

## What the agent can reach

| | Normal (`cbox`) | Safe (`cbox safe`) |
|---|---|---|
| Your project folder | read + write | read + write; secret files (`.env`, keys) read as empty |
| Other folders on your Mac | only cbox's share folder, plus the SSH folder and config you name in `cbox.env` | none |
| Internet | yes | only hosts you allow; the Mac asks for new ones |
| Your Claude settings, skills, hooks | read + write | read-only |
| [Your library](docs/configuration.md#your-library-instructions-for-every-agent) (`~/.config/claudebox/library`) | read-only | none |
| Transcripts of your other projects | read + write | hidden |
| Credentials (API keys, storage, SSH) | through [warden](docs/warden.md), never the secret itself | the same |
| `.git/config`, `.git/hooks` | read-only | read-only |

cbox asks before it shares a broad folder like `~` or `~/Documents` with a new container. Details: [docs/modes.md](docs/modes.md).

## Ask the agent

cbox copies these docs into every container (`/usr/share/doc/claudebox`) and tells Claude Code where they are. Ask it, e.g. "how do I let safe mode reach pypi.org?" or "give this project access to my S3 bucket". It answers from the docs and tells you which `cbox` command to run on your computer.

## Documentation

| Topic | |
|---|---|
| [Install](docs/install.md) | macOS, Linux, WSL |
| [Commands](docs/commands.md) | every `cbox` command |
| [Normal and safe mode](docs/modes.md) | sandbox, outbound traffic, hidden files, folder check, git safety |
| [Configuration](docs/configuration.md) | `cbox.env` settings, per-project `.cbox` |
| [Your library](docs/configuration.md#your-library-instructions-for-every-agent) | instructions for every agent and project, kept once |
| [Credentials (warden)](docs/warden.md) | APIs, storage, SSH, MCP servers, WhatsApp chats, agent mail, spoken replies |
| [Host MCP servers](docs/mcp.md) | Mac apps (Calendar, Reminders, …) in the container |
| [Several Claude accounts](docs/accounts.md) | switch subscriptions, pin one per project |
| [Codex as Claude's helper](docs/codex.md) | a second opinion from OpenAI's Codex, read-only |
| [The container image](docs/image.md) | what's inside, your own additions |
| [Voice and screenshots](docs/voice-and-screenshots.md) | `/voice` dictation, screenshots into the container (macOS) |
| [How it works](docs/how-it-works.md) | names, mounts, updates, sessions |

## Companion tools

- [claudedot](https://github.com/bpeterme/claudedot) (`cdot`) syncs your Claude config and project history across machines. cbox runs it at session start and end when it is installed. It syncs the folder containers use (`~/.config/claudebox/.claude`), unless `CDOT_CLAUDE_DIR` in `cdot.env` names another.
- [flux](https://github.com/bpeterme/flux) routes large files between git and Cloudflare R2. In a container, flux projects reach their storage through warden; the container never holds the R2 keys.

## License

MIT
