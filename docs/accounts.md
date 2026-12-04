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

- Each session start hands Claude Code its account's token (`CLAUDE_CODE_OAUTH_TOKEN`). A switch applies from the next session start; no container is recreated.
- The session also gets the account's name as `CBOX_ACCOUNT` (never the token), e.g. for your statusline script: `[ -n "$CBOX_ACCOUNT" ] && printf ' | %s' "$CBOX_ACCOUNT"`.
- `cbox --account <name>` uses another saved account for this start only, e.g. when the pinned one's usage is spent. The pin and the default stay; the next plain `cbox` is back on them. Tab offers the other saved accounts. A running session keeps its account: quit, start with `--account`, then `/resume`.
- A `claude -p` that the agent starts (e.g. from its Bash tool) uses the same account as the session. Claude Code keeps the token out of its tools' shells, so cbox's `claude` command in the container takes it from the session.
- A `claude` that runs detached from the session (`setsid`, an orphaned `nohup … &`, a daemon) cannot reach the session's token. With an account in use, it stops with a message instead of using Claude Code's saved login, which may be another subscription. A program that detaches its agents passes `CLAUDE_CODE_OAUTH_TOKEN` on to them before it detaches. The `.cbox` on-start script gets the token from cbox.
- Tokens from `claude setup-token` last a year and do not rotate. From about a month before, the end of each session says how to renew one: `claude setup-token` again, then `cbox account add <name>` with the same name. Your own steps (e.g. where you keep tokens) can go into `CBOX_ACCOUNT_RENEW` in `cbox.env`; cbox shows them along.
- Tokens are saved in `$CBOX_DATA_DIR/accounts/<name>/token`, outside every folder a container mounts. A container only gets the token of the account it uses.
- While accounts are saved, `/login` inside a container has no effect on which account is used. Claude features that need a claude.ai sign-in (such as Claude in Chrome) do not work with these tokens.
- Saved accounts are per machine: claudedot does not sync them. A token works on every machine, so you can keep it in a keychain and add it on each one without seeing it, e.g. `security find-generic-password -s claude-token-work -w | cbox account add work`. A token per machine instead lets you revoke one machine alone.
- Without saved accounts, nothing changes: containers use Claude Code's own login.

## One account per project

A project can always use one account, whatever `cbox account use` says. In its `.cbox`:

```ini
[container]
  account = work
```

- A new container takes the pin. When you add, change or remove the pin later, the next `cbox` start asks whether to use it. You answer on the Mac, so code in the container that edits `.cbox` cannot switch accounts by itself. The session start says which account a container uses.
- A machine without that account stops with what to do (`cbox account add work`). It never falls back to another account, which would bill the wrong subscription.
- `cbox account` shows which projects pin an account; a pinned account cannot be removed.
