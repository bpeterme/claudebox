# The container image

The image is based on Ubuntu 26.04 and includes:

- Node.js 22, Claude Code (other coding agents are yours to add, below)
- Python 3, [uv](https://github.com/astral-sh/uv)
- Git, git-crypt, openssh-client
- ripgrep, fd-find, jq, eza
- zsh with autosuggestions and syntax highlighting
- SoX + PulseAudio client (for voice input with `CBOX_AUDIO=pulse`, until 2027-01-31)
- A place for Playwright's browsers, `/opt/ms-playwright`, bind-mounted from
  `$CBOX_DATA_DIR/ms-playwright` on the host: Chromium is downloaded once per machine rather
  than once per container, and survives `cbox reset`, `cbox prune` and image rebuilds.
  To have it in the image already, add it yourself (below)

The container user is `claude` (UID matches your host UID to avoid permission issues on mounted volumes).

## Your own additions to the image

Keep a dockerfile with only your changes and let cbox put it on top of claudebox's:

```dockerfile
FROM claudebox

USER root
RUN apt-get update && apt-get install -y tmux
USER claude
```

Save it as `~/.config/claudebox/image/dockerfile` and run `cbox rebuild`; projects get the new image with `cbox reset`. A symlink to a dockerfile in your dotfiles works too: `ln -s <your dockerfile> ~/.config/claudebox/image/dockerfile`. Link the file, not a folder: the `image` folder is the build context, everything in it goes to the builder, so keep only the dockerfile there and the files it `COPY`s. cbox appends your file (without its `FROM` line) to claudebox's own dockerfile and builds both as one image. Updates to claudebox's image reach yours at the next rebuild, with no copy to keep in step. claudebox's dockerfile ends as `USER claude` in `/Workspace`, so switch to `root` only where needed and back at the end. A dockerfile there that starts from anything else is built as it is.

**A ready-made start:** `dockerfile.example` has commented-out lines for the other coding agents and for Playwright. Copy it to `~/.config/claudebox/image/dockerfile` and uncomment what you want. It is in `$(brew --prefix)/share/claudebox/` with Homebrew, in the cloned folder without.

**More coding agents.** Claude Code is in claudebox's image; other agents are in yours if you want them, so nobody carries the ones they do not use. cbox finds them in the image at `cbox rebuild` and updates them daily, like Claude Code:

```dockerfile
# opencode: start it with `cbox oc`
RUN npm install -g opencode-ai && opencode --version
# Codex: Claude can ask it for a second opinion; `cbox codex` starts it
RUN npm install -g @openai/codex && codex --version
```

`cbox help` shows `cbox oc` once opencode is in the image. To try an agent first, install it in a container (`cbox shell`, then `sudo npm install -g <package>`, or ask Claude to): it works there until `cbox reset`, but its login is not kept and cbox's help does not show it.

**Playwright + Chromium in the image** (about 1.3 GB). Without it, the first
project that needs a browser downloads it into the shared cache:

```dockerfile
# Playwright + Chromium, into /opt/ms-playwright (cbox's browser cache)
RUN uv run --no-project --with playwright python -m playwright install --with-deps chromium
```

When cbox creates a container and the cache is still empty, it copies these browsers into it once.
