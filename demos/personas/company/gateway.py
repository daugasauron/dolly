#!/usr/bin/env python3
"""The company's model gateway, on 127.0.0.1:9104: the one endpoint its agents ask, which keeps the
provider's key on this side, so that no sandbox ever holds it.

    python3 gateway.py --key-file ~/.openrouter [--model anthropic/claude-sonnet-5.5]

  POST /v1/chat/completions   sent on to --model-url with the key and the model's name, streamed back
A real one also says who asks, counts what each spends, and logs it.
"""
import argparse
import json
import urllib.error
import urllib.request

from corp import Handler, serve

parser = argparse.ArgumentParser()
parser.add_argument("--key-file")
parser.add_argument("--model", default="anthropic/claude-sonnet-5.5")
parser.add_argument("--model-url", default="https://openrouter.ai/api/v1/chat/completions")
arguments = parser.parse_args()
KEY = open(arguments.key_file).read().strip() if arguments.key_file else ""
LARGEST = 64 << 20


class Gateway(Handler):
    methods = "POST"

    def do_POST(self):
        length = int(self.headers.get("Content-Length") or 0)
        if self.path != "/v1/chat/completions":
            return self.reply(404, "text/plain", "not found\n")
        if length > LARGEST:
            return self.reply(413, "text/plain", "too large\n")
        try:
            request = {**json.loads(self.rfile.read(length)), "model": arguments.model}
        except (ValueError, TypeError):
            return self.reply(400, "text/plain", "not a JSON request\n")
        headers = {"Content-Type": "application/json", **({"Authorization": f"Bearer {KEY}"} if KEY else {})}
        try:
            answer = urllib.request.urlopen(urllib.request.Request(arguments.model_url, json.dumps(request).encode(), headers), timeout=600)
        except urllib.error.HTTPError as error:
            answer = error
        except OSError:
            return self.reply(502, "application/json", '{"error": {"message": "the model provider cannot be reached"}}')
        self.send_response(answer.status)
        self.send_header("Content-Type", answer.headers.get("Content-Type", "application/json"))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        for line in answer:
            self.wfile.write(line)
            self.wfile.flush()


serve("gateway", Gateway, 9104)
