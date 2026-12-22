---
name: tickets
description: Customers' support tickets and the engineers' own in Jira, read only - find them, read one with its comments, look for the same problem before, and draft a reply. Read it before any work on a ticket.
---

`J=http://127.0.0.1:9120/jira/rest/api/2`. The gateway signs in for you; send no key.

- Waiting: `curl -sS -G $J/search/jql --data-urlencode 'jql=project = SUP AND status != "Done" ORDER BY created' -d fields=summary,status,priority`
- Read, comments included: `curl -sS $J/issue/SUP-311`
- Seen before: `jql=project = SUP AND text ~ "charged twice"`, then the engineers' tickets with `project = ORD`. Try the customer's
  words and then ours.

## The reply

1. What happened, in the customer's words, one sentence. 2. What we know, from the page or ticket you name to the person (not to the
customer). 3. What happens next and when, only if a page or ticket says it. No promise, refund or date of your own.
Leave out other customers, internal names and ticket numbers. Under 120 words, in the customer's language.
Then tell the person apart from the draft: where it comes from, and what you could not confirm.
