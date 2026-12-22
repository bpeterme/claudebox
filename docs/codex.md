# Codex as Claude's helper

Claude can ask Codex, OpenAI's coding agent, for a second opinion: a review of a change, another view on a bug, a check of a plan. A different model catches different mistakes. You keep working with Claude only; Claude asks Codex when you tell it to ("ask Codex to review this diff") and reports back.

## Turn it on

1. Add Codex to your image: uncomment its line in your additions dockerfile (`dockerfile.example`, see [The container image](image.md)), or add it yourself:
   ```dockerfile
   RUN npm install -g @openai/codex && codex --version
   ```
2. Run `cbox rebuild`, then `cbox reset` in each project that should get Codex (normal and safe containers). A container made before the rebuild has no Codex: after its session, cbox says so.
3. Sign in once: run `cbox codex` and choose Codex's sign-in with ChatGPT, then open the link it shows. You sign in, and your browser returns to `http://127.0.0.1:1455/…`. While a `cbox codex` session runs, cbox listens on that address on your Mac and passes the return into the container, to Codex. A free ChatGPT account works, with a small usage allowance.

   Two `cbox codex` sessions at once: only the first can take that address, the second says so. Sign in from the first, or ask Claude to sign Codex in: it uses a link and a code instead (`codex login --device-auth`). If OpenAI refuses the code, turn on device code sign-in for Codex in your ChatGPT security settings.

The login is kept in `~/.config/claudebox/.codex/login` and shared by all your containers, normal and safe, so one sign-in covers every project and survives `cbox reset`.

## What Codex can do

- **Read only.** Codex reads your project and runs commands that change nothing. It cannot edit files: it suggests, and Claude decides what to apply. So only one agent ever writes to your project.
- **Follow-up questions.** Claude can continue a conversation with Codex, which remembers what it already read.
- **Safe mode too**, with the same login. Codex there reaches only OpenAI (`chatgpt.com`, `auth.openai.com`, `api.openai.com`), has no MCP servers, and keeps its sessions in the container's own folder, like Claude's. Your `AGENTS.md`, skills, subagents, prompts and rules come along as copies, fresh at each session start. It sends no usage data there, loads no plugins and does not check for its own updates (cbox updates it), unless your `config.toml` turns them on. A model you reach through warden (e.g. OpenRouter) works in normal mode only: safe mode has no warden.

## Updates

cbox updates Codex daily, like Claude Code (download in the background, install at the next start); `cbox update` updates both now. A rebuild installs the newest one.

## Start Codex yourself

`cbox codex` starts Codex instead of Claude Code, with the same login; in normal mode also with your MCP servers (the Mac's and warden's, see [MCP servers](mcp.md)). `cbox safe codex` starts it in a safe container. The container is its sandbox, as for Claude Code: Codex's own sandbox is off. Whether Codex asks before it acts is its own setting (`approval_policy` in `~/.codex/config.toml`). To make it the default for every session, set `CBOX_AGENT=codex` in `cbox.env`.

When you leave, Codex says how to continue: `codex resume <id>`. Run it as `cbox codex resume <id>` (`cbox safe codex resume <id>` in safe mode), or pick from a list with `cbox codex resume` ([Continue a session](commands.md)); `codex` on your Mac does not see the container's sessions. Codex runs without its background server in cbox: the container stops after your last session, so work you leave behind would not go on.

## Try it without a rebuild

Ask Claude to install Codex in the container (`sudo npm install -g @openai/codex`), or do it in `cbox shell`. It works until `cbox reset`, but the login stays in that container and Claude gets no instructions for it: tell it to use `codex exec` read-only (`-s read-only`).

## Turn it off

Remove its line from your dockerfile, run `cbox rebuild` and `cbox reset`. To also delete the login, remove `~/.config/claudebox/.codex` on your computer.
