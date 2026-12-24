"""What the company's services share: the page they answer, their CORS replies and their look.

Each service answers the browser's requests of one page only, the coder sandbox's (CORP_ORIGINS,
space-separated, default http://127.0.0.1:9103): Dolly's HTTP broker fetches from that page, so
a response without its origin in Access-Control-Allow-Origin is one the sandbox cannot read.
"""
import html
import os
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

ORIGINS = os.environ.get("CORP_ORIGINS", "http://127.0.0.1:9103").split()
STYLE = """
body { font: 15px/1.45 system-ui, sans-serif; margin: 0; color: #1d2430; background: #f4f5f7; }
header { background: #24364f; color: #fff; padding: 10px 20px; font-weight: 600; }
header a { color: #fff; text-decoration: none; } header span { float: right; font-weight: 400; }
main { padding: 14px 20px; }
table { border-collapse: collapse; width: 100%; background: #fff; }
th, td { text-align: left; padding: 6px 8px; border-bottom: 1px solid #dde1e6; vertical-align: top; }
th { background: #e9ecf0; font-weight: 600; }
a { color: #1f5fa8; }
pre { background: #fff; padding: 10px; overflow-x: auto; font: 13px/1.4 ui-monospace, monospace; border: 1px solid #dde1e6; }
.status { padding: 1px 7px; font-size: 13px; font-weight: 600; color: #fff; white-space: nowrap; }
.open { background: #6b7785; } .in-progress { background: #c07a12; } .review { background: #1f7a4d; } .done { background: #3b4a5c; }
.fresh { background: #fff6c8; }
.add { color: #1f7a4d; } .del { color: #b3261e; } .hunk { color: #6b7785; }
.comment { background: #fff; border: 1px solid #dde1e6; padding: 8px 10px; margin: 8px 0; }
.meta { color: #6b7785; font-size: 13px; }
"""


class Handler(BaseHTTPRequestHandler):
    """A request handler that answers the sandbox page's origin and its preflights."""

    methods = "GET"

    def parse_request(self):
        """Refuses what the page of any other site asks: a browser sends such a POST without asking
        first, and only keeps the answer from that page. A program outside a browser names no origin."""
        if not super().parse_request():
            return False
        if self.headers.get("Origin", ORIGINS[0]) in ORIGINS:
            return True
        self.send_error(403, "not this service's page")
        return False

    def end_headers(self):
        origin = self.headers.get("Origin")
        if origin in ORIGINS:
            self.send_header("Access-Control-Allow-Origin", origin)
        self.send_header("Vary", "Origin")
        super().end_headers()

    def do_OPTIONS(self):
        """A preflight: the page's origin may send the service's methods, with any header the
        page's HTTP policy lets through."""
        requested = self.headers.get("Access-Control-Request-Headers", "")
        self.log_message("preflight %s %s with %s", self.headers.get("Access-Control-Request-Method"), self.path, requested)
        self.send_response(204)
        self.send_header("Access-Control-Allow-Methods", self.methods)
        self.send_header("Access-Control-Allow-Headers", requested)
        self.send_header("Access-Control-Max-Age", "600")
        self.end_headers()

    def reply(self, status, content_type, body):
        data = body.encode() if isinstance(body, str) else body
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(data)

    def page(self, title, heading, body, refresh=None):
        """Sends an HTML page in the company's intranet look, which names the host it is
        served from; REFRESH seconds reloads it."""
        meta = f'<meta http-equiv="refresh" content="{refresh}">' if refresh else ""
        host = html.escape(self.headers.get("Host", ""))
        self.reply(200, "text/html; charset=utf-8", f'<!doctype html><meta charset="utf-8">{meta}'
                   f"<title>{html.escape(title)}</title><style>{STYLE}</style>"
                   f"<header>{heading}<span>{host}, on this machine</span></header><main>{body}</main>")


def serve(name, handler, port):
    """Serves on PORT, or on CORP_PORT where it is set (0: any free one, a test's)."""
    server = ThreadingHTTPServer(("127.0.0.1", int(os.environ.get("CORP_PORT", port))), handler)
    print(f"{name} on http://127.0.0.1:{server.server_port}/, answering {' '.join(ORIGINS)}", flush=True)
    server.serve_forever()
