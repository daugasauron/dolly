#!/usr/bin/env python3
"""The company's task tracker, on 127.0.0.1:9102: a JSON API for programs and pages for people,
stored in one JSON file.

    python3 tracker.py STATE/tasks.json

  GET  /api/tasks[?status=S&assignee=A]  the tasks, without comments and history
  GET  /api/tasks/ID                     one task, with its comments and history
  POST /api/tasks/ID/comments            {"author": "...", "body": "..."}: adds a comment
  POST /api/tasks/ID/status              {"status": "...", "author": "..."}: open, in-progress, review or done
  GET  /  and  /tasks/ID                 the same, as pages that reload every 3 seconds
"""
import html
import json
import os
import re
import sys
import threading
from datetime import datetime
from urllib.parse import parse_qs

from corp import Handler, serve

STORE = os.path.abspath(sys.argv[1])
STATUSES = ("open", "in-progress", "review", "done")
TASK = re.compile(r"^/api/tasks/([A-Z]+-\d+)(?:/(comments|status))?$")
lock = threading.Lock()


def load():
    with open(STORE) as file:
        return json.load(file)["tasks"]


def save(tasks):
    with open(STORE + ".new", "w") as file:
        json.dump({"tasks": tasks}, file, indent=1)
    os.replace(STORE + ".new", STORE)


def now():
    return datetime.now().astimezone().isoformat(timespec="seconds")


def summary(task):
    return {key: value for key, value in task.items() if key not in ("description", "comments", "history")}


class Tracker(Handler):
    methods = "GET, POST"

    def do_GET(self):
        path, _, query = self.path.partition("?")
        tasks = load()
        if path == "/api/tasks":
            filters = {key: values[0] for key, values in parse_qs(query).items()}
            return self.json(200, [summary(task) for task in tasks
                                   if all(str(task.get(key)) == value for key, value in filters.items())])
        match = TASK.match(path)
        if match and not match[2]:
            task = next((task for task in tasks if task["id"] == match[1]), None)
            return self.json(200, task) if task else self.json(404, {"error": f"no task {match[1]}"})
        if path == "/":
            return self.board(tasks)
        task = next((task for task in tasks if f"/tasks/{task['id']}" == path), None)
        if task:
            return self.task_page(task)
        self.json(404, {"error": "not found"})

    def do_POST(self):
        match = TASK.match(self.path)
        if not match or not match[2]:
            return self.json(404, {"error": "not found"})
        try:
            request = json.loads(self.rfile.read(int(self.headers.get("Content-Length") or 0)) or b"{}")
        except json.JSONDecodeError as error:
            return self.json(400, {"error": f"the body is not JSON: {error}"})
        with lock:
            tasks = load()
            task = next((task for task in tasks if task["id"] == match[1]), None)
            if not task:
                return self.json(404, {"error": f"no task {match[1]}"})
            author = str(request.get("author") or "unknown")
            if match[2] == "comments":
                if not str(request.get("body", "")).strip():
                    return self.json(400, {"error": 'a comment needs a "body"'})
                task["comments"].append({"author": author, "at": now(), "body": str(request["body"])})
            else:
                status = request.get("status")
                if status not in STATUSES:
                    return self.json(400, {"error": f'"status" is one of {", ".join(STATUSES)}'})
                task["history"].append({"author": author, "at": now(), "change": f"{task['status']} -> {status}"})
                task["status"] = status
            task["updated"] = now()
            save(tasks)
        self.json(201 if match[2] == "comments" else 200, task)

    def json(self, status, value):
        self.reply(status, "application/json", json.dumps(value, indent=1) + "\n")

    def board(self, tasks):
        rows = "".join(
            f'<tr><td><a href="/tasks/{task["id"]}">{task["id"]}</a></td><td>{html.escape(task["title"])}</td>'
            f'<td><span class="status {task["status"]}">{task["status"]}</span></td><td>{task["assignee"]}</td>'
            f'<td>{task["priority"]}</td><td class="meta">{task["updated"][11:16]} {task["updated"][:10]}</td></tr>'
            for task in tasks)
        self.page("Tasks", "Corp Tasks", "<table><tr><th>Task</th><th>Title</th><th>Status</th><th>Assignee</th>"
                  f"<th>Priority</th><th>Updated</th></tr>{rows}</table>", refresh=3)

    def task_page(self, task):
        entries = sorted([(c["at"], f'<div class="comment"><b>{html.escape(c["author"])}</b> <span class="meta">{c["at"][11:16]}</span>'
                           f'<div style="white-space:pre-wrap">{html.escape(c["body"])}</div></div>') for c in task["comments"]] +
                         [(h["at"], f'<p class="meta">{h["at"][11:16]} {html.escape(h["author"])}: {h["change"]}</p>') for h in task["history"]])
        self.page(task["id"], f'<a href="/">Corp Tasks</a> / {task["id"]}',
                  f'<h2>{task["id"]}: {html.escape(task["title"])}</h2>'
                  f'<p><span class="status {task["status"]}">{task["status"]}</span> &nbsp; assignee <b>{task["assignee"]}</b>'
                  f' &nbsp; repository <b>{task["repo"]}</b> &nbsp; priority {task["priority"]}</p>'
                  f'<div style="white-space:pre-wrap">{html.escape(task["description"])}</div>'
                  f'<h3>Activity</h3>{"".join(entry for _, entry in entries)}', refresh=3)


serve("tracker", Tracker, 9102)
