import io
import json
import unittest

from orders.api import application


def call(method, path, body=None):
    data = json.dumps(body).encode() if body is not None else b""
    environ = {"REQUEST_METHOD": method, "PATH_INFO": path,
               "CONTENT_LENGTH": str(len(data)), "wsgi.input": io.BytesIO(data)}
    answer = {}
    chunks = application(environ, lambda status, headers: answer.update(status=status))
    return answer["status"], json.loads(b"".join(chunks))


class ApiTest(unittest.TestCase):
    def test_health(self):
        self.assertEqual(call("GET", "/health"), ("200 OK", {"status": "ok"}))

    def test_quote(self):
        status, body = call("POST", "/quote", {"lines": [{"sku": "MUG", "unit_price": 1200, "quantity": 2}]})
        self.assertEqual(status, "200 OK")
        self.assertEqual(body, {"subtotal": 2400, "shipping": 490, "vat": 578, "total": 3468})

    def test_pricing_errors_are_bad_requests(self):
        status, body = call("POST", "/quote", {"lines": []})
        self.assertEqual((status, body), ("400 Bad Request", {"error": "an order needs at least one line"}))

    def test_malformed_order_is_a_bad_request(self):
        self.assertEqual(call("POST", "/quote", {"items": []})[0], "400 Bad Request")


if __name__ == "__main__":
    unittest.main()
