---
name: corp
description: Corp's Git repositories, engineering wiki and task tracker - where each is, how to clone, push, read a page, list, comment on and move a task. Read it before any work on Corp's code or tasks.
---

- **Git**: `cd /workspace && git clone http://git.corp.localhost:9100/NAME.git`. The repositories are
  orders-service, web-shop and infra. `main` takes no push: push a branch.
- **Wiki**, read only, Markdown: `curl -s http://wiki.corp.localhost:9101/` is the index. Read
  git-workflow.md before the first change to a repository, and follow it.
- **Tracker**, JSON; you are `pi`:

      curl -s 'http://tasks.corp.localhost:9102/api/tasks?status=open'
      curl -s http://tasks.corp.localhost:9102/api/tasks/ORD-142
      curl -s -X POST -H 'Content-Type: application/json' -d '{"author": "pi", "status": "in-progress"}' \
        http://tasks.corp.localhost:9102/api/tasks/ORD-142/status
      curl -s -X POST -H 'Content-Type: application/json' -d '{"author": "pi", "body": "..."}' \
        http://tasks.corp.localhost:9102/api/tasks/ORD-142/comments

These three and the model are all the page lets this workspace reach. Another address is refused before
it leaves the browser (curl's status 9): say so, and that Corp's recipe would need a row for it.
