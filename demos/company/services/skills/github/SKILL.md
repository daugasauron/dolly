---
name: github
description: The company's GitHub - list and read issues, pull requests, reviews and workflow runs, comment, and open a pull request. For code itself, clone with git.
---
Read the services skill first. In place of `acme/orders`, the repository's own name.

    ask github repos/acme/orders/issues state=open per_page=30 | jq -r '.[] | select(.pull_request | not) | "#\(.number) \(.title)"'
    ask github repos/acme/orders/issues/12 | jq -r '.title, .state, .body'
    ask github repos/acme/orders/issues/12/comments | jq -r '.[] | "\(.user.login): \(.body)"'
    ask github repos/acme/orders/pulls state=open | jq -r '.[] | "#\(.number) \(.title) (\(.head.ref))"'
    ask github repos/acme/orders/pulls/7/files | jq -r '.[] | "\(.filename)\n\(.patch)"'
    ask github repos/acme/orders/pulls/7/comments | jq -r '.[] | "\(.path):\(.line) \(.user.login): \(.body)"'
    ask github repos/acme/orders/actions/runs branch=fix-rounding per_page=5 | jq -r '.workflow_runs[] | "\(.name): \(.status) \(.conclusion)"'

A pull request's conversation is `issues/NUMBER/comments`; `pulls/NUMBER/comments` are its remarks on lines.

With the person's yes:

    ask github POST repos/acme/orders/issues/12/comments body@=comment.md | jq -r .html_url
    ask github POST repos/acme/orders/pulls title='Round prices half up' head=fix-rounding base=main body@=pull.md | jq -r .html_url

Push the branch before you open its pull request. Workflow logs are behind a redirect the page refuses:
run the failing test here, or ask the person for the log.
