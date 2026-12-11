import json
import unittest

from stock.app import handle
from stock.inventory import Inventory
from stock.pool import Pool
from tests.fakes import FakeWarehouse


def reservation(order, *lines):
    return json.dumps({"order": order, "lines": [{"sku": sku, "quantity": quantity} for sku, quantity in lines]})


class AppTest(unittest.TestCase):
    def setUp(self):
        self.inventory = Inventory(Pool(FakeWarehouse({"MUG-BLUE-350": 5}).connect, size=2, timeout=0.01))

    def test_health(self):
        self.assertEqual(handle(self.inventory, "GET", "/health", b""), (200, {"status": "ok"}))

    def test_reservation_is_created(self):
        status, value = handle(self.inventory, "POST", "/reservations", reservation("W-1", ("MUG-BLUE-350", 1)))
        self.assertEqual((status, len(value["holds"])), (201, 1))

    def test_unknown_sku_is_404(self):
        with self.assertLogs("stock.app", "WARNING"):
            status, _ = handle(self.inventory, "POST", "/reservations", reservation("W-2", ("MUG-RED-350", 1)))
        self.assertEqual(status, 404)

    def test_out_of_stock_is_409(self):
        status, _ = handle(self.inventory, "POST", "/reservations", reservation("W-3", ("MUG-BLUE-350", 9)))
        self.assertEqual(status, 409)

    def test_bad_body_is_400(self):
        self.assertEqual(handle(self.inventory, "POST", "/reservations", b"{")[0], 400)


if __name__ == "__main__":
    unittest.main()
