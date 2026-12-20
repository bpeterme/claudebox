# Coding agents

One folder per agent that cbox can start besides Claude Code. Claude Code is
built into cbox.sh (its agent.conf and hooks, with the same keys and names as
below), so cbox works even without this folder. cbox reads every
`agents/<name>/` at start; the folder name is the agent's name (`cbox <name>`,
`CBOX_AGENT=<name>`).
Delete a folder to drop an agent; change one by editing only its folder. Its
tests are in `tests/unit.bats` (search for the agent's name).

## agent.conf

git-config format, like `.cbox`:

```ini
[agent]
	title        = opencode               # in messages and the help
	command      = opencode               # what cbox looks for in the image
	start        = opencode               # how a session starts it (default: command)
	package      = opencode-ai            # npm package, updated daily
	alias        = oc                     # optional short word: cbox oc
	egress       = opencode.ai models.dev # hosts safe mode allows for it
	modes        = normal safe            # where it may start (default: both)
	capabilities = mcp                    # see below
	home         = .config/opencode:config  # its folders, see below (one line each)
	home         = .local/share/opencode:data
	safe-share   = AGENTS.md skills       # safe mode: these of its first home, see below
	common       = .agents                # a folder several agents read, see below
	mac          = ~/.config/opencode     # its folders on the Mac (one line each)
	resume-id    = -s                     # cbox oc resume <id> → opencode -s <id>
	resume-last  = -c                     # cbox oc resume --last → opencode -c
	resume-hint  = /sessions in opencode  # where to pick when it has no list at start
	screen       = full                   # its view takes the alternate screen, see below
```

`cbox <agent> resume [<id>|--last]` is the same for every agent; these keys
translate it. `resume` holds the agent's words for a list to pick from (Codex:
`resume`, Claude Code: `--resume`), `resume-id` the words before a session's
id (default: `resume`'s). An agent without any of them gets an error that
names `cbox <agent> -- …` for its own words.

`home` is a path in the container's home folder that survives `cbox reset`:
cbox keeps it in `~/.config/claudebox/.<agent>` on the computer, or in the
subfolder named after the colon, shared by all normal containers. Claude
Code's own folder (`.claude`) is cbox's core, not a `home` line.

`screen = full` says the agent's view takes the terminal's alternate screen,
so the screen is empty when it ends: cbox then puts the prompt back at the
top, right below cbox's start output. Without it, the agent's last output
stays on the screen. For Claude Code, cbox reads `"tui": "fullscreen"` in its
settings.json instead.

`safe-share` lists entries of the agent's first `home` that safe mode gets:
a safe container has a folder of its own there
(`$CBOX_DATA_DIR/safe-<agent>/<container>`, where the agent keeps its records),
and cbox copies these entries into it at each session start. Name the user's
instructions, skills, settings; never sessions or logins. Without
`safe-share`, safe mode mounts none of the agent's folders.

`common` is a folder in the home folder that several agents read (e.g.
`.agents` for skills): `~/.config/claudebox/<name>`, mounted once however many
agents name it; read-only in safe mode.

`mac` names the folders the agent uses when installed on the Mac itself
(`~/` and `~/.config/` follow your settings). The Mac runs and follows what
is there, so whatever a container would see of them, directly or through a
symlink in cbox's folders, it sees read-only, with a note after its first
session.

Capabilities are what cbox asks instead of the agent's name:

| Capability | Meaning |
|---|---|
| `mcp` | uses the host's MCP servers (relay, warden) |
| `mail` | reports through warden mail |
| `voice` | voice input (the Mac's microphone through the tunnel) |
| `account` | saved accounts (`cbox account`, `--account`) |
| `helper` | works inside other agents' sessions (Codex for Claude): its `egress` hosts count in every session of a container whose image has it |

A name must not be `claude`, a cbox command or a start word (`safe`, `shell`, `reset`, …):
such a folder is ignored with a warning.

## hooks.sh

Optional. Bash functions named `_cbox_agent_<name>_<hook>`, sourced by cbox.
Each runs inside cbox's own functions and may change their variables:

| Hook | When | May change |
|---|---|---|
| `create <container> <mode>` | a container is created; for every agent its image has | `args` (the runtime's arguments) |
| `before <container> <mode>` | session start, early; for every agent | — |
| `prepare <container> <mode> <command>` | session start, early; non-zero ends the start | — |
| `start <container> <mode> <command>` | session start, after warden | `_run`, `_exec_args` |
| `ready <container>` | just before the session | — |
| `pull <container> <mode>` / `push <container> <mode>` | before/after a session, when cdot runs | — |
| `after <container> <mode>` | after a session; print what the user should do | — |
| `note <container>` | session start; print text for Claude's managed instructions | — |
| `doctor` | `cbox doctor` | — |

`prepare`, `start`, `ready`, `pull` and `push` run for the agent of the session
only; the others for every agent.
