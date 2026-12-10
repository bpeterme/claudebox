# Credentials (warden)

Code in the container can use API keys and other credentials **without the
container ever holding them**. A broker on the host keeps the secret (macOS
Keychain or Linux keyring), checks each request against what you allowed, and adds the
credential on the way out. Inside the container, requests go to
`$WARDEN_URL/<resource>/...` — the key a client sends is always replaced.

| You have | Resource | The container gets |
|----------|----------|--------------------|
| An API key (OpenRouter, OpenAI, …) | `type = http` | `$WARDEN_URL/<resource>` plus the env vars you choose |
| S3-compatible storage keys (R2, S3, MinIO) | `type = http`, `auth = sigv4` | An AWS profile with dummy keys |
| An SSH key (GitHub, GitLab, servers) | `type = ssh` | An ssh agent that signs only for the hosts you list |
| An MCP server's token or rules (which tools, a check, a question) | `type = mcp` | The server in every agent's MCP list, with the rules applied on the Mac |
| WhatsApp chats you choose (WhatsApp Desktop on this Mac) | `type = whatsapp` | A read-only MCP server that knows only those chats (see [WhatsApp chats](#whatsapp-chats)) |
| Messages between the agents of your projects | `type = mail` | An MCP server to message the other projects in the group (see [Agent mail](#agent-mail)) |

```sh
cbox warden secret set openrouter   # paste the key; stored in the Keychain (Linux: keyring)
cbox warden edit                    # define the resource (template included)
cbox warden test openrouter         # check it from the host
```

To keep the secrets in a keychain other than your default one (e.g. one shared
across apps), set `CBOX_KEYCHAIN` in `cbox.env`.

Resources live in `$CBOX_DATA_DIR/warden/resources` (`~/.local/share/claudebox/warden/resources` by default).
The file holds no secrets — only Keychain/keyring item names and URLs — so it can be
kept in a dotfiles repo and symlinked there. Keep it out of anything a container
mounts: if a container could edit it, it could point a resource at its own
server. warden checks this and stays off, with a message, when the file or its
directory is visible inside a container.

Each `[section]` names a resource: lowercase letters, digits, `.`, `_` and `-`,
up to 64 characters, starting with a letter or digit (e.g. `[github]`, `[build.server]`).

A resource is either available to every container (`availability = global`)
or only to projects that ask for it in their tracked `.cbox`
(`[warden "<resource>"]`) **and** whose request you approved on the host
(`project`). Changing a `[warden "…"]` section — also from inside the
container — needs a new approval at the next session start; changes to
`[container]` do not.

**S3-compatible storage** (AWS S3, Cloudflare R2, MinIO, …) uses `auth = sigv4`:
the container gets an AWS profile with dummy keys (`AWS_CONFIG_FILE`), and the
broker re-signs every request with the real ones. `policy = dvc` limits a
resource to DVC's data layout in one bucket and prefix, with no deletes. The
prefix comes from the project's `.cbox`, so one resource serves every
project in a bucket:

```ini
# .cbox (tracked in the project)
[warden "storage"]
	prefix = my-project
```

**SSH keys** (`type = ssh`) stay on the host. The container gets an ssh agent
(`SSH_AUTH_SOCK`) instead of the key file, so `git push` and `ssh` work as
usual, but nothing in the container can copy the key. Keys come only from
`CBOX_SSH_DIR`, the claudebox ssh folder set in `cbox.env` — never from your own
`~/.ssh`:

```ini
[github]
type  = ssh
key   = id_ed25519            # a key file in CBOX_SSH_DIR; id_ed25519.pub must sit next to it
hosts = github.com            # the key signs only for these hosts
```

`hosts` takes names, IP addresses and `host:port`, e.g.
`hosts = github.com 203.0.113.5 198.51.100.7:2222` — the servers as the
container reaches them. Where ssh connects (IP, port, user) still comes from
the ssh command or `$CBOX_SSH_DIR/config`. A key outside `CBOX_SSH_DIR` is
refused; without `CBOX_SSH_DIR`, ssh resources stay off.

- warden runs an agent of its own (not your usual one) and adds the key with
  `ssh-add -h <host>`, so the agent itself refuses to sign for any other host.
  The first `cbox` session after a restart unlocks it; on macOS, ssh-add
  takes the passphrase from the Keychain, and asks once otherwise.
- The agent recognises each server by its host key. warden keeps its own list
  of confirmed server keys (`$CBOX_DATA_DIR/warden/ssh/known_hosts`, never mounted).
  For a new server, the next `cbox` session shows the key's fingerprint and asks
  once whether to trust it. The key comes from `$CBOX_SSH_DIR/known_hosts`
  if it lists the server, otherwise from the server itself (`ssh-keyscan` from
  the host). It is never trusted from that file alone, because containers can
  write it. If a server's key changes, delete its line from warden's list.
  The container's ssh gets the confirmed keys of its granted servers as its
  system list (`/etc/ssh/ssh_known_hosts`), so it does not ask again.
- Several resources may use the same key, e.g. `[github]` for every
  container and `[build.server]` with `availability = project`. Before each signature,
  ssh tells the agent which server it is connected to; warden signs only when
  that server belongs to a resource granted to the container. Adding, removing
  or locking keys is refused. Signatures are logged with the resource
  (`cbox warden log`).
- Once any ssh resource exists, `CBOX_SSH_DIR` mounts only `config`,
  `known_hosts` and `*.pub` files — no private keys (from the next `cbox reset`).

**MCP servers.** Every MCP server is listed in `~/.config/claudebox/mcp.json`
(see [Host MCP servers](mcp.md)). A `type = mcp` resource adds what warden
keeps for one of them, by its name there: a token, rules, which projects get
it, or all of these. One resource per server.

*A token.* The server stays in `mcp.json` with its URL only
(`"linear": {"url": "https://mcp.linear.app/mcp"}`); the container gets a
warden URL instead, and the broker adds the key and passes only the server's
own endpoint:

```ini
[linear]
type   = mcp
server = linear                  # its name in mcp.json
auth   = bearer                  # bearer | basic | header:<Name> | query:<param>
secret = cbox.warden.linear      # cbox warden secret set linear
```

`cbox warden test linear` sends an MCP `initialize` from the host. Servers that
only offer an OAuth login (no API key) are not supported through warden.

*Rules.* For any server in `mcp.json`, on this Mac or remote, and for every
agent (Claude Code, opencode, Codex) and anything else in the container:

```ini
[calendar]
type    = mcp
server  = iMCP
tools   = deny contacts_* *_delete     # or: allow <patterns>  (* and ?, several with spaces or |)
require = events_create calendar=Work  # only with these argument values
ask     = events_update                # a dialog on this Mac, each time
```

- `tools`: tools outside the rule are not even listed to the agent, and a call
  to one is refused.
- `require = <tools> <argument>=<value> …`: the named tools may only be called
  with these values. `*` and `?` work in values, `|` separates alternatives
  (`calendar=Work|Home`), quotes allow spaces (`"title=Team *"`), and a dotted
  name reaches into an argument (`options.mode=safe`). One rule per line;
  continue on the next line, indented. A missing argument, an empty list or
  one item of a list that does not match denies the call. A value with `..`
  in a path only matches a value spelled out in full, so
  `path=/data/notes/*` cannot be left with `../`.
- `ask = <tools>`: every call of these tools shows a dialog on the Mac with
  container, project, server, tool and the call's arguments. No answer within
  60 s denies.
- `cbox warden tools calendar` lists the server's tools with their arguments
  (`*` = required) and what the rules do with each, so you know what to write
  after `require`.
- The checks run in this order: `tools`, `require`, `guard`, `ask`. The first
  denial ends them.
- What these rules cannot do: decide on the server's own data. A call that
  only carries an ID (an event, an issue) says nothing about what the ID
  points to: such calls can be asked about or denied, or checked by a guard.

*A guard*, when plain rules are not enough: a script of yours that decides each
call. It lives in warden's own folder, `guards` next to the resources file,
which no container can see (`cbox warden edit` creates it, `cbox warden list`
shows it). To keep your guards in a dotfiles repo, make `guards` a link to a
folder there; if a container can see where it really is, warden stays off, as
for the resources file. The resource names the file, nothing else:

```ini
guard = events_update|events_delete check-event.py
```

- `.py` runs with `python3`, `.sh` with `sh`; any other file must be
  executable. A file that is a link to somewhere else, or that others may
  change, does not run (`cbox warden test` says why).
- It gets the call the way a Claude Code `PreToolUse` hook does (`tool_name`,
  `tool_input`, plus `cbox` with container, project, server and resource) and
  answers the same way (`hookSpecificOutput.permissionDecision`: `allow`,
  `deny` or `ask`, with a reason; exit 2 denies with the reason on stderr; no
  output allows). So a Claude Code hook script works here with few changes. A
  guard for a server on this Mac that needs to ask that server itself gets its
  command line in `CBOX_MCP_CONNECT`.
- Anything that cannot be checked denies: a guard that fails, times out, is
  missing or answers something else; broken rules; a server on this Mac whose
  resource the container has no grant for.
- The agent sees a denied call as a failed tool call with the reason
  ("Blocked by cbox: …").
- Rules apply where the calls pass, on the Mac: the MCP relay for servers on
  this Mac, the broker for remote ones (which then always go through warden).
  A change to a resource applies from the next `cbox` session.

*Which projects.* `availability = project` gives the server only to projects
whose `.cbox` lists the resource and that you approved; every other container
does not get it at all.

`cbox mcp` marks each server warden has a resource for; a resource whose server
is not in `mcp.json` (renamed, deleted, a typo) is named there, in
`cbox warden list` and at session start, since its rules apply to nothing.

*Old form.* A resource with `url =` instead of `server =` (the server defined
only here, with its token) works until 2027-02-28: move the URL into
`mcp.json` and write `server = <its name>`. `cbox warden list` shows which.

**opencode providers.** `opencode = <provider id>` on an http resource points
that opencode provider at warden (base URL and a dummy key), so the API key can
leave `opencode.json` — which a container can read when it is shared:

```ini
[openrouter]
upstream = https://openrouter.ai/api/v1
auth     = bearer
secret   = cbox.warden.openrouter
opencode = openrouter
```

**One endpoint outside the upstream path.** A request to
`$WARDEN_URL/<resource>/<path>` goes to the upstream URL plus `<path>`, and
`..` is refused, so an endpoint beside the upstream path needs a resource of
its own. Give it the same secret and allow just that one call. Example:
OpenRouter's decisions models (e.g. TypeSafe Jev, used for classification)
only answer at `https://openrouter.ai/api/alpha/decisions`, next to `/api/v1`:

```ini
[openrouter-decisions]
upstream = https://openrouter.ai/api/alpha
auth     = bearer
secret   = cbox.warden.openrouter            # the same Keychain item as [openrouter]
allow    = POST /decisions                   # this one call, nothing else
env      = OPENROUTER_DECISIONS_URL={url}/decisions
```

The container then posts to `$OPENROUTER_DECISIONS_URL`. A new resource
reaches a container at its next session start (exit its sessions, start
`cbox` again); a changed `allow` on an existing one applies at once.

**CI results** let the agent check its own pushes. GitLab, with a fine-grained
personal access token that has only **Pipeline: Read** and **Job: Read**,
limited to the projects you choose:

```ini
[gitlab-ci]
upstream = https://gitlab.com/api/v4                # self-hosted: https://<host>/api/v4
auth     = header:PRIVATE-TOKEN
secret   = cbox.warden.gitlab-ci                    # cbox warden secret set gitlab-ci
allow    = GET /projects/*/pipelines*, GET /projects/*/jobs/*
env      = WARDEN_GITLAB_API={url}
test     = GET /projects/my-group%2Fmy-project/pipelines?per_page=1
```

The token decides which projects can be read; `allow` keeps it to reading
pipelines and jobs. A project is named by its path with `/` written as `%2F`.
In the container:

```sh
curl -s "$WARDEN_GITLAB_API/projects/my-group%2Fmy-project/pipelines?ref=dev&per_page=1" | jq
curl -s "$WARDEN_GITLAB_API/projects/my-group%2Fmy-project/pipelines/<pipeline-id>/jobs" | jq
curl -s "$WARDEN_GITLAB_API/projects/my-group%2Fmy-project/jobs/<job-id>/trace"     # the job log
```

GitHub works the same way, with a fine-grained personal access token limited to
the repositories you choose. For reading CI, give it only **Actions: Read-only**
(Metadata: Read-only is added automatically):

```ini
[gh-actions]
upstream = https://api.github.com
auth     = bearer
secret   = cbox.warden.gh-actions                   # cbox warden secret set gh-actions
allow    = GET /repos/my-user/*/actions/*, GET /repos/my-user/*/commits/*/check-runs*
env      = WARDEN_GITHUB_API={url}
test     = GET /repos/my-user/my-repo/actions/runs?per_page=1
```

In the container:

```sh
curl -s "$WARDEN_GITHUB_API/repos/my-user/my-repo/actions/runs?branch=main&per_page=1" | jq
curl -s "$WARDEN_GITHUB_API/repos/my-user/my-repo/actions/runs/<run-id>/jobs" | jq
curl -sL "$WARDEN_GITHUB_API/repos/my-user/my-repo/actions/jobs/<job-id>/logs"   # the job log
```

To let the agent **re-run failed jobs** as well, set the token's Actions
permission to **Read and write** and add just the rerun calls to `allow`:

```ini
allow    = GET /repos/my-user/*/actions/*, GET /repos/my-user/*/commits/*/check-runs*,
           POST /repos/my-user/*/actions/runs/*/rerun-failed-jobs,
           POST /repos/my-user/*/actions/jobs/*/rerun
```

Actions write also lets the token cancel and delete runs, delete logs and
artifacts, start and disable workflows. GitHub offers nothing narrower, so here
`allow` is what keeps the agent to reruns. The agent then re-runs with:

```sh
curl -s -X POST "$WARDEN_GITHUB_API/repos/my-user/my-repo/actions/runs/<run-id>/rerun-failed-jobs"
```

**A local model server** (llama.cpp's `llama-server`, or any server with an
OpenAI-compatible API and an API key) works like any other API. `http://` and
LAN addresses are fine: the request leaves from the host, so the host must reach
the server. One resource lets code in the container call the model:

```ini
[llama]
upstream = http://192.0.2.10:8080/v1
auth     = bearer
secret   = cbox.warden.llama                 # cbox warden secret set llama: the server's --api-key
env      = LLAMA_BASE_URL={url} LLAMA_API_KEY=warden
test     = GET /models
```

If the server also speaks Anthropic's API (recent `llama-server` builds answer
`POST /v1/messages`), Claude Code itself can run on the local model. A second
resource with the same secret does it, for the projects that ask for it:

```ini
[llama-claude]
upstream     = http://192.0.2.10:8080       # no /v1: Claude Code adds /v1/messages itself
auth         = bearer
secret       = cbox.warden.llama
availability = project                       # only projects whose .cbox lists [warden "llama-claude"]
allow        = POST /v1/messages, POST /v1/messages/count_tokens, GET /v1/models
env          = ANTHROPIC_BASE_URL={url} ANTHROPIC_AUTH_TOKEN=warden
test         = GET /v1/models
```

Use `ANTHROPIC_AUTH_TOKEN`, not `ANTHROPIC_API_KEY`: the token goes out as
`Authorization: Bearer`, the header warden replaces with the real key. Keep it
`availability = project`: as `global`, every container's Claude Code would run
on the local model. One server answers both formats at once, sharing its slots
(`--parallel`) and context. Local models are much weaker at Claude Code's long
tool-call sessions than Claude: try a small multi-step task first.

Not available in safe mode.

## WhatsApp chats

Claude can read WhatsApp chats you choose — and only those. It cannot send,
react or mark anything as read. No WhatsApp login is involved: a server on the
Mac reads WhatsApp Desktop's own database read-only, copies just the chosen
chats into memory and answers from that copy, so no question can reach another
chat. Needs macOS with WhatsApp Desktop signed in.

**Set up (once):**

1. `cbox warden whatsapp pick work-chats` — answer `y` to create the resource
   (any name: lowercase letters, digits, `.`, `_`, `-`). It lists your groups
   and communities, numbered; type the numbers to share, e.g. `1 4 7-9`.
   `--all` lists 1:1 chats too.
2. `cbox warden test work-chats` — checks the database is readable. The first
   time, macOS may ask whether your terminal may access data from other apps:
   allow it.
3. In each project that should see the chats, add the line
   `[warden "work-chats"]` to its `.cbox`. The next `cbox` start there asks
   you to approve it.

In that container, Claude gets an MCP server named after the resource, with
four tools: `list_chats` (names, member and message counts), `list_members`,
`read_chat` (one chat, oldest first, paging back with `before_id`) and
`search`. Each message shows its id, the id of the message it replies to, its
type (text, image, link, album, poll, system, deleted, …), its sender, whether
it was forwarded, a document's file name and a link's preview. Never the
media itself, and not whether a message was edited (WhatsApp on the Mac does
not record that readably).

People appear as a name plus a pseudonym, e.g. `Anna [u_3f9a1c07be]` (mentions
too: `@Anna [u_3f9a1c07be]`); your own messages as `me`. The pseudonym is the
same for a person in every chat of the resource — whether WhatsApp knows them
by phone number or account ID — but another resource gives the same person
another one, so two projects cannot join what they know about someone. It is
derived with a secret that stays on the host (`$CBOX_DATA_DIR/warden/whatsapp/<resource>.key`):
back it up and never replace it, since a new one changes every pseudonym. The
name is what the person calls themselves on WhatsApp, else your address book
name, else `unknown`. When someone changed their number, both accounts keep
their own pseudonym; `list_members` shows the link as `(previously u_…)`.

**For scripts:** inside the container, `cbox-whatsapp export --out <folder>`
writes the same chats as JSON files for the project's own code (format and
exit codes: [docs/whatsapp-export.md](whatsapp-export.md)). The folder
gets a `.gitignore`, so the messages stay out of git.

**Good to know:**

- **Per project, by default.** The resource is `availability = project`; change
  it to `global` in `cbox warden edit` to give every container the chats. Use
  one resource per set of chats (e.g. `[work-chats]`, `[family]`) to give
  projects different chats.
- **Change the choice any time** with `pick` again (Enter keeps the current
  one, `none` shares nothing). Running sessions see the change within a minute.
- **New groups** you join are not shared automatically: the next `cbox` start
  in a terminal asks about each one (default: no). WhatsApp does not record on
  the Mac which groups belong to a community, so choose a community's groups
  yourself; the community's own entry is its announcements chat.
- **Never passed on:** media files and their keys, unsent drafts, locations,
  profile texts, phone numbers and WhatsApp IDs. Phone numbers written in a
  message (also `wa.me/…` links) show as `[phone number]`; that can also catch
  another number of 8–15 digits written the same way. The chat list stays on
  the host in `$CBOX_DATA_DIR/warden/whatsapp/`, never in the project.
- **Messages are written by other people.** Claude is told to treat them as
  data, not instructions — still, share only chats you would let it read.
- Not available in safe mode.

## Agent mail

Agents in different projects can ask each other questions directly — no more
copying Q&A files through the share folder. Each message goes through warden
on the host, which stamps the sender: an agent cannot pose as another project.

**Set up (once):**

1. `cbox warden edit` and add a mail group (any name):

   ```ini
   [team]
   type         = mail
   availability = project
   ```

2. In each project that should join, add the line `[warden "team"]` to its
   `.cbox`. The next `cbox` start there asks you to approve it.

A project is in the group once it had a session with its approved request.
In its container, Claude gets an MCP server named after the group, with four
tools: `mail_peers` (who is in the group, who has a session open),
`mail_send` (start a thread with `to` and `subject`, or reply with `thread`),
`mail_read` (new messages, or a whole thread) and `mail_wait` (waits up to 30
minutes for the answer). A thread is between two projects; only they can read
it.

**A folder with several repos** (say `apps/` holding `web` and `api`, each
with its own git repo) joins as one project, `apps`. Agents can still write
to `web`: when no project has that name, warden looks one folder level into
each project for a git repo of that name and delivers to the one that has it.
The sender is told where it went ("Sent to apps (it contains web)"), and
`mail_peers` lists the repos inside each project. A real project name always
wins, and a name found in two projects is refused, never guessed.

A typical exchange: you tell the agent in `api` "ask web how it builds the
login URL". It writes to `web` and waits. In `web`'s session, the agent reads
the question (when you prompt it, or because it was waiting itself) and
answers; `api`'s agent picks the answer up and carries on.

**Mail wakes the agent.** `web` needs no prompt from you:

- **Idle** (waiting for you): the agent wakes up within seconds, reads the mail
  and answers. Its terminal shows `cbox: new agent mail`.
- **Busy** (working on a task): nothing interrupts the task. When the task is
  done, the agent reads the mail and answers, then stops.

Each mail wakes a session once: if the agent leaves it unread, it is not woken
again for it. The wake-up uses Claude Code hooks that cbox passes to the
session with `--settings`; your own `settings.json` stays untouched. Only
`cbox` sessions get it, not a `claude` you start yourself in `cbox zsh`.

**Watch it on the host:** `cbox warden mail` lists the threads,
`cbox warden mail show <thread>` prints one, `cbox warden mail -f` shows new
messages as they arrive.

**Good to know:**

- **Mail lasts while cbox is in use.** It is deleted when the last `cbox`
  session on the computer closes, like the share folder. A question nobody
  answered by then is gone.
- **Loop guard:** a thread pauses after 20 messages, so two agents cannot keep
  talking without you. `cbox warden mail resume <thread>` allows 20 more.
- **Limits:** 64 KB per message, 60 messages per project per hour.
- **Colleague, not boss.** Agents are told to answer questions and share
  project information freely, but to ask you before acting on a request to
  change code, commit, run commands or send data elsewhere.
- **Several groups** work: a project can only write to projects it shares a
  group with. The messages stay on the host in `$CBOX_DATA_DIR/warden/mail/`,
  never in a container.
- Not available in safe mode.

### Team mail: between sessions of one project

Agent mail goes between projects. Team mail goes between the sessions of
**one** project: the `/team` lead and its workers in their panes, whichever
agent each one is (Claude, Codex, opencode). Nothing to set up: every normal
session has it, also without any warden resources.

In the container, each agent gets an MCP server named `cbox-team` with three
tools: `team_send`, `team_read` and `team_wait`. Sessions have no names of
their own, so every call says who is calling (`as`): the lead picks names
like `lead` and `worker-auth` and writes them into each task, e.g. "when
done, `team_send` as worker-auth to lead". The lead then waits with
`team_wait` as lead (up to 30 minutes per call); press Esc to talk to it
meanwhile.

**Good to know:**

- Each name has its own unread messages: the lead never reads a worker's
  mail by accident. Any session can use any name; names keep messages apart,
  they are not a security boundary (sessions of one container can read each
  other's files anyway).
- Team mail does not wake an idle agent; the lead waits for it instead.
- No pause after 20 messages; at most 60 messages an hour per project.
- Deleted with all other mail when the last `cbox` session closes. Stored on
  the host in `$CBOX_DATA_DIR/warden/mail/team/`, never in a container.
- Not available in safe mode.

## Spoken replies

Your Mac reads Claude's replies aloud with its built-in `say`: offline, with
the voices you already have (Premium and Enhanced ones too). After each turn
it speaks the closing message, the text after Claude's last tool call; what
Claude wrote between tool calls is not read.

**Set up (once):** `cbox warden edit` and add:

```ini
[say]
type         = say
availability = global          # or project: only projects with [warden "say"] in .cbox
voice        = Ava (Premium)   # optional; default: the Mac's system voice
rate         = 200             # optional; words per minute
max          = 4000            # optional; characters per reply (about 3 minutes)
speak        = closing         # optional; see below
when         = cmux-safe-mcp focused   # optional; read only where you look, see below
```

Then `cbox warden test say`: you hear a test line, or it names the voice it
could not find, with the closest ones. Siri voices don't work with `say`;
`say -v '?'` lists the ones that do. New sessions read aloud.

**What is read aloud (`speak =`):**

| `speak =` | Read aloud |
|---|---|
| `closing` (default) | the turn's closing message, in full |
| `first` | the first paragraph of the closing message |
| `all` | every message of the turn, including the ones between tool calls |
| a path, e.g. `~/.claude/say-pick` | what your own program prints |

A project can pick its own in its `.cbox`, which you approve at the next start:

```ini
[warden "say"]
speak = first
```

Your own program runs in the container with Claude Code's Stop hook JSON on
stdin (it has `transcript_path`); what it prints is read aloud. No output, an
error, or more than 5 seconds: nothing is read. Problems go to
`/tmp/cbox-say.log` in the container.

**Only where you look:** with several sessions working side by side, `when`
names a program on your Mac that says whether a session is in front. A reply
then waits until you look at its session and is read when you do; if more
replies come meanwhile, only the newest is read, and one that waits longer
than an hour is dropped. With cmux, `when = cmux-safe-mcp focused` reads a
reply when its workspace is shown and cmux is in front (cmux-safe-mcp
2026-12-07 or newer); two sessions in panes of the shown workspace are
both read, since cmux does not report which pane you clicked into. Any program works: it gets the session's terminal
variables (`CMUX_SURFACE_ID`, `TERM_SESSION_ID`, …, see `CBOX_SESSION_ENV`)
and exits 0 for "in front", 1 for "not yet"; anything else, or no answer
within 2 seconds, reads the reply right away. `/quiet` and `/mute` also drop
the session's waiting reply.

**How it sounds:** Markdown is turned into sentences. Headings, list items
and table rows each become a sentence; code blocks and inline code (paths,
hashes, commands) are skipped; links keep their text; emoji and ✔/✘ are
dropped.

**Quiet:**

- A new reply cuts off the one still being read.
- Voice input cuts it off too: when you start dictating with `/voice`
  (`CBOX_AUDIO=1`), the reading stops, so it doesn't talk over you.
- `/quiet` stops the reply being read now; the replies after it are read as
  usual. `/mute` also keeps this session quiet until `/unmute`; other
  sessions keep reading. None of them reaches Claude: no turn starts. (They
  show as `/cbox:quiet`, `/cbox:mute` and `/cbox:unmute`, commands cbox adds
  to sessions with spoken replies.)
- To run `/quiet` with one key, add it to your Claude Code keybindings
  (`~/.claude/keybindings.json`), for example on fn + Backspace, which
  terminals send as `delete` (forward delete in Claude's prompt then stops
  working):

  ```json
  { "context": "Chat", "bindings": { "delete": "command:cbox:quiet" } }
  ```

  Terminals never send fn alone, so fn + Esc or fn + Enter can't be told
  apart from Esc and Enter.
- To skip the rest of a reply with one key outside Claude Code too, make a
  shortcut in the Shortcuts app: add a "Run Shell Script" action with `killall say` (the first time,
  turn on Shortcuts > Settings > Advanced > Allow Running Scripts), then give
  it a key under the shortcut's details (ⓘ) > Add Keyboard Shortcut. The next
  reply is read again as usual.
- Tell Claude "stop reading aloud": it stops now and the whole container stays
  quiet, all its sessions, until you say "read aloud again" (or the container
  stops).

**Good to know:**

- The container only sends text. The voice, the speed and the program
  (`/usr/bin/say`) come from your resources file; nothing is written to disk
  and nothing goes over the network. `say`'s embedded commands (`[[ … ]]`)
  are removed, so a reply can't change voice or volume.
- At most `max` characters per reply, cut at a sentence end ("The rest is on
  screen."), and one reply per second per container.
- Text that a prompt injection put into a reply can be read aloud too. That is
  why safe mode doesn't get it.
- Claude Code only, macOS only. On Linux hosts the resource stays off, with
  one line at the session start saying so.
