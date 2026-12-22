# Workspaces for a company

Four example sandboxes a company makes from Dolly's npm packages alone: an agent, the programs its work
needs and skills for the company's services, in a browser tab. [The company guide](../../docs/company.md)
builds one step by step and explains each part; these are finished ones, with stand-ins for the services.

| Example | Its agent | What it may reach |
| --- | --- | --- |
| [`engineering`](engineering/) | Takes a Jira ticket to a tested pull request, with Git and Python | The model; Jira (read, comment, move a ticket); Confluence (read); one GitHub organisation (clone, push a branch, open a pull request, comment) |
| [`support`](support/) | Reads a customer's ticket, finds what the team already knows, drafts the reply, in WordCraft to change by hand. It has no way to post: customers write the tickets | The model; Jira and Confluence, read only |
| [`finance`](finance/) | Reconciles and explains the files a person gives it, with Python, openpyxl and GridCraft (`reconcile.py`) | The model |
| [`people`](people/) | Answers from the company's own policies and drafts letters in WordCraft. Nothing is kept once the tab closes | The model; Confluence, read only |

An example holds what is its own: the recipe, `gateway.json`, its skill and the packages it offers. The page
and `gateway.py` come out of the guide and the services' skills out of [`services`](services/README.md): `take.mjs`
writes them beside it at each build. The programs an agent opens beside the conversation (GridCraft, WordCraft) need
WebGPU, which Chrome has; elsewhere it opens a copy to read. Save keeps a session in the browser, in all but `people`.

## Try one

Node 22, Python 3.9, Git and Chrome. No account and no key: `standins.py` answers as Jira, Confluence and
GitHub do, over made-up data.

```sh
cd engineering               # or support, finance, people
npm install
npm run build                # the recipe's pins as installed, the image, in a headless browser, and the site
npm run services &           # the stand-ins, at http://127.0.0.1:9121/
npm start                    # the gateway: http://localhost:9120/
```

The model is yours to give: any OpenAI-compatible endpoint, its key in the stand-ins' environment.

```sh
MODEL_KEY=... npm run services -- --model-url https://llm.corp.example/v1/chat/completions
```

A pull request the agent opens is a page of the stand-ins: its address is in the answer.

## Make it yours

Start with the guide, and take from an example its recipe, `gateway.json` and skill. Then give the services' real
addresses in `gateway.json` and their keys in `keys.env`, and write your organisation, projects and repositories in place
of `acme`, `ORD` and `SUP`. Everyone acts as the gateway's one account in Jira and GitHub: only its log and a commit's
author name the person.

## Tests

```sh
node --test 'test/*.test.mjs'       # recipes against gateways, the stand-ins, reconcile.py: Python and Git
node test/company-browser.mjs       # the built examples behind a sign-on, with a scripted model
```
