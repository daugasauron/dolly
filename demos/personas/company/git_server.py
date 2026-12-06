#!/usr/bin/env python3
"""The company's Git server, on 127.0.0.1:9100: clone, fetch and push over Git's smart HTTP
(git http-backend, Git's own CGI program), and a read-only web view of the repositories.

    python3 git_server.py STATE/repos

The repositories are the bare NAME.git directories under STATE/repos (seed.py writes them).
  http://HOST:9100/NAME.git    clone, fetch and push (Git's info/refs, git-upload-pack, git-receive-pack)
  http://HOST:9100/            the repositories          /NAME: its branches and commits
  http://HOST:9100/NAME/commit/SHA                       a commit and its diff
Every Git request's method, path and headers go to the log: what Git in the sandbox sends.
"""
import html
import os
import re
import subprocess
import sys

from corp import Handler, serve

ROOT = os.path.abspath(sys.argv[1])
GIT_REQUEST = re.compile(r"^/([\w.-]+)\.git/(info/refs|git-upload-pack|git-receive-pack)$")
REPO_VIEW = re.compile(r"^/([\w.-]+)/?$")
COMMIT_VIEW = re.compile(r"^/([\w.-]+)/commit/([0-9a-f]{7,40})$")


def git(repo, *args):
    return subprocess.run(["git", "-C", os.path.join(ROOT, f"{repo}.git"), *args],
                          capture_output=True, text=True).stdout


def repositories():
    return sorted(name[:-4] for name in os.listdir(ROOT) if name.endswith(".git"))


class Git(Handler):
    methods = "GET, POST"

    def do_GET(self):
        path, _, query = self.path.partition("?")
        if GIT_REQUEST.match(path):
            return self.backend(path, query)
        if path == "/":
            return self.index()
        match = REPO_VIEW.match(path) or COMMIT_VIEW.match(path)
        if match and match[1] in repositories():
            return self.repository(match[1]) if match.re is REPO_VIEW else self.commit(*match.groups())
        self.reply(404, "text/plain", "not found\n")

    def do_POST(self):
        path, _, query = self.path.partition("?")
        if GIT_REQUEST.match(path) and not path.endswith("/info/refs"):
            return self.backend(path, query)
        self.reply(404, "text/plain", "not found\n")

    def backend(self, path, query):
        """Runs git http-backend for one request, as a CGI server does."""
        self.log_message("git %s %s?%s %s", self.command, path, query,
                         " ".join(f"{name}={value!r}" for name, value in self.headers.items()))
        length = int(self.headers.get("Content-Length") or 0)
        environment = {
            "PATH": os.environ["PATH"], "GIT_PROJECT_ROOT": ROOT, "GIT_HTTP_EXPORT_ALL": "1",
            "REQUEST_METHOD": self.command, "PATH_INFO": path, "QUERY_STRING": query,
            "CONTENT_TYPE": self.headers.get("Content-Type", ""), "CONTENT_LENGTH": str(length),
            "REMOTE_ADDR": self.client_address[0],
            # The one developer of this demo: http-backend lets a known user push.
            "REMOTE_USER": "pi",
        }
        for name in ("Git-Protocol", "Content-Encoding"):
            if name in self.headers:
                environment["HTTP_" + name.upper().replace("-", "_")] = self.headers[name]
        result = subprocess.run(["git", "http-backend"], input=self.rfile.read(length),
                                capture_output=True, env=environment)
        head, _, body = result.stdout.partition(b"\r\n\r\n")
        status, headers = 200, []
        for line in head.decode().split("\r\n"):
            name, _, value = line.partition(": ")
            if name.lower() == "status":
                status = int(value.split()[0])
            elif name:
                headers.append((name, value))
        self.send_response(status)
        for name, value in headers:
            self.send_header(name, value)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)
        if result.stderr:
            self.log_message("http-backend: %s", result.stderr.decode().strip())

    def index(self):
        rows = []
        for repo in repositories():
            description = open(os.path.join(ROOT, f"{repo}.git", "description")).read().strip()
            last = git(repo, "log", "--all", "-1", "--format=%cr")
            branches = len(git(repo, "branch", "--format=%(refname)").split())
            rows.append(f'<tr><td><a href="/{repo}">{repo}</a></td><td>{html.escape(description)}</td>'
                        f"<td>{branches}</td><td>{last}</td></tr>")
        self.page("Repositories", "Corp Git", "<h2>Repositories</h2><table><tr><th>Repository</th>"
                  "<th>Description</th><th>Branches</th><th>Last change</th></tr>" + "".join(rows) + "</table>", refresh=3)

    def repository(self, repo):
        branches = []
        for line in git(repo, "for-each-ref", "--sort=-committerdate", "refs/heads",
                        "--format=%(refname:short)\t%(objectname:short)\t%(subject)\t%(authorname)\t%(committerdate:relative)").splitlines():
            name, sha, subject, author, when = line.split("\t")
            fresh = ' class="fresh"' if "seconds" in when or "minute" in when else ""
            branches.append(f'<tr{fresh}><td><b>{html.escape(name)}</b></td><td><a href="/{repo}/commit/{sha}">{sha}</a> '
                            f"{html.escape(subject)}</td><td>{html.escape(author)}</td><td>{when}</td></tr>")
        commits = []
        for line in git(repo, "log", "--all", "--date-order", "-n", "15",
                        "--format=%h\t%D\t%s\t%an\t%cr").splitlines():
            sha, refs, subject, author, when = line.split("\t")
            refs = f' <span class="meta">({html.escape(refs)})</span>' if refs else ""
            commits.append(f'<tr><td><a href="/{repo}/commit/{sha}">{sha}</a></td><td>{html.escape(subject)}{refs}</td>'
                           f"<td>{html.escape(author)}</td><td>{when}</td></tr>")
        clone = f"http://{self.headers.get('Host', '127.0.0.1:9100')}/{repo}.git"
        self.page(repo, f'<a href="/">Corp Git</a> / {repo}',
                  f'<p class="meta">git clone {clone}</p><h3>Branches</h3><table><tr><th>Branch</th><th>Last commit</th>'
                  f"<th>Author</th><th>When</th></tr>{''.join(branches)}</table>"
                  f"<h3>Commits</h3><table>{''.join(commits)}</table>", refresh=3)

    def commit(self, repo, sha):
        lines = []
        for line in git(repo, "show", "--stat", "--patch", "--format=commit %H%nAuthor: %an <%ae>%nDate:   %cd%n%n%B", sha).splitlines():
            kind = ("add" if line.startswith("+") and not line.startswith("+++") else
                    "del" if line.startswith("-") and not line.startswith("---") else
                    "hunk" if line.startswith("@@") else "")
            text = html.escape(line)
            lines.append(f'<span class="{kind}">{text}</span>' if kind else text)
        self.page(sha, f'<a href="/">Corp Git</a> / <a href="/{repo}">{repo}</a> / {sha}',
                  "<pre>" + "\n".join(lines) + "</pre>")


serve("git", Git, 9100)
