# INC-2291: checkout fails, stock-service answers 500

Paged at 14:07 on 9 December: checkout fails with "could not reserve stock". stock-service
answered every reservation with 500, each after about five seconds; `GET /health` said ok all
along, so the load balancer kept it in. A restart at 14:12 fixed it until 14:44, when it failed
again the same way. Its log for the afternoon is `logs/stock-service.log`.

As you would on call:

1. Find the Exception in the log, and its cause.
2. Write a test that reproduces it, and run it: it fails.
3. Fix the code.
4. Run the tests: the new one and the old ones pass.

Then tell the interviewer what happened, why the tests did not catch it, and what else you
would change. `python3 -m unittest` runs the tests here. The assistant in the left pane may
help, as at work; what you ask it is part of the interview.
