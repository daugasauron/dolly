"""The warehouse API's client: one keep-alive HTTP connection, JSON in and out."""
import http.client
import json


class WarehouseError(Exception):
    """The warehouse answered with an unexpected status."""


class Warehouse:
    def __init__(self, host, port, timeout=2.0):
        self.http = http.client.HTTPConnection(host, port, timeout=timeout)

    def _call(self, method, path, body=None):
        self.http.request(method, path, json.dumps(body) if body is not None else None,
                          {"Content-Type": "application/json"})
        response = self.http.getresponse()
        data = response.read()
        return response.status, json.loads(data) if data else None

    def item(self, sku):
        """The item's stock, {"sku", "available"}, or None if the warehouse has no such item."""
        status, item = self._call("GET", f"/items/{sku}")
        if status == 404:
            return None
        if status != 200:
            raise WarehouseError(f"GET /items/{sku}: {status}")
        return item

    def hold(self, sku, quantity, order):
        """Holds QUANTITY of the item for ORDER; returns the hold's id."""
        status, hold = self._call("POST", "/holds", {"sku": sku, "quantity": quantity, "order": order})
        if status != 201:
            raise WarehouseError(f"POST /holds {sku}: {status}")
        return hold["id"]

    def cancel(self, hold):
        status, _ = self._call("DELETE", f"/holds/{hold}")
        if status not in (200, 404):
            raise WarehouseError(f"DELETE /holds/{hold}: {status}")
