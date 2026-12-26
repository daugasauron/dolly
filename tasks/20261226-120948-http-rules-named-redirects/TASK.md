# A page with network rules can follow named redirects

- STATUS: OPEN
- PRIORITY: 100
- TAGS: security,http

Draw me and `/local` fetch models from huggingface.co, which answers 302 to us.aws.cdn.hf.co (HEAD, 26 December 2026). An
image cannot narrow its network to these two: with any `HTTP` row the broker fetches with `redirect: "error"`
(page/http-policy.mjs has no `followRedirects` in a rule, host/http/broker.mjs line 307), and the browser does not tell where a
refused redirect led, so the program cannot ask the second address itself. The address is signed and expires, so it cannot be
pinned either. Today both run under the open policy of the public site.

Wanted: a rule may name the origins its redirect may end at. The browser follows by itself, so the page can judge only the final
address, before any byte of the answer goes to Wasm; the request to the second host is sent by then, and so are hops between.
What a compromised guest could send that way: only what the first, named host puts into its redirect. That is a decision about
the boundary, not part of a demo: not made here.

After the release; it changes the browser boundary (page/http-policy.mjs).
