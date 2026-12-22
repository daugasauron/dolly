# Starting an HTTP request stops every program while the page is busy

- STATUS: OPEN
- PRIORITY: 90
- TAGS: http,kernel,performance,0.1.12

`env.dolly_http_dispatch` is synchronous: the Worker that runs the kernel posts the request to the page and waits for
its verdict (`createHttpAdmission`, host/http/broker.mjs). Until the page's thread answers, no program's system call is
served, whichever program asked. A cancellation takes the same way.

Measured by Pi GPUI's agent on 22 December: in one traced run of its window test a frame took 282 ms, 278 of them
waiting for the kernel, whose thread was in `dolly_http_dispatch` while the page copied pixels for the test. Two more
frames, of 316 and 358 ms, look the same and were not traced. The busy page was the test's own doing; how often a
user's page is busy for so long at the start of a request is not measured, and is the first thing to find out.

A way: the request is posted and the call returns at once, and the page's refusal reaches the program through the
mailbox's FAILED state, which a transfer already has. The policy stays the page's, before any fetch. To settle first:
the errors that the call returns now (-EBUSY makes `http_start` try the next slot), and a request's body, which the
Worker must still copy out before it returns. This changes the kernel, so it goes with the next core batch
(20261222-001023's), never alone.

Done when a page kept busy for 300 ms delays only the program that made the request, by a test that fails today.
