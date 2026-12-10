"""Reserving stock for the web shop's orders: every line of an order is held in the warehouse,
or none is."""


class UnknownSku(Exception):
    """The warehouse has no item with this SKU."""


class OutOfStock(Exception):
    """The warehouse has fewer of the item than the order asks for."""


class Inventory:
    def __init__(self, pool):
        self.pool = pool

    def available(self, sku):
        with self.pool.connection() as warehouse:
            item = warehouse.item(sku)
        if item is None:
            raise UnknownSku(sku)
        return item["available"]

    def reserve(self, order, lines):
        """Holds each (sku, quantity) of LINES for ORDER; returns the holds' ids."""
        warehouse = self.pool.acquire()
        holds = []
        for sku, quantity in lines:
            item = warehouse.item(sku)
            if item is None:
                raise UnknownSku(sku)
            if item["available"] < quantity:
                # ORD-212: an order that cannot be filled gives back what it held.
                for hold in holds:
                    warehouse.cancel(hold)
                self.pool.release(warehouse)
                raise OutOfStock(sku)
            holds.append(warehouse.hold(sku, quantity, order))
        self.pool.release(warehouse)
        return holds
