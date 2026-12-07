# Plan: more agents in claudebox (Codex, pi)

Status: updated 2026-12-07. Phases 0–3 and 1b done, released (main 571f369) and checked on a Mac. Phase 7 (your library) released (main 302dd9e). Replanned 2026-12-07: workers in `/team` come first, with Claude, Codex and opencode (phase 4); pi (phase 5) only if those runs show a need for it. Phase 6 needs its own plan.

## Goals

- **Now: Codex as Claude's helper.** Codex runs inside the container and Claude drives it, e.g. as a reviewer from a different model. You keep working with Claude only.
- **Vision: `cbox codex`.** Codex (and pi) as agents of their own, started like Claude, with agents as modules and a switchable lead later.
- **Two uses:** a reviewer from a different model (catches other mistakes), and spreading work across providers and subscriptions.
- **Sign-in:** a ChatGPT login (the free plan works, see the findings) or an API key through warden.
- **opencode stays.**

Not in this plan: building lead switching (it gets its own plan).

## Stage 1: Codex as Claude's tool

### 1. How Claude talks to Codex

No MCP server and no mail: Claude runs Codex from its Bash tool and reads the result.

```
codex exec --json -s read-only -c approval_policy="never" "<task>"
codex exec --json -s read-only -c approval_policy="never" resume <thread_id> "<follow-up>"
```

- `--json` prints one event per line; `thread.started` carries the thread id, `item.completed` the answers and the commands Codex ran.
- `resume <thread_id>` continues the same thread with its context, so Claude can ask follow-up questions.
- `approval_policy="never"` is required: without it, `codex exec` stops at the first command that needs an approval.
- Every call runs under `timeout`: a model that keeps failing makes Codex retry for minutes.
- A finished `exec` is the "done" signal; no pane watching and no mail.

### 2. Sandbox: read-only

- Codex always runs with `-s read-only` (checked: a write attempt fails, no file is created). It reads, runs read-only commands and suggests; Claude applies the changes.
- So only one agent writes to the working tree, and Claude's permissions stay the one place that decides about changes.
- This differs from `cbox codex` (below), where the container is the sandbox and Codex's own sandbox is off.

### 3. Install: in your image, found by cbox

- **No setting.** An agent is on when your image has it, off when not. Claude Code is the only agent in claudebox's image; opencode moved out. `dockerfile.example` (installed next to `cbox.env.example`) has commented-out lines for opencode, Codex and Playwright, to copy into your additions dockerfile (`~/.config/claudebox/image/dockerfile`).
- **Found at `cbox rebuild`:** a throwaway container runs `command -v` for every agent cbox knows; the result is kept in `$CBOX_DATA_DIR/.image-agents-<image>`. An image built before (or elsewhere) is checked when the first container is created from it.
- **What follows from it:** `cbox help` and the completions show `cbox oc` only when the image has opencode; normal containers from an image with Codex get Codex's shared login and Claude's Codex instructions (label `cbox.codex=on`); a container made before Codex was in the image gets a `cbox reset` hint after its session.
- **Updates:** the daily update (and `cbox update`) runs `npm update -g` for every agent cbox knows; npm skips the ones not installed. So each container updates its own copy, as Claude Code always did.
- **Installed by hand in a container** (by you or Claude): works until `cbox reset`, also `cbox oc`, but without the shared login and without help entries. An agent missing from the container says how to add it instead of "command not found".
- **Discarded:** a shared install folder mounted read-only into every container, turned on by `CBOX_CODEX=1` (built first on 2026-12-06, replaced the same day). It saved disk space but needed a setting, a throwaway install container, a lock and a launcher.

### 4. Login: once, kept across resets

- `codex login --device-auth`: the browser login's callback on `localhost:1455` cannot reach the container; device auth shows a code to enter in the browser.
- `~/.config/claudebox/.codex` is mounted as `~/.codex` (from `home = .codex` in its `agent.conf`; every agent's folders live in `~/.config/claudebox/.<agent>`), shared by all normal containers from an image with Codex, like Claude's login, so a refresh in one keeps it valid for all.
- An API key through warden works instead (section "Spike findings").

### 5. Teaching Claude

A section in the managed instructions cbox already writes (`/etc/claude-code/CLAUDE.md`), only in containers that have Codex (label `cbox.codex=on`): when to ask Codex (only when the user wants it), the commands above, the sandbox rule, how to sign in, and what to do when its quota is used up: report it, do not retry. Always loaded, so no skill is needed.

### 6. Safe mode (phase 1b)

- **Hosts:** `chatgpt.com` (the model API with a ChatGPT login), `auth.openai.com` (sign-in, token refresh), `api.openai.com` (API key). Measured with a logging proxy (Codex 0.174.0): a turn reaches `chatgpt.com` and `ab.chatgpt.com`; the latter is analytics and stays off the list. Codex is Claude's helper, so its hosts count in every session of a container whose image has it (capability `helper`), not only in `cbox safe codex`.
- **Analytics off:** `[analytics] enabled = false` in the safe container's `config.toml` (checked: no more `ab.chatgpt.com`), unless the user's own config sets analytics. Otherwise every session would raise the egress dialog.
- **Plugins off:** `features.plugins = false` the same way (in the user's `[features]` table if there is one). Codex 0.174.0 downloads its curated plugins from `*.oaiusercontent.com` (several Azure regions) on each start; measured: gone with plugins off. Safe mode has no MCP servers, which plugins bring too.
- **Login, not by hard link:** Codex saves `auth.json` by replacing it and refuses a hard-linked file ("atomic credential replacement does not support hard-linked files"). It follows a symlink and keeps it. So the login lives alone in `~/.config/claudebox/.codex/login/auth.json`; `auth.json` in the shared folder and in each safe container's own folder (`$CBOX_DATA_DIR/safe-codex/<container>`) is a link to `login/auth.json`. Safe containers mount only `login/`, so the shared folder's sessions stay hidden. At every session start (new hook `before`), a plain `auth.json` (a sign-in after a logout) is the newest login and moves into `login/`; anything but a plain file in `login/` is removed, since safe containers can write there.
- **Config:** the safe folder's `config.toml` is a copy of the shared one, renewed when that changes.
- **Not in safe mode:** MCP servers (as for Claude Code) and models through warden (open decision 4).
- If the shared folder is the Mac's own Codex folder, cbox leaves it alone: no shared login for safe containers.

## Vision: `cbox codex` and agent modules

### 1. One folder per agent

```
agents/
  claude/    agent.conf  hooks.sh
  opencode/  agent.conf  hooks.sh
  codex/     ...
  pi/        ...
```

- `agent.conf` (git-config format, like `.cbox`): command name, login folders kept across resets, hosts safe mode allows, and capabilities (below).
- `hooks.sh` (optional): functions cbox calls at fixed points, e.g. when a container is created, when config is written, at sign-in.
- No `install.sh`: agents come from the user's image (stage 1, section 3); `agent.conf` names the command and npm package cbox looks for and updates.
- **Drop an agent** = delete its folder. **Adapt one** = edit only its folder. Built: `agents/README.md` describes the keys and hooks; the tests stay in `tests/unit.bats`.
- The Homebrew formula installs `agents/` next to the dockerfile.

### 2. Capabilities, not names

cbox's core and `/team` never ask "is this Claude?". They ask what an agent can do:

| Capability | Meaning |
|---|---|
| `lead` | can run `/team` as the lead |
| `mcp` | can use MCP servers (relay, warden mail) |
| `mail` | can report "done" through warden mail |
| `voice` | voice mode |

This is what makes lead switching possible later: an agent becomes lead-capable by gaining the capability, not by changes to the core.

### 3. Commands

One pattern for every agent: `cbox [<agent>] [safe|shell|…]`.

| You type | What runs |
|---|---|
| `cbox` | the project's default agent |
| `cbox codex` | Codex, normal mode |
| `cbox codex safe` | Codex, safe mode |
| `cbox pi shell` | a shell in the container pi uses |
| `cbox oc` | opencode (`oc` is an alias its module declares) |

- Agent names come from the `agents/*/` folders; help and tab completions show an agent's commands only when the image has it (as `cbox oc` does since stage 1). No agent has its own branch in cbox's command handling (today `oc` is hard-coded).
- Default agent, first match wins: `[container] agent =` in the project's `.cbox`, then `CBOX_AGENT` in `cbox.env`, then `claude`.
- An agent folder named like a cbox command (`safe`, `reset`, …) is refused when it loads.
- No picker at start: the choice rarely changes within a project.
- `cbox codex` reuses stage 1's login: nothing new to sign in to. Like `cbox oc`, it also runs an agent installed by hand in the container.

### 4. The container is the sandbox

Agents you start yourself run without their own sandbox, as Claude Code does today (its sandbox is off): Codex gets `--sandbox danger-full-access`, and `--no-daemon`: its shared background server would outlive the session, but the container stops after the last one. When an agent asks before acting (Claude's permissions, Codex's `--ask-for-approval`) stays the user's choice. Codex as Claude's tool is the exception (stage 1, section 2).

### 5. Workers in `/team`

- The `worker` command takes an agent name; the lead picks one per task.
- Codex as a reviewer needs no worker: stage 1 covers it. Workers are for agents you want to watch in a pane.
- First workers: Claude, Codex and opencode: all three have MCP and get the Mac's MCP relay.
- Today's `/team` workers report with Claude Code's `SendMessage`, which other agents lack, and warden mail only goes between projects (the lead and its workers share one). So phase 4 adds team mail (below).
- "Done" signal: team mail. Agents without MCP (pi) need another signal; that waits until such an agent joins (phase 5).
- Still to check per agent: how it takes its first task at start (Codex: the prompt as an argument; opencode: possibly `--prompt`).
- opencode gives workers OpenRouter's and other providers' models through warden: the use pi was meant for.
- Workers can only be agents the user's image has (opencode and Codex come from it, not from claudebox's image).

#### Team mail: between sessions of one project

- **Built in:** a host server `cbox-team` that the MCP relay runs, in every normal session, whether or not warden has resources. It reuses warden mail's store and server (`cbox.sh`, `_cbox_mail_py`); safe sessions have no relay, so no team mail.
- **Names, not projects:** each call names the caller (`as`: `lead`, `worker-auth`); `to` is another session's name. The lead picks the names and writes them into each task. Any session in the container can use any name: they can read each other's files anyway, so names only keep messages apart.
- **Read state per name**, so the lead and its workers never mark each other's mail read. Stored in warden's folder under `mail/team/<container>/`, deleted with all mail when the last cbox session on the Mac closes.
- **Tools:** `team_send`, `team_read`, `team_wait` (no peer list: there are no members). No pause after 20 messages; at most 60 messages an hour per container.
- **The lead waits** with `team_wait` (up to 30 minutes per call, then again). It works for any lead, which lead switching (phase 6) needs; the lead's session is busy meanwhile, Esc interrupts. Mail wake-up hooks stay for warden mail groups only.
- **Cost:** every normal session now runs the relay, also without MCP servers of the user's own (a few idle processes per container).

### 6. Your library: instructions for every agent

Instructions you want in every project, whichever agent works there, kept once instead of in each agent's own global file (`CLAUDE.md`, Codex's and opencode's `AGENTS.md`).

- **The folder:** `~/.config/claudebox/library/`, defined by cbox and documented. It may itself be a link (e.g. into a dotfiles repo); cbox resolves it. Files in it should be real files: links inside it to other places are not followed.
- **Same path on both sides:** cbox mounts it at `~/.config/claudebox/library/` in the container, so `~/.config/claudebox/library/<name>.md` means the same file in a container and on the Mac (with the default `XDG_CONFIG_HOME`).
- **Read-only, always:** no container can change instructions the Mac's agents follow too.
- **Normal mode only:** safe sessions do not get it (one general rule, no per-project switch). A project that points to a file there finds nothing in safe mode; Claude's `@` import then loads nothing.
- **Name:** library, not instructions: to an agent, "instructions" also means `CLAUDE.md`, MCP server instructions and more. cbox's managed `CLAUDE.md` tells Claude what "the library" is.
- **Opt-in per project:** a project's `AGENTS.md` names the files it wants ("Read and follow `~/.config/claudebox/library/<name>.md`"); `CLAUDE.md` holds `@AGENTS.md`, so Claude imports them, other agents read them.
- **Applies to newly created containers** (`cbox reset`), like every mount. An empty or missing folder: nothing mounted, no message.
- **Container side:** in normal mode the container's `~/.config` is cbox's own folder (`~/.config/claudebox/.config`); the instructions mount sits inside it, with its mount point created first so the runtime does not create it as root. Only this subfolder is mounted, never the rest of `~/.config/claudebox` (cbox.env, MCP tokens).

Later, not in phase 7:

- **Always-on instructions:** one file in the folder that every agent loads through its own mechanism (Claude: cbox's managed `CLAUDE.md`; Codex and opencode: theirs), so agents without `@` imports follow it reliably too. Needs a check of how Codex and opencode take a global file from cbox.
- **Sync across Macs:** a dotfiles link works today; claudedot could sync the folder instead.
- **Safe sessions and your global `CLAUDE.md`:** safe sessions get it today through their Claude folder, which does not match "no personal instructions in safe mode". Decide separately.

## Phases

| # | Step | Time | Result |
|---|---|---|---|
| 0 | Spike: Codex and pi in a container | done | Findings below |
| 1 | Codex as Claude's tool | done | Agents from your image (`dockerfile.example`), opencode out of claudebox's image, shared Codex login, daily update of all agents, instructions for Claude; normal mode only |
| 1b | Codex in safe mode | done | Allowlist hosts (also for Claude's helper), login shared through a link into `login/`, analytics off; `cbox safe codex` |
| 2 | Module refactor: claude, opencode and codex in `agents/` | done | Core asks agent.conf and hooks, never an agent's name; one rule for a missing agent: stop with the fix |
| 3 | `cbox codex` | done | Codex as its own agent (normal mode, sandbox off), on phase 1's detection and login; browser sign-in through a host bridge on `127.0.0.1:1455`; the Mac's and warden's MCP servers |
| 4 | Workers in `/team` (claudebox + cmux-safe-mcp) | about 4.5 h (team mail ~3 h, skill and checks ~1.5 h) | Team mail (`cbox-team`: `team_send`, `team_read`, `team_wait`) in every normal session; the `/team` skill uses it; Claude, Codex and opencode workers in panes |
| 5 | pi, basic support (optional) | about 2 h | `cbox pi`, OpenRouter, normal mode only; build only if phase 4's runs show a need for a third model |
| 6 | Lead switching | own plan | — |
| 7 | Your library: instructions for every agent | done | `~/.config/claudebox/library/` read-only in normal containers, same path as on the Mac; docs (commands, configuration), tests |

## Spike findings

### 2026-11-17 (Codex 0.169.1, pi 0.73.1, both from npm)

| | Codex | pi |
|---|---|---|
| Install size | about 400 MB (native binary) | about 20 MB |
| API it calls | Responses API only (`<base>/responses`) | Chat Completions (`<base>/chat/completions`) |
| Custom base URL | yes: `-c model_providers.<id>={base_url=…, env_key=…}` | yes: `models.json` overrides the built-in `openrouter` provider's `baseUrl` |
| Key from env | `env_key` names the variable | reads `OPENROUTER_API_KEY` |
| Warden's placeholder key | sent as `Bearer warden` | sent as `Bearer warden` |
| Config folder | `CODEX_HOME` (default `~/.codex`) | `PI_CODING_AGENT_DIR` (default `~/.pi/agent`) |
| Own sandbox | works in a normal container (read-only, no network by default) | none |
| Subscription sign-in | `codex login --device-auth` | — |
| Background network | — | update check and install ping; `PI_OFFLINE=1` turns them off |

- Warden's existing OpenRouter resource (`OPENROUTER_BASE_URL` + placeholder key) fits both agents; Codex needs `POST /responses` in the resource's `allow` list, and warden's template should list it too.
- pi through warden works. Its npm package moved to `@earendil-works/pi-coding-agent`; `@mariozechner/…` is deprecated.
- Codex through warden works after adding `POST /responses`. It warns that it has no model metadata for OpenRouter model IDs and falls back to defaults.

### 2026-12-06 (Codex 0.174.0)

- **`codex mcp-server` is gone** (not in the help, not in the binary). What's left is an experimental `app-server` and `codex queue`. Stage 1 uses `codex exec` + `resume` instead.
- **A free ChatGPT account works:** `codex login --device-auth` in a container, then `codex exec` with the plan's default model (`gpt-6-luna`). The size of the free quota is still unknown.
- **Claude-driven thread checked end to end:** a question (8 s), a follow-up via `resume` that quoted what Codex had read in the first turn (4 s), and a write attempt under `-s read-only` that failed without creating a file. About 26k input tokens per turn, mostly cached.
- **Model choice through OpenRouter matters:** `openai/gpt-5-mini` produced a broken tool call (arguments cut off) and kept retrying for 10 minutes. Use a Codex model (`openai/gpt-5.3-codex` or newer) and always a `timeout`.
- Codex through warden was not retested end to end: large requests through warden failed on the test machine for reasons outside Codex (investigated separately).

Still to check: pi in safe mode (hosts for the allowlist). Codex: see section 6 of stage 1.

## Open decisions

1. **pi's "done" signal:** watch the pane (leaning) or a small `cbox-mail` command. Decide in phase 5, if it is built.
7. **Decided (2026-12-07): workers before pi.** Phase 4 builds `/team` workers with Claude, Codex and opencode, which all have MCP; they report through team mail (warden mail between sessions of one project, decided 2026-12-07 over a shell-only `cbox-team` command), so the pane-watch question waits. pi became optional: it moves fast (its package was renamed once), has no MCP, runs in normal mode only, and reaches warden through a `models.json` override that can break without an error. It is built only if the worker runs show a need for it; opencode through warden already covers cheaper, different models.
2. **Decided (2026-12-06):** every agent except Claude Code comes from the user's own image, not claudebox's (opencode moved out); no settings per agent. `dockerfile.example` lists them commented out.
3. **Decided (2026-12-06): `cbox codex` gets the MCP servers too.** Codex's `~/.codex/config.toml` is shared by all normal containers, so cbox passes each session's servers (the Mac's relay and warden's) as `-c mcp_servers.<name>={…}` on Codex's command line instead.
6. **Decided (2026-12-06): one rule for every agent, no fallback.** An agent that is missing from the container, not allowed in the mode, or unknown stops the start with how to fix it, whether named at the start (`cbox oc`) or set as `CBOX_AGENT`. `cbox claude` starts Claude Code by name.
4. **Warden in safe mode:** safe containers start no warden, so agents that reach their model through warden run in normal mode only. Reaching warden through the tunnel, like the egress proxy, would change that but widens what safe mode can reach. Decide when phase 4 starts (it matters for opencode workers and Codex workers with an API key, which reach their model through warden; a ChatGPT login doesn't need warden).
5. **Decided (2026-12-06):** Codex stays read-only in stage 1; Claude applies its suggestions. Write tasks (`workspace-write`) can be reconsidered once stage 1 is in use.
