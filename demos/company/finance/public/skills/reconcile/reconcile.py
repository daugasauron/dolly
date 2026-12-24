"""Compares two lists of payments and writes a workbook: Matched, Decide, and what is in one list alone.

    python3 reconcile.py FIRST SECOND RESULT.xlsx [--days N] [--flip] [--decimal . or ,] [--date-format F]
                         [--first date=H,amount=H,text=H] [--second ...]

Two rows are a pair only if their amounts are the same to the cent, their dates lie within N days and neither
fits another row as well; a reference in both texts (a word with four digits or more) decides between several.
Rows that fit several are listed under Decide with their candidates: a person chooses, not this program.
"""
import argparse
import csv
import io
import re
import sys
from datetime import date, datetime
from decimal import Decimal, InvalidOperation

HEADINGS = {"date": ("date", "booked", "booking date", "posting date", "transaction date", "value date"),
            "amount": ("amount", "value", "sum", "total"), "debit": ("debit", "paid out", "money out", "withdrawal"),
            "credit": ("credit", "paid in", "money in", "deposit"),
            "text": ("text", "description", "details", "reference", "memo", "payee", "narrative")}


def stop(why):
    sys.exit(f"reconcile: {why}")


def table(path):
    """Every row of a CSV file or of a workbook's first sheet, with its number in the file."""
    if path.lower().endswith((".xlsx", ".xlsm")):
        from openpyxl import load_workbook
        book = load_workbook(path, read_only=True, data_only=True)
        rows = [list(row) for row in book.worksheets[0].iter_rows(values_only=True)]
    else:
        with open(path, "rb") as file:
            raw = file.read()
        try:
            text = raw.decode("utf-8-sig")
        except UnicodeDecodeError:
            text = raw.decode("cp1252")
        first = text.split("\n", 1)[0]
        separator = max(";\t,", key=first.count)
        rows = list(csv.reader(io.StringIO(text, newline=""), delimiter=separator))
    return [(number, row) for number, row in enumerate(rows, 1) if any(cell not in (None, "") for cell in row)]


def columns(path, headings, named):
    """Which column is which: as named, else by its heading."""
    clean = [str(heading or "").strip().lower() for heading in headings]
    found = {}
    for part in filter(None, (named or "").split(",")):
        what, _, heading = part.partition("=")
        if what not in HEADINGS or heading.strip().lower() not in clean:
            stop(f"{path} has no column {heading!r} for {what}; its headings: {', '.join(map(str, headings))}")
        found[what] = clean.index(heading.strip().lower())
    for what, names in HEADINGS.items():
        at = [clean.index(name) for name in names if name in clean]
        if at and what not in found and not (what in ("debit", "credit") and "amount" in found):
            found[what] = at[0]
    if "date" not in found or not ({"amount"} & found.keys() or {"debit", "credit"} <= found.keys()):
        stop(f"{path}: name its columns, as date=HEADING,amount=HEADING,text=HEADING; its headings: {', '.join(map(str, headings))}")
    return found


def amount(value, decimal, where):
    if value in (None, ""):
        return Decimal(0)
    if not isinstance(value, str):
        return Decimal(str(value)).quantize(Decimal("0.01"))
    text = re.sub(r"[\s\u00a0'’]|[A-Z]{3}|[€$£¥]", "", value.strip().replace("\u2212", "-"))
    minus = text.startswith(("-", "(")) or text.endswith("-")
    text = text.strip("+-()")
    marks = re.findall(r"[.,]", text)
    if marks and not decimal:
        last = marks[-1]
        if marks.count(last) == 1 and (len(set(marks)) == 2 or not re.search(r"[.,]\d{3}$", text)):
            decimal = last
        elif marks.count(last) > 1:
            decimal = "," if last == "." else "."
        else:
            stop(f"{where}: {value!r} can be read two ways; say which mark is the decimal one with --decimal")
    if decimal:
        text = text.replace("," if decimal == "." else ".", "").replace(decimal, ".")
    try:
        number = Decimal(text)
    except InvalidOperation:
        stop(f"{where}: {value!r} is not an amount")
    if number != number.quantize(Decimal("0.01")):
        stop(f"{where}: {value!r} has parts of a cent")
    return (-number if minus else number).quantize(Decimal("0.01"))


def day(value, form, where):
    if isinstance(value, datetime):
        return value.date()
    if isinstance(value, date):
        return value
    text = str(value or "").strip()
    if form:
        try:
            return datetime.strptime(text, form).date()
        except ValueError:
            stop(f"{where}: {text!r} is not a date as {form}")
    if re.fullmatch(r"\d{4}-\d\d-\d\d([T ].*)?", text):
        return date.fromisoformat(text[:10])
    stop(f"{where}: {text!r} can be read more than one way; say how dates are written with --date-format, as %d/%m/%Y")


def payments(path, named, options, flip=False):
    rows = table(path)
    if not rows:
        stop(f"{path} is empty")
    (_, headings), found, out = rows[0], None, []
    found = columns(path, headings, named)
    for number, row in rows[1:]:
        where = f"{path}, row {number}"
        cell = lambda what: row[found[what]] if what in found and found[what] < len(row) else None
        value = amount(cell("amount"), options.decimal, where) if "amount" in found else \
            amount(cell("credit"), options.decimal, where) - abs(amount(cell("debit"), options.decimal, where))
        text = str(cell("text") or "")
        out.append({"row": number, "date": day(cell("date"), options.date_format, where), "amount": -value if flip else value, "text": text,
                    "references": {word.lower() for word in re.findall(r"[\w-]+", text) if len(re.findall(r"\d", word)) >= 4}})
    return out


def match(first, second, days):
    """Pairs, and for each row left with a fitting one the rows that fit it."""
    fits = lambda a, b: a["amount"] == b["amount"] and abs((a["date"] - b["date"]).days) <= days
    pairs, left, right = [], list(first), list(second)
    for by, close in (("reference", lambda a, b: fits(a, b) and a["references"] & b["references"]), ("amount and date", fits)):
        # Again until nothing changes: a pair taken away can leave another alone with its own.
        while True:
            of = {id(a): [b for b in right if close(a, b)] for a in left}
            back = {id(b): [a for a in left if close(a, b)] for b in right}
            new = [(a, of[id(a)][0], by) for a in left if len(of[id(a)]) == 1 and len(back[id(of[id(a)][0])]) == 1]
            if not new:
                break
            pairs += new
            taken = {id(row) for a, b, _ in new for row in (a, b)}
            left, right = [a for a in left if id(a) not in taken], [b for b in right if id(b) not in taken]
    decide = [(a, [b for b in right if fits(a, b)]) for a in left]
    decide = [(a, candidates) for a, candidates in decide if candidates]
    open_first = {id(a) for a, _ in decide}
    open_second = {id(b) for _, candidates in decide for b in candidates}
    return pairs, decide, [a for a in left if id(a) not in open_first], [b for b in right if id(b) not in open_second], [b for b in right if id(b) in open_second]


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    for name in ("first_file", "second_file", "result"):
        parser.add_argument(name)
    parser.add_argument("--days", type=int, default=3)
    parser.add_argument("--flip", action="store_true")
    parser.add_argument("--decimal", choices=(".", ","))
    parser.add_argument("--date-format")
    parser.add_argument("--first")
    parser.add_argument("--second")
    options = parser.parse_args()
    first = payments(options.first_file, options.first, options)
    second = payments(options.second_file, options.second, options, options.flip)
    pairs, decide, only_first, only_second, open_second = match(first, second, options.days)
    total = lambda rows: sum((row["amount"] for row in rows), Decimal(0))
    names = options.first_file.rsplit("/", 1)[-1], options.second_file.rsplit("/", 1)[-1]
    summary = [("", *names), ("Rows", len(first), len(second)), ("Sum", total(first), total(second)), ("Matched", len(pairs), len(pairs)),
               ("Matched, sum", total([a for a, _, _ in pairs]), total([b for _, b, _ in pairs])), ("To decide", len(decide), len(open_second)),
               ("To decide, sum", total([a for a, _ in decide]), total(open_second)), ("In this list alone", len(only_first), len(only_second)),
               ("In this list alone, sum", total(only_first), total(only_second)), ("Difference of the sums", total(first) - total(second), "")]
    assert len(pairs) + len(decide) + len(only_first) == len(first) and len(pairs) + len(open_second) + len(only_second) == len(second)

    from openpyxl import Workbook
    from openpyxl.styles import Font
    book = Workbook()

    def sheet(title, rows, widths):
        page = book.create_sheet(title)
        for row in rows:
            page.append([float(cell) if isinstance(cell, Decimal) else cell for cell in row])
            for cell, value in zip(page[page.max_row], row):
                if isinstance(value, Decimal):
                    cell.number_format = "#,##0.00"
                elif isinstance(value, str):
                    cell.data_type = "s"  # a text that begins with = is a text
        for cell in page[1]:
            cell.font = Font(bold=True)
        page.freeze_panes = "A2"
        for letter, width in zip("ABCDEFGHI", widths):
            page.column_dimensions[letter].width = width

    flat = lambda row: (row["row"], row["date"], row["amount"], row["text"])
    heads = ("Row", "Date", "Amount", "Text")
    book.remove(book.active)
    sheet("Summary", summary, (26, 22, 22))
    sheet("Decide", [("In", *heads)] + [line for a, candidates in decide for line in
                                       ([(names[0], *flat(a))] + [("   fits " + names[1], *flat(b)) for b in candidates])], (28, 6, 12, 14, 50))
    sheet(f"Only {names[0]}"[:31], [heads] + [flat(row) for row in only_first], (6, 12, 14, 60))
    sheet((f"Only {names[1]}" if names[0] != names[1] else "Only the second")[:31], [heads] + [flat(row) for row in only_second], (6, 12, 14, 60))
    sheet("Matched", [heads + tuple(f"{head} " for head in heads) + ("Matched by",)] + [(*flat(a), *flat(b), by) for a, b, by in pairs], (6, 12, 14, 40, 6, 12, 14, 40, 18))
    book.save(options.result)
    for line in summary:
        print(f"{line[0]:26}{line[1]!s:>20}{line[2]!s:>20}")
    print("Every row of both files is on exactly one of Matched, Decide and Only.")


if __name__ == "__main__":
    main()
