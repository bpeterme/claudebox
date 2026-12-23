# Several Claude accounts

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

- A Claude session switches with `/cbox:account <name>` while it runs (see [Switching during a session](#switching-during-a-session)). `cbox account use` applies from the next session start; no container is recreated.
- The session also gets the account's name as `CBOX_ACCOUNT` (never the token), e.g. for your statusline script: `[ -n "$CBOX_ACCOUNT" ] && printf ' | %s' "$CBOX_ACCOUNT"`. After `/account`, the new name is in `~/.cache/cbox/account.<session id>` (the statusline gets the session id as `session_id`).
- `cbox --account <name>` uses another saved account for this start only, e.g. when the pinned one's usage is spent. The pin and the default stay; the next plain `cbox` is back on them. Tab offers the other saved accounts.
- A `claude -p` that the agent starts (e.g. from its Bash tool) uses the same account as the session. Claude Code keeps the token out of its tools' shells, so cbox's `claude` command in the container takes it from the session.
- A `claude` that runs detached from the session (`setsid`, an orphaned `nohup … &`, a daemon) cannot reach the session's token. With an account in use, it stops with a message instead of using Claude Code's saved login, which may be another subscription. A program that detaches its agents passes `CLAUDE_CODE_OAUTH_TOKEN` on to them before it detaches. The `.cbox` on-start script gets the token from cbox.
- Tokens from `claude setup-token` last a year and do not rotate. From about a month before, the end of each session says how to renew one: `claude setup-token` again, then `cbox account add <name>` with the same name. Your own steps (e.g. where you keep tokens) can go into `CBOX_ACCOUNT_RENEW` in `cbox.env`; cbox shows them along.
- Tokens are saved in `$CBOX_DATA_DIR/accounts/<name>/token`, outside every folder a container mounts. A Claude session that goes through warden never gets a token; one that connects directly gets only the token of the account it uses.
- While accounts are saved, `/login` inside a container has no effect on which account is used. Claude features that need a claude.ai sign-in (such as Claude in Chrome) do not work with these tokens.
- Saved accounts are per machine: claudedot does not sync them. A token works on every machine, so you can keep it in a keychain and add it on each one without seeing it, e.g. `security find-generic-password -s claude-token-work -w | cbox account add work`. A token per machine instead lets you revoke one machine alone.
- Without saved accounts, nothing changes: containers use Claude Code's own login.

## Switching during a session

```text
/cbox:account              which account this session uses, and the others
/cbox:account personal     switch to personal: the next reply already uses it
```

Type `/cbox:account` and a space to see the names of your saved accounts next to it. An account you add during a session shows there from the next one.

- Your Mac asks first ("cbox: switch the Claude account?"), because code in the container could ask for a switch too. Only that session switches; other sessions keep their account, and the pin stays.
- In an SSH login, and on Linux, cbox asks in the terminal instead: the session makes way for the question, and comes back after your answer. Type `y` to switch; anything else, or no answer within 60 seconds, keeps the account. This applies to sessions started with this version of cbox or later.
- It works because Claude Code's calls go through warden, cbox's broker on your Mac: the session holds a placeholder, and warden adds the token of the session's account to each call. You need no warden resources for this.
- The first reply after a switch takes a little longer: the new account starts without Claude's cache of the conversation.
- Each start checks that a call gets through warden to Anthropic. If it does not (a network problem on the Mac), that session connects directly, as before, and `/cbox:account` says how to switch instead: quit, `cbox --account <name>`, then `cbox resume`.
- Voice input (`/voice`) works on the switched account too. Claude Code sends dictation to Anthropic itself, not through warden's address, so in sessions with voice input (`CBOX_AUDIO`) cbox routes Claude's connections to `api.anthropic.com` through warden as well. For that, warden makes a certificate authority of its own on first use, valid for `api.anthropic.com` only. Its key stays on your Mac, in warden's folder (`anthropic-ca/`); only the claude process trusts it, not your Bash commands, and connections to other hosts go out directly.
- If three calls in a row fail during a session, your Mac shows a notification; a single failed call on shaky wifi does not count, because Claude Code tries it again itself. Quit and run `cbox resume`: that start connects directly, and the start after it tries warden again.
- Not in safe mode, and not for `cbox shell`: those always connect directly.

## One account per project

A project can always use one account, whatever `cbox account use` says. In its `.cbox`:

```ini
[container]
  account = work
```

- A new container takes the pin. When you add, change or remove the pin later, the next `cbox` start asks whether to use it. You answer on the Mac, so code in the container that edits `.cbox` cannot switch accounts by itself. The session start says which account a container uses.
- A machine without that account stops with what to do (`cbox account add work`). It never falls back to another account, which would bill the wrong subscription.
- `cbox account` shows which projects pin an account; a pinned account cannot be removed.
