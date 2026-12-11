# Plan: voice input on a cbox account through warden

Status: phase 1 built 2026-12-12 (dev); phase 2 (dev branch test on the Mac) open. Builds on [voice-via-warden.md](voice-via-warden.md) (phase 1) and the account route ([accounts.md](accounts.md)).

## Problem

On a cbox account, Claude Code's API calls go to `ANTHROPIC_BASE_URL` = warden, which adds the account's token; the container holds only a stand-in (`CLAUDE_CODE_OAUTH_TOKEN=warden`). Voice input does not use that address. Claude Code (2.1.337) opens its speech connection itself:

- `wss://api.anthropic.com/api/ws/speech_to_text/voice_stream?…`, header `Authorization: Bearer <OAuth token>`.
- The host comes from its OAuth settings (`BASE_API_URL`). The only override, `CLAUDE_CODE_CUSTOM_OAUTH_URL`, accepts a fixed list of Anthropic addresses.
- It honors `HTTPS_PROXY` / `NO_PROXY` for this connection, and extra CAs from `NODE_EXTRA_CA_CERTS`.

With the stand-in token, Anthropic refuses the connection; after three tries Claude Code pauses voice input ("Check your microphone").

## Goal

Voice input works on a cbox account, live switching included, and the account's token still never enters the container.

## Design

```
claude ─HTTPS_PROXY─▶ cbox-tunnel proxy (container, 127.0.0.1)
          │  CONNECT api.anthropic.com:443 ─▶ tunnel channel `anthropic` ─▶ warden (Mac)
          │                                     TLS with warden's own certificate for api.anthropic.com
          │                                     stand-in token → the account's token, then TLS to Anthropic
          └  CONNECT anything else ─▶ straight out from the container (no Mac involved)
```

1. **Only where needed.** Sessions on the account route with voice input (`CBOX_AUDIO`, not safe mode). Every other session is unchanged.
2. **Stand-in names the session.** `CLAUDE_CODE_OAUTH_TOKEN=warden-<key>` instead of `warden`, `<key>` being the session's route key (already in `ANTHROPIC_BASE_URL`). Warden maps it to the account like the route does, so a switch applies to voice too.
3. **Container proxy.** The tunnel's container side listens on `127.0.0.1:<port>` (like safe mode's egress). `CONNECT api.anthropic.com:443` goes to the host channel `anthropic`; any other `CONNECT` is spliced directly from the container. Plain-HTTP proxy requests are refused.
4. **Claude only.** `HTTPS_PROXY` and `NODE_EXTRA_CA_CERTS` are set for the claude process. A SessionStart hook writes `unset HTTPS_PROXY https_proxy NODE_EXTRA_CA_CERTS` into `$CLAUDE_ENV_FILE`, so Bash commands and the tools they start never see them.
5. **Warden's certificate.** A CA of warden's own, created on first use with `openssl`: key `0600` in the warden folder, never in the container. It is name-constrained to `api.anthropic.com` and signs one leaf for that name. The container gets only the CA's public certificate.
6. **Host side (channel `anthropic`).** TLS server with ALPN `http/1.1` only. Per request: read the head; if `Authorization` is exactly `Bearer warden-<key>` of a live session of this container, replace it with the account's token; anything else passes unchanged. Then TLS to the real `api.anthropic.com` (normal key exchange). Upgrade requests (`101`): splice both ways. Other requests: one per connection (`Connection: close`).
7. **Refusals.** No live session key → the stand-in passes unchanged and Anthropic refuses it (no token leaks). Channel without a grant (session not on the route, or safe mode) → closed at once, like `mic`.

## Risks

- **A trusted certificate for api.anthropic.com in the container.** Limited by: name constraint, CA key only on the Mac, CA trusted only by the claude process (not the system store), and nothing passes through warden that Claude did not already send to Anthropic.
- **Claude Code changes.** The speech URL, its header or the proxy handling can change with an update. Then only voice input stops working; the rest of the session is unaffected.
- **Other api.anthropic.com calls of Claude** (profile, hello, OAuth) take the same path and get the same swap. Expected to work like the route; tested in phase 1.

## Phases

1. Container proxy + channel `anthropic` + certificate + token swap; tests with a fake upstream (TLS, own CA) and a fake websocket. About 1 day.
2. Dev branch test on the Mac: dictation on a cbox account, switch account mid-session then dictate, a Bash `curl https://api.anthropic.com` sees no proxy.

## Tests

- Proxy: api.anthropic.com goes to the host; another host goes direct; plain HTTP refused.
- Host: the session's stand-in is swapped; a foreign `Authorization` or `x-api-key` passes unchanged; an unknown stand-in passes unchanged; the token never appears in the log.
- Websocket: 101 and frames both ways after the swap.
- Certificate: created once, `0600` key, name constraint present, reused.
- Env: the SessionStart hook's line unsets the variables.

## Phase 1 as built

- Stand-in `warden-<key>` for every session on the route (not only with voice input): it costs nothing and keeps one code path.
- The container proxy listens in every normal container's tunnel (`anthropic=proxy:127.0.0.1:3129`), never in safe mode. Only sessions with voice input set `HTTPS_PROXY`; the host refuses the channel while no Claude session of the container is on a cbox account.
- `NO_PROXY` also names warden's host, so Claude's calls to `ANTHROPIC_BASE_URL` never take the proxy.
- The host relays TLS in one thread per connection (select), not two: an SSL socket must not read and write in two threads at once. It ends with `close_notify`, so clients see a clean end.
- Certificates: EC P-256, CA 10 years, leaf 1 year, both renewed 30 days before their end (checked at every session start). Works with macOS's LibreSSL and OpenSSL 3.
- Session start waits for the container's proxy listener (as safe mode does for its egress proxy), so the first connection cannot fail.
