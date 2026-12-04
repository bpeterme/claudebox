# Installing claudebox

## Prerequisites
- **macOS:** [Apple Container](https://github.com/apple/container) 1.0.0+ — requires macOS 26 and Apple Silicon (`cbox doctor` tells you when newer releases fix security issues)
- **Linux (incl. WSL2):** Docker — see [Linux and WSL](#linux-and-wsl)

### Linux and WSL

claudebox uses Docker on Linux. On WSL2 that is either Docker Engine installed in
the distro (behaves like any Linux) or Docker Desktop with WSL integration.

warden keeps secrets in the desktop keyring through `secret-tool`, as flux does:

```bash
sudo apt install libsecret-tools        # Fedora: sudo dnf install libsecret
```

WSL2 and servers usually run no keyring; start one per session first:

```bash
sudo apt install gnome-keyring dbus-x11
[ -n "$DBUS_SESSION_BUS_ADDRESS" ] || eval "$(dbus-launch --sh-syntax)"
read -rsp "Keyring password: " pw; echo   # the first unlock creates the keyring with it
printf '%s' "$pw" | gnome-keyring-daemon --unlock --components=secrets >/dev/null; unset pw
```

Docker Desktop: turn on Settings → Resources → WSL integration for your distro,
and add yourself to the `docker` group (`sudo usermod -aG docker $USER`, then
`wsl --shutdown`). `cbox` says which of these is missing.

The warden broker listens on the Docker bridge address (`docker0`). Docker
Desktop on WSL has none inside the distro; there `cbox` uses the distro's `eth0`
address, which Docker Desktop's containers reach (WSL 2 distros share one
network). Set `CBOX_WARDEN_HOST` to choose another address.

Mac-only features (iMCP and other host MCP servers that need macOS apps,
WhatsApp chats) are not available on Linux.

## Installation
### Homebrew (macOS)

```bash
brew tap bpeterme/claudebox
brew install bpeterme/claudebox/claudebox
cbox --help
```

### Manual (Linux, WSL — or macOS)

Homebrew on Linux is untested; use a clone:

```bash
git clone https://github.com/bpeterme/claudebox.git ~/.local/share/claudebox-src
mkdir -p ~/.local/bin && ln -s ~/.local/share/claudebox-src/cbox.sh ~/.local/bin/cbox
# update later: git -C ~/.local/share/claudebox-src pull
```

The link puts `cbox` on your `PATH`, where scripts find it. If your shell says
`cbox: command not found`, add `export PATH="$HOME/.local/bin:$PATH"` to your
`~/.zshrc` or `~/.bashrc`.

For tab completion, also add to your `~/.zshrc` or `~/.bashrc`:

```bash
source ~/.local/share/claudebox-src/cbox.sh
```

Then:

```bash
cbox --help
```
