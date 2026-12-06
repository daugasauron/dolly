---
name: company-wiki
description: Corp's engineering wiki, read only - the development practices (Git workflow, review, testing, code style, the tracker). Read it before you change code in a Corp repository.
---
The wiki is at http://wiki.corp.localhost:9101/: Markdown pages, read with GET.

    curl -s http://wiki.corp.localhost:9101/                  # the index: its pages, and what each covers
    curl -s http://wiki.corp.localhost:9101/git-workflow.md

Read the index, then every page that applies to the change, before you start it. The wiki is
Corp's rule: where it and your habits differ, follow the wiki.
