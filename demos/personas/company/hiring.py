#!/usr/bin/env python3
"""Corp's hiring service, on 127.0.0.1:9107: the one host the interview sandbox reaches. It sends
the interviewer's model requests on with the company's key, takes the interview's events as
they happen, and writes the report from them, every time by its own clock.

    python3 hiring.py STATE [--key-file FILE] [--model ID] [--model-url URL]

  POST /api/v1/chat/completions  the interviewer's request, sent to --model-url with the key of
                                 --key-file and --model in place of the model it names
  POST /api/events               the sandbox's events; its HTTP rows admit this and the above
  POST /api/page                 the page's own: the tab's focus, and each paste's size. No row
                                 admits this path, so the sandbox cannot send these
  GET  /                         the report, a page that reloads every 3 seconds
  GET  /report.md, /stats.json   the report and its numbers

STATE/events.jsonl keeps every event with the time it arrived; a service started on a STATE
with events goes on from them. Everything in the sandbox, its tests and the assistant included,
is the candidate's to change: the report is evidence for the interviewer, not a verdict.
"""
import argparse
import ast
import difflib
import hashlib
import html
import json
import os
import re
import threading
import time
import urllib.error
import urllib.request
from datetime import datetime

os.environ.setdefault("CORP_ORIGINS", "http://127.0.0.1:9106")
from corp import Handler, serve  # noqa: E402

SANDBOX_KINDS = {"baseline", "edit", "command", "test", "prompt", "reply", "tool", "form"}
LARGEST_EVENT = 1024 * 1024
LARGEST_MODEL_REQUEST = 16 * 1024 * 1024
# A compromised sandbox may send as many requests as it likes: past this many, the company's
# key spends no more on the interview.
MODEL_REQUESTS = 600


class Hiring(Handler):
    methods = "GET, POST"

    def do_GET(self):
        if self.path in ("/report.md", "/stats.json"):
            path = os.path.join(STATE, self.path[1:])
            text = open(path).read() if os.path.exists(path) else ""
            return self.reply(200, "text/markdown; charset=utf-8" if self.path.endswith(".md") else "application/json", text)
        if self.path == "/":
            path = os.path.join(STATE, "report.md")
            text = open(path).read() if os.path.exists(path) else "No event yet."
            text = re.sub(r"^(#+ .*)$", r"<b>\1</b>", html.escape(re.sub(r"\\(.)", r"\1", text)), flags=re.M)
            return self.page("Interview report", "Corp Hiring", f'<pre style="white-space:pre-wrap">{text}</pre>', refresh=3)
        self.reply(404, "text/plain", "not found\n")

    def do_POST(self):
        length = int(self.headers.get("Content-Length") or 0)
        if self.path == "/api/v1/chat/completions":
            return self.relay(length)
        if self.path not in ("/api/events", "/api/page"):
            return self.reply(404, "text/plain", "not found\n")
        if length > LARGEST_EVENT:
            return self.reply(413, "text/plain", "too large\n")
        try:
            event = json.loads(self.rfile.read(length))
            kind = event["kind"]
        except (ValueError, TypeError, KeyError):
            return self.reply(400, "text/plain", "an event is a JSON object with a kind\n")
        if self.path == "/api/events" and kind in SANDBOX_KINDS:
            record(event, "sandbox")
        elif self.path == "/api/page" and kind in ("focus", "blur"):
            record({"kind": kind}, "page")
        elif self.path == "/api/page" and kind == "paste":
            record({"kind": kind, "chars": int(event.get("chars", 0)), "lines": int(event.get("lines", 0))}, "page")
        else:
            return self.reply(400, "text/plain", f"no event of kind {kind!r} here\n")
        self.reply(204, "text/plain", "")

    def relay(self, length):
        """The interviewer's model request, its answer sent back as it streams."""
        if length > LARGEST_MODEL_REQUEST:
            return self.reply(413, "text/plain", "too large\n")
        if sum(event["kind"] == "model" for event in events) >= MODEL_REQUESTS:
            return self.reply(429, "application/json", '{"error": {"message": "this interview used its model requests"}}')
        try:
            request = json.loads(self.rfile.read(length))
            # OpenRouter's usage accounting: the answer ends with its tokens and cost.
            request.update(model=arguments.model, usage={"include": True})
            if arguments.model.startswith("anthropic/"):
                cache_prefix(request["messages"])
        except (ValueError, TypeError, AttributeError, KeyError):
            return self.reply(400, "text/plain", "not a JSON request\n")
        headers = {"Content-Type": "application/json", **({"Authorization": f"Bearer {KEY}"} if KEY else {})}
        started = time.monotonic()
        try:
            response = urllib.request.urlopen(urllib.request.Request(arguments.model_url, json.dumps(request).encode(), headers),
                                              timeout=600)
        except urllib.error.HTTPError as error:
            response = error
        except OSError as error:
            record({"kind": "model", "status": None, "error": type(error).__name__}, "service")
            return self.reply(502, "application/json", '{"error": {"message": "the model provider cannot be reached"}}')
        self.send_response(response.status)
        self.send_header("Content-Type", response.headers.get("Content-Type", "application/json"))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        size, usage, finish = 0, {}, None
        for line in response:
            self.wfile.write(line)
            self.wfile.flush()
            size += len(line)
            if b'"usage"' in line or b'"finish_reason"' in line:
                chunk = json_of(line)
                usage = chunk["usage"] if isinstance(chunk.get("usage"), dict) else usage
                finish = next((choice["finish_reason"] for choice in chunk.get("choices") or []
                               if isinstance(choice, dict) and choice.get("finish_reason")), finish)
        # Whether the answer ended the interviewer's turn ("stop") or asked for tools, and its cost.
        record({"kind": "model", "status": response.status, "seconds": round(time.monotonic() - started, 1), "bytes": size,
                "finish": finish, "cost": usage.get("cost"), "tokensIn": usage.get("prompt_tokens"),
                "tokensOut": usage.get("completion_tokens")}, "service")


def cache_prefix(messages):
    """Marks the system prompt and the candidate's last message as cache breakpoints (Anthropic's
    prompt caching, through OpenRouter): each request of the interview then reads the
    conversation before them from the cache, at a tenth of the price."""
    roles = [message.get("role") if isinstance(message, dict) else None for message in messages]
    marked = [messages[index] for index, role in enumerate(roles) if role in ("system", "developer")][:1]
    marked += [messages[index] for index, role in enumerate(roles) if role == "user"][-1:]
    for message in marked:
        content = message.get("content")
        if isinstance(content, str):
            message["content"] = content = [{"type": "text", "text": content}]
        texts = [part for part in content or [] if isinstance(part, dict) and part.get("type") == "text"]
        if texts:
            texts[-1]["cache_control"] = {"type": "ephemeral"}


def json_of(line):
    """A line of the provider's answer, a stream's event or the whole answer, as a JSON object."""
    try:
        value = json.loads(line.decode("utf-8", "replace").strip().removeprefix("data:"))
    except ValueError:
        return {}
    return value if isinstance(value, dict) else {}


def record(event, source):
    """Keeps EVENT with the time it arrived and where from, and writes the report again."""
    with lock:
        event = {"at": datetime.now().astimezone().isoformat(timespec="milliseconds"), "source": source,
                 **{key: value for key, value in event.items() if key not in ("at", "source")}}
        with open(EVENTS, "a") as file:
            file.write(json.dumps(event) + "\n")
        events.append(event)
        report, stats = write_report(Interview(events))
        for name, text in (("report.md", report), ("stats.json", json.dumps(stats, indent=1) + "\n")):
            with open(os.path.join(STATE, name + ".new"), "w") as file:
                file.write(text)
            os.replace(os.path.join(STATE, name + ".new"), os.path.join(STATE, name))


# Reading the events.

def clock(at):
    return at[11:19]


def seconds(start, end):
    return (datetime.fromisoformat(end) - datetime.fromisoformat(start)).total_seconds()


def duration(total):
    minutes, rest = divmod(round(total), 60)
    return f"{minutes} min {rest} s" if minutes else f"{rest} s"


def count(number, noun, nouns=None):
    return f"{number} {noun if number == 1 else nouns or noun + 's'}"


def plain(text):
    """TEXT without a terminal's escape sequences (Python 3.14 colours a traceback for a terminal)
    and other control characters."""
    return re.sub(r"\x1b\[[0-?]*[ -/]*[@-~]|[\x00-\x08\x0b-\x1f\x7f]", "", str(text))


def md(text):
    """TEXT on one line, none of it Markdown's markup."""
    return re.sub(r"([\\`*_\[\]<>!#|~])", r"\\\1", " ".join(plain(text).split()))


def fenced(text, language=""):
    fence = "`" * max(3, max((len(run) for run in re.findall(r"`+", text)), default=0) + 1)
    return f"{fence}{language}\n{text.rstrip()}\n{fence}"


def baseline_tests(files):
    """The ids, as unittest names them from the exercise's top, of the tests it came with."""
    ids = set()
    for path, text in files.items():
        if not (path.startswith("tests/") and path.endswith(".py")):
            continue
        try:
            tree = ast.parse(text)
        except SyntaxError:
            continue
        module = path[:-3].replace("/", ".")
        ids.update(f"{module}.{node.name}.{item.name}" for node in tree.body if isinstance(node, ast.ClassDef)
                   for item in node.body if isinstance(item, ast.FunctionDef) and item.name.startswith("test"))
    return ids


def code(digests):
    """The digests of the exercise's code, without its tests."""
    return {path: digest for path, digest in digests.items() if path.endswith(".py") and not path.startswith("tests/")}


class Interview:
    """What the events say, read in the order they arrived. The interviewer's records come with
    its messages: a message's records apply before its text, so the question that opens or goes
    on with a chain is that chain's."""

    def __init__(self, events):
        self.events, self.baseline, self.files, self.deployed, self.original_tests = events, {}, {}, {}, set()
        self.restarts, self.chains, self.current, self.between = -1, {}, None, []
        self.runs, self.tools, self.forms, self.pastes, self.timeline = [], [], [], [], []
        self.commands = self.edits = self.models = self.left = 0
        self.cost = 0.0
        self.away, blurred = 0.0, None
        for event in events:
            at, kind = event["at"], event["kind"]
            who, what = "candidate", None
            if kind == "baseline":
                self.start(event)
                what = "the sandbox started" if self.restarts == 0 else "the sandbox started again: its files are as deployed"
            elif kind == "edit":
                what = self.edit(event)
            elif kind == "command":
                self.commands += 1
                what = f"command `{md(event.get('command'))}`, status {event.get('status')}"
            elif kind == "test":
                who, what = self.test(event)
            elif kind == "prompt":
                self.say(at, "Candidate", event.get("text"))
                what = f"says: {md(str(event.get('text'))[:160])}"
            elif kind == "reply":
                for entry in event.get("records") or []:
                    self.mark(at, dict(entry))
                if event.get("text"):
                    self.say(at, "Pi", event["text"])
                    who, what = "pi", f"says: {md(str(event['text'])[:160])}"
            elif kind == "form":
                answers = [f"{entry.get('question')}: {entry.get('answer')}" for entry in event.get("answers") or []
                           if isinstance(entry, dict)]
                self.forms.append(answers)
                self.say(at, "Candidate", "; ".join(answers))
                what = f"answers a form: {md('; '.join(answers))}"
            elif kind == "tool":
                self.tools.append({"tool": str(event.get("tool")), "target": str(event.get("target")), "chain": self.current})
                who, what = "pi", f"{md(event.get('tool'))} {md(str(event.get('target'))[:160])}" + (" (failed)" if event.get("error") else "")
            elif kind == "model":
                self.models += 1
                self.cost += event.get("cost") or 0
            elif kind == "blur":
                self.left += 1
                blurred, who, what = at, "page", "the tab loses the focus"
            elif kind == "focus":
                self.away += seconds(blurred, at) if blurred else 0
                blurred, who, what = None, "page", "the tab has the focus again"
            elif kind == "paste":
                self.pastes.append(event)
                who, what = "page", f"a paste of {count(event.get('chars', 0), 'character')}, {count(event.get('lines', 0), 'line')}"
            if what:
                self.timeline.append((at, who, what))

    def start(self, event):
        """The sandbox's files as it starts, as deployed: at boot, and again after a reload."""
        self.restarts += 1
        self.baseline = {path: text for path, text in dict(event.get("files") or {}).items() if isinstance(text, str)}
        self.files = dict(self.baseline)
        self.deployed = code({path: hashlib.sha256(text.encode()).hexdigest() for path, text in self.baseline.items()})
        self.original_tests = baseline_tests(self.baseline)

    def edit(self, event):
        path = str(event.get("path"))
        before, after = self.files.get(path) or "", None if event.get("deleted") else event.get("text")
        self.files[path] = after
        self.edits += 1
        if event.get("deleted"):
            return f"edit {md(path)}: removed"
        if not isinstance(after, str):
            return f"edit {md(path)}: too large to keep"
        changed = list(difflib.unified_diff(before.splitlines(), after.splitlines(), lineterm="", n=0))[2:]
        return (f"edit {md(path)}: +{sum(line.startswith('+') for line in changed)} "
                f"-{sum(line.startswith('-') for line in changed)}")

    def test(self, event):
        failed = {str(test): plain(why) for test, why in dict(event.get("failed") or {}).items()}
        passed = [str(test) for test in event.get("passed") or []]
        against = "deployed" if code(dict(event.get("files") or {})) == self.deployed else "changed"
        who = "pi" if event.get("actor") == "assistant" else "candidate"
        self.runs.append({"at": event["at"], "who": who, "passed": passed, "failed": failed, "code": against})
        return who, (f"tests: {len(passed)} passed, {len(failed)} failed against the {against} code"
                     + (f" ({md('; '.join(f'{test}: {why}' for test, why in failed.items()))})" if failed else ""))

    def mark(self, at, entry):
        """A record of the interviewer's. A model may record a chain done after it opened the next
        one, in one message: only the open chain's done closes it. A call without a chain or
        step is the tool's error, not a record."""
        chain, step = entry.get("chain"), entry.get("step")
        if not isinstance(chain, str) or not chain or step not in ("ask", "follow-up", "deeper", "done"):
            return
        state = self.chains.setdefault(chain, {"asked": at, "done": None, "follow-up": 0, "deeper": 0,
                                               "covered": [], "missed": [], "note": "", "messages": []})
        if step in ("follow-up", "deeper"):
            state[step] += 1
        if step == "done":
            state.update(done=at, covered=[str(point) for point in entry.get("covered") or []],
                         missed=[str(point) for point in entry.get("missed") or []], note=str(entry.get("note") or ""))
        if step != "done":
            self.current = chain
        elif self.current == chain:
            self.current = None
        self.timeline.append((at, "pi", f"records {md(chain)}: {md(step)}"))

    def say(self, at, who, text):
        (self.chains[self.current]["messages"] if self.current in self.chains else self.between).append((at, who, str(text)))

    def order(self):
        """The practical step's runs: whether a new test failed against the deployed code, then
        passed with every other once the code changed."""
        new = list(dict.fromkeys(test for run in self.runs for test in run["passed"] + list(run["failed"])
                                 if test not in self.original_tests))
        failing = next(((index, test) for index, run in enumerate(self.runs) for test in new
                        if test in run["failed"] and run["code"] == "deployed"), None)
        passing = failing and next((run for run in self.runs[failing[0] + 1:] if failing[1] in run["passed"]
                                    and run["code"] == "changed" and not run["failed"]), None)
        first = next((run for run in self.runs if set(new) & (set(run["passed"]) | set(run["failed"]))), None)
        if not self.runs:
            return new, "No test ran."
        if failing and passing:
            run, test = self.runs[failing[0]], failing[1]
            return new, (f"Reproduced first: {test} failed against the deployed code at {clock(run['at'])} "
                         f"({run['failed'][test]}), then passed at {clock(passing['at'])} once the code changed, "
                         f"with every other test.")
        if failing:
            return new, (f"Reproduced, not fixed: {failing[1]} failed against the deployed code at "
                         f"{clock(self.runs[failing[0]]['at'])}; no run since passes every test with changed code.")
        if first and first["code"] == "changed":
            return new, f"Test after the fix: the first run of a new test, at {clock(first['at'])}, was against changed code."
        if first:
            return new, f"No reproduction: the new tests passed against the deployed code at {clock(first['at'])}."
        return new, "No new test: no run holds a test the exercise did not come with."

    def change(self):
        """The exercise's files as the candidate left them, against the deployed ones."""
        changed = sorted(path for path, text in self.files.items() if text != self.baseline.get(path))
        return "\n".join(line for path in changed for line in difflib.unified_diff(
            (self.baseline.get(path) or "").splitlines(), (self.files[path] or "").splitlines(),
            f"a/{path}", f"b/{path}", lineterm=""))


def transcript(messages):
    return "\n>\n".join(f"> **{who}** {clock(at)}: {md(text)}" for at, who, text in messages) or "> (nothing said)"


def chain_lines(heading, state, last):
    took = duration(seconds(state["asked"], state["done"] or last)) + ("" if state["done"] else ", not finished")
    return [f"### {heading}: {took}, {count(state['follow-up'], 'follow-up')}, {state['deeper']} deeper", "",
            f"- Covered: {md('; '.join(state['covered'])) or '-'}", f"- Missed: {md('; '.join(state['missed'])) or '-'}",
            f"- The interviewer's note: {md(state['note']) or '-'}", "", transcript(state["messages"]), ""]


def write_report(interview):
    """report.md, and the numbers of stats.json."""
    events, chains = interview.events, interview.chains
    started, last = events[0]["at"], events[-1]["at"]
    questions = {chain: state for chain, state in chains.items() if chain not in ("setup", "practical")}
    setup, practical = chains.get("setup"), chains.get("practical")
    new, order = interview.order()
    said = [who for state in [*chains.values(), {"messages": interview.between}] for _, who, _ in state["messages"]]
    in_practical = [who for _, who, _ in practical["messages"]] if practical else []
    written = sorted({tool["target"] for tool in interview.tools if tool["chain"] == "setup" and tool["tool"] in ("write", "edit")})
    points = sum(len(state["covered"]) for state in questions.values())
    stats = {
        "started": started, "last": last, "minutes": round(seconds(started, last) / 60, 1), "restarts": max(interview.restarts, 0),
        "setup": {"form": interview.forms[0] if interview.forms else [], "note": setup["note"] if setup else "", "written": written},
        "questions": [{"id": chain, "seconds": round(seconds(state["asked"], state["done"] or last)),
                       "followUps": state["follow-up"], "deeper": state["deeper"], "covered": state["covered"],
                       "missed": state["missed"], "note": state["note"]} for chain, state in questions.items()],
        "practical": {"seconds": round(seconds(practical["asked"], practical["done"] or last)) if practical else 0,
                      "order": order, "newTests": new,
                      "testRuns": {who: sum(run["who"] == who for run in interview.runs) for who in ("candidate", "pi")},
                      "messagesToPi": in_practical.count("Candidate"),
                      "piTools": [f"{tool['tool']} {tool['target']}" for tool in interview.tools if tool["chain"] == "practical"]},
        "candidate": {"messagesToPi": said.count("Candidate"), "commands": interview.commands, "edits": interview.edits},
        "pi": {"messages": said.count("Pi"), "tools": len(interview.tools), "modelRequests": interview.models,
               "modelCost": round(interview.cost, 4)},
        "page": {"leftTheTab": interview.left, "awaySeconds": round(interview.away), "pastes": len(interview.pastes),
                 "pastedCharacters": sum(paste.get("chars", 0) for paste in interview.pastes)},
    }
    runs = stats["practical"]["testRuns"]
    lines = [
        "# Interview: senior software engineer", "",
        "Written by Corp's hiring service from the sandbox's events as they arrived, at the service's times.",
        "Everything in the sandbox, its tests and Pi included, was the candidate's to change: this is evidence",
        "for the interviewer's follow-up, not a verdict.", "",
        "## Summary", "", "| | |", "| --- | --- |",
        f"| Interview | {clock(started)} to {clock(last)}, {duration(seconds(started, last))}"
        + (f"; the sandbox started again {count(interview.restarts, 'time')}" if interview.restarts > 0 else "") + " |",
        f"| Setup | {md(stats['setup']['note'].rstrip('.')) or '-'}; Pi wrote {md(', '.join(written)) or 'nothing'} |",
        f"| Questions | {count(len(questions), 'chain')}, {points} of "
        f"{points + sum(len(state['missed']) for state in questions.values())} points covered, "
        f"{count(sum(state['follow-up'] for state in questions.values()), 'follow-up')} needed, "
        f"{count(sum(state['deeper'] for state in questions.values()), 'link')} deeper |",
        f"| Practical | {md(order)} |",
        f"| Test runs | {runs['candidate']} by the candidate, {runs['pi']} by Pi |",
        f"| Pi as assistant | {count(stats['candidate']['messagesToPi'], 'message')} to it, {stats['practical']['messagesToPi']} "
        f"in the practical step; {count(len(interview.tools), 'tool call')}, "
        f"{count(interview.models, 'model request')} (${interview.cost:.2f}) |",
        f"| The page | left {count(interview.left, 'time')}, {duration(interview.away)} away; "
        f"{count(len(interview.pastes), 'paste')}, {count(stats['page']['pastedCharacters'], 'character')} |", "",
        "## Setup", "", transcript(setup["messages"] if setup else []), "",
        "## Questions", ""]
    for chain, state in questions.items():
        lines += chain_lines(md(chain), state, last)
    lines += ["## Practical: stock-service", "", md(order), ""]
    if practical:
        lines += chain_lines("The step", practical, last)
    lines += ["| Test run | By | Code | Passed | Failed |", "| --- | --- | --- | --- | --- |",
              *[f"| {clock(run['at'])} | {run['who']} | {run['code']} | {len(run['passed'])} | "
                f"{md('; '.join(f'{test}: {why}' for test, why in run['failed'].items())) or '-'} |" for run in interview.runs], "",
              "The change, from the deployed files to the last ones:", "", fenced(interview.change() or "(none)", "diff"), "",
              "## Timeline", "", "| Time | Who | What |", "| --- | --- | --- |",
              *[f"| {clock(at)} | {who} | {what} |" for at, who, what in interview.timeline], ""]
    return "\n".join(lines), stats


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Corp's hiring service: the interview sandbox's model relay and its report")
    parser.add_argument("state", help="the directory of events.jsonl, report.md and stats.json")
    parser.add_argument("--key-file", help="the model provider's API key, read once at start")
    parser.add_argument("--model", default="anthropic/claude-sonnet-5.5", help="the model every request is sent to")
    parser.add_argument("--model-url", default="https://openrouter.ai/api/v1/chat/completions")
    arguments = parser.parse_args()
    STATE = os.path.abspath(arguments.state)
    KEY = open(arguments.key_file).read().strip() if arguments.key_file else None
    EVENTS = os.path.join(STATE, "events.jsonl")
    os.makedirs(STATE, exist_ok=True)
    events = [json.loads(line) for line in open(EVENTS)] if os.path.exists(EVENTS) else []
    lock = threading.Lock()
    serve("hiring", Hiring, 9107)
