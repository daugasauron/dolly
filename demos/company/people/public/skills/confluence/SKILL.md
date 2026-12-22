---
name: confluence
description: The company's policies in Confluence, read only - search them and read a page as text. Read it before you say what the company offers, requires or allows.
---

`C=http://127.0.0.1:9120/confluence/wiki`. The gateway signs in for you; send no key.

- Search: `curl -sS -G $C/rest/api/search --data-urlencode 'cql=type = page AND text ~ "branch"' -d limit=10`: titles, ids and excerpts.
- Read a page by its id, as text: `sh ~/.pi/agent/skills/confluence/page.sh 4001`

Search for the subject ("parental leave"), never with a person's name or case: Confluence keeps what was searched.
Quote the page's title when you follow it. You cannot write here: give the person the text to paste.
