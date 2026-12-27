---
name: jira
description: The company's Jira - search issues with JQL, read one with its comments, comment on it, move it to another status. Use it to find work, to learn what is asked, and to report progress.
---
Read the services skill first.

    ask jira search/jql jql='project = ORD AND statusCategory != Done ORDER BY updated DESC' fields=summary,status maxResults:=30 | jq -r '.issues[] | "\(.key) \(.fields.status.name): \(.fields.summary)"'
    ask jira issue/ORD-142 fields=summary,status,description,comment | jq -r '.fields | .summary, .status.name, .description, (.comment.comments[] | "\(.author.displayName): \(.body)")'
    ask jira issue/ORD-142/transitions | jq -r '.transitions[] | "\(.id) \(.name)"'

- A search answers only the `fields` you name, and must limit itself (a project, a date). More results:
  repeat it with `nextPageToken=` from the answer; there is no total.
- Words inside JQL: `text ~ "rounding error"`, `assignee = currentUser()`, `updated >= -7d`.

With the person's yes:

    ask jira POST issue/ORD-142/comment body@=comment.txt | jq -r .id
    ask jira POST issue/ORD-142/transitions transition:='{"id": "31"}'

The transitions an issue has depend on its status: list them, then use an `id` from that list. Texts are
Jira's own markup, not Markdown: `*bold*`, `{{code}}`, `{code}...{code}`, `[text|address]`.
