# Plan: MCP servers in mcp.json, their rules in warden

Status: proposal, 2026-12-06. Nothing built.

## Goals

- **One place for each question.** `mcp.json` says which MCP servers exist, in the format people already know (and `cbox mcp import` brings in). Warden says what containers may do with them: tokens, which projects get a server, which tools, and which calls need a check or a question on the Mac.
- **Every agent, the same rules.** Claude Code, opencode and Codex all get their MCP servers from cbox. The rules must not depend on one agent's hook system, and nothing in the container can go around them.
- **Rules where the calls pass.** Calls to the Mac's servers pass cbox's relay on the Mac; calls to remote servers with a token pass warden's broker. Both enforce the same rules.
- **Fail closed.** A rule that cannot be checked (a guard that fails, times out or is missing; a question nobody answers) denies.

Not in this plan: warden's own servers (WhatsApp, mail). They are part of cbox, not something the user defines, and keep their resource types.

## Today

- `mcp.json`: the Mac's servers (stdio, run on the Mac through the relay) and remote servers (`url`, reached straight from the container). No rules; every container gets every server.
- Warden `type = mcp`: a remote server defined completely in warden (`url`, `auth`, `secret`), so its token never lands in `mcp.json`, which containers can read.
- Rules on tool calls exist only as Claude Code hooks (`PreToolUse` in Claude's settings). opencode and Codex do not run them.

## Design

### 1. The split

| Question | Where |
|---|---|
| Which servers exist, how they start or where they are | `mcp.json` |
| A server's token | warden |
| Which projects get a server (default: all) | warden (`availability`, `.cbox`) |
| Which tools, which calls need a check or a question | warden |

A warden resource names its server; the name is the link:

```ini
# warden resources
[calendar]
type     = mcp
server   = iMCP                        # the server's name in mcp.json
tools    = deny contacts_* reminders_delete*
guard    = events_create|events_update|events_delete  python3 -I ~/bin/calendar-guard.py
```

`type = mcp` keeps its name and now means "warden's rules for an mcp.json server": a token, rules, or both. One server, at most one resource.

### 2. Tokens

The server is listed in `mcp.json` with its URL only. Warden holds the token under a resource that names it:

```json
"linear": { "url": "https://mcp.linear.app/mcp" }
```

```ini
[linear]
type   = mcp
server = linear
auth   = bearer                  # bearer | basic | header:<Name> | query:<param>
secret = cbox.warden.linear
```

- A remote server with a warden resource is never reached straight from the container: the container gets a warden URL instead (as today for `type = mcp`), and the broker adds the token and applies the rules.
- A token in `mcp.json` itself (`headers`) keeps the warning it has today ("readable inside the container; keep the token in warden"), now with the exact resource to add.
- Remote servers without a resource stay as they are: straight from the container, no rules.

### 3. Rules

- **`tools = allow …` / `deny …`**: glob patterns on tool names. Denied tools are also left out of `tools/list`, so agents do not try them.
- **`guard = <tools> <command>`**: for each matching `tools/call`, warden runs the command on the Mac. Input and output follow Claude Code's hook format, so existing hook scripts work with few changes:
  - stdin: `{"tool_name": "mcp__<server>__<tool>", "tool_input": {…}, "cbox": {"container": "…", "project": "…"}}`
  - stdout: `{"hookSpecificOutput": {"permissionDecision": "allow" | "deny" | "ask", "permissionDecisionReason": "…"}}`
  - A guard that needs to ask the server itself (e.g. "which calendar is this event in?") gets a command in `CBOX_MCP_CONNECT` that speaks to the same server on the Mac.
- **Deny**: the agent gets an MCP tool error with the reason. Every agent shows it like any failed tool call.
- **Ask**: a dialog on the Mac, like safe mode's egress prompt: container, project, server, tool and the guard's reason, with Allow and Deny. No answer within 60 s: deny.
- **Per project**: `availability = project` works as for other resources. A project without the grant does not get the server at all.

### 4. Enforcement

- **Mac servers (stdio)**: the relay's host side (`serve` in `cbox.sh`) reads the client-to-server JSON-RPC lines, holds each `tools/call` until warden's rules say allow, answers denied calls itself, and filters `tools/list` answers.
- **Remote servers with a resource**: the broker does the same on the HTTP requests (MCP over HTTP sends JSON-RPC in POST bodies).
- Both run on the Mac, outside every container.

### 5. Safety of the link

- A warden resource whose `server` is not in `mcp.json` (renamed, deleted, typo): a warning at every session start and in `cbox warden list`, until fixed. Its rules would otherwise silently stop applying.
- `cbox mcp` marks each server: `rules: calendar` or `no rules`, and `token: warden` where it applies.
- The guard command comes from warden's resources file, which no container can see or edit (warden already checks this and stays off otherwise).

### 6. Migration

- `type = mcp` with `url` and no `server` (today's form) keeps working until 2027-02-28, with a note after the session: move the URL into `mcp.json` and add `server = <name>`. `cbox warden edit`'s template shows the new form.
- Claude Code hooks that guard MCP tools keep working. Once the warden rules are checked on the Mac, remove the hook; while both exist, a call may be asked about twice.

## Tests

- Unit: rule parsing; glob allow/deny; `tools/list` filtering; guard allow/deny/ask/fail/timeout; the dialog's timeout denies; a resource without its server warns; `cbox mcp` markers; the compat form.
- Relay: a fake stdio server and client through `serve`, with a denied call answered by the relay and an allowed one passed unchanged.
- Broker: the same over HTTP with a fake remote server.
- Mac: Claude, opencode and Codex each try a denied call and an asked call against a real Mac server.

## Open questions

- Should a guard see which agent made the call? The relay knows the container, not the agent; a session could pass it along.
- Rules for warden's own servers (WhatsApp, mail) later, in the same format?
- An "Always" answer in the dialog, as for egress, or once only?
