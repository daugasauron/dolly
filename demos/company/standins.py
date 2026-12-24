#!/usr/bin/env python3
"""Stand-ins for a company's services, on 127.0.0.1:9121, for trying the examples and for their tests:
the few calls of each API that the skills use, answered in the services' own shapes, over made-up data.

    python3 standins.py STATE [--model-url URL]

  /git/acme/NAME.git     GitHub's Git over HTTP
  /github/repos/acme/…   GitHub's REST API: a repository, its pull requests and their comments
  /jira/rest/api/2/…     Jira's REST API: search by JQL, an issue, its comments and transitions
  /confluence/wiki/…     Confluence's: search by CQL, a page in its storage format
  /acme/NAME/pull/N          a pull request's page, for a person
  /llm/v1/chat/completions   sent on to --model-url (an OpenAI-compatible endpoint; its key in MODEL_KEY)
Each asks for the key of KEYS below, as the real one would: a request without it is a 401.
STATE keeps what was changed. The first time it is filled from demos/personas/company (seed.py: repositories,
tickets, the engineers' pages) and standins.json (customers' tickets, the support and people teams' pages).
"""
import argparse
import base64
import html
import json
import os
import re
import subprocess
import sys
import threading
import urllib.error
import urllib.request
from datetime import datetime
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlsplit

HERE = os.path.dirname(os.path.abspath(__file__))
PERSONAS = os.path.join(HERE, "../personas/company")
basic = lambda user, token: "Basic " + base64.b64encode(f"{user}:{token}".encode()).decode()
KEYS = {"git": basic("x-access-token", "github-standin"), "github": "Bearer github-standin", "llm": "Bearer llm-standin",
        "jira": basic("workspace@corp.example", "atlassian-standin"), "confluence": basic("workspace@corp.example", "atlassian-standin")}
STATUSES = {"open": "To Do", "in-progress": "In Progress", "review": "In Review", "done": "Done"}

parser = argparse.ArgumentParser()
parser.add_argument("state")
parser.add_argument("--model-url")
arguments = parser.parse_args()
STATE = os.path.abspath(arguments.state)
STORE = os.path.join(STATE, "services.json")
lock = threading.Lock()
now = lambda: datetime.now().astimezone().isoformat(timespec="seconds")


def seed():
    subprocess.run([sys.executable, os.path.join(PERSONAS, "seed.py"), STATE], check=True, stdout=subprocess.DEVNULL)
    with open(os.path.join(STATE, "tasks.json")) as file:
        tasks = json.load(file)["tasks"]
    issues = [{"key": task["id"], "fields": {
        "summary": task["title"], "description": task["description"], "status": {"name": STATUSES[task["status"]]},
        "assignee": {"displayName": task["assignee"].capitalize()}, "priority": {"name": task["priority"].capitalize()},
        "issuetype": {"name": "Task"}, "components": [{"name": task["repo"]}], "updated": task["updated"],
        "comment": {"comments": [{"author": {"displayName": comment["author"].capitalize()}, "created": comment["at"], "body": comment["body"]}
                                 for comment in task["comments"]]}}} for task in tasks]
    pages = []
    for index, name in enumerate(sorted(os.listdir(os.path.join(PERSONAS, "wiki")))):
        with open(os.path.join(PERSONAS, "wiki", name)) as file:
            text = file.read()
        for ours, jiras in STATUSES.items():
            text = text.replace(f"`{ours}`", jiras)
        pages.append({"id": str(4001 + index), "title": text.split("\n")[0].lstrip("# "), "text": text.split("\n", 1)[1].strip()})
    with open(os.path.join(HERE, "standins.json")) as file:
        more = json.load(file)
    issues += [{"key": issue["key"], "fields": {"assignee": {"displayName": "Unassigned"}, "issuetype": {"name": "Support"}, "components": [{"name": "support"}],
                                                "comment": {"comments": []}, **issue["fields"]}} for issue in more["issues"]]
    pages += more["pages"]
    with open(STORE, "w") as file:
        json.dump({"issues": issues, "pages": pages, "pulls": []}, file, indent=1)


def storage(text):
    """A wiki page's text as Confluence keeps one: XHTML."""
    out, listed = [], False
    for block in re.split(r"\n\s*\n", text):
        for line in re.split(r"\n(?=- |#)", block):
            line = re.sub(r"`([^`]+)`", r"<code>\1</code>", html.escape(" ".join(line.split()), quote=False))
            item = line.startswith("- ")
            if item != listed:
                out.append("<ul>" if item else "</ul>")
                listed = item
            out.append(f"<li>{line[2:]}</li>" if item else f"<h2>{line.lstrip('# ')}</h2>" if line.startswith("#") else f"<p>{line}</p>")
    return "".join(out) + ("</ul>" if listed else "")


def matches(issue, jql):
    """Enough of JQL: FIELD = VALUE, != and ~, joined by AND, an ORDER BY passed over. None: not understood."""
    fields = issue["fields"]
    values = {"project": issue["key"].split("-")[0], "key": issue["key"], "status": fields["status"]["name"], "statuscategory": "Done" if fields["status"]["name"] == "Done" else "To Do",
              "assignee": fields["assignee"]["displayName"],
              "component": fields["components"][0]["name"], "summary": fields["summary"], "text": f"{fields['summary']} {fields['description']}", "priority": fields["priority"]["name"]}
    for term in re.split(r"\s+AND\s+", re.split(r"\s*ORDER BY\s", jql, flags=re.I)[0].strip(), flags=re.I):
        found = re.fullmatch(r'(\w+)\s*(!=|=|~)\s*"?([^"]*)"?', term.strip())
        if not found or found[1].lower() not in values:
            return None if term.strip() else True
        value, wanted = values[found[1].lower()].lower(), found[3].lower()
        if {"=": value == wanted, "!=": value != wanted, "~": wanted.strip("*") in value}[found[2]] is False:
            return False
    return True


class Services(BaseHTTPRequestHandler):
    def do_GET(self):
        self.route(None)

    def do_POST(self):
        self.route(self.rfile.read(int(self.headers.get("Content-Length") or 0)))

    def route(self, body):
        url = urlsplit(self.path)
        if pull := re.fullmatch(r"/acme/([\w-]+)/pull/(\d+)", url.path):
            return self.pull_page(pull[1], int(pull[2]))
        _, name, *rest = url.path.split("/", 2)
        if name not in KEYS:
            return self.json(404, {"message": "Not Found"})
        if self.headers.get("Authorization") != KEYS[name]:
            return self.json(401, {"message": "Bad credentials"})
        query = {key: values[0] for key, values in parse_qs(url.query).items()}
        with lock:
            with open(STORE) as file:
                store = json.load(file)
            before = json.dumps(store)
            if name not in ("git", "llm"):
                answer = getattr(self, name)(store, f"{self.command} {rest[0] if rest else ''}", query, json.loads(body or b"{}"))
                if json.dumps(store) != before:
                    with open(STORE, "w") as file:
                        json.dump(store, file, indent=1)
                return self.json(*answer)
        getattr(self, name)(rest[0] if rest else "", url.query, body or b"")

    def github(self, store, asked, query, body):
        found = re.fullmatch(r"(GET|POST) repos/acme/([\w-]+)(?:/(pulls|issues)(?:/(\d+)(/comments)?)?)?", asked)
        if not found or not os.path.isdir(repository(found[2])):
            return 404, {"message": "Not Found"}
        method, repo, kind, number, comments = found.groups()
        if not kind:
            return 200, {"full_name": f"acme/{repo}", "default_branch": "main", "private": True}
        pulls = [pull for pull in store["pulls"] if pull["base"]["repo"]["full_name"] == f"acme/{repo}"]
        if not number and method == "GET":
            return 200, [pull for pull in pulls if query.get("state", "open") in (pull["state"], "all")]
        if not number:
            branch = str(body.get("head", "")).split(":")[-1]
            if not body.get("title") or subprocess.run(["git", "-C", repository(repo), "rev-parse", "-q", "--verify", f"refs/heads/{branch}"], capture_output=True).returncode:
                return 422, {"message": "Validation Failed", "errors": [{"resource": "PullRequest", "field": "head", "code": "invalid"}]}
            count = len(pulls) + 1
            store["pulls"].append({"number": count, "state": "open", "title": body["title"], "body": body.get("body"), "draft": bool(body.get("draft")), "comments": [],
                                   "html_url": f"http://127.0.0.1:{self.server.server_port}/acme/{repo}/pull/{count}", "head": {"ref": branch},
                                   "base": {"ref": body.get("base", "main"), "repo": {"full_name": f"acme/{repo}"}}, "user": {"login": "workspace-app"}, "created_at": now()})
            return 201, store["pulls"][-1]
        pull = next((pull for pull in pulls if pull["number"] == int(number)), None)
        if not pull:
            return 404, {"message": "Not Found"}
        if not comments:
            return 200, pull
        if method == "POST":
            pull["comments"].append({"user": {"login": "workspace-app"}, "body": body.get("body", ""), "created_at": now()})
            return 201, pull["comments"][-1]
        return 200, pull["comments"]

    def pull_page(self, repo, number):
        """What a person opens to review a pull request, to anyone here who asks."""
        with lock, open(STORE) as file:
            pull = next((pull for pull in json.load(file)["pulls"] if pull["number"] == number and pull["base"]["repo"]["full_name"] == f"acme/{repo}"), None)
        if not pull:
            return self.json(404, {"message": "Not Found"})
        git = lambda *command: subprocess.run(["git", "-C", repository(repo), *command], capture_output=True, text=True).stdout
        span = f"{pull['base']['ref']}...{pull['head']['ref']}"
        lines = "".join(f'<span class="{ {"+": "added", "-": "removed", "@": "at"}.get(line[:1], "") }">{html.escape(line)}\n</span>' for line in git("diff", span).splitlines())
        author = git("log", "-1", "--format=%an", pull["head"]["ref"]).strip()
        page = f"""<!doctype html><meta charset="utf-8"><title>{html.escape(pull["title"])}</title><style>
body {{ margin: 2em auto; max-width: 60em; background: #1c1c1c; color: #b7b1a6; font: 15px/1.5 monospace }} h1 {{ font-size: 1.3em; color: #f2d45c }}
pre {{ border: 1px solid #55524c; padding: 1em; white-space: pre-wrap }} .added {{ color: #a9c77d }} .removed {{ color: #e08a70 }} .at {{ color: #8a857b }}</style>
<p>acme/{repo}, a stand-in for GitHub</p><h1>{html.escape(pull["title"])} #{number}</h1>
<p>{pull["state"]}: {html.escape(author)} wants to merge {html.escape(pull["head"]["ref"])} into {html.escape(pull["base"]["ref"])}</p>
<p style="white-space: pre-wrap">{html.escape(pull["body"] or "")}</p><pre>{lines}</pre>""".encode()
        self.send_response(200)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Content-Length", str(len(page)))
        self.end_headers()
        self.wfile.write(page)

    def jira(self, store, asked, query, body):
        if asked == "GET rest/api/2/search/jql":
            found = [(issue, matches(issue, query.get("jql", ""))) for issue in store["issues"]]
            if any(match is None for _, match in found):
                return 400, {"errorMessages": [f"Error in the JQL Query: {query.get('jql', '')}"], "errors": {}}
            names = [name for name in query.get("fields", "").split(",") if name]
            return 200, {"isLast": True, "issues": [{"key": issue["key"], "fields": {name: issue["fields"].get(name) for name in names}} for issue, match in found if match]}
        found = re.fullmatch(r"(GET|POST) rest/api/2/issue/([A-Z]+-\d+)(?:/(comment|transitions))?", asked)
        issue = found and next((issue for issue in store["issues"] if issue["key"] == found[2]), None)
        if not issue:
            return 404, {"errorMessages": ["Issue does not exist or you do not have permission to see it."], "errors": {}}
        if (found[1], found[3]) == ("GET", None):
            return 200, issue
        others = [{"id": str(11 + index), "name": name, "to": {"name": name}} for index, name in enumerate(STATUSES.values())]
        if (found[1], found[3]) == ("GET", "transitions"):
            return 200, {"transitions": others}
        if found[3] == "comment" and isinstance(body.get("body"), str) and body["body"].strip():
            issue["fields"]["comment"]["comments"].append({"author": {"displayName": "Workspace"}, "created": now(), "body": body["body"]})
            return 201, issue["fields"]["comment"]["comments"][-1]
        chosen = next((other for other in others if other["id"] == body.get("transition", {}).get("id")), None)
        if not chosen:
            return 400, {"errorMessages": [], "errors": {found[3] or "issue": "is not valid"}}
        issue["fields"]["status"] = chosen["to"]
        return 204, None

    def confluence(self, store, asked, query, body):
        if asked == "GET wiki/rest/api/search":
            words = re.findall(r'(?:text|title|siteSearch)\s*~\s*"([^"]*)"', query.get("cql", ""))
            if not words:
                return 400, {"statusCode": 400, "message": "Could not parse cql"}
            hits = [page for page in store["pages"] if all(word.lower() in f"{page['title']} {page['text']}".lower() for words_ in words for word in words_.split())]
            return 200, {"results": [{"content": {"id": page["id"], "type": "page", "title": page["title"]}, "title": page["title"], "excerpt": page["text"][:160], "lastModified": "2026-11-30T10:00:00.000Z"} for page in hits]}
        page = next((page for page in store["pages"] if asked == f"GET wiki/api/v2/pages/{page['id']}"), None)
        if not page:
            return 404, {"errors": [{"status": 404, "code": "NOT_FOUND"}]}
        return 200, {"id": page["id"], "title": page["title"], "version": {"createdAt": "2026-11-30T10:00:00.000Z"},
                     "body": {"storage": {"representation": "storage", "value": storage(page["text"])}} if query.get("body-format") == "storage" else {}}

    def git(self, path, query, body):
        """git http-backend, Git's own CGI program, for one request."""
        environment = {"PATH": os.environ["PATH"], "GIT_PROJECT_ROOT": os.path.join(STATE, "repos"), "GIT_HTTP_EXPORT_ALL": "1", "REMOTE_USER": "workspace",
                       "REQUEST_METHOD": self.command, "PATH_INFO": f"/{path.removeprefix('acme/')}", "QUERY_STRING": query, "CONTENT_TYPE": self.headers.get("Content-Type", ""),
                       "CONTENT_LENGTH": str(len(body)), "HTTP_GIT_PROTOCOL": self.headers.get("Git-Protocol", ""), "HTTP_CONTENT_ENCODING": self.headers.get("Content-Encoding", "")}
        head, _, content = subprocess.run(["git", "http-backend"], input=body, capture_output=True, env=environment).stdout.partition(b"\r\n\r\n")
        fields = dict(line.split(": ", 1) for line in head.decode().split("\r\n") if line)
        self.send_response(int(fields.pop("Status", "200").split()[0]))
        for name, value in fields.items():
            self.send_header(name, value)
        self.send_header("Content-Length", str(len(content)))
        self.end_headers()
        self.wfile.write(content)

    def llm(self, path, query, body):
        if path != "v1/chat/completions" or not arguments.model_url:
            return self.json(404, {"error": {"message": "no model: start the stand-ins with --model-url"}})
        headers = {"Content-Type": "application/json", "Authorization": f"Bearer {os.environ.get('MODEL_KEY', '')}"}
        try:
            answer = urllib.request.urlopen(urllib.request.Request(arguments.model_url, body, headers), timeout=600)
        except urllib.error.HTTPError as error:
            answer = error
        self.send_response(answer.status)
        self.send_header("Content-Type", answer.headers.get("Content-Type", "application/json"))
        self.end_headers()
        while part := answer.read1(65536):
            self.wfile.write(part)
            self.wfile.flush()

    def json(self, status, value):
        data = b"" if value is None else json.dumps(value).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        if status != 204:
            self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)


def repository(name):
    return os.path.join(STATE, "repos", f"{name}.git")


if not os.path.exists(STORE):
    seed()
server = ThreadingHTTPServer(("127.0.0.1", int(os.environ.get("PORT", 9121))), Services)
print(f"http://127.0.0.1:{server.server_port}/", flush=True)
server.serve_forever()
