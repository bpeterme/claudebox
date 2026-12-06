# Plan: MCP servers in mcp.json, their rules in warden

Status: sections 1–7 built on dev, 2026-12-06, not yet checked on the Mac. The old form's note shows in `cbox warden list` and the docs, not after each session. Section 7 replaced section 3's guard command with a file in the guards folder before release. Not built from section 7: "is not" in `require` (open question).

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
require  = events_create calendar=Work
ask      = events_update events_delete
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

### 7. Rules without a script

Most rules should not need a script. A guard script is one more thing to write, keep and put somewhere safe, so the common cases become plain rules. Nothing here knows a particular server: every MCP server receives the same thing, a tool name and a JSON object of arguments, and the rules look only at that.

- **`require = <tools> <argument>=<pattern> …`**: the named tools may be called only with these argument values. Several lines are allowed (continuation lines, as elsewhere in the resources file).
  - Patterns use `*` and `?`, as in `tools`. Text, numbers and true/false are compared as text.
  - A list argument matches only if every item does.
  - A missing argument does not match, so the call is denied (a server's default, like "the default calendar", is not known to warden).
  - Nested arguments by dotted name: `options.calendar=Work`.
  - A value with a `..` path segment never matches a pattern with `*`, so `path=/data/notes/*` cannot be left with `../`.
  - Examples: `events_create calendar=Work`, `create_issue owner=my-org`, `write_file path=/data/notes/*`, `post_message channel=#bots`.
- **`ask = <tools>`**: these calls always open the dialog on the Mac (section 3), without a script.
- **Order:** `tools`, then `require`, then `guard`, then `ask`. The first denial ends the check; a call in `ask`, or one a guard answers with "ask", is asked about.
- **What plain rules cannot do:** decide on the server's current data. A call that carries only an ID (an event, an issue, a file handle) says nothing about what the ID points to. Without a guard, such calls can be asked about or denied, not checked.

**The guard folder.** When a script is needed, it lives in warden's own folder, `$CBOX_WARDEN_DIR/guards/`, which no container can see (as for the resources file). `guard = <tools> <file>` names a file there, nothing else:

- No paths: a name with `/` or `~` is refused, with the folder to use, so no guard can run from a folder a container can write to. Nobody has to remember a convention; `cbox warden edit` and `cbox warden list` show the folder.
- `.py` runs with `python3 -I`, `.sh` with `sh`; any other file runs directly and must be executable (`cbox warden test` says so if it is not).
- Input, output, `CBOX_MCP_CONNECT` and fail-closed stay as in section 3.
- The command form built in section 3 (`guard = <tools> <command>`) is replaced before release, so it needs no compat.

**Which arguments a server takes.** `cbox warden tools <resource>` lists the server's tools with their arguments (name, type, required), from the schema every MCP server publishes, and marks what the resource's rules do with each tool: denied, required values, guard, ask. It starts a server on this Mac the way the relay does, and reaches a remote one through the broker with its token. Writing `require` should not mean guessing argument names.

## Tests

- Unit: rule parsing; glob allow/deny; `tools/list` filtering; guard allow/deny/ask/fail/timeout; the dialog's timeout denies; a resource without its server warns; `cbox mcp` markers; the compat form.
- Relay: a fake stdio server and client through `serve`, with a denied call answered by the relay and an allowed one passed unchanged.
- Broker: the same over HTTP with a fake remote server.
- Section 7: `require` with text, numbers, lists, nested names, a missing argument and a `..` path; `ask` without a guard; the order of the checks; a guard name with a path is refused; `.py`/`.sh`/executable guards; `cbox warden tools` against a fake stdio server and a fake remote one.
- Mac: Claude, opencode and Codex each try a denied call and an asked call against a real Mac server.

## Open questions

- Should a guard see which agent made the call? The relay knows the container, not the agent; a session could pass it along.
- Rules for warden's own servers (WhatsApp, mail) later, in the same format?
- An "Always" answer in the dialog, as for egress, or once only?
- Should `require` also offer "is not" (`calendar!=Private`), or is allow-only enough?
