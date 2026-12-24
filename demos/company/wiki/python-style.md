# Python style

- PEP 8, four spaces, lines of at most 120 characters.
- Money is integer cents, never a float. Round with the service's `round_half_up`, never
  `round()`, which rounds halves to even.
- A business rule's values (rates, thresholds, codes) are constants at the top of their module,
  in UPPER_CASE.
- Type hints on public functions; a one-line docstring on each public function and class.
- An error the client causes raises the module's own error class (`PricingError` in
  orders-service); the API answers it with 400 and its message.
- The standard library first: no new dependency without a task for it.
