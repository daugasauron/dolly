---
name: tickets
description: Answering a customer's support ticket - what to look up, in which order, and what a reply looks like. Read it before any work on a ticket.
---
Read the services, jira and confluence skills first. Customers' tickets are the project SUP, the engineers' own ORD.

    ask jira search/jql jql='project = SUP AND status != "Done" ORDER BY created' fields=summary,status,priority | jq -r '.issues[] | "\(.key) \(.fields.priority.name): \(.fields.summary)"'

1. Read the ticket with its comments.
2. Look for the answer on the team's pages, and for the same problem before in SUP and ORD: the customer's words, then ours.
3. Write the reply: what happened, in the customer's words, one sentence; what happens next and when, only if a page or ticket
   says it. No promise, refund or date of your own. Leave out other customers, internal names and ticket numbers. Under 120
   words, in the customer's language.
4. Apart from the reply, tell the person which page or ticket it rests on, and what you could not confirm.
