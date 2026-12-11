# stock-service

Reserves stock for the web shop's orders: each line of an order is held in the warehouse
system (WMS) over its HTTP API, or none is. Request threads share a pool of keep-alive
connections to the WMS (`stock/pool.py`).

```sh
python3 -m unittest          # the tests, with an in-memory warehouse (tests/fakes.py)
python3 -m stock.app         # the API on :8000; WAREHOUSE, POOL_SIZE and POOL_TIMEOUT configure it
```

| Request | Answer |
| --- | --- |
| `GET /health` | `{"status": "ok"}` |
| `GET /stock/SKU` | `{"sku", "available"}`, 404 for an unknown SKU |
| `POST /reservations` `{"order", "lines": [{"sku", "quantity"}]}` | 201 with the holds, 404 for an unknown SKU, 409 out of stock |
