---
name: company-tasks
description: Corp's task tracker, where work is assigned - list your open tasks, read one, comment on it, set its status. Use it to find your next task, to record the developer's answers, and to report progress.
---
The tracker's API is at http://tasks.corp.localhost:9102/api: JSON, no login. You are `pi`.

    curl -s 'http://tasks.corp.localhost:9102/api/tasks?assignee=pi&status=open'
    curl -s http://tasks.corp.localhost:9102/api/tasks/ORD-1
    curl -s -X POST -H 'Content-Type: application/json' -d '{"author": "pi", "status": "in-progress"}' \
      http://tasks.corp.localhost:9102/api/tasks/ORD-1/status
    curl -s -X POST -H 'Content-Type: application/json' -d '{"author": "pi", "body": "..."}' \
      http://tasks.corp.localhost:9102/api/tasks/ORD-1/comments

- A task names its repository (`repo`); the company-git skill says how to clone it.
- Statuses are open, in-progress, review and done; the wiki's tracker.md says when each applies.
- When a task leaves a choice open (its description says so, or you find one while coding), ask
  the developer with the `ask_user` tool before you code it, the options as its choices, and
  record their answer in a comment on the task.
