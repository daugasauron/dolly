# The company gateway reads a body as UTF-8 while the server behind it may read another charset

- STATUS: CLOSED
- PRIORITY: 90
- TAGS: gateway,security,npm

## State (26 December 2026)

Mended on `fix/gateway-one-reading` for the model's name, in the guide's `gateway.py` (`docs/company.md`), with host tests.
For MCP's tools the charset is mended on `swarm/workspace-next-mcp` (75201cb10), not on `swarm/company-mcp` (e75fb93cf); both still
pass on `Content-Encoding` and read UTF-16. Left: give MCP the two further mends below before it is merged.

## The fault

The gateway lets the sandbox ask for the models of `models.json` alone. `names_one` parses the body as JSON in UTF-8 and wants one
`model`, a listed one. Then `ask` passed the body on with the sender's own `Content-Type`. A server that honours
its `charset` reads the same bytes as other text, and can find a second `model` in them, which wins.

Input, from anything that runs in the sandbox (a hostile page or ticket that talked the assistant round is enough):

    POST /llm/v1/chat/completions
    Content-Type: application/json; charset=utf-7

    {"model":"company-model","+AG0-odel":"dearest-model"}

`+AG0-` is `m` in UTF-7. Seen on 24 December with the guide's gateway before and after the mend, before a server of express 5.3.0
(body-parser 2.4.0, iconv-lite 0.7.3) that says which model it was asked for: `dearest-model` before, `company-model` after.
body-parser takes any charset that begins with `utf-`.

The same with MCP: `{"name":"find","+AG4-ame":"close"}` ran the tool `close`, which `tools` left out, on
`@modelcontextprotocol/sdk` 1.32.3 with its own Express app.

## Reach

- What it gives: another model on the company's key, so cost, or a model the company did not approve. With MCP, a tool that writes where only
  reading was allowed.
- What it does not give: the key, which stays in the gateway; another service or path (`allow` is checked on the path); another site.
- It needs a server behind the gateway that decodes by the header, as Node's Express does. A server that always reads JSON as UTF-8
  is not reached. No provider's or LLM gateway's own server was tried.

## Versions

The guide came on 22 December (43c63d95e). It is in no release and not on `main`. `demos/personas/company/gateway.py` writes the
model and the content type itself, so it is not reached.

## The mend

A body the gateway checked goes on with `content-type: application/json`, which is UTF-8 by its standard, whatever the sender said.
Test: "the company's key answers for the models of models.json alone" in `test/company-guide.test.mjs`, which failed before.

26 December, by reading: two more ways to be read differently, closed in the same place.

- `Content-Encoding` went on with a body that the gateway reads unpacked. Bytes that are JSON and also a valid packed stream
  would be another request to a service that unpacks. Zstandard and gzip cannot begin as JSON; for brotli and bare deflate
  no such body was built, and none was shown to be impossible. A checked body is now sent without the header.
- Python reads JSON's bytes also as UTF-16 or UTF-32, by their first bytes. Only UTF-8 is taken now, without a mark at its start.

No difference found, by reading: a second `Content-Type` line (the first alone went on, now none does), repeated or escaped names
of `model` at the top (one is wanted), a chunked body and so its trailers (refused). A field with further models, such as LiteLLM's `fallbacks`, is
passed on: the guide says that the key must bound those.

- Found by agent 02 on 23-24 December while reviewing `swarm/company-mcp`: the gateway checks the JSON body, then passes on the sender's
  `Content-Type`. With `charset=utf-7` a tool left out of `tools` was still called; seen with the official MCP package on Express.
- The gateway in 0.1.12's guide has the same for the model's name: a service that honours the header could be asked for another model on the
  company's key. Read in the code, not tried. The key does not leak.
- Mended for MCP with a host test on `swarm/workspace-next-mcp` (74e600b03), not built, no browser test. `swarm/company-mcp` is not to be merged without it.
- Done when the gateway sends a checked body with a content type of its own, for the model and for MCP, with a host test for each.

Closed, 27 December 2026. In the release for the model's gateway: `docs/company.md` sends the body on as plain JSON, whatever charset or encoding the sandbox named. The MCP part is out of scope (the owner: no MCP).
