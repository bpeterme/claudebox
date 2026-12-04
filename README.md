# claudebox

A shell utility that runs AI coding agents ([Claude Code](https://github.com/anthropics/claude-code) or [opencode](https://github.com/opencode-ai/opencode)) inside an isolated container, scoped to your current project directory. Uses [Apple Container](https://github.com/apple/container) on macOS and Docker on Linux, including WSL2 on Windows.

Each project gets its own container, named after the directory. Two modes are available: **normal** (full access to your config and SSH keys) and **safe** (sandboxed with dropped capabilities, memory/CPU limits, and internet access only to hosts you allow).

## Prerequisites

- **macOS:** [Apple Container](https://github.com/apple/container) 1.0.0+ — requires macOS 26 and Apple Silicon (`cbox doctor` tells you when newer releases fix security issues)
- **Linux (incl. WSL2):** Docker — see [Linux and WSL](#linux-and-wsl)

### Linux and WSL

claudebox uses Docker on Linux. On WSL2 that is either Docker Engine installed in
the distro (behaves like any Linux) or Docker Desktop with WSL integration.

warden keeps secrets in the desktop keyring through `secret-tool`, as flux does:

```bash
sudo apt install libsecret-tools        # Fedora: sudo dnf install libsecret
```

WSL2 and servers usually run no keyring; start one per session first:

```bash
sudo apt install gnome-keyring dbus-x11
[ -n "$DBUS_SESSION_BUS_ADDRESS" ] || eval "$(dbus-launch --sh-syntax)"
read -rsp "Keyring password: " pw; echo   # the first unlock creates the keyring with it
printf '%s' "$pw" | gnome-keyring-daemon --unlock --components=secrets >/dev/null; unset pw
```

Docker Desktop: turn on Settings → Resources → WSL integration for your distro,
and add yourself to the `docker` group (`sudo usermod -aG docker $USER`, then
`wsl --shutdown`). `cbox` says which of these is missing.

The warden broker listens on the Docker bridge address (`docker0`). Docker
Desktop on WSL has none inside the distro; there `cbox` uses the distro's `eth0`
address, which Docker Desktop's containers reach (WSL 2 distros share one
network). Set `CBOX_WARDEN_HOST` to choose another address.

Mac-only features (iMCP and other host MCP servers that need macOS apps,
WhatsApp chats) are not available on Linux.

## Installation

### Homebrew (macOS)

```bash
brew tap bpeterme/claudebox
brew install bpeterme/claudebox/claudebox
cbox --help
```

### Manual (Linux, WSL — or macOS)

Homebrew on Linux is untested; use a clone:

```bash
git clone https://github.com/bpeterme/claudebox.git ~/.local/share/claudebox-src
mkdir -p ~/.local/bin && ln -s ~/.local/share/claudebox-src/cbox.sh ~/.local/bin/cbox
# update later: git -C ~/.local/share/claudebox-src pull
```

The link puts `cbox` on your `PATH`, where scripts find it. If your shell says
`cbox: command not found`, add `export PATH="$HOME/.local/bin:$PATH"` to your
`~/.zshrc` or `~/.bashrc`.

For tab completion, also add to your `~/.zshrc` or `~/.bashrc`:

```bash
source ~/.local/share/claudebox-src/cbox.sh
```

Then:

```bash
cbox --help
```

## Quick Start

The image is built once before the first session: on Linux the first `cbox`
does it (about 5–10 minutes); on macOS run `cbox rebuild` once.

```bash
cd ~/my-project
cbox           # start Claude Code in a container for this project
cbox safe      # same, but sandboxed
cbox shell     # open a zsh shell instead of Claude Code
cbox oc        # use opencode instead of Claude Code
cbox oc safe   # opencode in safe mode
```

## Commands

| Command | Description |
|---------|-------------|
| `cbox` | Start or enter normal container (Claude Code) |
| `cbox safe` | Start or enter sandboxed container |
| `cbox shell` | Open a zsh shell in the container, in whatever mode it has (a new one is normal) |
| `cbox keepalive` | Run agent; keep container alive for 10 min after exit |
| `cbox oc [...]` | Same as above but use opencode (e.g. `cbox oc safe`, `cbox oc shell`) |

**Container management**

| Command | Description |
|---------|-------------|
| `cbox stop` | Stop the current project's container |
| `cbox reset [<name>]` | Remove the current project's container (or a named container); asks first while it is open in another terminal |
| `cbox rebuild` | Rebuild the container image; also remove the old images earlier rebuilds left behind (Docker: only cbox's; Apple's runtime: every image without a name) |
| `cbox list` | List all cbox containers |
| `cbox prune` | Remove all stopped cbox containers; on macOS also reclaim unused disk space in running ones, and old images no container uses any more, as `cbox rebuild` does |

**Maintenance**

| Command | Description |
|---------|-------------|
| `cbox update` | Force-update the active agent inside a running container |
| `cbox doctor` | Run environment diagnostics: where your settings, data and logs are, companion tool status and, on macOS, whether Apple container is up to date |
| `cbox mcp` | Show host MCP servers and relay status |
| `cbox mcp import` | Import MCP servers from Claude Desktop / Claude Code on the host |
| `cbox account` | List saved Claude accounts; `add <name>`, `use <name>`, `remove <name>` (see [Several Claude accounts](#several-claude-accounts)) |
| `cbox warden` | List credential resources (APIs, storage, ssh keys, MCP servers, WhatsApp chats, mail groups) and what this project gets (see [Credentials (warden)](#credentials-warden)) |
| `cbox warden edit` | Define resources the container may use |
| `cbox warden secret set <resource>` | Store a resource's secret in the macOS Keychain (Linux: keyring) |
| `cbox warden approve` | Approve what this project's `.cbox` asks warden for |
| `cbox warden test <resource>` | Check a resource from the host |
| `cbox warden whatsapp pick <resource>` | Choose the WhatsApp chats Claude may read (read-only) |
| `cbox warden mail [show <thread>\|-f]` | Read what agents sent each other; `resume <thread>` lets a paused thread go on (see [Agent mail](#agent-mail)) |
| `cbox warden log` | Show recent broker requests |
| `cbox version` | Show version |

## Container Modes

### Normal mode (`cbox`)
- Mounts your Claude config and optionally SSH keys and dotfiles
- Intended for trusted development work

### Safe mode (`cbox safe`, `cbox oc safe`)
- All Linux capabilities dropped (`--cap-drop=ALL`)
- No privilege escalation: `sudo` cannot switch to root without capabilities (Docker also sets `--security-opt no-new-privileges`)
- 4 GB memory limit, 2 CPU cores, 512 max processes
- Agent config read-only, except the login: safe and normal containers share one login, and a refresh in either keeps it valid for both. Each safe container has its own `~/.claude` (in `$CBOX_DATA_DIR/safe-claude/<name>`) whose entries link to the shared folder; its `.credentials.json` is the shared file itself (a hard link). A safe container can therefore change the shared login, but not your settings, hooks or skills. Claude Code's own records (transcripts for `/resume`, file history, prompt history) stay in the safe container's folder
- Your other sessions' records are hidden: a safe container cannot read the transcripts, prompt history or file history of your other projects, nor of normal sessions in its own. It sees its own project's memory, read-only, so a safe session cannot leave notes for normal ones; other projects' memory is hidden too. Apple's runtime needs container 1.2.1 or newer for this; safe containers created by an older cbox say so at session start, `cbox reset` recreates them
- Claude Code's telemetry and error reports are off (`CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1`)
- Internet access only to allowed hosts (see below)
- Secret files in the project read as empty (see below)
- A project has one container, safe or normal. `cbox safe` with a stopped normal one (or `cbox` with a stopped safe one) asks whether to replace it; the default is no. Project files and conversations stay; tools installed inside the container are lost. A container still in use is never replaced: close its sessions, then `cbox reset`

#### Outbound traffic in safe mode

A safe container has no network of its own: Docker gives it none, and Apple's runtime puts it on a host-only network (`cbox-safe`). Its only way out is a proxy on your Mac, reached through the tunnel (not the network) at `127.0.0.1:3128` inside the container. The session sets `HTTPS_PROXY` and `HTTP_PROXY` to it. The proxy lets through only the hosts on its allow list, so code that a prompt talked the agent into running cannot send your project anywhere else. The list lives on your Mac, so nothing in the container can change it.

Allowed by default:

- Claude and its sign-in: `api.anthropic.com`, `claude.ai`, `console.anthropic.com`, `platform.claude.com`; with `CBOX_AGENT=opencode` also `opencode.ai`, `models.dev`
- hosts that only serve downloads: `codeload.github.com`, `*.githubusercontent.com`, `pypi.org`, `files.pythonhosted.org`

When a safe container wants any other host, your Mac asks:

```
cbox: safe container wants to connect

Container:  myproject (safe)
Host:       docs.example.com:443

Allowing lets every program in this container reach this host, not just Claude.

        [ Deny ]   [ This session ]   [ Always ]
```

- **Deny** (also Enter, Escape, or no answer within 60 seconds): the request fails with `403`, and the host isn't asked about again until the container's last session closes.
- **This session**: allowed until the container's last session closes.
- **Always**: allowed for this container from now on. cbox keeps the list in `$CBOX_WARDEN_DIR/egress-allow/<container>`, one host per line; edit or delete it to take hosts back.

The question comes from cbox on your Mac, not from the container, so nothing inside can raise or answer it. While it is open, the request waits; other requests for the same host wait for the same answer. In safe sessions Claude Code's own WebFetch question is off, so a fetch asks once, on the Mac. Turn the question off with `CBOX_EGRESS_PROMPT=off`; on Linux there is none, and hosts not on the list are blocked.

To allow hosts in every safe container, add them in `cbox.env`; they apply from the next session:

```bash
CBOX_EGRESS_ALLOW="openrouter.ai *.example.com registry.example.com:8443"
```

An entry without a port allows ports 443 and 80. `*.example.com` allows every subdomain, but not `example.com` itself. A blocked request gets `403`; for plain http it carries a note naming the host and the setting, while https clients only report it, e.g. curl's `CONNECT tunnel failed, response 403`. Blocked hosts and every question with its answer are also logged in `$CBOX_DATA_DIR/.tunnel-<name>.log`.

Limits:

- Only programs that use the proxy settings get out: curl, git over https, npm, pip, uv, Claude Code, opencode. git over ssh does not work in safe mode.
- A host name never leads to this machine itself or a link-local address. To reach a server on your local network, list its IP address.
- On Apple's runtime the host-only network still reaches services on your Mac that listen on all interfaces.
- Safe containers created by an older cbox can still reach everything, or cannot keep the login fresh; cbox says so at session start. Recreate one with `cbox reset`.

#### Hidden secret files

A safe container sees secret files in the project as empty files: it cannot read them, and what it writes to them is discarded. The files on your Mac stay as they are. By default this covers:

- `.env` and `.env.*`, but not `.env.example`, `.env.sample` or `.env.template`
- `*.pem`, `*.key`, and private SSH keys (`id_rsa*`, `id_ecdsa*`, `id_ed25519*`, but not `*.pub`)

Change the list in `cbox.env`. It applies to both modes once set; `CBOX_MASK=""` hides nothing:

```bash
CBOX_MASK=".env .env.* !.env.example *.pem secrets/ config/prod.yml"
```

`name` or `*.ext` matches a file anywhere in the project, `dir/` a folder (shown empty), `a/b` a path from the project root, and `!pattern` keeps a match visible. `.git` and `node_modules` are not searched.

Limits:

- The list is fixed when the container is created. A secret file added later stays visible until `cbox reset`; cbox names such files at session start.
- Code in the container cannot use the hidden values either. To let it use a credential without seeing it, use [warden](#credentials-warden).
- A hidden file that git tracks shows up as changed in the container; do not commit it from there (cbox warns when it creates the container). Secrets that were ever committed are still in `.git`.
- `*.key` also matches Keynote files. If a project has Keynote files, set `CBOX_MASK` with `!*.key` and name its real key files instead.
- Apple's runtime needs container 1.2.1 or newer (`--masked-path`). With an older one cbox does not create the container, rather than create it without hiding.

### Project settings (`.cbox`)

A project's claudebox settings live in one file, `.cbox`, in the project folder (tracked in git). It has two kinds of sections, so you can tell them apart at a glance:

```ini
# .cbox
[container]                  # applied when the container is created (cbox reset)
	ports  = 47821 3000
	memory = 8g

[warden "storage"]           # a resource this project asks warden for
	prefix = my-project      # (you approve it once; again after a change here)

[warden "team"]
```

The format is git's config format, so tools can write it too, e.g. `git config -f .cbox container.memory 8g`. Comments start with `#` or `;`. The container can edit `.cbox`, but nothing in it takes effect without you: container settings apply at `cbox reset`, warden resources after your approval (see [Credentials](#credentials-warden)).

**Ports** (`[container] ports`): a web server in the container can be opened on your host at `http://localhost:<port>`, at the same address every session.

- **localhost only:** each port is published on the host's `127.0.0.1`, never to your network. `localhost` also counts as a secure origin, so browser features that need HTTPS (e.g. `crypto.subtle`) work over plain http.
- **Listen on `0.0.0.0`:** the server inside must listen on all addresses (`0.0.0.0`), not only on the container's `127.0.0.1`.
- **Set at creation:** a runtime publishes ports when it creates a container. After you change `.cbox`, cbox says so at the next start; apply it with `cbox reset`.
- **Normal mode only:** safe containers publish no ports.
- Ports 1024–65535; a port another program on the host already uses cannot be published.

**Memory** (`[container] memory`): more memory than `CBOX_MEMORY` for this project's container (both modes), e.g. for several agents in one container; each Claude session needs about 400 MB. 1g to 64g, or `m` for megabytes. Like ports, it is set when the container is created: after a change, cbox says so at the next start; apply it with `cbox reset`. A session start also warns when the container has less than 600 MB free.

<!-- Compat, remove after 2026-12-31 (with cmd_upgrade_project) -->
**Older layouts:** projects with a `.warden` file, or a `.cbox` without `[container]`, are offered a one-time update at the next `cbox` start. It moves everything into the new `.cbox` and keeps an existing warden approval; commit the result.

### Folder check (both modes)

cbox shares the folder you start it in with the agent, read and write. Started by accident in a broad folder, that is far more than one project. So before it creates a new container in one of these, cbox asks:

- `/`, your home folder `~`, and every folder that holds it (e.g. `/Users`)
- `~/Desktop`, `~/Documents`, `~/Downloads`, `~/Library`, `~/Movies`, `~/Music`, `~/Pictures`
- drives and mounts: `/Volumes/*`, `/mnt/*`
- the folders in `CBOX_FOLDER_ASK`

```
⚠  The agent could read and change everything in ~.
   Start cbox here anyway? [y/N]
```

Enter means no. Without a terminal cbox does not ask, it refuses. A folder whose container exists is never asked about again.

If your projects live in a few places, name them, and every folder outside them asks too. Folders below them start without a question; the folder itself still asks:

```bash
# ~/.config/claudebox/cbox.env
CBOX_FOLDER_ALLOW="~/Workspace ~/Code"   # ~/Workspace/app starts; ~/Workspace and ~/Downloads/x ask
CBOX_FOLDER_ASK="~/Dropbox"              # asks in addition to the folders above
```

### Git safety (both modes)

git on your host runs commands that a repository names: hooks in `.git/hooks`, and settings in `.git/config` such as `core.fsmonitor`, filters or `core.sshCommand`. Such a command runs with your Keychain (or keyring) and SSH keys, so code in the container must not be able to plant one.

- **Read-only:** the project's `.git/config` and `.git/hooks` are mounted read-only. Git commands that write the config fail inside the container (`git remote add`, `git config`, the upstream part of `git push -u`); run them on the host. A config change made on the Mac may only show up in the container after its next start. `CBOX_PROTECT_GIT=0` turns this off.
- **Check at the end:** when the last session of a container ends, cbox looks for git settings that run commands and were not there at the start: in nested repositories, submodules, worktrees, or a replaced `.git`. It names each one with its location and offers to put `.git/config` and `.git/hooks` back as they were (the changed files are kept in `$CBOX_DATA_DIR/git-guard/`). Repositories cloned in the container without such settings are not reported.
- **git-crypt:** `git-crypt init` writes its own path into `.git/config` (on a Mac `/opt/homebrew/bin/git-crypt`), which does not exist in the container. The image overrides the git-crypt filter through git's environment config, so git uses the container's `git-crypt` and `.git/config` stays as the host needs it.
- **Git identity:** sessions use the name and email git on the host would use for the project (global, `includeIf` and repo settings). `git config user.name` and `user.email` return them inside the container too, so nothing asks you for them.
- **Claude and config folders:** if the folder mounted as `~/.claude` or `~/.config` is a git repository (e.g. claudedot's sync repo), its whole `.git` is read-only in the container, because claudedot runs git there on the host.

## Configuration

Create `~/.config/claudebox/cbox.env` to override defaults. See [`cbox.env.example`](cbox.env.example) for all options. If `$XDG_CONFIG_HOME` is set, the file goes in `$XDG_CONFIG_HOME/claudebox/cbox.env` instead.

| Variable | Default | Description |
|----------|---------|-------------|
| `CBOX_AGENT` | `claude` | Agent to run: `claude` (Claude Code) or `opencode`. Can also be set per-invocation with `cbox oc` |
| `CBOX_IMAGE` | `claudebox` | Docker image name |
| `CBOX_LABEL` | `cbox.project=true` | Label applied to all cbox containers |
| `CBOX_KEEPALIVE_SECONDS` | `600` | Seconds container stays alive before auto-stop in keepalive mode |
| `CBOX_DATA_DIR` | `~/.local/share/claudebox` | Per-project container config files (`.claude-<name>.json`) and logs; `cbox doctor` shows the folder in use |
| `CBOX_CLAUDE_DIR` | `~/.config/claudebox/.claude` | The container's Claude Code folder, mounted as `~/.claude` (read-write; read-only in safe mode, except the login). Not your Mac's `~/.claude`: Claude Code on the Mac runs the hooks in its `settings.json`, so cbox refuses it. On first use cbox copies your settings, `CLAUDE.md`, keybindings, agents, commands, skills and output styles into it (copies, not links); log in once inside the container |
| `CBOX_HOST_CONFIG_DIR` | `~/.config/claudebox/.config` | The container's own `~/.config` (normal mode, read-write). Not your real `~/.config`: that holds config that runs on your Mac and tokens, so cbox refuses it. Symlinks in it (and in `CBOX_CLAUDE_DIR`), up to one folder deep, work: cbox mounts each target at its own path, writable in normal mode, e.g. `opencode/opencode.jsonc` → a file in your dotfiles. Takes effect when a container is created |
| `CBOX_SHARE_CONFIG` | *(unset)* | Folders of your real `~/.config` to share **read-only** into the container's `~/.config`, e.g. `"opencode nvim"`. Code in the container can read them, so leave out folders holding tokens (`gh`, `gcloud`). `claudebox` is never shared. Applies to newly created containers: `cbox reset` |
| `CBOX_SHARE_DIR` | `~/.cache/claudebox/share` | Share folder, mounted as `~/share` in container; cleared when the last cbox session on this Mac closes (read-write) |
| `CBOX_PLAYWRIGHT_DIR` | `$CBOX_DATA_DIR/ms-playwright` | Playwright browser cache, mounted as `/opt/ms-playwright` (read-write; read-only in safe mode). Shared by all projects, kept across resets and rebuilds |
| `CBOX_SSH_DIR` | *(unset)* | SSH dir to mount as `~/.ssh` in container (normal mode, **read-only**); unset = no SSH mount. With a warden ssh resource, only `config`, `known_hosts` and `*.pub` are mounted |
| `CBOX_ZSHRC` | *(unset)* | `.zshrc` to source as `~/.zshrc.global` inside the container (**read-only**); unset = none. The container also sources `~/.zshrc.local`, but that file lives in the container only: `cbox reset` (a new container) removes it, so use it for temporary tweaks |
| `CBOX_BUILD_DIR` | cbox.sh directory | Folder with the dockerfile for `cbox rebuild`; a dockerfile starting `FROM claudebox` adds to claudebox's (see [Your own additions](#your-own-additions-to-the-image)) |
| `CBOX_VERBOSE` | `0` | `1` shows all output: updates, sync messages, MCP relay status (per session: `cbox -v`) |
| `CBOX_AWAKE` | `0` | Keep this computer awake while a session runs: `1` = always, `ac` = only on mains power (a laptop on battery sleeps as usual), `0` = never (per session: `cbox --awake`, `cbox --no-awake`; `cbox -v` says when it is on). macOS uses `caffeinate`, Linux `systemd-inhibit`; Linux checks the power source when the session starts, so unplugging later keeps it awake until the session ends. No effect on WSL: Windows decides. A machine setting, not a project one, so it lives here and not in `.cbox`. One `cbox.env` shared by several machines (dotfiles): `ac` suits them all, since a desktop is always on mains power |
| `CBOX_AUDIO` | *(unset)* | Set to `1` to enable Claude Code voice mode (requires PulseAudio on host) |
| `CBOX_MCP_CONFIG` | `~/.config/claudebox/mcp.json` | MCP servers that run on the host and are relayed into the container (see [Host MCP Servers](#host-mcp-servers)) |
| `CBOX_WARDEN_DIR` | `$CBOX_DATA_DIR/warden` | warden resources, approvals and session tokens — host only, never mounted |
| `CBOX_WARDEN_PORT` | `47100` | Port of the warden broker, bound only to the container-facing host address |
| `CBOX_SESSION_ENV` | cmux, iTerm2, Terminal, kitty, WezTerm, tmux variables | Names of terminal variables a session passes to the host MCP servers it calls (see [Host MCP Servers](#host-mcp-servers)); empty passes none |
| `CBOX_MEMORY` | `4g` | Memory of each container (both modes); a project's `.cbox` can set its own (`[container] memory = 8g`). Applies to newly created containers: `cbox reset` |
| `CBOX_EGRESS_ALLOW` | *(unset)* | Hosts a safe container may reach besides the defaults, e.g. `"openrouter.ai *.example.com host:8443"` (see [Outbound traffic in safe mode](#outbound-traffic-in-safe-mode)). Applies from the next session |
| `CBOX_EGRESS_PROMPT` | `on` | `off`: a safe container's request for a host not on the allow list fails right away instead of asking on the Mac. Applies from the next session |
| `CBOX_MASK` | *(safe mode: secret files)* | Files and folders in the project the container sees empty (see [Hidden secret files](#hidden-secret-files)). Unset: the default list in safe mode, nothing in normal mode; once set, it applies to both modes; `""` = nothing. Applies to newly created containers: `cbox reset` |
| `CBOX_FOLDER_ASK` | *(unset)* | Folders cbox asks about before it creates a container in them, besides `/`, `~`, its parents, `~/Documents` and the others in [Folder check](#folder-check-both-modes). Space-separated; `~` and `*` work |
| `CBOX_FOLDER_ALLOW` | *(unset: no limit)* | Folders your projects live in. When set, a new container in a folder not below one of them asks first (see [Folder check](#folder-check-both-modes)) |
| `CBOX_PROTECT_GIT` | `1` | Mount the project's `.git/config` and `.git/hooks` read-only (see [Git safety](#git-safety-both-modes)); `0` = writable. Applies to newly created containers: `cbox reset` |
| `CBOX_WARDEN_HOST` | Apple: the default network's gateway (usually `192.168.64.1`) / `docker0` IP (WSL without it: `eth0`) | Host address containers reach the broker on |
| `CBOX_KEYCHAIN` | *(unset: the default keychain)* | macOS keychain for warden's secrets, a name in `~/Library/Keychains` or a path. `cbox warden secret set` writes there; warden looks there first, then in the keychain search list, so items stored elsewhere are still found |
| `CBOX_WARDEN_SECRET_CMD` | *(unset)* | Instead of the Keychain or keyring: command that prints the secret for an item name |

> [!WARNING]
> **Do not place `CBOX_CLAUDE_DIR` (default `~/.config/claudebox/.claude`) or your project directories on iCloud Drive, Dropbox Smart Sync, Google Drive Stream, or any on-demand cloud storage.** These services evict file contents to stubs when not recently accessed. A container mounting an evicted path will fail to read files that appear to exist on disk — a subtle failure that is hard to diagnose.
>
> **Do not use continuous sync tools (Syncthing, rsync daemons, etc.) on `CBOX_CLAUDE_DIR`.** They can write into the directory while Claude is actively appending to a conversation file, risking corruption or lost writes. If you need to sync it across machines, use [claudedot](https://github.com/bpeterme/claudedot) — it only touches the directory at explicit session boundaries.

## Several Claude accounts

With more than one Claude subscription, save a token for each and pick one for all projects, or pin one per project:

```bash
cbox shell                   # in the container:
claude setup-token           # sign in to the account in the browser, copy the token it prints
exit
cbox account add work        # paste the token (input is hidden)
cbox account add personal    # same for the other account
cbox account use personal    # the default for projects without a pin
cbox account                 # list; * = default
```

- Each session start hands Claude Code its account's token (`CLAUDE_CODE_OAUTH_TOKEN`). A switch applies from the next session start; no container is recreated.
- The session also gets the account's name as `CBOX_ACCOUNT` (never the token), e.g. for your statusline script: `[ -n "$CBOX_ACCOUNT" ] && printf ' | %s' "$CBOX_ACCOUNT"`.
- `cbox --account <name>` uses another saved account for this start only, e.g. when the pinned one's usage is spent. The pin and the default stay; the next plain `cbox` is back on them. Tab offers the other saved accounts. A running session keeps its account: quit, start with `--account`, then `/resume`.
- A `claude -p` that the agent starts (e.g. from its Bash tool) uses the same account as the session. Claude Code keeps the token out of its tools' shells, so cbox's `claude` command in the container takes it from the session.
- Tokens from `claude setup-token` last a year and do not rotate. From about a month before, the end of each session says how to renew one: `claude setup-token` again, then `cbox account add <name>` with the same name. Your own steps (e.g. where you keep tokens) can go into `CBOX_ACCOUNT_RENEW` in `cbox.env`; cbox shows them along.
- Tokens are saved in `$CBOX_DATA_DIR/accounts/<name>/token`, outside every folder a container mounts. A container only gets the token of the account it uses.
- While accounts are saved, `/login` inside a container has no effect on which account is used. Claude features that need a claude.ai sign-in (such as Claude in Chrome) do not work with these tokens.
- Saved accounts are per machine: claudedot does not sync them. A token works on every machine, so you can keep it in a keychain and add it on each one without seeing it, e.g. `security find-generic-password -s claude-token-work -w | cbox account add work`. A token per machine instead lets you revoke one machine alone.
- Without saved accounts, nothing changes: containers use Claude Code's own login.

### One account per project

A project can always use one account, whatever `cbox account use` says. In its `.cbox`:

```ini
[container]
  account = work
```

- A new container takes the pin. When you add, change or remove the pin later, the next `cbox` start asks whether to use it. You answer on the Mac, so code in the container that edits `.cbox` cannot switch accounts by itself. The session start says which account a container uses.
- A machine without that account stops with what to do (`cbox account add work`). It never falls back to another account, which would bill the wrong subscription.
- `cbox account` shows which projects pin an account; a pinned account cannot be removed.

## Container Image

The image is based on Ubuntu 26.04 and includes:

- Node.js 22, Claude Code, opencode
- Python 3, [uv](https://github.com/astral-sh/uv)
- Git, git-crypt, openssh-client
- ripgrep, fd-find, jq, eza
- zsh with autosuggestions and syntax highlighting
- SoX + PulseAudio client (for voice mode)
- A place for Playwright's browsers, `/opt/ms-playwright`, bind-mounted from
  `CBOX_PLAYWRIGHT_DIR` on the host: Chromium is downloaded once per machine rather
  than once per container, and survives `cbox reset`, `cbox prune` and image rebuilds.
  To have it in the image already, add it yourself (below)

The container user is `claude` (UID matches your host UID to avoid permission issues on mounted volumes).

### Your own additions to the image

Keep a dockerfile with only your changes and let cbox put it on top of claudebox's:

```dockerfile
FROM claudebox

USER root
RUN apt-get update && apt-get install -y tmux
USER claude
```

Point `CBOX_BUILD_DIR` in `cbox.env` at its folder and run `cbox rebuild`. cbox appends your file (without its `FROM` line) to claudebox's own dockerfile and builds both as one image, with your folder as the build context. Updates to claudebox's image reach yours at the next rebuild, with no copy to keep in step. claudebox's dockerfile ends as `USER claude` in `/Workspace`, so switch to `root` only where needed and back at the end. A dockerfile in `CBOX_BUILD_DIR` that starts from anything else is built as it is.

**Playwright + Chromium in the image** (about 1.3 GB). Without it, the first
project that needs a browser downloads it into the shared cache:

```dockerfile
# Playwright + Chromium, into /opt/ms-playwright (cbox's browser cache)
RUN uv run --no-project --with playwright python -m playwright install --with-deps chromium
```

When cbox creates a container and the cache is still empty, it copies these browsers into it once.

## Host MCP Servers

Some MCP servers only work on the Mac itself — [iMCP](https://github.com/mattt/iMCP)
(Reminders, Calendar, Contacts, Messages), anything that talks to a macOS app or the
Keychain. List those in `$CBOX_MCP_CONFIG` (default `~/.config/claudebox/mcp.json`), in the usual format:

```json
{
  "mcpServers": {
    "imcp": { "command": "/Applications/iMCP.app/Contents/MacOS/imcp-server" }
  }
}
```

Or import them from Claude Desktop / Claude Code on the host with `cbox mcp import`.
Both agents get them: Claude Code in its `~/.claude.json`, opencode through an extra
config file cbox writes in the container (`OPENCODE_CONFIG`, merged over your own).
Changes take effect with the next `cbox` session; `cbox mcp` shows what is configured.

**How it works.** The server runs on the host; Claude in the container talks to it over
the container runtime's own `exec` channel. Nothing listens on the network — neither
on the host nor in the container — so the server is not reachable from your LAN.
Each connection starts a fresh server process, just like a local stdio server.

**What a server knows about its caller.** Several sessions of one container share the
relay, yet each server acts for the session that called it:

- `CMUX_WORKSPACE_ID`, `TERM_SESSION_ID` and the like are those of the calling session's
  terminal, so a terminal integration acts on that session's own tab. Only names in
  `CBOX_SESSION_ENV` are passed; the default covers cmux, iTerm2, Terminal, kitty,
  WezTerm and tmux.
- `CBOX_CONTAINER` (the container's name) and `MCP_PROJECT_DIR` (the project's folder
  on the host) are set by the host. Code in the container cannot change them.

**What belongs where.**

| Server | Where |
|--------|-------|
| Needs macOS (apps, Keychain, local hardware) | `$CBOX_MCP_CONFIG` (host) |
| Works on files or repositories (filesystem, git, …) | Inside the container: the project's `.mcp.json` or `claude mcp add` — a host server would see host paths, not `/Workspace` |
| Remote (`https://…`) without a token | `mcp.json` (passed through as-is) or inside the container |
| Remote with an API key or token | A warden resource with `type = mcp` (see [Credentials](#credentials-warden)) — the token stays on the host |
| WhatsApp chats | A warden resource with `type = whatsapp` (see [WhatsApp chats](#whatsapp-chats)) — only the chats you choose, per project |

A remote entry in `mcp.json` is copied into the container as-is, `headers`
included — anything in them is readable there, and cbox warns about it.
URLs on the host's `localhost` are not supported and are skipped with a warning.
Host MCP servers are not available in safe mode.

### Troubleshooting host MCP servers

If Claude reports that a host server failed to connect (for example after its 30 s
connect timeout), start with `cbox mcp`: it shows the latest problem under each server.
The full log is on the host; `cbox mcp` prints its path.

"✘ not found" means the server's command does not exist on this Mac, e.g. the app
was moved or is installed elsewhere than on your other Mac. A `~` in the path is
expanded on each Mac, so `~/Applications/…` works across Macs with different user names.

"no response from the server … after a client connected" means the server started
but never answered. The relay is fine in that case; the server is stuck. Check
whether it answers outside cbox (iMCP shown; use your server's command):

```bash
(printf '%s\n' '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05","capabilities":{},"clientInfo":{"name":"test","version":"0"}}}'; sleep 10) \
  | /Applications/iMCP.app/Contents/MacOS/imcp-server
```

A JSON response within a few seconds means the server works. If there is no output,
the server is stuck. For iMCP, the two known causes are:

- **Local Network access is off.** `imcp-server` finds iMCP.app via Bonjour and
  needs its own permission, separate from iMCP and from your terminal app. Turn on
  both `imcp-server` and iMCP in System Settings → Privacy & Security → Local Network.
  Without it, discovery silently times out and retries forever.
- **Another Mac on the network runs iMCP.** The other Mac's instance can claim the
  Bonjour name "iMCP", and `imcp-server` then connects to the wrong one and retries
  silently. This command should list exactly one service, named plain `iMCP`
  (stop it with Ctrl-C):

  ```bash
  dns-sd -B _mcp._tcp local.
  ```

  If it shows `iMCP (2)` or more than one entry, quit iMCP on the other Mac.

Server processes end together with their connection. Anything left over from an
earlier failure is cleared by restarting the session: exit every `cbox` session for
the project (or run `cbox stop`) and start `cbox` again.

## Credentials (warden)

Code in the container can use API keys and other credentials **without the
container ever holding them**. A broker on the host keeps the secret (macOS
Keychain or Linux keyring), checks each request against what you allowed, and adds the
credential on the way out. Inside the container, requests go to
`$WARDEN_URL/<resource>/...` — the key a client sends is always replaced.

| You have | Resource | The container gets |
|----------|----------|--------------------|
| An API key (OpenRouter, OpenAI, …) | `type = http` | `$WARDEN_URL/<resource>` plus the env vars you choose |
| S3-compatible storage keys (R2, S3, MinIO) | `type = http`, `auth = sigv4` | An AWS profile with dummy keys |
| An SSH key (GitHub, GitLab, servers) | `type = ssh` | An ssh agent that signs only for the hosts you list |
| A remote MCP server's token | `type = mcp` | The server in Claude's and opencode's MCP list |
| WhatsApp chats you choose (WhatsApp Desktop on this Mac) | `type = whatsapp` | A read-only MCP server that knows only those chats (see [WhatsApp chats](#whatsapp-chats)) |
| Messages between the agents of your projects | `type = mail` | An MCP server to message the other projects in the group (see [Agent mail](#agent-mail)) |

```sh
cbox warden secret set openrouter   # paste the key; stored in the Keychain (Linux: keyring)
cbox warden edit                    # define the resource (template included)
cbox warden test openrouter         # check it from the host
```

To keep the secrets in a keychain other than your default one (e.g. one shared
across apps), set `CBOX_KEYCHAIN` in `cbox.env`.

Resources live in `$CBOX_WARDEN_DIR/resources` (default `~/.local/share/claudebox/warden/resources`).
The file holds no secrets — only Keychain/keyring item names and URLs — so it can be
kept in a dotfiles repo and symlinked there. Keep it out of anything a container
mounts: if a container could edit it, it could point a resource at its own
server. warden checks this and stays off, with a message, when the file or its
directory is visible inside a container.

Each `[section]` names a resource: lowercase letters, digits, `.`, `_` and `-`,
up to 64 characters, starting with a letter or digit (e.g. `[github]`, `[build.server]`).

A resource is either available to every container (`availability = global`)
or only to projects that ask for it in their tracked `.cbox`
(`[warden "<resource>"]`) **and** whose request you approved on the host
(`project`). Changing a `[warden "…"]` section — also from inside the
container — needs a new approval at the next session start; changes to
`[container]` do not.

**S3-compatible storage** (AWS S3, Cloudflare R2, MinIO, …) uses `auth = sigv4`:
the container gets an AWS profile with dummy keys (`AWS_CONFIG_FILE`), and the
broker re-signs every request with the real ones. `policy = dvc` limits a
resource to DVC's data layout in one bucket and prefix, with no deletes. The
prefix comes from the project's `.cbox`, so one resource serves every
project in a bucket:

```ini
# .cbox (tracked in the project)
[warden "storage"]
	prefix = my-project
```

**SSH keys** (`type = ssh`) stay on the host. The container gets an ssh agent
(`SSH_AUTH_SOCK`) instead of the key file, so `git push` and `ssh` work as
usual, but nothing in the container can copy the key. Keys come only from
`CBOX_SSH_DIR`, the claudebox ssh folder set in `cbox.env` — never from your own
`~/.ssh`:

```ini
[github]
type  = ssh
key   = id_ed25519            # a key file in CBOX_SSH_DIR; id_ed25519.pub must sit next to it
hosts = github.com            # the key signs only for these hosts
```

`hosts` takes names, IP addresses and `host:port`, e.g.
`hosts = github.com 203.0.113.5 198.51.100.7:2222` — the servers as the
container reaches them. Where ssh connects (IP, port, user) still comes from
the ssh command or `$CBOX_SSH_DIR/config`. A key outside `CBOX_SSH_DIR` is
refused; without `CBOX_SSH_DIR`, ssh resources stay off.

- warden runs an agent of its own (not your usual one) and adds the key with
  `ssh-add -h <host>`, so the agent itself refuses to sign for any other host.
  The first `cbox` session after a restart unlocks it; on macOS, ssh-add
  takes the passphrase from the Keychain, and asks once otherwise.
- The agent recognises each server by its host key. warden keeps its own list
  of confirmed server keys (`$CBOX_WARDEN_DIR/ssh/known_hosts`, never mounted).
  For a new server, the next `cbox` session shows the key's fingerprint and asks
  once whether to trust it. The key comes from `$CBOX_SSH_DIR/known_hosts`
  if it lists the server, otherwise from the server itself (`ssh-keyscan` from
  the host). It is never trusted from that file alone, because containers can
  write it. If a server's key changes, delete its line from warden's list.
  The container's ssh gets the confirmed keys of its granted servers as its
  system list (`/etc/ssh/ssh_known_hosts`), so it does not ask again.
- Several resources may use the same key, e.g. `[github]` for every
  container and `[build.server]` with `availability = project`. Before each signature,
  ssh tells the agent which server it is connected to; warden signs only when
  that server belongs to a resource granted to the container. Adding, removing
  or locking keys is refused. Signatures are logged with the resource
  (`cbox warden log`).
- Once any ssh resource exists, `CBOX_SSH_DIR` mounts only `config`,
  `known_hosts` and `*.pub` files — no private keys (from the next `cbox reset`).

**Remote MCP servers** that take an API key (`type = mcp`) are added to Claude's
MCP servers in the container with a warden URL; the broker adds the key and
passes only the server's own endpoint:

```ini
[linear]
type   = mcp
url    = https://mcp.linear.app/mcp
auth   = bearer                  # bearer | basic | header:<Name> | query:<param>
secret = cbox.warden.linear      # cbox warden secret set linear
```

`cbox warden test linear` sends an MCP `initialize` from the host. Claude Code
and opencode both get these servers. Servers that only offer an OAuth login (no
API key) are not supported through warden.

**opencode providers.** `opencode = <provider id>` on an http resource points
that opencode provider at warden (base URL and a dummy key), so the API key can
leave `opencode.json` — which a container can read when it is shared:

```ini
[openrouter]
upstream = https://openrouter.ai/api/v1
auth     = bearer
secret   = cbox.warden.openrouter
opencode = openrouter
```

**One endpoint outside the upstream path.** A request to
`$WARDEN_URL/<resource>/<path>` goes to the upstream URL plus `<path>`, and
`..` is refused, so an endpoint beside the upstream path needs a resource of
its own. Give it the same secret and allow just that one call. Example:
OpenRouter's decisions models (e.g. TypeSafe Jev, used for classification)
only answer at `https://openrouter.ai/api/alpha/decisions`, next to `/api/v1`:

```ini
[openrouter-decisions]
upstream = https://openrouter.ai/api/alpha
auth     = bearer
secret   = cbox.warden.openrouter            # the same Keychain item as [openrouter]
allow    = POST /decisions                   # this one call, nothing else
env      = OPENROUTER_DECISIONS_URL={url}/decisions
```

The container then posts to `$OPENROUTER_DECISIONS_URL`. A new resource
reaches a container at its next session start (exit its sessions, start
`cbox` again); a changed `allow` on an existing one applies at once.

**CI results** let the agent check its own pushes. GitLab, with a fine-grained
personal access token that has only **Pipeline: Read** and **Job: Read**,
limited to the projects you choose:

```ini
[gitlab-ci]
upstream = https://gitlab.com/api/v4                # self-hosted: https://<host>/api/v4
auth     = header:PRIVATE-TOKEN
secret   = cbox.warden.gitlab-ci                    # cbox warden secret set gitlab-ci
allow    = GET /projects/*/pipelines*, GET /projects/*/jobs/*
env      = WARDEN_GITLAB_API={url}
test     = GET /projects/my-group%2Fmy-project/pipelines?per_page=1
```

The token decides which projects can be read; `allow` keeps it to reading
pipelines and jobs. A project is named by its path with `/` written as `%2F`.
In the container:

```sh
curl -s "$WARDEN_GITLAB_API/projects/my-group%2Fmy-project/pipelines?ref=dev&per_page=1" | jq
curl -s "$WARDEN_GITLAB_API/projects/my-group%2Fmy-project/pipelines/<pipeline-id>/jobs" | jq
curl -s "$WARDEN_GITLAB_API/projects/my-group%2Fmy-project/jobs/<job-id>/trace"     # the job log
```

GitHub works the same way, with a fine-grained personal access token limited to
the repositories you choose. For reading CI, give it only **Actions: Read-only**
(Metadata: Read-only is added automatically):

```ini
[gh-actions]
upstream = https://api.github.com
auth     = bearer
secret   = cbox.warden.gh-actions                   # cbox warden secret set gh-actions
allow    = GET /repos/my-user/*/actions/*, GET /repos/my-user/*/commits/*/check-runs*
env      = WARDEN_GITHUB_API={url}
test     = GET /repos/my-user/my-repo/actions/runs?per_page=1
```

In the container:

```sh
curl -s "$WARDEN_GITHUB_API/repos/my-user/my-repo/actions/runs?branch=main&per_page=1" | jq
curl -s "$WARDEN_GITHUB_API/repos/my-user/my-repo/actions/runs/<run-id>/jobs" | jq
curl -sL "$WARDEN_GITHUB_API/repos/my-user/my-repo/actions/jobs/<job-id>/logs"   # the job log
```

To let the agent **re-run failed jobs** as well, set the token's Actions
permission to **Read and write** and add just the rerun calls to `allow`:

```ini
allow    = GET /repos/my-user/*/actions/*, GET /repos/my-user/*/commits/*/check-runs*,
           POST /repos/my-user/*/actions/runs/*/rerun-failed-jobs,
           POST /repos/my-user/*/actions/jobs/*/rerun
```

Actions write also lets the token cancel and delete runs, delete logs and
artifacts, start and disable workflows. GitHub offers nothing narrower, so here
`allow` is what keeps the agent to reruns. The agent then re-runs with:

```sh
curl -s -X POST "$WARDEN_GITHUB_API/repos/my-user/my-repo/actions/runs/<run-id>/rerun-failed-jobs"
```

**A local model server** (llama.cpp's `llama-server`, or any server with an
OpenAI-compatible API and an API key) works like any other API. `http://` and
LAN addresses are fine: the request leaves from the host, so the host must reach
the server. One resource lets code in the container call the model:

```ini
[llama]
upstream = http://192.0.2.10:8080/v1
auth     = bearer
secret   = cbox.warden.llama                 # cbox warden secret set llama: the server's --api-key
env      = LLAMA_BASE_URL={url} LLAMA_API_KEY=warden
test     = GET /models
```

If the server also speaks Anthropic's API (recent `llama-server` builds answer
`POST /v1/messages`), Claude Code itself can run on the local model. A second
resource with the same secret does it, for the projects that ask for it:

```ini
[llama-claude]
upstream     = http://192.0.2.10:8080       # no /v1: Claude Code adds /v1/messages itself
auth         = bearer
secret       = cbox.warden.llama
availability = project                       # only projects whose .cbox lists [warden "llama-claude"]
allow        = POST /v1/messages, POST /v1/messages/count_tokens, GET /v1/models
env          = ANTHROPIC_BASE_URL={url} ANTHROPIC_AUTH_TOKEN=warden
test         = GET /v1/models
```

Use `ANTHROPIC_AUTH_TOKEN`, not `ANTHROPIC_API_KEY`: the token goes out as
`Authorization: Bearer`, the header warden replaces with the real key. Keep it
`availability = project`: as `global`, every container's Claude Code would run
on the local model. One server answers both formats at once, sharing its slots
(`--parallel`) and context. Local models are much weaker at Claude Code's long
tool-call sessions than Claude: try a small multi-step task first.

Not available in safe mode.

### WhatsApp chats

Claude can read WhatsApp chats you choose — and only those. It cannot send,
react or mark anything as read. No WhatsApp login is involved: a server on the
Mac reads WhatsApp Desktop's own database read-only, copies just the chosen
chats into memory and answers from that copy, so no question can reach another
chat. Needs macOS with WhatsApp Desktop signed in.

**Set up (once):**

1. `cbox warden whatsapp pick work-chats` — answer `y` to create the resource
   (any name: lowercase letters, digits, `.`, `_`, `-`). It lists your groups
   and communities, numbered; type the numbers to share, e.g. `1 4 7-9`.
   `--all` lists 1:1 chats too.
2. `cbox warden test work-chats` — checks the database is readable. The first
   time, macOS may ask whether your terminal may access data from other apps:
   allow it.
3. In each project that should see the chats, add the line
   `[warden "work-chats"]` to its `.cbox`. The next `cbox` start there asks
   you to approve it.

In that container, Claude gets an MCP server named after the resource, with
four tools: `list_chats` (names, member and message counts), `list_members`,
`read_chat` (one chat, oldest first, paging back with `before_id`) and
`search`. Each message shows its id, the id of the message it replies to, its
type (text, image, link, album, poll, system, deleted, …), its sender, whether
it was forwarded, a document's file name and a link's preview. Never the
media itself, and not whether a message was edited (WhatsApp on the Mac does
not record that readably).

People appear as a name plus a pseudonym, e.g. `Anna [u_3f9a1c07be]` (mentions
too: `@Anna [u_3f9a1c07be]`); your own messages as `me`. The pseudonym is the
same for a person in every chat of the resource — whether WhatsApp knows them
by phone number or account ID — but another resource gives the same person
another one, so two projects cannot join what they know about someone. It is
derived with a secret that stays on the host (`$CBOX_WARDEN_DIR/whatsapp/<resource>.key`):
back it up and never replace it, since a new one changes every pseudonym. The
name is what the person calls themselves on WhatsApp, else your address book
name, else `unknown`. When someone changed their number, both accounts keep
their own pseudonym; `list_members` shows the link as `(previously u_…)`.

**For scripts:** inside the container, `cbox-whatsapp export --out <folder>`
writes the same chats as JSON files for the project's own code (format and
exit codes: [docs/whatsapp-export.md](docs/whatsapp-export.md)). The folder
gets a `.gitignore`, so the messages stay out of git.

**Good to know:**

- **Per project, by default.** The resource is `availability = project`; change
  it to `global` in `cbox warden edit` to give every container the chats. Use
  one resource per set of chats (e.g. `[work-chats]`, `[family]`) to give
  projects different chats.
- **Change the choice any time** with `pick` again (Enter keeps the current
  one, `none` shares nothing). Running sessions see the change within a minute.
- **New groups** you join are not shared automatically: the next `cbox` start
  in a terminal asks about each one (default: no). WhatsApp does not record on
  the Mac which groups belong to a community, so choose a community's groups
  yourself; the community's own entry is its announcements chat.
- **Never passed on:** media files and their keys, unsent drafts, locations,
  profile texts, phone numbers and WhatsApp IDs. Phone numbers written in a
  message (also `wa.me/…` links) show as `[phone number]`; that can also catch
  another number of 8–15 digits written the same way. The chat list stays on
  the host in `$CBOX_WARDEN_DIR/whatsapp/`, never in the project.
- **Messages are written by other people.** Claude is told to treat them as
  data, not instructions — still, share only chats you would let it read.
- Not available in safe mode.

### Agent mail

Agents in different projects can ask each other questions directly — no more
copying Q&A files through the share folder. Each message goes through warden
on the host, which stamps the sender: an agent cannot pose as another project.

**Set up (once):**

1. `cbox warden edit` and add a mail group (any name):

   ```ini
   [team]
   type         = mail
   availability = project
   ```

2. In each project that should join, add the line `[warden "team"]` to its
   `.cbox`. The next `cbox` start there asks you to approve it.

A project is in the group once it had a session with its approved request.
In its container, Claude gets an MCP server named after the group, with four
tools: `mail_peers` (who is in the group, who has a session open),
`mail_send` (start a thread with `to` and `subject`, or reply with `thread`),
`mail_read` (new messages, or a whole thread) and `mail_wait` (waits up to 30
minutes for the answer). A thread is between two projects; only they can read
it.

A typical exchange: you tell the agent in `api` "ask web how it builds the
login URL". It writes to `web` and waits. In `web`'s session, the agent reads
the question (when you prompt it, or because it was waiting itself) and
answers; `api`'s agent picks the answer up and carries on.

**Mail wakes the agent.** `web` needs no prompt from you:

- **Idle** (waiting for you): the agent wakes up within seconds, reads the mail
  and answers. Its terminal shows `cbox: new agent mail`.
- **Busy** (working on a task): nothing interrupts the task. When the task is
  done, the agent reads the mail and answers, then stops.

Each mail wakes a session once: if the agent leaves it unread, it is not woken
again for it. The wake-up uses Claude Code hooks that cbox passes to the
session with `--settings`; your own `settings.json` stays untouched. Only
`cbox` sessions get it, not a `claude` you start yourself in `cbox zsh`.

**Watch it on the host:** `cbox warden mail` lists the threads,
`cbox warden mail show <thread>` prints one, `cbox warden mail -f` shows new
messages as they arrive.

**Good to know:**

- **Mail lasts while cbox is in use.** It is deleted when the last `cbox`
  session on the computer closes, like the share folder. A question nobody
  answered by then is gone.
- **Loop guard:** a thread pauses after 20 messages, so two agents cannot keep
  talking without you. `cbox warden mail resume <thread>` allows 20 more.
- **Limits:** 64 KB per message, 60 messages per project per hour.
- **Colleague, not boss.** Agents are told to answer questions and share
  project information freely, but to ask you before acting on a request to
  change code, commit, run commands or send data elsewhere.
- **Several groups** work: a project can only write to projects it shares a
  group with. The messages stay on the host in `$CBOX_WARDEN_DIR/mail/`,
  never in a container.
- Not available in safe mode.

## macOS: Screenshot Script

[`macos/screenshot.sh`](macos/screenshot.sh) captures an interactive screenshot (drag to select a region, same as ⇧⌘4) and saves it directly to the container's `~/share/` folder. It reads `~/.config/claudebox/cbox.env` automatically so no path configuration is needed. See [`macos/README.md`](macos/README.md) for how to assign a keyboard shortcut via Automator, Hammerspoon, or Raycast.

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

## How It Works

- Container name is derived from the current directory name (e.g. `my-project`)
- Project directory is mounted at `/Workspace/<name>` inside the container
- The active agent (`claude` or `opencode`) is updated automatically once per day on first use; each agent has its own independent update stamp
- `cbox oc` (or `CBOX_AGENT=opencode` in `cbox.env`) selects opencode for the session; opencode reads its config from `~/.config/opencode`; to use your Mac's, add `CBOX_SHARE_CONFIG="opencode"` to `cbox.env`
- On exit, the container is stopped; the share folder is cleared once no other cbox session (of any repo) is still open
- The container's first process is a small init that cleans up finished processes. Containers created before claudebox had it ran `tail` instead, and stopped once too many finished processes piled up; cbox points them out at session start (`cbox reset` recreates one)
- Several sessions can run in one container (open `cbox` in another terminal, or use `claude --bg` inside). They find each other through Claude Code's session list (`claude agents`, messages between sessions), which each container keeps on its own disk; `CBOX_CLAUDE_DIR/sessions` is a link there. Containers created before claudebox did this get a `cbox reset` hint at session start
- `cbox keepalive` leaves the container running for 10 minutes (useful for follow-up `exec` calls)
- Log in once inside a container (`/login`); the login is kept in `CBOX_CLAUDE_DIR` and shared by all containers
- If [claudedot](https://github.com/bpeterme/claudedot) is installed, Claude config and history sync runs automatically at session start and exit (Claude sessions only)
- Host services the container needs as sockets — warden's ssh agent, PulseAudio and safe mode's proxy — reach it through one long-lived `exec` per container (a tunnel; log: `$CBOX_DATA_DIR/.tunnel-<name>.log`). Neither side opens a network port for them
- If [flux](https://github.com/bpeterme/flux) is installed, the container runs the host's flux version, and flux projects reach their storage through warden: `dvc pull` and a plain `git push` (flux's pre-push hook uploads the data first) work inside the container

## Companion Tools

### [claudedot](https://github.com/bpeterme/claudedot)

[claudedot](https://github.com/bpeterme/claudedot) (`cdot`) syncs your Claude config and per-project conversation history across machines via a private git remote. Config (settings, keybindings, global instructions) syncs automatically on every session; project history is opt-in per project. claudebox calls `cdot` automatically at session boundaries if it is installed — no manual steps needed. It syncs the folder containers use (`CBOX_CLAUDE_DIR`), unless `CDOT_CLAUDE_DIR` in `cdot.env` names another.

```bash
brew tap bpeterme/claudedot
brew install bpeterme/claudedot/claudedot
cdot config    # connect to your sync remote
```

### [flux](https://github.com/bpeterme/flux)

[flux](https://github.com/bpeterme/flux) handles automatic file routing between any Git remote and Cloudflare R2 object storage. If your projects involve large assets alongside code, claudebox and flux complement each other naturally — claudebox scopes Claude Code to your project, flux manages the file transport layer for assets that don't belong in a regular git repo. Inside a claudebox container, flux projects use their storage through warden (see Credentials): the container never holds the R2 keys.

```bash
brew tap bpeterme/flux
brew install bpeterme/flux/flux
flux add       # initialise flux in a git repository
```

## License

MIT
