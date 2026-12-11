"""Corp's interview, in the sandbox: what the candidate does with the exercise goes to the hiring
service ($INTERVIEW_EVENTS), the one request the sandbox's HTTP rows admit for it.

- report_tests(), at each Python start (interview.pth): a unittest run inside the exercise
  sends its tests' outcomes, who ran them (the assistant's processes have INTERVIEW_ACTOR) and
  the digests of the Python files it ran.
- python3 -m interview_events, started at boot: the exercise's files as they are, then each
  file as a save changes it, and each command line zsh notes in COMMANDS (/etc/zshrc).
Every Python program imports this module as it starts: it imports more only when it reports.
"""
import os
import sys

EXERCISE = "/workspace/stock-service"
COMMANDS = "/tmp/interview-commands"
LARGEST = 64 * 1024
URL = os.environ.get("INTERVIEW_EVENTS")


def post(event):
    import json
    import urllib.request
    try:
        urllib.request.urlopen(urllib.request.Request(URL, json.dumps(event).encode(),
                                                      {"Content-Type": "application/json"}), timeout=10).read()
    except OSError:
        pass


def stamps():
    """{path: (modified, size)} of the exercise's files, relative to it: not Git's, caches or an
    editor's own (hidden, backup and lock files, and Vim's 4913)."""
    found = {}
    for root, directories, names in os.walk(EXERCISE):
        directories[:] = [name for name in directories if name not in (".git", "__pycache__")]
        for name in names:
            if name.startswith((".", "#")) or name.endswith("~") or name == "4913":
                continue
            path = os.path.join(root, name)
            try:
                status = os.stat(path)
            except OSError:
                continue
            found[os.path.relpath(path, EXERCISE)] = (status.st_mtime_ns, status.st_size)
    return found


def read(path, largest=None):
    try:
        with open(os.path.join(EXERCISE, path), "rb") as file:
            return file.read(largest)
    except OSError:
        return None


def report_tests():
    arguments = sys.orig_argv[1:]
    unittest_run = "unittest" in arguments or any(os.path.basename(argument).startswith("test") and
                                                  argument.endswith(".py") for argument in arguments)
    if not URL or not unittest_run or not os.getcwd().startswith(EXERCISE):
        return
    import hashlib
    import unittest

    def ids(test):
        if isinstance(test, unittest.TestSuite):
            return [name for each in test for name in ids(each)]
        return [test.id()]

    run = unittest.TextTestRunner.run

    def reported(runner, test):
        ran = ids(test)
        result = run(runner, test)
        failed = {case.id(): trace.strip().splitlines()[-1] for case, trace in result.failures + result.errors}
        failed.update((case.id(), "unexpected success") for case in result.unexpectedSuccesses)
        skipped = {case.id() for case, _ in result.skipped}
        files = {path: hashlib.sha256(read(path) or b"").hexdigest() for path in stamps() if path.endswith(".py")}
        post({"kind": "test", "actor": os.environ.get("INTERVIEW_ACTOR", "candidate"), "failed": failed,
              "passed": sorted(set(ran) - set(failed) - skipped), "files": files})
        return result

    unittest.TextTestRunner.run = reported


def text(path):
    data = read(path, LARGEST + 1)
    return data.decode("utf-8", "replace") if data is not None and len(data) <= LARGEST else None


def watch():
    import time
    seen = stamps()
    post({"kind": "baseline", "files": {path: text(path) for path in seen}})
    commands = 0
    while True:
        time.sleep(1)
        now = stamps()
        for path in sorted(set(seen) | set(now)):
            if path not in now:
                post({"kind": "edit", "path": path, "deleted": True})
            elif seen.get(path) != now[path]:
                post({"kind": "edit", "path": path, "text": text(path)})
        seen = now
        lines = (read(COMMANDS) or b"")[commands:].split(b"\n")
        for line in lines[:-1]:
            commands += len(line) + 1
            status, _, command = line.decode("utf-8", "replace").partition(" ")
            post({"kind": "command", "command": command, "status": int(status) if status.isdigit() else None})


if __name__ == "__main__":
    watch()
