import unittest

from stock.inventory import Inventory, OutOfStock, UnknownSku
from stock.pool import Pool
from tests.fakes import FakeWarehouse


class InventoryTest(unittest.TestCase):
    def setUp(self):
        self.warehouse = FakeWarehouse({"MUG-BLUE-350": 5, "LAMP-OAK": 1})
        self.inventory = Inventory(Pool(self.warehouse.connect, size=2, timeout=0.01))

    def test_every_line_is_held(self):
        holds = self.inventory.reserve("W-1", [("MUG-BLUE-350", 2), ("LAMP-OAK", 1)])
        self.assertEqual(len(holds), 2)
        self.assertEqual(self.warehouse.stock, {"MUG-BLUE-350": 3, "LAMP-OAK": 0})

    def test_out_of_stock_gives_back_what_was_held(self):
        with self.assertRaises(OutOfStock):
            self.inventory.reserve("W-2", [("MUG-BLUE-350", 2), ("LAMP-OAK", 3)])
        self.assertEqual(self.warehouse.stock, {"MUG-BLUE-350": 5, "LAMP-OAK": 1})
        self.assertEqual(self.warehouse.holds, {})

    def test_unknown_sku_is_refused(self):
        with self.assertRaises(UnknownSku):
            self.inventory.reserve("W-3", [("MUG-RED-350", 1)])

    def test_available(self):
        self.assertEqual(self.inventory.available("LAMP-OAK"), 1)


if __name__ == "__main__":
    unittest.main()
