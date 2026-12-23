# The company gateway reads a body as UTF-8 while the server behind it may read another charset

- STATUS: OPEN
- PRIORITY: 90
- TAGS: gateway,security,npm

## State (24 December 2026)

Mended on this branch, `fix/gateway-charset`, for the model's name, in the guide's `gateway.py` (`docs/company.md`), with a host test.
For MCP's tools the same mend is on `swarm/workspace-next-mcp` (75201cb10); `swarm/company-mcp` (e75fb93cf) lacks it.
Left: merge this one with the guide; merge MCP only from the branch that has the mend.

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
Refusing other charsets would do as well, with more code. Test: "the company's key answers for the models of models.json alone" in
`test/company-guide.test.mjs`, which failed before.
