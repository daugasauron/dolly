"""A warehouse in memory, which the tests' pools connect to in place of the API."""
import itertools


class FakeWarehouse:
    def __init__(self, stock):
        self.stock = dict(stock)
        self.holds = {}
        self.ids = itertools.count(1)

    def connect(self):
        return self

    def item(self, sku):
        if sku not in self.stock:
            return None
        return {"sku": sku, "available": self.stock[sku]}

    def hold(self, sku, quantity, order):
        hold = f"H-{next(self.ids)}"
        self.stock[sku] -= quantity
        self.holds[hold] = (sku, quantity, order)
        return hold

    def cancel(self, hold):
        sku, quantity, _ = self.holds.pop(hold)
        self.stock[sku] += quantity
