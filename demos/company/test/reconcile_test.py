"""The finance example's reconcile.py: what it pairs, what it leaves to a person, what it refuses to read."""
import os
import sys
import tempfile
import unittest
from datetime import date
from decimal import Decimal
from types import SimpleNamespace

FINANCE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../finance/public")
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(FINANCE, "skills/reconcile"))
import reconcile

OPTIONS = SimpleNamespace(decimal=None, date_format=None)


def row(number, day, amount, text=""):
    return {"row": number, "date": date(2026, 11, day), "amount": Decimal(amount), "text": text, "references": {word for word in text.split() if word.startswith("INV")}}


class Reconcile(unittest.TestCase):
    def test_the_sample(self):
        lists = [reconcile.payments(os.path.join(FINANCE, "workspace", name), None, OPTIONS) for name in ("bank.csv", "ledger.csv")]
        pairs, decide, first, second, _ = reconcile.match(*lists, 3)
        self.assertEqual([(a["row"], b["row"], by) for a, b, by in pairs],
                         [(2, 2, "reference"), (3, 3, "reference"), (7, 8, "reference"), (8, 7, "reference"), (6, 6, "amount and date")])
        self.assertEqual([(a["row"], [b["row"] for b in fitting]) for a, fitting in decide], [(4, [4, 5]), (5, [4, 5])])
        self.assertEqual([[a["row"] for a in rows] for rows in (first, second)], [[9, 10], [9, 10]])

    def test_a_cent_or_a_day_too_many_is_no_pair(self):
        self.assertEqual(reconcile.match([row(1, 1, "5.00")], [row(1, 1, "5.01")], 3)[0], [])
        self.assertEqual(reconcile.match([row(1, 1, "5.00")], [row(1, 5, "5.00")], 3)[0], [])
        self.assertEqual(len(reconcile.match([row(1, 1, "5.00")], [row(1, 4, "5.00")], 3)[0]), 1)

    def test_one_payment_for_two_equal_invoices_is_for_a_person(self):
        pairs, decide, first, second, open_second = reconcile.match([row(1, 1, "5.00")], [row(1, 1, "5.00"), row(2, 1, "5.00")], 3)
        self.assertEqual((pairs, len(decide), first, second, len(open_second)), ([], 1, [], [], 2))

    def test_amounts(self):
        for text, value in {"1.250,00": "1250.00", "1,250.00": "1250.00", "1 250,5": "1250.50", "(12.40)": "-12.40", "12,40-": "-12.40", "−3": "-3.00",
                            "€ 1.234.567": "1234567.00", "SEK 89,90": "89.90", "": "0"}.items():
            self.assertEqual(reconcile.amount(text, None, "here"), Decimal(value), text)
        self.assertEqual(reconcile.amount("1,234", ".", "here"), Decimal("1234"))
        self.assertEqual(reconcile.amount(0.1 + 0.2, None, "here"), Decimal("0.30"))
        for text in ("1,234", "12.345", "abc", "1.2.3,4,5"):
            with self.assertRaises(SystemExit, msg=text):
                reconcile.amount(text, None, "here")

    def test_a_date_that_reads_two_ways_is_asked_for(self):
        with self.assertRaises(SystemExit):
            reconcile.day("04/05/2026", None, "here")
        self.assertEqual(reconcile.day("04/05/2026", "%d/%m/%Y", "here"), date(2026, 5, 4))

    def test_named_columns_and_a_list_with_the_opposite_sign(self):
        with tempfile.TemporaryDirectory() as folder:
            path = os.path.join(folder, "odd.csv")
            with open(path, "w") as file:
                file.write("When,How much,Who\n2026-11-02,-5.00,\"Ada, Ltd\nsecond line\"\n")
            with self.assertRaises(SystemExit):
                reconcile.payments(path, None, OPTIONS)
            read = reconcile.payments(path, "date=When,amount=How much,text=Who", OPTIONS, flip=True)
        self.assertEqual([(line["amount"], line["text"]) for line in read], [(Decimal("5.00"), "Ada, Ltd\nsecond line")])


unittest.main()
