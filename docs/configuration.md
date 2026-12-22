# Configuration

## cbox's folder

Everything cbox keeps for you is in `~/.config/claudebox/` (`$XDG_CONFIG_HOME/claudebox/` if that is set). The folders are fixed; each one is a folder of its own rather than your Mac's, because your Mac runs hooks and commands from the real ones (`~/.claude/settings.json`, `~/.config`), so cbox refuses those.

| On your computer | In the container | What |
|---|---|---|
| `cbox.env`, `mcp.json` | — | Your settings and [host MCP servers](mcp.md) (never visible to containers) |
| `library/` | `~/.config/claudebox/library` | [Your library](#your-library-instructions-for-every-agent): instructions for every agent and project, read-only (normal mode; safe sessions do not get it) |
| `image/dockerfile` | — | Your additions to the image ([The container image](image.md#your-own-additions-to-the-image)); a link to your dotfiles copy works |
| `.claude/` | `~/.claude` | Claude Code: settings, login, transcripts. Read-write; read-only in safe mode, except the login. On first use cbox copies your settings, `CLAUDE.md`, keybindings, agents, commands, skills and output styles from your Mac's `~/.claude` (copies, not links); log in once inside the container |
| `.config/` | `~/.config` | The container's own `~/.config` (normal mode, read-write), for other tools. `CBOX_SHARE_CONFIG` shares folders of your real `~/.config` read-only instead |
| `.opencode/config/`, `.opencode/data/` | `~/.config/opencode`, `~/.local/share/opencode` | opencode's config, and its login and sessions (if your image has opencode; normal mode; safe mode gets a copy of its config, see [Safe mode](modes.md#safe-mode-cbox-safe-cbox-oc-safe)) |
| `.codex/` | `~/.codex` | Codex's login, `config.toml` and sessions (if your image has Codex; normal mode; safe mode gets the login and a copy of its config) |
| `.agents/` | `~/.agents` | Skills for Codex and opencode (`.agents/skills/<name>/SKILL.md`; if your image has one of them). Read-only in safe mode. Claude Code does not read it: its skills are in `.claude/skills` |

All containers share these folders, so one login covers every project and survives `cbox reset`. They hold logins: if you keep `~/.config/claudebox` in a dotfiles repository, link only `cbox.env` (and `mcp.json`), not the whole folder. Symlinks in them, up to one folder deep, work: cbox mounts each target at its own path, writable in normal mode, e.g. `.opencode/config/opencode.jsonc` → a file in your dotfiles. An agent saves its config by replacing the file, which needs its folder: a file linked from an agent's folder (e.g. `.codex/config.toml`) brings its dotfiles folder along when that folder holds nothing else, so keep it in a folder of its own. Otherwise only the file is mounted, the agent can't save it (trusting a folder, changing the model), and cbox says so after the session. Each agent's folders come from its `agent.conf` (`home`). Changes take effect when a container is created.

Each agent reads its skills from its own folder, so using only one agent needs nothing new. To share one skills folder between agents, link their folders to it in your dotfiles, e.g. `.claude/skills` and `.agents/skills` → `dotfiles/skills`. Keep the agents' own entries out of your dotfiles' git: Codex writes `.system/` there, Claude Code `synced/`.

### Your library: instructions for every agent

Instructions you want in more than one project, whichever agent works there, go into your library, `~/.config/claudebox/library/`: one file per topic (the folder may be a link to one in your dotfiles). Every normal container sees it read-only at the same path, so a project names a file the same way for its sessions in cbox and for agents on your Mac. In the project's `AGENTS.md`:

```markdown
Read and follow @~/.config/claudebox/library/<file>.md
```

For Claude Code, add a `CLAUDE.md` with the line `@AGENTS.md`: Claude imports `AGENTS.md` and, through the `@`, the file it names. Other agents (Codex, opencode) read `AGENTS.md` themselves and open the file when they follow the line, which is likely but not certain: put rules that must always hold into `AGENTS.md` itself.

- Claude in a container knows the library: "check … in the library" means this folder to it, and "global instructions" your `~/.claude/CLAUDE.md`. For Claude on your Mac, add a line saying so to your own `CLAUDE.md`.
- No container can change it, so nothing in a container can rewrite what your Mac's agents follow.
- Safe sessions do not get it: a project that names a file finds nothing there in safe mode.
- Links inside the folder to other places are not followed: keep real files in it.
- A container sees the folder from its creation: run `cbox reset` once in projects created before you made it.

**Run your coding agents in claudebox.** These folders are separate from any agent installed on your Mac itself, on purpose: your Mac runs and follows what is in its own `~/.claude`, `~/.codex` and `~/.config/opencode` (hooks, MCP commands, instructions), so a container must never write there. A link from cbox's folders into those folders, or to a file they link to as well (e.g. a shared dotfiles file), still works, but read-only in containers; after the container's first session cbox lists what it made read-only. We strongly advise against such links: keep the files claudebox uses separate.

Generated data lives in `CBOX_DATA_DIR` (`~/.local/share/claudebox`): logs, the Playwright browser cache (`ms-playwright`, mounted as `/opt/ms-playwright`, read-only in safe mode), the download cache of the agents' daily update (`npm-cache`, mounted as `/opt/npm-cache`, read-only in safe mode; only the last two days are kept; `npm-cache/.cbox/ready` lists the versions downloaded last; `update.lock` lets one session update at a time), and warden's resources, approvals and tokens (`warden`, never visible to containers). The share folder is `~/.cache/claudebox/share` (`~/share` in containers), emptied when the last session on this computer closes.

`CBOX_CLAUDE_DIR`, `CBOX_HOST_CONFIG_DIR`, `CBOX_SHARE_DIR`, `CBOX_PLAYWRIGHT_DIR`, `CBOX_MCP_CONFIG`, `CBOX_WARDEN_DIR` and `CBOX_BUILD_DIR` used to move these. A `cbox.env` that still sets one works for now and gets a note after each session saying what to move.

## Settings for all projects (`cbox.env`)

Create `~/.config/claudebox/cbox.env` to override defaults. See [`cbox.env.example`](../cbox.env.example) for all options. If `$XDG_CONFIG_HOME` is set, the file goes in `$XDG_CONFIG_HOME/claudebox/cbox.env` instead.

| Variable | Default | Description |
|----------|---------|-------------|
| `CBOX_AGENT` | `claude` | Agent a session starts: `claude` (Claude Code), `opencode` (or `oc`) or `codex`, if it is in your image ([more coding agents](image.md#your-own-additions-to-the-image)). Not in the container, not allowed in the mode (Codex in safe mode), or unknown: the start stops and says how to fix it. Per session: `cbox oc`, `cbox codex` |
| `CBOX_IMAGE` | `claudebox` | Docker image name |
| `CBOX_LABEL` | `cbox.project=true` | Label applied to all cbox containers |
| `CBOX_KEEPALIVE_SECONDS` | `600` | Seconds the container stays running after a session started with `--keep` |
| `CBOX_DATA_DIR` | `~/.local/share/claudebox` | Per-project container config files (`.claude-<name>.json`) and logs; `cbox doctor` shows the folder in use |
| `CBOX_SHARE_CONFIG` | *(unset)* | Folders of your real `~/.config` to share **read-only** into the container's `~/.config`, e.g. `"opencode nvim"`. Code in the container can read them, so leave out folders holding tokens (`gh`, `gcloud`). `claudebox` is never shared. Applies to newly created containers: `cbox reset` |
| `CBOX_SSH_DIR` | *(unset)* | SSH dir to mount as `~/.ssh` in container (normal mode, **read-only**); unset = no SSH mount. With a warden ssh resource, only `config`, `known_hosts` and `*.pub` are mounted |
| `CBOX_ZSHRC` | *(unset)* | `.zshrc` to source as `~/.zshrc.global` inside the container (**read-only**); unset = none. The container also sources `~/.zshrc.local`, but that file lives in the container only: `cbox reset` (a new container) removes it, so use it for temporary tweaks |
| `CBOX_UPDATE_TIMEOUT` | `20` | Seconds a safe session's start waits for the agents' update download; slower, it starts without the update and tries again next time. `0` = no limit. Normal sessions download in the background and never wait |
| `CBOX_VERBOSE` | `0` | `1` shows all output: updates, sync messages, MCP relay status (per session: `cbox -v`) |
| `CBOX_AWAKE` | `0` | Keep this computer awake while a session runs: `1` = always, `ac` = only on mains power (a laptop on battery sleeps as usual), `0` = never (per session: `cbox --awake`, `cbox --no-awake`; `cbox -v` says when it is on). macOS uses `caffeinate`, Linux `systemd-inhibit`; Linux checks the power source when the session starts, so unplugging later keeps it awake until the session ends. No effect on WSL: Windows decides. A machine setting, not a project one, so it lives here and not in `.cbox`. One `cbox.env` shared by several machines (dotfiles): `ac` suits them all, since a desktop is always on mains power |
| `CBOX_AUDIO` | *(unset)* | Set to `1` for Claude Code's voice input (`/voice`, Mac only); `pulse` keeps the PulseAudio way until 2027-01-31 |
| `CBOX_WARDEN_PORT` | `47100` | Port of the warden broker, bound only to the container-facing host address |
| `CBOX_SESSION_ENV` | cmux, iTerm2, Terminal, kitty, WezTerm, tmux variables | Names of terminal variables a session passes to the host MCP servers it calls (see [Host MCP Servers](mcp.md)); empty passes none |
| `CBOX_MEMORY` | `4g` | Memory of each container (both modes); a project's `.cbox` can set its own (`[container] memory = 8g`). Applies to newly created containers: `cbox reset` |
| `CBOX_WORKTREE_PROMPT` | `on` | `off`: a second Claude session in a project does not ask whether it gets a worktree of its own (see [How it works](how-it-works.md)) |
| `CBOX_EGRESS_ALLOW` | *(unset)* | Hosts a safe container may reach besides the defaults, e.g. `"openrouter.ai *.example.com host:8443"` (see [Outbound traffic in safe mode](modes.md#outbound-traffic-in-safe-mode)). Applies from the next session |
| `CBOX_EGRESS_PROMPT` | `on` | `off`: a safe container's request for a host not on the allow list fails right away instead of asking on the Mac. Applies from the next session |
| `CBOX_MASK` | *(safe mode: secret files)* | Files and folders in the project the container sees empty (see [Hidden secret files](modes.md#hidden-secret-files)). Unset: the default list in safe mode, nothing in normal mode; once set, it applies to both modes; `""` = nothing. Applies to newly created containers: `cbox reset` |
| `CBOX_FOLDER_ASK` | *(unset)* | Folders cbox asks about before it creates a container in them, besides `/`, `~`, its parents, `~/Documents` and the others in [Folder check](modes.md#folder-check-both-modes). Space-separated; `~` and `*` work |
| `CBOX_FOLDER_ALLOW` | *(unset: no limit)* | Folders your projects live in. When set, a new container in a folder not below one of them asks first (see [Folder check](modes.md#folder-check-both-modes)) |
| `CBOX_PROTECT_GIT` | `1` | Mount the project's `.git/config` and `.git/hooks` read-only (see [Git safety](modes.md#git-safety-both-modes)); `0` = writable. Applies to newly created containers: `cbox reset` |
| `CBOX_WARDEN_HOST` | Apple: the default network's gateway (usually `192.168.64.1`) / `docker0` IP (WSL without it: `eth0`) | Host address containers reach the broker on |
| `CBOX_KEYCHAIN` | *(unset: the default keychain)* | macOS keychain for warden's secrets, a name in `~/Library/Keychains` or a path. `cbox warden secret set` writes there; warden looks there first, then in the keychain search list, so items stored elsewhere are still found |
| `CBOX_WARDEN_SECRET_CMD` | *(unset)* | Instead of the Keychain or keyring: command that prints the secret for an item name |

> [!WARNING]
> **Do not place `~/.config/claudebox` or your project directories on iCloud Drive, Dropbox Smart Sync, Google Drive Stream, or any on-demand cloud storage.** These services evict file contents to stubs when not recently accessed. A container mounting an evicted path will fail to read files that appear to exist on disk — a subtle failure that is hard to diagnose.
>
> **Do not use continuous sync tools (Syncthing, rsync daemons, etc.) on `~/.config/claudebox/.claude`.** They can write into the directory while Claude is actively appending to a conversation file, risking corruption or lost writes. If you need to sync it across machines, use [claudedot](https://github.com/bpeterme/claudedot) — it only touches the directory at explicit session boundaries.

## Project settings (`.cbox`)

A project's claudebox settings live in one file, `.cbox`, in the project folder (tracked in git). It has two kinds of sections, so you can tell them apart at a glance:

```ini
# .cbox
[container]                  # applied when the container is created (cbox reset)
	ports  = 47821 3000
	memory = 8g
	on-start = scripts/resume.sh

[warden "storage"]           # a resource this project asks warden for
	prefix = my-project      # (you approve it once; again after a change here)

[warden "team"]
```

The format is git's config format, so tools can write it too, e.g. `git config -f .cbox container.memory 8g`. Comments start with `#` or `;`. The container can edit `.cbox`, but nothing in it takes effect without you: container settings apply at `cbox reset`, warden resources after your approval (see [Credentials](warden.md)).

**Ports** (`[container] ports`): a web server in the container can be opened on your host at `http://localhost:<port>`, at the same address every session.

- **localhost only:** each port is published on the host's `127.0.0.1`, never to your network. `localhost` also counts as a secure origin, so browser features that need HTTPS (e.g. `crypto.subtle`) work over plain http.
- **Listen on `0.0.0.0`:** the server inside must listen on all addresses (`0.0.0.0`), not only on the container's `127.0.0.1`.
- **Set at creation:** a runtime publishes ports when it creates a container. After you change `.cbox`, cbox says so at the next start; apply it with `cbox reset`.
- **Normal mode only:** safe containers publish no ports.
- Ports 1024–65535; a port another program on the host already uses cannot be published.

**Memory** (`[container] memory`): more memory than `CBOX_MEMORY` for this project's container (both modes), e.g. for several agents in one container; each Claude session needs about 400 MB. 1g to 64g, or `m` for megabytes. Like ports, it is set when the container is created: after a change, cbox says so at the next start; apply it with `cbox reset`. A session start also warns when the container has less than 600 MB free.

**Sizing for many agents:** count about 400 MB per Claude session or headless `claude -p` agent, plus what their jobs use (a numpy or build job can take several GB). Leave about 1 GB for the rest. Example: 10 agents with small jobs fit in `memory = 8g`; 20 agents that each start numpy jobs need more, or fewer at a time.

- **Start agents by free memory**, not by a fixed number: read `CBOX_MEMORY_MB` (below) and `MemAvailable` in `/proc/meminfo` before starting the next one.
- **Cap each job:** `ulimit -v` in the job's shell (not for Node programs such as Claude Code itself, nor for browsers), or Python's `resource.setrlimit`, ends a job that grows too big with an error, instead of filling the container.
- **When memory runs low anyway**, `earlyoom` in the container stops the biggest job while 10% is still free: browsers first, then the biggest, an agent only after the rest, the container's own processes never. Without it the container could hang for hours instead of ending a job. On Docker it watches Docker's VM (or the host), so a container's own memory limit stays with the kernel, which also ends a session or one of its jobs first (cbox marks them so, `oom_score_adj` 500). The memory log below shows what happened.

**Inside the container**, projects that start many agents or jobs can size themselves by two variables, since `/proc/meminfo` and `nproc` may show the whole VM rather than the container's limits:

- `CBOX_MEMORY_MB`: the container's memory in MB (e.g. `8192`)
- `CBOX_CPUS`: its CPUs (safe mode 2; Apple's runtime 4; Docker all of its VM's)

**Memory log:** from its start, every container writes one line a minute to `~/.local/state/cbox/memory.log`: free memory, use and limit, swap, the kernel's out-of-memory kills so far, and the 5 programs using the most memory. A line with `OOM:` marks a kill, by the kernel or by earlyoom (which says what it stopped). Each line goes straight to disk, so after a crash the last minute is still there; ask the agent to read it. At 2.5 MB it moves to `memory.log.1` (at most 5 MB, about three weeks). It lives on the container's own disk: `cbox reset` deletes it.

Both reach a container when it is created: `cbox reset`.

**On start** (`[container] on-start`): a script in the project that runs in the background whenever cbox starts the container: when it is created, or started again after it stopped or its VM crashed. Not when you join a running container. Use it to resume a project's own background jobs.

- **You allow it, and again after every change:** the first time, cbox asks on your terminal; again when the setting points to another script, or when the script's content changed since your yes (cbox then says so and where to look). The container and a cloned repo can both write `.cbox` and the script, so nothing runs without your yes to exactly that content. Taking the line out of `.cbox` also takes back your yes: put it back and cbox asks again.
- **How it runs:** in the project folder, as the agent's user, with the session's environment; it keeps running after the session's start. Its output goes to `~/.local/state/cbox/on-start.log` in the container.
- **Only when cbox starts:** after a crash, nothing runs until you start `cbox` in the project again. The container stops when its last session ends (unless `cbox --keep`), and the script with it.
- The script must be executable (`chmod +x`); cbox says so if it isn't.

<!-- Compat, remove after 2026-12-31 (with cmd_upgrade_project) -->
**Older layouts:** projects with a `.warden` file, or a `.cbox` without `[container]`, are offered a one-time update at the next `cbox` start. It moves everything into the new `.cbox` and keeps an existing warden approval; commit the result.
