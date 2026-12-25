# The company gateway's test of a body without a length failed once

- STATUS: OPEN
- PRIORITY: 130
- TAGS: tests,guide

## State

Found while the demos of the next version were made, on or after 24 December 2026.

## The finding

**Seen:** 26 December, on `next/tina-page` beside seven other test files on a full PC: "a body whose length is not said is refused, and
none is taken for the next request" (`test/company-guide.test.mjs`) was red once, then green 4 of 4 alone. The message was not kept.

**Not known:** the cause. One to check first: the gateway answers 400 to a chunked body and closes while bytes it has not read are still
in the socket. The system then sends a reset, and the client can lose the answer that was already written. If so it is a fault of the
gateway in the guide, not only of the test: a program would see a broken connection in place of the reason.

**Done when:** the cause is shown by a run that makes it happen on purpose, the mend is where the cause is, and the test is green
100 times running beside a full PC's load.
