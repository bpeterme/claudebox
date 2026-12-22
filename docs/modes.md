# Normal and safe mode

## Normal mode (`cbox`)
- Mounts your Claude config and optionally SSH keys and dotfiles
- Intended for trusted development work

## Safe mode (`cbox safe`, `cbox oc safe`)
- All Linux capabilities dropped (`--cap-drop=ALL`)
- No privilege escalation: `sudo` cannot switch to root without capabilities (Docker also sets `--security-opt no-new-privileges`)
- 4 GB memory limit, 2 CPU cores, 512 max processes
- Agent config read-only, except the login: safe and normal containers share one login, and a refresh in either keeps it valid for both. Each safe container has its own `~/.claude` (in `$CBOX_DATA_DIR/safe-claude/<name>`) whose entries link to the shared folder; its `.credentials.json` is the shared file itself (a hard link). A safe container can therefore change the shared login, but not your settings, hooks or skills. Claude Code's own records (transcripts for `/resume`, file history, prompt history) stay in the safe container's folder
- Codex and opencode get the same: their instructions (`AGENTS.md`), skills, subagents, commands or prompts, rules and settings, and `~/.agents` read-only. They get copies, fresh at each session start, in the safe container's own folder (`$CBOX_DATA_DIR/safe-codex/<name>`, `safe-opencode/<name>`), so a safe session cannot change yours and never sees their sessions in other projects. opencode's plugins and tools stay out (they install packages). Its login stays in the container: sign in there once
- Your other sessions' records are hidden: a safe container cannot read the transcripts, prompt history or file history of your other projects, nor of normal sessions in its own. It sees its own project's memory, read-only, so a safe session cannot leave notes for normal ones; other projects' memory is hidden too. Apple's runtime needs container 1.2.1 or newer for this; safe containers created by an older cbox say so at session start, `cbox reset` recreates them
- [Your library](configuration.md#your-library-instructions-for-every-agent) (`~/.config/claudebox/library`) is not there
- Claude Code's telemetry and error reports are off (`CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1`)
- Internet access only to allowed hosts (see below)
- Secret files in the project read as empty (see below)
- A project has one container, safe or normal. `cbox safe` with a stopped normal one (or `cbox` with a stopped safe one) asks whether to replace it; the default is no. Project files and conversations stay; tools installed inside the container are lost. A container still in use is never replaced: close its sessions, then `cbox reset`

### Outbound traffic in safe mode

A safe container has no network of its own: Docker gives it none, and Apple's runtime puts it on a host-only network (`cbox-safe`). Its only way out is a proxy on your Mac, reached through the tunnel (not the network) at `127.0.0.1:3128` inside the container. The session sets `HTTPS_PROXY` and `HTTP_PROXY` to it. The proxy lets through only the hosts on its allow list, so code that a prompt talked the agent into running cannot send your project anywhere else. The list lives on your Mac, so nothing in the container can change it.

Allowed by default:

- Claude and its sign-in: `api.anthropic.com`, `claude.ai`, `console.anthropic.com`, `platform.claude.com`; in an opencode session (`cbox oc safe`) also `opencode.ai`, `models.dev`
- Codex, when your image has it (see [Codex](codex.md)): `chatgpt.com`, `auth.openai.com`, `api.openai.com`
- hosts that only serve downloads: `codeload.github.com`, `*.githubusercontent.com`, `pypi.org`, `files.pythonhosted.org`
- `registry.npmjs.org`, only while cbox downloads the agents' update at a session start, no other session uses the container, and no normal session downloaded today's already (then the start installs that one, without npm). At most `CBOX_UPDATE_TIMEOUT` seconds (20). With another session running, the download waits for the next start; `cbox update` then asks.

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
- **Always**: allowed for this container from now on. cbox keeps the list in `$CBOX_DATA_DIR/warden/egress-allow/<container>`, one host per line; edit or delete it to take hosts back.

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

### Hidden secret files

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
- Code in the container cannot use the hidden values either. To let it use a credential without seeing it, use [warden](warden.md).
- A hidden file that git tracks shows up as changed in the container; do not commit it from there (cbox warns when it creates the container). Secrets that were ever committed are still in `.git`.
- `*.key` also matches Keynote files. If a project has Keynote files, set `CBOX_MASK` with `!*.key` and name its real key files instead.
- Apple's runtime needs container 1.2.1 or newer (`--masked-path`). With an older one cbox does not create the container, rather than create it without hiding.

## Folder check (both modes)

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

## Git safety (both modes)

git on your host runs commands that a repository names: hooks in `.git/hooks`, and settings in `.git/config` such as `core.fsmonitor`, filters or `core.sshCommand`. Such a command runs with your Keychain (or keyring) and SSH keys, so code in the container must not be able to plant one.

- **Read-only:** the project's `.git/config` and `.git/hooks` are mounted read-only. Git commands that write the config fail inside the container (`git remote add`, `git config`, the upstream part of `git push -u`); run them on the host. A config change made on the Mac may only show up in the container after its next start. `CBOX_PROTECT_GIT=0` turns this off.
- **Check at the end:** when the last session of a container ends, cbox looks for git settings that run commands and were not there at the start: in nested repositories, submodules, worktrees, or a replaced `.git`. It names each one with its location and offers to put `.git/config` and `.git/hooks` back as they were (the changed files are kept in `$CBOX_DATA_DIR/git-guard/`). When the session ended without a terminal (detached), the project's next `cbox` shows this instead. Repositories cloned in the container without such settings are not reported.
- **git-crypt:** `git-crypt init` writes its own path into `.git/config` (on a Mac `/opt/homebrew/bin/git-crypt`), which does not exist in the container. The image overrides the git-crypt filter through git's environment config, so git uses the container's `git-crypt` and `.git/config` stays as the host needs it.
- **Git identity:** sessions use the name and email git on the host would use for the project (global, `includeIf` and repo settings). `git config user.name` and `user.email` return them inside the container too, so nothing asks you for them.
- **Claude and config folders:** if the folder mounted as `~/.claude` or `~/.config` is a git repository (e.g. claudedot's sync repo), its whole `.git` is read-only in the container, because claudedot runs git there on the host.
