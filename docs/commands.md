# Commands

`cbox help` shows the commands; `cbox help warden`, `cbox help account` and `cbox help mcp` show one area each.

**Start a session.** The words `safe`, `shell` and an agent's name (`oc`, `codex`) combine, in any order, with each other and with the start options: `cbox safe shell`, `cbox shell safe` and `cbox oc safe --keep` all work.

**Continue a session.** `resume` works the same for every agent; cbox turns it into the agent's own words:

| Command | Continues |
|---------|-----------|
| `cbox resume` | a session you pick from a list (Claude Code, or the agent `CBOX_AGENT` names) |
| `cbox resume <id>` | that session |
| `cbox resume --last` | the most recent session |
| `cbox codex resume`, `cbox oc resume --last`, `cbox safe codex resume <id>` | the same for another agent, or in safe mode |

opencode has no list to pick from at its start: start it with `cbox oc` and pick one with `/sessions`. Safe containers keep their own sessions, so `cbox safe resume` lists only that project's safe ones.

**Words for the agent.** After an agent's name, the first word that is not one of cbox's goes to the agent, with everything after it: `cbox claude --model opus`, `cbox codex exec "…"`. Put cbox's words first (`cbox safe codex …`); for a word cbox would take itself, such as `-v` or `resume`, use `--`: `cbox codex -- -v`.

| Command | Description |
|---------|-------------|
| `cbox` | Start or enter this project's container (Claude Code) |
| `cbox safe` | The same, sandboxed (see [Normal and safe mode](modes.md)) |
| `cbox shell` | A zsh shell instead of the agent, in the container's mode (a new one is normal) |
| `cbox safe shell` | A zsh shell in a safe container |
| `cbox oc` | opencode instead of Claude Code, once you added it to your image ([more coding agents](image.md#your-own-additions-to-the-image)) |
| `cbox codex` | Codex instead of Claude Code (`cbox safe codex` in safe mode), once you added it to your image; see [Codex](codex.md) |

`cbox help` lists only the agents your image has. An agent that is not in the container (named at the start or set as `CBOX_AGENT`) stops the start and says how to add it. `cbox claude` starts Claude Code when `CBOX_AGENT` names another agent.

**Options for a start**

| Option | Description |
|--------|-------------|
| `-v`, `--verbose` | Show all output (updates, sync, relay status) |
| `--keep` | Keep the container running 10 minutes (`CBOX_KEEPALIVE_SECONDS`) after you leave, e.g. for follow-up `exec` calls. The older `cbox keepalive` still works |
| `--account <name>` | Use this saved Claude account for this start (see [Several Claude accounts](accounts.md)) |
| `--awake`, `--no-awake` | Keep this computer awake during the session, or not (default: `CBOX_AWAKE`) |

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
| `cbox update` | Force-update the coding agents inside a running container |
| `cbox doctor` | Run environment diagnostics: where your settings, data and logs are, companion tool status and, on macOS, whether Apple container is up to date |
| `cbox mcp` | Show host MCP servers and relay status |
| `cbox mcp import` | Import MCP servers from Claude Desktop / Claude Code on the host |
| `cbox account` | List saved Claude accounts; `add <name>`, `use <name>`, `remove <name>` (see [Several Claude accounts](accounts.md)) |
| `cbox warden` | List credential resources (APIs, storage, ssh keys, MCP servers, WhatsApp chats, mail groups, spoken replies) and what this project gets (see [Credentials (warden)](warden.md)) |
| `cbox warden edit` | Define resources the container may use |
| `cbox warden secret set <resource>` | Store a resource's secret in the macOS Keychain (Linux: keyring) |
| `cbox warden approve` | Approve what this project's `.cbox` asks warden for |
| `cbox warden test <resource>` | Check a resource from the host |
| `cbox warden tools <resource>` | An MCP server's tools and their arguments, and what the rules do with each |
| `cbox warden whatsapp pick <resource>` | Choose the WhatsApp chats Claude may read (read-only) |
| `cbox warden mail [show <thread>\|-f]` | Read what agents sent each other; `resume <thread>` lets a paused thread go on (see [Agent mail](warden.md#agent-mail)) |
| `cbox warden log` | Show recent broker requests |
| `cbox version` | Show the version; with `-v` also the path of the running script |
