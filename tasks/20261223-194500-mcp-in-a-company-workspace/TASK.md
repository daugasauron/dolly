# MCP servers in a company's workspace

- STATUS: CLOSED
- PRIORITY: 70
- TAGS: npm,docs,agents,parked

- Atlassian, GitHub, Slack and many in-house platforms offer MCP servers; the company guide says nothing of them. Agent 09, `swarm/company-mcp`.
- Found on 23 December, in Node only: Pi 1.10.0, in the workspace image already, has a whole MCP client (`~/.pi/agent/mcp.json`). The guide's
  gateway drops MCP's headers, so both kinds of remote server fail today. Five request headers and one answer header let both through, with
  the token on the gateway's side only. The protocol changed on 2026-07-28: no sessions any more, every call a POST; older servers still use
  sessions, so both are needed.
- Decided by the coordinator: no new command, skill or host module. The gateway passes the headers and may hold a list of allowed tools per
  service, judged by the call's body; a section in the guide, reading first and writing as a second step; a browser test with both kinds.
- `exposure` must be `direct` or `deferred`: Pi's default reaches tools through `codemode`, which fails in Dolly.
- Local servers over stdio from Pi do not work: it starts them with `detached` (`tasks/20261223-161000-spawn-its-own-session`).
- Written on `swarm/company-mcp` (b6233053b); in Node everything passed, Pi's calls included. The first run in Dolly (Chrome) failed: the
  official packages read an event stream through the global `TextDecoderStream`, which Janis lacked, and hide the error. Janis has it and
  `TextEncoderStream` now (`swarm/company-janis-web`, d959b58ef; 26 recipes get new pins). The rerun waits.
- Second run in Dolly (Chrome, once): both official packages passed over HTTP and stdio, and `pi mcp list`. Pi's own request failed: the
  test's helper reads its input with `for await (... of process.stdin)`, which Janis did not support. Fixed in Janis (aa04096b3, in
  `swarm/company-mcp` fcdeb1085); its new cases have not run in Dolly. The third run waits.
- Third run, with both Janis fixes (fcdeb1085): 10 of 10 in Chrome and 10 of 10 in Firefox, Pi's own request with a tool that reports its
  progress included, against a stand-in server. The comparison of Janis with Node then found that a strict `TextDecoder`'s error lacked Node's
  code; mended (86b5fe426, in e75fb93cf), and all runs are queued again on it. A real MCP server was never asked.
- e75fb93cf, the final commit: MCP, the API clients and the comparison of Janis with Node each 10 of 10 in Chrome and in Firefox, against stand-ins.
  Not tried: a cut stream resumed, a server with only a sign-in page, any real server. Left: merging after 0.1.12.
- For the version after 0.1.12. Done when the test passed ten times in both browsers and the guide has its section.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
