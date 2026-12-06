# Testing

- Every change comes with tests: the ordinary case, the edges (limits, rounding) and the
  errors.
- Our services test with the standard library's `unittest`: `tests/test_<module>.py`, one
  `TestCase` per unit, each test named for the behaviour it checks:
  `test_shipping_is_free_from_fifty_euros`.
- Run them all from the repository's root; all pass before a push:

      python -m unittest discover -s tests -v

- Write amounts in cents with an underscore: `12_00` is 12.00.
