# Development inside a Donna image, with Claude

- STATUS: OPEN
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
