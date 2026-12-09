# Development inside a Donna image, with Claude

- STATUS: CLOSED
- PRIORITY: 100
- TAGS: donna,agent,owner

The owner (2026-12-01): "Separately, I want to migrate all the development to a custom image
running inside donna. The problem is how to actually run claude from in there. Ideally I want to
use pi agent but I guess thats against the TOS still?.."

## The terms, read 2026-12-01

https://code.claude.com/docs/en/legal-and-compliance ("Authentication and credential use"):

- "OAuth authentication is intended exclusively for purchasers of Claude Free, Pro, Max, Ultra,
  Team, and Enterprise subscription plans and is designed to support ordinary use of Claude Code
  and other native Anthropic applications."
- "Developers building products or services that interact with Claude's capabilities, including
  those using the Agent SDK, should use API key authentication ... developers may not collect,
  store, or intermediate Claude.ai credentials or session tokens — sign-in to a Claude account
  must complete through Anthropic's own flow."
- "Nor does it prevent an end user from signing in to the unmodified Claude Code binary with their
  own Claude subscription, including where a platform hosts Claude Code".

So Pi with the subscription's sign-in is outside the terms; Pi with an Anthropic API key is
within them (it ran in Dolly on 2026-10-23, tasks/20261023-132500-claude-subscription); the
unmodified Claude Code signed in with the owner's own subscription is within them, wherever it is
hosted.

## What Donna changes

The 2026-10-23 attempt (same task) failed only because a browser cannot complete the sign-in: the
OAuth endpoints and Claude Code's first-run checks send no CORS headers. Donna's `http@0` is
native (`~/dev/donna/docs/host-boundary.md`): no CORS, so Claude Code's own flow could complete
without any relay.

## Unknowns to measure

- `closed-source-agent` runs Claude Code 2.1.112, the last JavaScript release; later releases are
  native executables, which cannot run in Wasm. Whether 2.1.112 still signs in and serves today's
  models, and how long Anthropic keeps accepting it, is unknown; staying on it means no updates.
- Its Bash tool wants `bash` or `zsh` (Slop is neither); `zsh` is in the catalog.
- Under Janis (QuickJS-ng), the speed of a full Claude Code session.
- What of the development itself (image builds, browser tests in Chrome and Firefox) can run in a
  Donna image at all.

## The owner: "Could I use some emulator to run a native newer claude binary?" (2026-12-01)

Not measured; what it would take, from what is measured:
- Releases after 2.1.112 are Bun executables (JavaScriptCore and the bundled JS) for x86-64 or
  arm64 Linux. Inside Wasm only an interpreting user-mode emulator fits (a Blink-style one, in C);
  box64 and FEX need a native host to recompile to, QEMU's user mode its JIT.
- Speed: the nearest measurement is d8 on V8's arm64 simulator, 90 to 220 times slower than V8's
  interpreter natively (demos/chromium/README.md, "Speed"), against which Janis is 2 to 3 times
  slower. JavaScriptCore's JIT gains nothing under an interpreted CPU, so every line of Claude
  Code's JS, its start-up and its terminal redraws, runs at about that pace.
- Network: the binary opens TCP connections and does its own TLS. Programs in Dolly and Donna get
  no outside sockets, only `http@0` (AGENTS.md). It would need a proxy in the image that ends
  its TLS with a CA of ours (`HTTPS_PROXY` and `NODE_EXTRA_CA_CERTS`, which Claude Code supports for
  corporate proxies) and sends each request through `http@0`; the sign-in token passes through
  that proxy.
- Interface: Bun wants epoll, eventfd, futex-based threads, signals for its collector and
  `/proc/self/exe` to find its code; epoll is not in Dolly's substrate today.
- Terms: the binary runs unmodified, as published.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 1 December. Donna is not a focus (the owner, 3 December).
