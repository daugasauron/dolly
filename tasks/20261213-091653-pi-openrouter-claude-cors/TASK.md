# Pi: Claude on OpenRouter never answers in the browser (Messages API, anthropic-version refused by CORS)

- STATUS: CLOSED
- PRIORITY: 240
- TAGS: bug,pi,agents,network,0.1.11

## State (15 December 2026)

Fixed for every Pi image of the catalog: fix/pi-openrouter-claude merged for round 11n (2a8bf914c),
which passed every stage (c9fb364ae). Left: only the four personas' own models.json, dropped at the
release that bumps them to this pi-dolly ("Left: the personas" below). Close then.

## Finding (home planner, 13 December 2026)

In Pi 1.8's model catalog, Claude on OpenRouter goes through OpenRouter's Messages API
(`/api/v1/messages`), which needs the `anthropic-version` header. OpenRouter's CORS answer does not
allow that header, so the browser refuses every such request before it is sent (net::ERR_FAILED):
Claude through OpenRouter cannot answer in any page. Seen on the home planner's Pi on
9081 with a valid key ($0 spent: nothing reached OpenRouter). Not yet checked on pi-dolly and the
other Pi images, which most likely hit the same wall.

The planner's fix, in its image only (feature/home-planner 36c6fe134): ~/.pi/agent/models.json gives
anthropic/claude-sonnet-5.5 and claude-opus-5.5 OpenRouter's chat completions endpoint, which allows
Authorization through CORS, with Pi's own prices and context. Other Claude ids in Pi's list (Haiku,
Fable, the "latest" aliases) still go through the Messages API and fail the same way.

## Measured (lane A, 13 December 2026)

Real browser, real openrouter.ai, a placeholder key (nothing billed), pi-dolly on round 11m's images
(`work/evidence-2026-12-13/pi-openrouter-claude-cors/`, `probe-*.log`):

- In a page's development mode (no HTTP policy, every request header kept, as the local servers
  run), Chrome refuses each Claude request at the preflight: "Request header field
  anthropic-dangerous-direct-browser-access is not allowed by Access-Control-Allow-Headers"
  (`/api/v1/messages?beta=true`, net::ERR_FAILED). OpenRouter's preflight allows neither that header
  nor `anthropic-version` or `anthropic-beta`. A model Pi asks over chat completions
  (openai/gpt-5-mini) reached OpenRouter (401 for the placeholder).
- Under a hardened policy whose rule names Authorization and X-Api-Key, the broker drops the other
  headers and the Claude request reached OpenRouter's Messages API (401). Whether OpenRouter
  answers a real key there without `anthropic-version` is not measured.
- Pi 1.8 has no provider-level setting that moves a built-in model to another API: models.json's
  provider `api` applies only to the models it defines, and `modelOverrides` take no `api` or
  `baseUrl` (pi-coding-agent's provider-composer.js).

## Fix (fix/pi-openrouter-claude)

- `demos/pi/openrouter-claude.mjs` writes Pi's models.json from the pinned pi-ai's catalog: the 20
  Claude models it sends to OpenRouter's Messages API (the "~…-latest" aliases among them) on
  chat completions, with Pi's own name, prices, limits and thinking levels, and the compat Pi gives
  Claude there (its ":batch" models'). Pi's preparation runs it; pi-dolly, which every Pi image of
  the catalog installs, puts it at `~/.pi/agent/models.json`. A later Pi version's catalog
  regenerates it.
- pi-browser: a stand-in for OpenRouter on an origin of its own answers preflights with the headers
  openrouter.ai allowed on 13 December; a page in development mode relays OpenRouter to it, and
  every Claude model `pi --list-models openrouter` lists (":batch" aside) has to answer. On round
  11m's pi-agent, without the fix, all 20 failed (`negative-11m-chromium.log`); with it, pi-browser
  passed 10 of 10 in each browser (13 December, 13:53-14:49, in lane A's build tree on round 11h's
  images with the upgrades of steps 1 and 2, where pi-dolly and pi-agent were built; `fixed/`).
- Rebuilds pi-dolly and the catalog images that install it: pi-agent, pi-minimal, pi-runtime,
  pi-desktop, pi-llm, pi-local, classicube-agent, dollyfile-studio, rts-arena, seven-kingdoms,
  slopyard.

## Left: the personas, at the release that bumps their dependencies

The personas are npm projects that dolly-build builds from published packages, not catalog
images. Four of them write their own `~/.pi/agent/models.json`, which takes the place of
pi-dolly's (Pi reads only that file), and route only Claude Sonnet 5.5 over chat completions; their
other Claude models fail the same way. Decision (13 December): at the release whose bump moves
them to a pi-dolly with this file, they drop their models.json and inherit pi-dolly's; their
answer caps (8000 tokens, classroom 4000) go. Delete the `FILE /home/dolly/.pi/agent/models.json`
block and its comment from:

- `demos/personas/analyst/Dollyfile-analyst`
- `demos/personas/classroom/Dollyfile-classroom`
- `demos/personas/coder/Dollyfile-coder`
- `demos/personas/office/Dollyfile-office`

Not before the bump: on 0.1.10's pi-dolly, without the file, their default model would fail too.
The interview persona needs nothing: its Pi uses only its corp provider (hiring.py's chat
completions), with no OpenRouter sign-in. A merge at preparation does not reach the personas, and
dolly-build has no step that could merge (`persona-attempt/`).

## Done when

Every Claude model Pi lists for OpenRouter answers in Chrome and Firefox in every Pi image, and a
test whose mock refuses the Messages API's headers like OpenRouter does passes; the four personas
have dropped their models.json at their bump.

## Closed (18 December 2026, 18:59)

Not done: Pi on OpenRouter with Claude is not a focus; the finding is above.
