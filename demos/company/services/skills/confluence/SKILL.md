---
name: confluence
description: The company's Confluence - search pages, read one, and leave a draft for a person to publish. Use it for how things are done here before you decide how to do them.
---
Read the services skill first.

    ask confluence rest/api/search cql='type = page AND space = ENG AND text ~ "refund policy"' limit:=10 | jq -r '.results[] | "\(.content.id) \(.title) (\(.lastModified))"'
    ask confluence api/v2/pages/65601 body-format=storage | jq -r '.title, .version.createdAt, .body.storage.value'

- Search first, read one or two pages, and say which page and date an answer rests on: old pages stay.
- A page's text is HTML with Confluence's own `ac:` elements. Read it as it is.

With the person's yes, a draft only they and you see, from HTML in `page.html`; they publish it:

    ask confluence POST api/v2/pages spaceId=98306 status=draft title='Rounding in orders-service' body:="$(jq -n --rawfile text page.html '{representation: "storage", value: $text}')" | jq -r .id

`spaceId` is a number: `ask confluence api/v2/pages/ID | jq -r .spaceId` of a page in that space gives it.
