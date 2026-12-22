# Company services

Pi skills for a company's GitHub, GitLab, Jira, Confluence, Slack and Teams, and `ask`, the one command
they use (`skills/services/ask`: `curl` and `jq`, no service's code). They are for a sandbox made with
[dolly-build](../../../docs/npm.md).

1. Copy `skills/services` and the services you have into the project's `public/skills/`. Write your own
   projects and channels in place of the examples: an agent follows what it reads there.
2. In the recipe, install `curl` and `jq`, and give the sandbox `ask` and each service's address:

       FILE /usr/bin/ask
           #!/bin/slop
           exec /bin/slop /home/dolly/.pi/agent/skills/services/ask "$@"
       FILE /home/dolly/.config/services/jira
           https://agents.corp.example/jira/rest/api/2

3. Add the `HTTP` rows it may ask, reads first:

       HTTP GET https://agents.corp.example/jira/*
       HTTP POST https://agents.corp.example/jira/rest/api/2/issue/*

The addresses are those of a gateway of yours, which signs in to the service, so that no key is in the
sandbox. Without a gateway, for a trial by one person against a service that lets browsers ask
(GitHub, GitLab), the file's second line is the header, `Authorization: Bearer TOKEN`, and the row ends with
`authorization`. The person writes that line in the sandbox; it never goes into the recipe or `public/`,
which anyone who can open the page can read.

| Service | Address ends with | The account behind it |
| --- | --- | --- |
| `github` | `api.github.com`, or `/api/v3` on your server | Fine-grained token for chosen repositories: Contents, Issues, Pull requests, Actions (read) |
| `gitlab` | `/api/v4` | A project access token with the Developer role, or a fine-grained token |
| `jira` | `/rest/api/2` | A user of its own, in the projects it needs: `read:jira-work`, `write:jira-work` |
| `confluence` | `/wiki` | The same user: `search:confluence`, `read:page:confluence`, `write:page:confluence` for drafts |
| `slack` | `slack.com/api` | A bot, invited to its channels: `channels:read`, `channels:history`, `chat:write` |
| `teams` | the webhook's whole address | A Workflows webhook of one channel |

- The rows see an address, never a body: that the agent writes only to one channel or project is the
  account's right, not a row's. Protect `main` at the Git host.
- A row for a service many companies share names your part of it (`/repos/acme/*`), or others' keys and
  repositories are as open to a hostile text as yours.
- Jira Data Center: `search` in place of `search/jql`, with `startAt` and `total`. Confluence Data Center: the
  address without `/wiki`, `rest/api/content/ID` with `expand=body.storage,version` for a page.

`node --test demos/company/services/test/ask.test.mjs` runs every command the skills show against stand-ins that
answer as each service's documentation says; `test/services-browser.mjs` runs them in Dolly.
