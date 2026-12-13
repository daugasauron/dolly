# Pi: Claude on OpenRouter never answers in the browser (Messages API, anthropic-version refused by CORS)

- STATUS: OPEN
- PRIORITY: 360
- TAGS: bug,pi,agents,network,0.1.11

## Finding (home planner, 13 December 2026)

In Pi 1.8's model catalog, Claude on OpenRouter goes through OpenRouter's Messages API
(`/api/v1/messages`), which needs the `anthropic-version` header. OpenRouter's CORS answer does not
allow that header, so the browser refuses every such request before it is sent (net::ERR_FAILED):
Claude through OpenRouter cannot answer in any page. Seen on the home planner's newera-pi image on
9081 with a valid key ($0 spent: nothing reached OpenRouter). Not yet checked on pi-dolly and the
other Pi images, which most likely hit the same wall.

The planner's fix, in its image only (feature/home-planner 36c6fe134): ~/.pi/agent/models.json gives
anthropic/claude-sonnet-5.5 and claude-opus-5.5 OpenRouter's chat completions endpoint, which allows
Authorization through CORS, with Pi's own prices and context. Other Claude ids in Pi's list (Haiku,
Fable, the "latest" aliases) still go through the Messages API and fail the same way.

## Next

Check pi-dolly and the other Pi images in a real browser (the refusal happens before any request, so
it costs nothing). If they fail, decide where the general fix lives: one models.json the Pi images
share, every Claude id OpenRouter lists on chat completions, or Pi's own OpenRouter provider. A
browser test whose mock enforces OpenRouter's CORS answer keeps it from coming back.

## Done when

Every Claude model Pi lists for OpenRouter answers in Chrome and Firefox in every Pi image, and a
test whose mock refuses the Messages API's headers like OpenRouter does passes.
