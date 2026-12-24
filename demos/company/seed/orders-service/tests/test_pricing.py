import unittest

from orders.pricing import Line, PricingError, Quote, quote, round_half_up


class QuoteTest(unittest.TestCase):
    def test_small_order_pays_shipping(self):
        self.assertEqual(quote([Line("MUG", 12_00, 2)]), Quote(subtotal=24_00, shipping=4_90, vat=5_78, total=34_68))

    def test_shipping_is_free_from_fifty_euros(self):
        self.assertEqual(quote([Line("LAMP", 50_00, 1)]), Quote(subtotal=50_00, shipping=0, vat=10_00, total=60_00))

    def test_vat_rounds_half_up(self):
        # 2.53 + 4.90 shipping = 7.43, whose 20 % is 1.486.
        self.assertEqual(quote([Line("PEN", 2_53, 1)]).vat, 1_49)

    def test_empty_order_is_refused(self):
        with self.assertRaises(PricingError):
            quote([])

    def test_quantity_must_be_positive(self):
        with self.assertRaisesRegex(PricingError, "MUG: quantity"):
            quote([Line("MUG", 12_00, 0)])


class RoundHalfUpTest(unittest.TestCase):
    def test_halves_go_away_from_zero(self):
        self.assertEqual([round_half_up(n, 2) for n in (1, 3, -1, -3)], [1, 2, -1, -2])

    def test_below_half_goes_down(self):
        self.assertEqual(round_half_up(149, 100), 1)


if __name__ == "__main__":
    unittest.main()
