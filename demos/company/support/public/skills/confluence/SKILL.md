---
name: confluence
description: The support team's pages in Confluence, read only - search them and read a page as text. Read it before you answer what the company does, allows or knows.
---

`C=http://127.0.0.1:9120/confluence/wiki`. The gateway signs in for you; send no key.

- Search: `curl -sS -G $C/rest/api/search --data-urlencode 'cql=type = page AND text ~ "branch"' -d limit=10`: titles, ids and excerpts.
- Read a page by its id, as text: `sh ~/.pi/agent/skills/confluence/page.sh 4001`

Quote the page's title when you follow it. You cannot write here: give the person the text to paste.
