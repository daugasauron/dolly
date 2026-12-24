"""The quote API, a WSGI application: POST /quote prices an order, GET /health answers ok."""
import json

from orders.pricing import Line, PricingError, quote


def respond(start_response, status, body):
    data = json.dumps(body).encode()
    start_response(status, [("Content-Type", "application/json"), ("Content-Length", str(len(data)))])
    return [data]


def application(environ, start_response):
    method, path = environ["REQUEST_METHOD"], environ.get("PATH_INFO", "/")
    if (method, path) == ("GET", "/health"):
        return respond(start_response, "200 OK", {"status": "ok"})
    if (method, path) != ("POST", "/quote"):
        return respond(start_response, "404 Not Found", {"error": "not found"})
    try:
        length = int(environ.get("CONTENT_LENGTH") or 0)
        order = json.loads(environ["wsgi.input"].read(length))
        lines = [Line(item["sku"], int(item["unit_price"]), int(item["quantity"])) for item in order["lines"]]
        result = quote(lines)
    except (ValueError, KeyError, TypeError) as error:
        message = str(error) if isinstance(error, PricingError) else "invalid order"
        return respond(start_response, "400 Bad Request", {"error": message})
    return respond(start_response, "200 OK", result.__dict__)


if __name__ == "__main__":
    from wsgiref.simple_server import make_server
    make_server("127.0.0.1", 8000, application).serve_forever()
