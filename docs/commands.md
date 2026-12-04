# Commands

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
| `cbox account` | List saved Claude accounts; `add <name>`, `use <name>`, `remove <name>` (see [Several Claude accounts](accounts.md)) |
| `cbox warden` | List credential resources (APIs, storage, ssh keys, MCP servers, WhatsApp chats, mail groups) and what this project gets (see [Credentials (warden)](warden.md)) |
| `cbox warden edit` | Define resources the container may use |
| `cbox warden secret set <resource>` | Store a resource's secret in the macOS Keychain (Linux: keyring) |
| `cbox warden approve` | Approve what this project's `.cbox` asks warden for |
| `cbox warden test <resource>` | Check a resource from the host |
| `cbox warden whatsapp pick <resource>` | Choose the WhatsApp chats Claude may read (read-only) |
| `cbox warden mail [show <thread>\|-f]` | Read what agents sent each other; `resume <thread>` lets a paused thread go on (see [Agent mail](warden.md#agent-mail)) |
| `cbox warden log` | Show recent broker requests |
| `cbox version` | Show the version; with `-v` also the path of the running script |
