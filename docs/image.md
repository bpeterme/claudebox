# The container image

The image is based on Ubuntu 26.04 and includes:

- Node.js 22, Claude Code, opencode
- Python 3, [uv](https://github.com/astral-sh/uv)
- Git, git-crypt, openssh-client
- ripgrep, fd-find, jq, eza
- zsh with autosuggestions and syntax highlighting
- SoX + PulseAudio client (for voice mode)
- A place for Playwright's browsers, `/opt/ms-playwright`, bind-mounted from
  `CBOX_PLAYWRIGHT_DIR` on the host: Chromium is downloaded once per machine rather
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

Point `CBOX_BUILD_DIR` in `cbox.env` at its folder and run `cbox rebuild`. cbox appends your file (without its `FROM` line) to claudebox's own dockerfile and builds both as one image, with your folder as the build context. Updates to claudebox's image reach yours at the next rebuild, with no copy to keep in step. claudebox's dockerfile ends as `USER claude` in `/Workspace`, so switch to `root` only where needed and back at the end. A dockerfile in `CBOX_BUILD_DIR` that starts from anything else is built as it is.

**Playwright + Chromium in the image** (about 1.3 GB). Without it, the first
project that needs a browser downloads it into the shared cache:

```dockerfile
# Playwright + Chromium, into /opt/ms-playwright (cbox's browser cache)
RUN uv run --no-project --with playwright python -m playwright install --with-deps chromium
```

When cbox creates a container and the cache is still empty, it copies these browsers into it once.
