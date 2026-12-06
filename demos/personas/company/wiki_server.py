#!/usr/bin/env python3
"""The company's engineering wiki, on 127.0.0.1:9101: Markdown pages, read only.

    python3 wiki_server.py WIKI_DIRECTORY

GET / is index.md; GET /NAME.md a page, as text a browser shows. Any other method is refused.
"""
import sys
from functools import partial
from http.server import SimpleHTTPRequestHandler

from corp import Handler, serve


class Wiki(Handler, SimpleHTTPRequestHandler):
    extensions_map = {".md": "text/plain; charset=utf-8"}

    def do_GET(self):
        if self.path == "/":
            self.path = "/index.md"
        super().do_GET()

    def list_directory(self, path):
        self.send_error(404)


serve("wiki", partial(Wiki, directory=sys.argv[1]), 9101)
