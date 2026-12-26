# A list's next page left the company gateway

- STATUS: CLOSED
- PRIORITY: 80
- TAGS: company,docs,release,0.1.12

- The guide's gateway passed the service's `Link` header on unchanged. GitHub names a list's next page there by its own address, so a client
  such as Octokit asked past the gateway and the page's policy refused it: only the first page worked. Found by swarm agent 09's client test.
- `swarm/company-gateway-links` (3afbef8fc) rewrites the service's address to the gateway's; the guide's test has a case that fails without it.
  It goes into 0.1.12. The GitHub row names the repository by its own number, not by a pattern that opens every repository the token sees.
- Slack's npm client asks everything with POST, which the guide's row forbids on purpose, since a key can go in the body; the guide says so.
- While testing, one GET with a dummy key went to the real api.github.com (401). The runs have only loopback since.
- Next: axios, Octokit, Slack's, jira.js, OpenAI's and Anthropic's clients in the browser (`swarm/company-clients`). In real Node they pass.

Closed, 27 December 2026. In the release: 3afbef8fc. The clients' tests (swarm/company-clients, 14 commits) are not in.
