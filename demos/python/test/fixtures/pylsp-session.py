"""A language server session with pylsp over its standard streams, as an editor's client has it:
initialize, a document opened, completion at a cursor (jedi) and the document's diagnostics
(pyflakes). Exits with status 0 when each answers as it should.

    python3 pylsp-session.py [COMMAND...]   (default: pylsp)
"""
import json
import subprocess
import sys

server = subprocess.Popen(sys.argv[1:] or ["pylsp"], stdin=subprocess.PIPE, stdout=subprocess.PIPE)
ids = iter(range(1, 100))


def send(method, params, request=True):
    message = {"jsonrpc": "2.0", "method": method, "params": params, **({"id": next(ids)} if request else {})}
    body = json.dumps(message).encode()
    server.stdin.write(b"Content-Length: %d\r\n\r\n" % len(body) + body)
    server.stdin.flush()
    return message.get("id")


def receive():
    length = None
    while (line := server.stdout.readline().strip()):
        name, _, value = line.decode().partition(":")
        if name.lower() == "content-length":
            length = int(value)
    assert length is not None, f"the server ended, status {server.wait()}"
    return json.loads(server.stdout.read(length))


def until(test):
    while not test(message := receive()):
        pass
    return message


uri = "file:///tmp/pylsp-check.py"
text = "import json\nprint(undefined_name)\njson.du"
answer = send("initialize", {"processId": None, "rootUri": "file:///tmp", "capabilities": {}})
assert "completionProvider" in until(lambda message: message.get("id") == answer)["result"]["capabilities"]
send("initialized", {}, request=False)
send("textDocument/didOpen", {"textDocument": {"uri": uri, "languageId": "python", "version": 1, "text": text}}, request=False)
answer = send("textDocument/completion", {"textDocument": {"uri": uri}, "position": {"line": 2, "character": 7}})
# The diagnostics come from a lint that pylsp starts on a timer after didOpen: before or after the answer.
completions = diagnostics = None
while completions is None or diagnostics is None:
    message = receive()
    if message.get("id") == answer:
        completions = message["result"]["items"]
    elif message.get("method") == "textDocument/publishDiagnostics":
        diagnostics = message["params"]["diagnostics"]
labels = [item["label"] for item in completions]
assert any(label.startswith("dumps") for label in labels), labels
assert any("undefined_name" in diagnostic["message"] for diagnostic in diagnostics), diagnostics
send("shutdown", None)
send("exit", None, request=False)
server.wait(30)
print("pylsp answered: completion and a diagnostic")
