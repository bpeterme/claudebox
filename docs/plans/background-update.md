# Plan: agent updates that never hold up a session start

Status: built 2026-12-21 on dev; waits for the Mac check (dev branch test).

## Problem

The day's first start in each container ran `npm update -g` for the agents before the session opened. On a slow or metered connection, such as a phone hotspot on a train, the start waited at "checking for claude updates..." for as long as npm took. There was no time limit and no way past it.

## Goals

- **A session opens within seconds, on any connection.** The update never decides when you can start working.
- **Updates still arrive by themselves**, at most one start later than before.
- **No half-installed agent.** Only what is safe to cut short gets cut short.

Not in this plan: detecting metered connections; cbox's own update (Homebrew) and image rebuilds.

## Decided

- No way to put off downloads for a day; the background download may use the connection while you work (user, 2026-12-21).
- Install at the session start, never during a session (user, 2026-12-21). Installing at session end was considered: it saves the few seconds, but runs when the lid is about to close, so an install is cut off more often, and it needs the start as a fallback anyway.
- The scratch install's temporary second copy of the agents on disk is fine (user, 2026-12-21).

## Idea: split the update into download and install

| Phase | Needs network | Time | Safe to stop halfway |
|---|---|---|---|
| Download (fetch the new versions into the npm cache) | yes | seconds to minutes | yes: the cache only gains files |
| Install (replace the agent from the cache) | no | a few seconds | no: can leave the agent broken |

So: download in the background or with a time limit; install only from the cache, at the start, never cut short.

## How it works

One script in the container (`_CBOX_UPDATE_SCRIPT`, as root) with actions; cbox runs it per session start under the host's update lock.

1. **Install (every start, when no other session uses the container).** `.cbox/ready` in the cache lists the date and `package version` of the last download. Every installed agent with a newer version there is installed with `npm install -g --offline pkg@version`. Never an older one (`sort -V`), so `cbox update` or a safe container's own download is not undone. A marker (`/root/.cbox-update-installing`) is set first and removed after: an install cut off (Ctrl+C, Mac shut down) is repeated at the next start. A failed install says: "Try again: cbox update". With another session in the container, nothing is installed under its agent: only `check`.
2. **Download due?** The script's exit code says whether `.cbox/ready` is from today (UTC).
3. **Normal mode: download in the background.** `background` takes a lock in the shared cache (`.cbox/download.lock`, taken over after 70 minutes), and starts `download` under `nohup setsid`, as on-start scripts run. The download runs `npm install -g --prefix <scratch> --ignore-scripts` for the installed agents only, so every file (with the platform packages, e.g. Claude Code's native binary) lands in the cache while the installed agents stay untouched; then it writes `.cbox/ready` and deletes the scratch folder. Limit: one hour. It ends with the container (last session): the cache keeps what it got, the next session goes on.
4. **Safe mode: download at the start, within `CBOX_UPDATE_TIMEOUT` (20 s).** npm is closed while the agent runs, so it can't go to the background. The safe container's own cache is seeded from the shared one whenever that has a newer `.cbox/ready`: a normal container's download of the day means no npm at all. Otherwise the npm window opens (as before: only with no other session), the download runs with `timeout`, the window closes, and the start installs what it got. Over the limit: "⚠  Skipped the claude update: slow connection — tried again next start".

`cbox update` stays a full `npm update -g` in the foreground, no time limit.

## Checked by hand (Linux, real npm)

Offline install from the cache after a scratch install works, also for packages with platform binaries (esbuild); an uncached version fails at once (0.2 s) and keeps the installed one. Claude Code's and opencode's postinstall scripts copy from their platform package and need no network. The no-op install takes about 0.1 s.

## Mac checks still open

- The background download survives the end of the `exec` that started it (as on-start scripts do) and ends with the container.
- A safe session on a slow connection starts after about 20 s with the skip line.
- `container exec` passes the script's exit codes (3, 4, 124) through.

## Tests

Host side, with a stubbed runtime: install, then background when due; check only with another session; failed install message; safe: proxy, npm window only during the download, limit 20/0/custom, slow connection skip, no download with another session or without the proxy; the lock on every way out. The script, run with sh and stubbed npm/node/timeout/setsid: download only for installed agents, into scratch, list written, cut-off download keeps the old list, cleanup spares `.cbox`; install newer only, no downgrade, no npm when up to date, due/not due, marker repeat and keep on failure; safe seeding from a read-only shared cache, own newer download kept; background lock, stale lock, not twice a day; `cbox update`.
