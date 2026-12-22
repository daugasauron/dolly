#!/usr/bin/env python3
"""The one server a company runs for a workspace: it serves the built site, and passes the sandbox's
requests on to the company's services with keys the sandbox never sees.

    python3 gateway.py engineering/gateway.json        (Python 3.9 or later, nothing to install)

The configuration (README.md, "The gateway") lists the services: the path each has here, its real
address, what of it may be asked, and the environment variables its key is in. A request that matches
no line is refused here as the page refuses it. Put your sign-on in front and name the header in which
it says who the person is; without one the gateway answers this machine alone.
Each request is a JSON line on standard output: when, who, what, and how it ended.
"""
import base64
import json
import os
import re
import sys
import time
import urllib.error
import urllib.request
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer

LARGEST = 64 << 20
# What goes on of a request and of an answer; everything else stays on its side.
SENT = ("accept", "content-type", "content-encoding", "git-protocol")
# The site's pages load and reach this server alone, whatever runs in them (Dolly's docs/embedding.md).
PAGE_POLICY = ("default-src 'self'; script-src 'self' 'wasm-unsafe-eval' blob:; worker-src 'self' blob:; "
               "img-src 'self' blob:; object-src 'none'; base-uri 'none'; frame-ancestors 'self'")
# A service's page is data here: opened as a page of this origin, it could run no script.
DATA_POLICY = "sandbox; default-src 'none'"
ANSWERED = ("content-type", "content-encoding", "retry-after", "link")


class NoRedirect(urllib.request.HTTPRedirectHandler):
    """A service's redirect is answered as it is: following it would take the key elsewhere."""

    def redirect_request(self, *_):
        return None


opener = urllib.request.build_opener(NoRedirect)


def authorization(service):
    """The service's Authorization header, from the environment: {"bearer": "$TOKEN"} or
    {"basic": ["$USER", "$TOKEN"]}; a name without a dollar is meant as it is."""
    def value(name):
        if not name.startswith("$"):
            return name
        if not os.environ.get(name[1:]):
            sys.exit(f"gateway: {service['at']} needs its key in the environment: {name[1:]}")
        return os.environ[name[1:]]
    if "basic" in service:
        return "Basic " + base64.b64encode(":".join(map(value, service["basic"])).encode()).decode()
    return "Bearer " + value(service["bearer"]) if "bearer" in service else None


class Gateway(SimpleHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    extensions_map = {**SimpleHTTPRequestHandler.extensions_map, ".mjs": "text/javascript", ".wasm": "application/wasm", "": "application/octet-stream"}

    def __init__(self, configuration, *args):
        self.configuration = configuration
        super().__init__(*args, directory=configuration["site"])

    def person(self):
        """Who asks, as the sign-on in front says; the configuration's developer without one."""
        header = self.configuration.get("person_header")
        return self.headers.get(header) if header else self.configuration.get("developer", "developer")

    def service(self):
        return next((service for service in self.configuration["services"] if self.path.startswith(service["at"])), None)

    def bodied(self):
        """The length of the request's body; None where it is not plainly said: what is left unread would
        be taken for the connection's next request, whoever is in its headers."""
        length = self.headers.get("Content-Length", "0")
        if "Transfer-Encoding" in self.headers or not re.fullmatch(r"[0-9]{1,12}", length) or (self.command != "POST" and int(length)):
            return self.refuse(400, "a body only with POST, its length said")
        return int(length)

    def do_GET(self):
        if self.bodied() is None:
            return None
        if self.service():
            return self.pass_on()
        if not self.person():
            return self.refuse(401, "sign in first")
        if self.path == "/me":
            return self.answer(200, "application/json", json.dumps({"person": self.person()}))
        return super().do_GET()

    def do_HEAD(self):
        self.refuse(405, "GET or POST")

    def do_POST(self):
        self.pass_on()

    def pass_on(self):
        service, person = self.service(), self.person()
        if not person:
            return self.refuse(401, "sign in again: reload the page")
        # The page's own requests alone: not another site's in the person's browser, nor a tab's.
        if self.headers.get("Sec-Fetch-Site") != "same-origin" or self.headers.get("Sec-Fetch-Mode") == "navigate":
            return self.refuse(403, "the workspace's page alone may ask this")
        rest = self.path[len(service["at"]):] if service else ""
        path = rest.partition("?")[0]
        # The patterns are read on the path as it is sent: nothing in it that a server might read otherwise.
        plain = re.fullmatch(r"[\w.~!$'()*+,=:@/-]+", path, re.ASCII) and not {"", ".", ".."} & set(path.split("/"))
        if not service or not plain or not any(re.fullmatch(pattern, f"{self.command} {path}") for pattern in service["allow"]):
            return self.refuse(403, f"{self.command} {self.path.partition('?')[0]} is not among what this workspace may do")
        length = self.bodied()
        if length is None:
            return None
        if length > LARGEST:
            return self.refuse(413, "too large")
        body = self.rfile.read(length) if self.command == "POST" else None
        headers = {name: self.headers[name] for name in SENT if name in self.headers}
        if service["authorization"]:
            headers["authorization"] = service["authorization"]
        request = urllib.request.Request(service["to"] + rest, body, {"user-agent": "workspace-gateway", **headers}, method=self.command)
        try:
            answer = opener.open(request, timeout=600)
        except urllib.error.HTTPError as error:
            answer = error
        except OSError as error:
            return self.refuse(502, f"{service['at'].strip('/')} cannot be reached: {error}")
        with answer:
            self.send_response(answer.status)
            for name in ANSWERED:
                if name in answer.headers:
                    self.send_header(name, answer.headers[name])
            self.send_header("Cache-Control", "no-store")
            if answer.status in (204, 304):
                return self.end_headers()
            self.send_header("Transfer-Encoding", "chunked")
            self.end_headers()
            # As it comes: a model's answer is read while it is written.
            while part := answer.read1(65536):
                self.wfile.write(b"%x\r\n%s\r\n" % (len(part), part))
            self.wfile.write(b"0\r\n\r\n")

    def refuse(self, status, why):
        self.close_connection = True # its body was not read
        self.answer(status, "application/json", json.dumps({"error": why, "refused_by": "the workspace's gateway"}))

    def answer(self, status, content_type, text):
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(text.encode())))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(text.encode())

    def end_headers(self):
        # Dolly's page needs cross-origin isolation; no other site may frame it.
        for name, value in (("Cross-Origin-Opener-Policy", "same-origin"), ("Cross-Origin-Embedder-Policy", "require-corp"),
                            ("Cross-Origin-Resource-Policy", "same-origin"), ("X-Content-Type-Options", "nosniff"),
                            ("Content-Security-Policy", DATA_POLICY if self.service() else PAGE_POLICY)):
            self.send_header(name, value)
        super().end_headers()

    def list_directory(self, path):
        self.send_error(404)

    def log_request(self, code="-", size="-"):
        if self.service() or self.command != "GET":
            print(json.dumps({"at": time.strftime("%Y-%m-%dT%H:%M:%S%z"), "person": self.person(), "asked": f"{self.command} {self.path}",
                              "status": int(code)}), flush=True)

    def log_error(self, *_):
        pass


def main():
    path = os.path.abspath(sys.argv[1])
    with open(path) as file:
        configuration = json.load(file)
    configuration["site"] = os.path.join(os.path.dirname(path), configuration["site"])
    if not os.path.exists(os.path.join(configuration["site"], "index.html")):
        sys.exit(f"gateway: no site in {configuration['site']}: npm run build makes it")
    for service in configuration["services"]:
        service["authorization"] = authorization(service)
    host, port = configuration.get("host", "127.0.0.1"), int(os.environ.get("PORT", configuration.get("port", 9120)))
    if host != "127.0.0.1" and not configuration.get("person_header"):
        sys.exit("gateway: answering other machines needs person_header, the header your sign-on names the person in")
    server = ThreadingHTTPServer((host, port), partial(Gateway, configuration))
    print(f"http://{host}:{server.server_port}/", flush=True)
    server.serve_forever()


if __name__ == "__main__":
    main()
