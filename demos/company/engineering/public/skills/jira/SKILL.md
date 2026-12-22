---
name: jira
description: The team's Jira tickets - find them with JQL, read one with its comments, comment, move it to another status. Read it before any work on a ticket.
---

`J=http://127.0.0.1:9120/jira/rest/api/2`. The gateway signs in for you; send no key.

- Find: `curl -sS -G $J/search/jql --data-urlencode 'jql=project = ORD AND status = "To Do" ORDER BY updated' -d fields=summary,status,assignee`
- Read, comments included: `curl -sS $J/issue/ORD-140`
- Comment (plain text and Jira's own markup, not Markdown):

      python3 -c 'import json,sys; print(json.dumps({"body": sys.stdin.read()}))' < comment.txt > /tmp/c.json
      curl -sS --fail-with-body -X POST -H 'Content-Type: application/json' --data-binary @/tmp/c.json $J/issue/ORD-140/comment

- Move: `curl -sS $J/issue/ORD-140/transitions` lists what is possible from where it is; then
  `curl -sS --fail-with-body -X POST -H 'Content-Type: application/json' -d '{"transition": {"id": "12"}}' $J/issue/ORD-140/transitions`
  answers 204 and nothing else. Read the ticket again to be sure.

Nothing else is allowed: no creating, assigning, editing or deleting. Say so and give the person the text to paste.
