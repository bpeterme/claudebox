# Host MCP servers

Some MCP servers only work on the Mac itself — [iMCP](https://github.com/mattt/iMCP)
(Reminders, Calendar, Contacts, Messages), anything that talks to a macOS app or the
Keychain. List those in `~/.config/claudebox/mcp.json`, in the usual format:

```json
{
  "mcpServers": {
    "imcp": { "command": "/Applications/iMCP.app/Contents/MacOS/imcp-server" }
  }
}
```

Or import them from Claude Desktop / Claude Code on the host with `cbox mcp import`.
Every agent gets them: Claude Code in its `~/.claude.json`, opencode through an extra
config file cbox writes in the container (`OPENCODE_CONFIG`, merged over your own),
Codex as `-c mcp_servers.<name>=…` on its command line when `cbox codex` starts it
(your `~/.codex/config.toml` stays untouched; a name with a `.` is skipped for Codex).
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
| Needs macOS (apps, Keychain, local hardware) | `~/.config/claudebox/mcp.json` (host) |
| Works on files or repositories (filesystem, git, …) | Inside the container: the project's `.mcp.json` or `claude mcp add` — a host server would see host paths, not `/Workspace` |
| Remote (`https://…`) without a token | `mcp.json` (passed through as-is) or inside the container |
| Remote with an API key or token | `mcp.json` with the URL only, and its token in a warden resource with `type = mcp` (see [Credentials](warden.md)) — the token stays on the host |
| WhatsApp chats | A warden resource with `type = whatsapp` (see [WhatsApp chats](warden.md#whatsapp-chats)) — only the chats you choose, per project |

**Rules.** Which tools a server offers, which calls need a check or your answer
on the Mac, and which projects get it at all: that is warden's part, a
`type = mcp` resource that names the server (see [MCP servers in Credentials](warden.md)).
The rules hold for every agent and for anything else in the container.

A remote entry in `mcp.json` without a warden resource is copied into the
container as-is, `headers` included — anything in them is readable there, and
cbox warns about it.
URLs on the host's `localhost` are not supported and are skipped with a warning.
Host MCP servers are not available in safe mode.

## Troubleshooting host MCP servers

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
