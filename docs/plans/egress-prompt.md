# Plan: ask before a safe container reaches a new host

Status: built on dev, 2026-12-02; Mac-checked: dialog in front, Enter denies, denies stick, Always survives a new session. Not yet checked: the 60 s timeout, statsig.

## Goals

- **Ask instead of fail.** When a safe container wants a host that is not on the allow list, the Mac asks the user. Today the request fails with `403` and the user has to edit `cbox.env` and start a new session.
- **The question comes from the host.** Only the host-side proxy can show it, and only the user can answer it. Nothing in the container can trigger an approval or fake one.
- **A short default list.** By default, allow only what the agents need to run and hosts that only serve downloads. Everything else asks.
- **One prompt per fetch.** In safe sessions Claude Code's WebFetch no longer asks; the host's question is the gate.

Not in this plan: prompts on Linux hosts (blocked hosts stay blocked there, as today).

## Design

### 1. The question

When the egress proxy (`egress_serve` in `cbox.sh`) gets a request for a host that isn't allowed, it holds the connection and shows a native macOS dialog (`osascript`, `display dialog`):

```
cbox: safe container wants to connect

Container:  <name> (safe)
Host:       docs.example.com:443

Allowing lets every program in this container reach this host, not just Claude.

        [ Deny ]   [ This session ]   [ Always ]
```

- **Enter = Deny.** `Deny` is the default and the cancel button. The dialog takes focus, so a stray Enter while typing in the terminal must never approve.
- **Three buttons** (the `display dialog` limit). There is no "Once", because one fetch often opens several connections.
- **Gives up after 60 seconds = Deny**, so an unattended request fails cleanly instead of hanging.
- **The host is shown in ASCII** (IDN as punycode), so a look-alike name can't pass as a familiar one.
- **The port is always shown.** Ports other than 80/443 are approved as `host:port`, the same rule as `CBOX_EGRESS_ALLOW`.

### 2. Answers

| Answer | Effect | Stored |
|---|---|---|
| Deny / timeout | `403` with a note that the user denied it | in memory until the tunnel stops: the same host doesn't ask again this session |
| This session | allowed | in memory until the tunnel stops |
| Always | allowed, now and in later sessions of this container | `$CBOX_WARDEN_DIR/egress-allow/<name>`, one entry per line |

- **Always is per container, not global.** Approving `registry.npmjs.org` for one project leaves the others as they are. `CBOX_EGRESS_ALLOW` in `cbox.env` stays the global list.
- **A separate file, not `cbox.env`.** `cbox.env` is a shell file that cbox sources; rewriting it from a background process is fragile. The per-container file is plain text the user can read and edit; `cbox reset` keeps it, and deleting it forgets every "Always". It lives in the warden folder, which is never mounted, so no container can add to it.
- **Denies stick for the session.** A loop in the container can't keep a dialog on screen until someone clicks the wrong button.

### 3. Many requests at once

- **One dialog at a time.** Others wait in a queue.
- **One question per host.** Further requests for a host whose dialog is open wait for that answer (`threading.Event` per host).
- **Queue cap:** past 5 waiting hosts, new unknown hosts get `403` without a dialog and a line in the tunnel log.

### 4. When there is no dialog

- **Linux, or no GUI session:** no prompt; `403` and the log line, as today.
- **Setting:** `CBOX_EGRESS_PROMPT=on|off` in `cbox.env`, default `on` on macOS. `off` restores today's behavior.
- **Tests** replace the dialog with a command named in `CBOX_EGRESS_DIALOG` (internal, not documented), which prints the answer.

### 5. Default list

| Group | Hosts |
|---|---|
| Claude and its sign-in | `api.anthropic.com`, `claude.ai`, `console.anthropic.com`, `platform.claude.com` |
| opencode (only when `CBOX_AGENT=opencode`) | `opencode.ai`, `models.dev` |
| Downloads | `codeload.github.com`, `*.githubusercontent.com`, `pypi.org`, `files.pythonhosted.org` |

- `github.com`, `api.github.com` and `registry.npmjs.org` leave the default list and ask on first use. "Always" brings back the old behavior for a project in one click.
- `statsig.anthropic.com` is off the list. If Claude Code still contacts it with `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1`, the Mac asks about it; the Mac check settles whether it goes back.
- **Upgrade notice:** the first safe session after the update prints, at session end, which hosts now ask and how to allow them for good.

### 6. WebFetch in safe sessions

Safe sessions start Claude with `WebFetch` allowed, through the `claude --settings` file cbox already passes for mail hooks (merged when both apply). The user's own settings stay untouched. Bash commands like `curl` keep asking in Claude Code as configured.

## Steps

1. **Prompt in the proxy:** dialog, answers, per-host wait, queue cap, sticky denies, `CBOX_EGRESS_PROMPT`, `CBOX_EGRESS_DIALOG`. Unit tests for the decision logic; integration test with a stub dialog (session → `200`, deny → `403` and no second question).
2. **Always file:** read at tunnel start and on each approval; unit tests.
3. **Default list:** new list, opencode hosts by agent, statsig check, upgrade notice.
4. **WebFetch allowed** in safe sessions; unit test on the `--settings` content.
5. **README:** rewrite "Outbound traffic in safe mode".
6. **Mac check (dev branch test):** dialog shows from the background tunnel, takes focus, Enter denies, 60 s timeout, Always survives a new session, `npm install` with `registry.npmjs.org` asking once.

## Open questions

None open.

Settled:
- "This session" lasts as long as the tunnel, which stops when the container's last session closes.
- `display dialog` from the detached tunnel process comes to the front with `activate`; no `System Events` needed.
