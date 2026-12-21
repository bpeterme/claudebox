# Plan: agent updates that never hold up a session start

Status: plan, 2026-12-21. Not started.

## Problem

The day's first start in each container runs `npm update -g` for the agents (`_cbox_maybe_update`) before the session opens. On a slow or metered connection, such as a phone hotspot on a train, the start waits at "checking for claude updates..." for as long as npm takes. There is no time limit and no way past it.

## Goals

- **A session opens within seconds, on any connection.** The update never decides when you can start working.
- **Updates still arrive by themselves**, at most one start later than today.
- **No half-installed agent.** Whatever is cut short is something that is safe to cut short.

Not in this plan: detecting metered connections; throttling npm's bandwidth; cbox's own update (Homebrew) and image rebuilds.

## Idea: split the update into download and install

Today's single step does two things with different risks:

| Phase | Needs network | Time | Safe to stop halfway |
|---|---|---|---|
| Download (fetch the new versions into the npm cache) | yes | seconds to minutes | yes: the cache only gains files |
| Install (replace the agent in the container from the cache) | no | a few seconds | no: can leave the agent broken |

So: download in the background or with a time limit; install only from the cache, at the start, never cut short.

## How it works

### Normal mode

1. **Start: install what is ready.** If the shared cache holds a download newer than this container's last install, cbox runs `npm update -g --offline <pkgs>` before the session opens. No network, a few seconds. No ready download: nothing runs, no spinner.
2. **Session runs: download in the background.** Once a day per computer (not per container), after the agent started, cbox starts a background job: `npm install -g --prefix <scratch> <pkgs>` in the container, then deletes the scratch folder. This resolves the full package tree, including platform packages such as Claude Code's native binary, and leaves every file in the shared cache (`/opt/npm-cache`). The installed agent is not touched while it runs.
3. **Done:** the job writes a marker in `$CBOX_DATA_DIR` (date, versions). The next start in any normal container installs it (step 1).

The background job:
- takes the existing update lock (`update.lock`), so only one download per computer runs; a second session sees the lock and does not wait for it.
- runs in its own process session (setsid, as the detach keeper does), output to the session log, so closing or detaching the terminal doesn't end it.
- is simply lost if the container stops first (last session ends). Nothing is half done: the next session tries again.

### Safe mode

npm stays closed while the agent runs, as today. So the download can't move into the background there:

1. A fresh marker from a normal container (today's): install offline from the shared cache's copy, as in normal mode. No npm window at all. This also means safe containers usually reach npm less often than today.
2. No fresh marker: the download runs at the start, as today, but **with a time limit** (`CBOX_UPDATE_TIMEOUT`, default 20 s). Within the limit: install offline, open the session. Over the limit: stop the download, close the npm window, open the session with one line: `⚠  Skipped the claude update: slow connection — tried again next start`.

### `cbox update`

Stays as it is: a full update in the foreground, no time limit. You asked for it, so you wait for it.

## Notices

- Normal mode: nothing during the session. One line at session end only if the download failed for 3 days in a row (rule: notices at session end, terse).
- Safe mode: the skip line above, when the time limit hit.
- `cbox -v` shows npm's output for both phases, as today.

## Settings

- `CBOX_UPDATE_TIMEOUT` (seconds, default `20`): the time limit for downloads at the start (safe mode). `0` = no limit, today's behavior.

## Open questions

1. **Bandwidth during the session.** The background download still uses the hotspot while you work, competing with the agent's own traffic. Enough to accept, or also a way to skip downloads for a day (for example `cbox update --later`)?
2. **Install at start in normal mode, or in the background too?** Installing while the agent runs replaces files under a running process. That usually works on Linux, but an agent that loads files later could break mid-session. The plan installs at the start (a few seconds) to stay safe.
3. **Disk.** The scratch install is a second copy of the agents for a few seconds, about the size of one agent install. Fine for the container's disk?

## Changes in cbox.sh

- `_cbox_maybe_update` → `_cbox_update_install` (offline install at start, marker vs. container stamp) and `_cbox_update_prefetch` (download, background in normal mode, time limit in safe mode).
- `_CBOX_UPDATE_SCRIPT` split into an install script (`--offline`) and a download script (scratch prefix; cleanup of cache files older than two days stays there).
- The day stamp moves from per-container in `$TMPDIR` to per-computer in `$CBOX_DATA_DIR` for downloads; per container for installs.
- The time limit runs on the host side (kill the `exec` after N seconds), so it also works when the container's `timeout` is missing.

## Docs

`docs/how-it-works.md` (updates line), `docs/modes.md` (npm line for safe mode), `docs/configuration.md` (`CBOX_UPDATE_TIMEOUT`, marker in `CBOX_DATA_DIR`), CHANGELOG.

## Tests

With a stubbed `container`:
- Normal: start with a ready marker runs only the offline install, before the agent; without one, nothing runs before the agent.
- Normal: the download starts after the agent, once per computer per day, under the lock; a second session doesn't wait for it; it never touches the installed agent.
- Safe: fresh marker → offline install, no npm window; no marker → download with the window, then install.
- Safe: a download slower than the time limit is stopped, the window closes, the session opens, the skip line shows, and the next start tries again.
- `CBOX_UPDATE_TIMEOUT=0` waits as today; `cbox update` has no limit.
- A failed or stopped download leaves no marker.
