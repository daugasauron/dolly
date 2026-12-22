# Workspaces for a company

Example sandboxes that a company makes from Dolly's npm packages alone and serves to its people: an
agent, the programs its work needs and skills for the company's services, in a browser tab.

| Example | Its agent | What it may reach |
| --- | --- | --- |
| [`engineering`](engineering/) | Takes a Jira ticket to a tested pull request, with Git and Python | The model; Jira (read, comment, move a ticket); Confluence (read); one GitHub organisation (clone, push a branch, open a pull request, comment) |
| [`support`](support/) | Reads a customer's ticket, finds what the team already knows, drafts the reply. It has no way to post: customers write the tickets | The model; Jira and Confluence, read only |
| [`finance`](finance/) | Reconciles and explains the files a person gives it, with Python, openpyxl and a spreadsheet (`reconcile.py`) | The model |
| [`people`](people/) | Answers from the company's own policies and drafts letters in WordCraft. Nothing is kept once the tab closes | The model; Confluence, read only |

`support`, `finance` and `people` are a recipe, a `gateway.json` and skills; their page is `engineering`'s, which
`npm run build` copies.

```mermaid
flowchart LR
  B["browser tab<br/>sandbox, no keys"] -- "the recipe's HTTP rows" --> S["your sign-on"]
  S -- "who the person is" --> G["gateway.py<br/>the site, the list, the keys"]
  G --> L["LLM"] & J["Jira, Confluence"] & H["GitHub"]
```

## Try it

Node 22, Python 3.9, Git and Chrome. No account and no key: the services are stand-ins
(`standins.py`) that answer as the real ones do, over made-up data.

```sh
cd engineering                # or support, finance, people
npm install
npm run build                # the image, in a headless browser, and the site: engineering/
npm run services &           # the stand-ins, at http://127.0.0.1:9121/
export LLM_KEY=llm-standin GITHUB_TOKEN=github-standin
export ATLASSIAN_USER=workspace@corp.example ATLASSIAN_TOKEN=atlassian-standin
npm start                    # the gateway: http://127.0.0.1:9120/
```

The model is yours to give: any OpenAI-compatible endpoint, its key in the stand-ins' environment.

```sh
MODEL_KEY=... npm run services -- --model-url https://llm.corp.example/v1/chat/completions
```

## Make it yours

Copy `engineering/` and `gateway.py` (for another example its directory too), then:

1. **Services**: in `gateway.json`, each `to` is the service's address and `allow` what may be asked of it.

   | At | `to`, in the cloud | Your own server |
   | --- | --- | --- |
   | `/llm/` | your LLM gateway's address, up to `v1/` | the same |
   | `/git/` | `https://github.com/` | `https://github.corp.example/` |
   | `/github/` | `https://api.github.com/` | `https://github.corp.example/api/v3/` |
   | `/jira/` | `https://YOU.atlassian.net/` | your Jira's address; find with `rest/api/2/search`, not `search/jql` |
   | `/confluence/` | `https://YOU.atlassian.net/` | your Confluence's address; its API has no `wiki/api/v2`: change the skill |

2. **Names**: `acme` is the GitHub organisation, `ORD` the Jira project, `company-model` the model.
   They are in the recipe, `gateway.json` and `public/skills/`.
3. **Keys**: in the environment of the gateway, which `bearer` and `basic` name. A Jira or Confluence server's
   personal token is a `bearer`; Atlassian's cloud wants `basic`, the account's address and its API token.
   Give each the least it needs, and protect `main` on GitHub.
4. **Address**: the one your people open, over HTTPS, in the recipe and the skills at once:

   ```sh
   sed -i 's|http://127.0.0.1:9120|https://workspace.corp.example|' Dollyfile-engineering public/skills/*/*
   ```

5. **Sign-on**: put your proxy for it (oauth2-proxy, an identity-aware load balancer) in front of the whole address,
   and name in `person_header` the header it says the person in (`X-Forwarded-Email`). It must remove that header from
   what a browser sends, and nothing but the proxy may reach the gateway. To answer another machine set `"host": "0.0.0.0"`,
   which the gateway accepts only with a `person_header`.
6. `npm run build` again. The host modules, programs and the agent's instructions are in the recipe too.

## What holds, and what does not

- The page refuses what the recipe's `HTTP` rows do not list, before it leaves the browser; the gateway refuses it
  again, by its narrower `allow`. Neither depends on what the agent or a repository's script does.
- The sandbox holds no key and no cookie. Its page adds the person's sign-on to requests for the gateway
  (`public/main.mjs`), and says so when it has ended.
- The gateway answers only the workspace's own page (`Sec-Fetch-Site`), follows no redirect and logs who asked
  what as JSON lines, not the bodies.
- **What is listed can be misused.** A hostile ticket can talk the agent into a comment or a branch with something it
  read. Ask of each `allow` line what an enemy would type.
- **Every person acts as the gateway's account** in Jira and GitHub, and reads what it can read; only the log and the
  commits' author tell them apart. Where that will not do, exchange the sign-on for each person's own token in
  `authorization()`.
- **What the agent reads goes to the model**, a payroll file as much as a ticket: choose the model's host accordingly.
- The gateway has no limit per person and no cache. It is small enough to read whole, which you should.

## Tests

```sh
node --test 'test/*.test.mjs'          # the gateway, the stand-ins, the recipes, reconcile.py: Python and Git
node test/company-browser.mjs         # the built examples behind a sign-on, with a scripted model
```
