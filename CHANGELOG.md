# Changelog

What changed for you in each release. Newest first; releases are named by date.

## 2026-12-25

- **A failed update download no longer puts you back on an old Claude Code:** when the day's download failed or its session ended too early, a new or reset container could start with the version from your last `cbox rebuild`, days old. Now the last complete download stays until a newer one is complete, and every container installs at least that.
- **`cbox update` counts for all your containers:** the version it downloads is now also installed in the others at their next start, instead of only in the project where you ran it. In a safe container it still updates only that one.
- **A cut-off download starts again after about two minutes, not 70:** a session that ended during the download blocked new downloads on this computer for over an hour. And one agent's failed download no longer holds up the others.
- **cbox tells you when an update did not download:** one line at the session's end, with npm's reason. Until now it was only in a log in the container.

## 2026-12-23

- **No more "Claude lost its connection through warden" after a single wifi hiccup:** one failed call was enough for the notification, the message at the session's end and a next start without live account switching, even when Claude went on working. Now it takes three failed calls in a row, and any call that gets through starts the count again.

- **`/cbox:account <name>` works in an SSH login, and on Linux:** the question "switch the Claude account?" opened as a dialog on the Mac's own screen, where nobody saw it over SSH, so the switch never happened; Linux could not ask at all. Now cbox asks in the terminal you are in, then brings the session back. On the Mac itself, the dialog stays.

- **`/cbox:account` shows your account names as you type:** after the command and a space, Claude Code now shows, for example, `[personal | work]` instead of `[name]`.

## 2026-12-22

- **No more "hosts[*]: unbound variable" when a session ends:** on macOS, cbox printed this line when no agent needed internet hosts of its own, for example without Codex in the image. It was harmless; now it is gone.
- **`cbox --keep` no longer stops a session you started since:** its 10-minute timer stopped the container even when you were working in it again. Now a new session ends the timer, and it never stops a container that is in use.
- **Git warnings of a detached session reach you:** when a session ended without a terminal, a warning about new git settings that would run commands on your Mac went only to a log. Now the project's next `cbox` shows it, with the offer to restore, before the container starts.
- **`cbox doctor` checks everything even when something is missing:** it stopped halfway, without a word, when `~/.config/claudebox/library` did not exist or, on a Mac, Apple's container tool was not installed.
- **`cbox update` in safe mode no longer quits without a word:** it did when another session was open. And when npm fails or you press Ctrl+C, it now says so and closes npm's way out of the safe container right away.

## 2026-12-20

- **A slow connection no longer holds up the start:** on a phone hotspot, the day's first session waited for Claude Code's update (and Codex's or opencode's) to download. Now a normal session downloads it in the background while you work, and the next start installs it in a few seconds, without the network. A safe session still downloads at its start, but for at most 20 seconds (`CBOX_UPDATE_TIMEOUT`); slower, it starts without the update and says so. An install cut off halfway is repeated at the next start, and nothing is replaced under a running agent. `cbox update` still updates right away.
- **A failed update no longer ends cbox without a word:** when the day's agent update failed, cbox quit right after starting the container and left you at the prompt. Now a failed update never stops the session from starting.
- **An agent that ends right at its start leaves its message on the screen:** after a full-screen agent, cbox clears the screen to put the prompt at the top; when Claude Code (or Codex or opencode) ended within seconds, that clear also wiped the error it printed. Now its output stays.
- **Codex can save its config again when `config.toml` links into your dotfiles:** trusting a folder failed with "failed to persist config.toml", because only the file reached the container, not its folder. Now a file linked from an agent's folder brings its dotfiles folder along, if that folder holds nothing else: never your keys, a `.git` or other files. Otherwise cbox says after the session what to move. Run `cbox reset` in a project to get it there.

## 2026-12-20

- **cbox's start output stays, and the prompt is back at the top:** since sessions run detachable, cbox's start output was gone during the session, and after it ended the prompt sat at the bottom of an empty screen below `[EOF - dtach terminating]`. Now the start output is in the scrollback, one scroll up, and that line is gone. After a full-screen agent (Claude Code with `"tui": "fullscreen"`, Codex, opencode) the prompt starts at the top; after `cbox shell` or Claude Code's inline view, their last output stays on the screen.


- **No more endless "syncing config..." in an SSH login:** when the config sync could not log in to git, for example because macOS keeps the keychain with your SSH key's passphrase locked in an SSH login, cbox waited for a passphrase prompt you could not see. Now the session starts within seconds with your local config and says what to do: `security unlock-keychain` in an SSH login, `ssh-add` elsewhere. Any other failed pull at the start is shown too, instead of hidden. Needs the cdot of the same day. See "Starting cbox in an SSH login" in the commands docs.

## 2026-12-20

- **Leave a session running, and come back to it from any terminal:** closing the window, losing the SSH connection or typing `/cbox:detach` in Claude Code no longer ends the session: the agent keeps working in the container. `cbox attach` brings you back to it, from the Mac, an SSH login or another tab, and takes it over from a terminal that still shows it. `cbox list` shows the running sessions. `/exit` or `cbox stop` ends a session. Run `cbox rebuild`, then `cbox reset` in a project, to get it there (the image now has `dtach`).
- **cbox works over SSH:** in an SSH login on the Mac, `cbox list`, `cbox stop`, `cbox resume` and new sessions no longer claim the container system is not running while it is. cbox now also counts it as running when `container ls` works.

## 2026-12-17

- **cmux 2.0:** each session passes its cmux terminal (`CMUX_TUI_TERMINAL_ID`) to host MCP servers too, so cmux-safe-mcp's pane tools work with cmux 2.0. The relay restarts once by itself.

## 2026-12-16

- **Two sessions starting at once share one update:** when a second cbox session starts while the first is still updating Claude Code (or Codex or opencode), it now waits for that update instead of running its own next to it. In the same container it then starts right away; in another container it installs from the download the first one just made. A session that never finishes its update holds the others for at most 10 minutes.

## 2026-12-13

- **Every container gets the daily update:** Claude Code (and Codex or opencode) used to update once a day per Mac, so a second container started the same day kept its older version. Each container now updates at its first start of the day, and a new container at its very first start.
- **Updates download once, not once per container:** containers share the download cache of the daily update, so a new Claude Code version comes from the internet only for the first container that needs it. Safe containers use a copy of it. Containers created before this release keep their own cache until `cbox reset`.

## 2026-12-11

- **Voice input without PulseAudio:** with `CBOX_AUDIO=1`, `/voice` now records with your Mac's own microphone support. Nothing to install: run `cbox doctor` once and allow the microphone for your terminal app. PulseAudio is no longer needed (`brew uninstall pulseaudio`); `CBOX_AUDIO=pulse` keeps the old way until 2027-01-31. See "Voice Mode" in the voice docs.
- **Voice input on a cbox account:** `/voice` no longer stops with "Voice input is failing repeatedly" in sessions on a cbox account, and follows `/cbox:account` switches. The token still stays on your Mac. See "Switching during a session" in the accounts docs.

## 2026-12-11

- **Switch the Claude account without leaving the session:** type `/cbox:account personal`, confirm on your Mac, and the next reply already runs on that account. `/cbox:account` alone shows which one the session uses. The token now stays on your Mac: Claude's calls go through warden, which adds it. If that connection fails, cbox falls back to the direct one and your Mac tells you. See "Switching during a session" in the accounts docs.

## 2026-12-10

- **Replies are read where you look:** with several sessions side by side, add `when = cmux-safe-mcp focused` to your `say` resource (`cbox warden edit`), and a reply is read only when you look at its cmux workspace; until then it waits. Other terminals can use a program of their own. See "Spoken replies" in the warden docs.
- **`/quiet`, `/mute` and `/unmute`:** type `/quiet` (or press the key you give it) and the reply being read stops; the next reply is read as usual. `/mute` keeps this session quiet until `/unmute`, while other sessions keep reading. None of them reaches Claude. To put it on a key such as fn + Backspace, see "Spoken replies" in the warden docs.
- **Dictating stops the reading:** when you start voice input with `/voice` while a reply is being read aloud, the reading stops, so it no longer talks over you.
- **`cbox warden help`:** `help`, `-h` and `--help` after `warden`, `account` and `mcp` now show that command's help, the same as `cbox help warden`.

## 2026-12-10

- **cbox starts again with spoken replies on:** in a project with `type = say` but no agent mail, `cbox` stopped with "prompt[@]: unbound variable".

## 2026-12-10

- **Your Mac reads Claude's replies aloud:** add a warden resource with `type = say` (`cbox warden edit`), and after each turn your Mac speaks Claude's closing message with its built-in `say`, in the voice you choose. Read aloud just the first paragraph, every message, or what your own program picks, for all projects or some. Say "stop reading aloud" to mute it. Normal mode only; see [Spoken replies](docs/warden.md#spoken-replies).
- **opencode sessions no longer run claudedot:** claudedot now syncs Claude Code only. It used to overwrite the opencode config on your Mac, which containers don't read. To keep opencode's or Codex's config the same on every Mac, link it to your dotfiles (see [Configuration](docs/configuration.md)).

## 2026-12-09

- **A container no longer hangs when memory runs out:** when a job (for example a headless browser) fills the container's memory, cbox now stops that job while 10% is still free, instead of the whole container freezing for hours. The memory log says what was stopped. Run `cbox rebuild`, then `cbox reset` in a project, to get it there.

## 2026-12-08

- **Two Claude sessions in one project no longer get in each other's way:** when you start `cbox` in a project where another session is already working, cbox asks whether this one should get its own worktree, a separate copy of the project on its own branch, started from the branch you have checked out. Claude asks at the end whether to keep it; merge its branch to use the work. Turn the question off with `CBOX_WORKTREE_PROMPT=off`.
- **Worktrees open on your Mac too:** worktrees made in a container, by Claude or `/team`, now work with git on your Mac as well, and never end up in your commits. For this cbox adds two lines to each project's `.git/config`. Needs git 2.48 or newer on the Mac.
- **No more git warning for worktrees:** worktrees Claude makes inside the project (also for `/team`) no longer trigger the "New git settings" warning at the end of a session.

## 2026-12-08

- **Codex and opencode in safe mode get your instructions and skills:** like Claude there, they now see your `AGENTS.md`, skills, subagents, commands and settings, as copies that safe sessions cannot change, and never their sessions in other projects. Run `cbox reset` in a project to add this to its safe container.
- **A skills folder for Codex and opencode:** put skills into `~/.config/claudebox/.agents/skills` (a link to your dotfiles works, for `skills` or the whole `.agents` folder); both read it, in normal and safe mode. Claude keeps its own in `.claude/skills`. Run `cbox reset` in a project to add it to its container.

## 2026-12-07

- **Team mail for every agent:** sessions of one project can now message each other by name (MCP server `cbox-team`), so a `/team` lead can hand tasks to Codex and opencode workers, not only to Claude, and hear back when they are done. Nothing to set up; normal mode only.
- **Containers stop again after you used Codex in them:** once the Codex sign-in helper had ended (at the latest when the Mac restarted), every later session of that container quit early when you left it, so the container kept running. If one is still running, `cbox stop` it.

## 2026-12-07

- **Agents can read the claudebox docs again:** the docs folder in containers (`/usr/share/doc/claudebox`) was readable only by root. Run `cbox reset` in a project, or start a new session, to fix it there.

## 2026-12-07

- **Your instructions folder is now your library:** rename `~/.config/claudebox/instructions` to `~/.config/claudebox/library` (cbox reminds you) and run `cbox reset` in your projects. "Instructions" means many things to an agent; "check … in the library" means only this. Claude in a container now knows the library and where it is.

## 2026-12-07

- **Your instructions, for every agent:** put instructions you want in many projects into `~/.config/claudebox/instructions/` (a link to your dotfiles works). Every normal container sees them read-only at the same path, so a project's `AGENTS.md` can name them for Claude, Codex and opencode alike. Safe sessions do not get them. Run `cbox reset` in a project to add them to its container.
- **Continue a session, the same way for every agent:** `cbox resume` lets you pick an earlier session, `cbox resume <id>` opens one, `cbox resume --last` the most recent; with an agent's name for the others: `cbox codex resume`, `cbox oc resume --last`. opencode has no list at its start: pick there with `/sessions`.
- **Words for the agent:** after an agent's name, words cbox does not know go to the agent, e.g. `cbox claude --model opus` or the `codex resume <id>` Codex names when you leave, with `cbox` in front.
- **`cbox codex` no longer promises work it can't keep:** Codex said "Any running work continues" when you left, but the container stops after your last session and its work with it. Codex now runs without its background server, so leaving stops the work in plain sight, and its 390 MB copy of itself in `~/.config/claudebox/.codex/packages` is no longer made (you can delete that folder).

## 2026-12-07

- **Codex in safe mode:** Claude can ask Codex in safe containers too, and `cbox safe codex` starts it there, with the same login as in normal mode. Safe mode lets Codex reach only OpenAI; Codex loads no plugins there and leaves update checks to cbox. Run `cbox reset` in a safe project to get it.
- **Safe mode updates the agents without asking:** the day's first start no longer asks about `registry.npmjs.org`; npm is open for that container only while cbox's update runs, and only when no other session uses it.
- **Safe containers get cbox's docs again:** the copy failed there (no right to change file owners), so Claude in a safe container did not know where cbox's documentation is or how to ask Codex.
- Safe sessions no longer start with Node's warning that its proxy support (`EnvHttpProxyAgent`) is experimental.

## 2026-12-06

- **Rules for MCP servers, for every agent:** a warden resource can now limit an MCP server from `mcp.json` to certain tools, allow calls only with certain argument values (`require = events_create calendar=Work`), or ask you on the Mac before certain calls (`ask`) — no script needed. When plain rules are not enough, a check script of yours (the same format as a Claude Code hook) can decide; it lives in warden's own folder, out of every container's reach. `cbox warden tools <resource>` shows a server's tools and their arguments. The rules hold for Claude Code, opencode and Codex alike, and nothing in the container can get around them. See "MCP servers" under Credentials in the docs.
- **MCP tokens move next to their server:** a remote server with a token is now listed in `mcp.json` with its URL, and the warden resource names it (`server = <name>`) instead of holding the URL. The old form keeps working until 2027-02-28; `cbox warden list` shows which resources to change.
- **Codex:** add Codex to your image and Claude can ask OpenAI's Codex for a second opinion, such as a review of a change. Codex only reads and suggests; Claude applies. A free ChatGPT account is enough. See "Codex as Claude's helper" in the docs.
- **opencode is no longer in claudebox's image.** To keep using `cbox oc`, add opencode to your own additions dockerfile: the new `dockerfile.example` has the line, next to Codex and Playwright, ready to uncomment. Then run `cbox rebuild`. `cbox help` shows `cbox oc` only when your image has opencode.
- `cbox update` and the daily update now update every coding agent in the container, also one you installed there yourself.
- **`cbox codex`** starts Codex instead of Claude Code (normal mode), once Codex is in your image. Codex's own sign-in works as on the Mac: the browser's return to `127.0.0.1:1455` reaches Codex in the container while a `cbox codex` session runs. Codex gets your MCP servers too (the Mac's and warden's), like Claude Code and opencode.
- `CBOX_AGENT` set to an agent that is not in the container, not allowed in safe mode, or unknown now stops the start and says how to fix it (an unknown value used to start Claude Code silently). `cbox claude` starts Claude Code whatever `CBOX_AGENT` says.
- A container first started with `cbox oc` now also has Claude Code's settings, so `cbox` works in it right away.
- **One folder for everything:** each agent keeps its files in `~/.config/claudebox/` (`.claude`, `.opencode`, `.codex`), shared by all containers. opencode's login now survives `cbox reset`; its config moves from `~/.config/claudebox/.config/opencode` to `.opencode/config` by itself, the first time a container is created.
- **Safety:** anything in cbox's folders that links into the folders of an agent installed on your Mac (`~/.claude`, `~/.codex`, `~/.config/opencode`), or to a file those link to as well, is now read-only in containers, so a container cannot change what your Mac runs or follows. cbox lists it after the container's first session.
- **Your image additions** go in `~/.config/claudebox/image/dockerfile` (a link to your dotfiles copy works), instead of a folder named by `CBOX_BUILD_DIR`.
- `CBOX_CLAUDE_DIR`, `CBOX_HOST_CONFIG_DIR`, `CBOX_SHARE_DIR`, `CBOX_PLAYWRIGHT_DIR`, `CBOX_MCP_CONFIG`, `CBOX_WARDEN_DIR` and `CBOX_BUILD_DIR` are going away: the folders are fixed (only `CBOX_DATA_DIR` still moves cbox's data). If your `cbox.env` sets one, it still works for now, and cbox says after each session what to move.

## 2026-12-05

- **Warden:** when a secure connection to an API fails at the start (as with OpenRouter behind some networks), warden's retry falls back to the older, widely supported encryption setup and notes this in its log. Needs Python 3.15 on the host.

## 2026-12-04

- **Warden:** its "unreachable" error now says whether connecting failed or the request broke off afterwards.

## 2026-12-04

- **Warden:** when an API can't be reached, warden tries the connection once more before giving up, and its error now says why (e.g. the exact TLS error), in the reply and in warden's log.

## 2026-12-04

- **Accounts:** a `claude -p` that runs detached from the session (e.g. started with `setsid` or by a daemon) no longer falls back to another subscription's login: with an account in use, it stops and says how to pass the account on.
- **Agent mail:** agents can write to a repo by its name even when it lives inside a bigger project folder (e.g. `claudebox` inside `companyon-apps`); the mail reaches that project, and `mail_peers` lists the repos each project contains.

## 2026-12-04

- **On start:** cbox now also asks again when the on-start script changed since you allowed it, so an edited script never runs unseen.
- **On start:** taking the `on-start` line out of `.cbox` also takes back your yes; nothing else to clean up.

## 2026-12-04

- **On start:** a project can name a script in `.cbox` (`[container] on-start = scripts/resume.sh`) that runs whenever cbox starts its container, e.g. to resume interrupted background jobs. cbox asks you once before it runs.
- **Memory log:** every container now keeps a log of its memory use, one line a minute, so a container that ran out of memory can be looked into afterwards. Projects can read the container's size from `CBOX_MEMORY_MB` and `CBOX_CPUS`. Both need a `cbox reset`.
- **When memory runs out**, the kernel now ends an agent session or one of its jobs first, not the container. docs/configuration.md has a short guide to sizing a container for many agents.
- **Folder check:** before a new container shares a broad folder (`~`, `/`, `~/Documents`, `~/Downloads`, a drive, …), cbox asks. `CBOX_FOLDER_ASK` adds folders to that list; with `CBOX_FOLDER_ALLOW` set, any folder outside your project folders asks too. Details: docs/modes.md.
- **Safe mode hides your other sessions:** a safe container can no longer read the transcripts, prompt history or file history of your other projects. It still sees its own project's memory, read-only. Existing safe containers say so at start; `cbox reset` recreates them.
- **Start words combine:** `cbox safe shell` opens a shell in a safe container; `safe`, `shell` and `oc` work in any order. `--keep` replaces `cbox keepalive` (which still works).
- **Shorter help:** `cbox help` is one page; `cbox help warden`, `account` and `mcp` show one area each. A mistyped command or word gets one line instead of the whole help.
- **Docs:** the README is short; topics moved to docs/. cbox copies the docs into every container, so you can ask Claude about cbox there.
- `cbox version` prints one line; `cbox -v version` adds the path of the running script.
