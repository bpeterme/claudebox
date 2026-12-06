# How it works

- Container name is derived from the current directory name (e.g. `my-project`)
- Project directory is mounted at `/Workspace/<name>` inside the container
- The coding agents in the container (Claude Code, and opencode or Codex if your image has them) are updated automatically once per day on first use; each agent you start has its own independent update stamp
- Each agent cbox can start has a folder in `agents/` next to cbox's dockerfile: what to look for in the image, how to start and update it, the hosts safe mode allows for it, and its own setup steps (`agents/README.md`)
- `cbox oc` (or `CBOX_AGENT=opencode` in `cbox.env`) selects opencode for the session, if it is in your image (`dockerfile.example`); opencode keeps its config and login in `~/.config/claudebox/.opencode`; to use your Mac's config instead, add `CBOX_SHARE_CONFIG="opencode"` to `cbox.env`
- On exit, the container is stopped; the share folder is cleared once no other cbox session (of any repo) is still open
- The container's first process is a small init that cleans up finished processes. Containers created before claudebox had it ran `tail` instead, and stopped once too many finished processes piled up; cbox points them out at session start (`cbox reset` recreates one)
- Several sessions can run in one container (open `cbox` in another terminal, or use `claude --bg` inside). They find each other through Claude Code's session list (`claude agents`, messages between sessions), which each container keeps on its own disk; `~/.config/claudebox/.claude/sessions` is a link there. Containers created before claudebox did this get a `cbox reset` hint at session start
- `cbox --keep` leaves the container running for 10 minutes (useful for follow-up `exec` calls)
- Log in once inside a container (`/login`); the login is kept in `~/.config/claudebox/.claude` and shared by all containers
- If [claudedot](https://github.com/bpeterme/claudedot) is installed, Claude config and history sync runs automatically at session start and exit (Claude sessions only)
- Host services the container needs as sockets — warden's ssh agent, PulseAudio and safe mode's proxy — reach it through one long-lived `exec` per container (a tunnel; log: `$CBOX_DATA_DIR/.tunnel-<name>.log`). Neither side opens a network port for them
- If [flux](https://github.com/bpeterme/flux) is installed, the container runs the host's flux version, and flux projects reach their storage through warden: `dvc pull` and a plain `git push` (flux's pre-push hook uploads the data first) work inside the container
