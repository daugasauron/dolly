# orders-service

Prices orders for the web shop: `POST /quote` with the order's lines answers the subtotal,
shipping, VAT and total, in integer cents.

```sh
python -m unittest discover -s tests -v   # the tests
python -m orders.api                      # the API on 127.0.0.1:8000
```

```json
{"lines": [{"sku": "MUG", "unit_price": 1200, "quantity": 2}]}
```

Shipping is 4.90, free from a 50.00 subtotal; VAT is 20 % of the subtotal and shipping.
