"""stock-service's HTTP API.

  GET  /health               {"status": "ok"}
  GET  /stock/SKU            {"sku", "available"}
  POST /reservations         {"order": "W-1", "lines": [{"sku": "MUG-BLUE-350", "quantity": 2}]}
                             201 {"holds": [...]}, 404 for an unknown SKU, 409 when out of stock
"""
import json
import logging
import os
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

from stock.inventory import Inventory, OutOfStock, UnknownSku
from stock.pool import Pool
from stock.warehouse import Warehouse

log = logging.getLogger("stock.app")


def handle(inventory, method, path, body):
    """Answers one request: (status, JSON value)."""
    if method == "GET" and path == "/health":
        return 200, {"status": "ok"}
    if method == "GET" and path.startswith("/stock/"):
        sku = path.removeprefix("/stock/")
        try:
            return 200, {"sku": sku, "available": inventory.available(sku)}
        except UnknownSku:
            return 404, {"error": f"unknown sku {sku}"}
    if method == "POST" and path == "/reservations":
        try:
            request = json.loads(body)
            order = request["order"]
            lines = [(line["sku"], int(line["quantity"])) for line in request["lines"]]
        except (ValueError, KeyError, TypeError) as error:
            return 400, {"error": f"bad reservation: {error}"}
        try:
            return 201, {"order": order, "holds": inventory.reserve(order, lines)}
        except UnknownSku as error:
            log.warning("unknown sku %s (order %s)", error, order)
            return 404, {"error": f"unknown sku {error}"}
        except OutOfStock as error:
            return 409, {"error": f"out of stock: {error}"}
    return 404, {"error": "not found"}


class Handler(BaseHTTPRequestHandler):
    inventory = None

    def answer(self):
        started = time.monotonic()
        body = self.rfile.read(int(self.headers.get("Content-Length") or 0))
        try:
            status, value = handle(self.inventory, self.command, self.path, body)
        except Exception:
            log.exception("%s %s failed", self.command, self.path)
            status, value = 500, {"error": "internal error"}
        data = json.dumps(value).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)
        log.info("%s %s %d %dms", self.command, self.path, status, (time.monotonic() - started) * 1000)

    do_GET = do_POST = answer

    def log_message(self, *args):
        pass


def main():
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s %(message)s")
    host, _, port = os.environ.get("WAREHOUSE", "wms.internal:8080").partition(":")
    size, timeout = int(os.environ.get("POOL_SIZE", "8")), float(os.environ.get("POOL_TIMEOUT", "5"))
    Handler.inventory = Inventory(Pool(lambda: Warehouse(host, int(port)), size, timeout))
    log.info("stock-service on :8000, warehouse %s:%s, pool of %d", host, port, size)
    ThreadingHTTPServer(("0.0.0.0", 8000), Handler).serve_forever()


if __name__ == "__main__":
    main()
