---
name: reconcile
description: Compare two lists of payments (a bank statement and a ledger, CSV or .xlsx) - what matches, what is in one alone, what a person must decide - as a workbook. Read it before any reconciliation or matching of amounts.
---

    python3 ~/.pi/agent/skills/reconcile/reconcile.py bank.csv ledger.xlsx result.xlsx --days 3

- It finds the columns by their headings (date, amount or debit and credit, text); where it cannot, name them:
  `--first date=Booked,amount=Value,text=Details --second ...`. Look at the first lines of both files before you run it.
- `1,234` or `04/05/2026` can be read two ways. It stops and says so: ask the person, then give `--decimal ,` or `--date-format %d/%m/%Y`.
- It pairs two rows only if the amount is the same to the cent, the dates lie within `--days`, and no other row fits as well. A
  shared reference (an invoice's number) decides between several. The sheet Matched says by what: look over those
  matched by amount and date alone, whose texts may name different invoices. The rest goes to the sheet Decide with its candidates: go through
  them with the person, never choose yourself.
- One side may write payments with the opposite sign: `--flip` turns the second file's.
- It prints the sums, and that every row of both files is on exactly one sheet. Repeat those numbers, not your own.
- Then `open_program` gridcraft with result.xlsx, and offer it as a download.
- The person's own workbook you open only as a copy (`cp budget.xlsx budget-copy.xlsx`): GridCraft can drop sheet protection and
  names when it saves.
