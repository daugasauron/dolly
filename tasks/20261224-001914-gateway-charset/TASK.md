# The company gateway reads a body as UTF-8 while the server behind it may read another charset

- STATUS: CLOSED
- PRIORITY: 90
- TAGS: gateway,security,npm

- Found by agent 02 on 23-24 December while reviewing `swarm/company-mcp`: the gateway checks the JSON body, then passes on the sender's
  `Content-Type`. With `charset=utf-7` a tool left out of `tools` was still called; seen with the official MCP package on Express.
- The gateway in 0.1.12's guide has the same for the model's name: a service that honours the header could be asked for another model on the
  company's key. Read in the code, not tried. The key does not leak.
- Mended for MCP with a host test on `swarm/workspace-next-mcp` (74e600b03), not built, no browser test. `swarm/company-mcp` is not to be merged without it.
- Done when the gateway sends a checked body with a content type of its own, for the model and for MCP, with a host test for each.

Closed, 27 December 2026. In the release for the model's gateway: `docs/company.md` sends the body on as plain JSON, whatever charset or encoding the sandbox named. The MCP part is out of scope (the owner: no MCP).
