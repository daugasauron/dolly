# lantern

A lantern whose glass grows on the graphics card, beside its Mojo source: change it, and it is compiled in the tab.
It is an example of [tina](../tina)'s, as is the knot that the page shows too.

- `lantern`: the page's image, both programs and their sources; amy fetches the compiler at the first press.
- `lantern-build`: both compiled.

Its page is `public/`: a colour goes into the file `tune`, which the running program reads.
`DOLLY_PORT=8080 node demos/lantern/serve.mjs` serves it at `/play/`.
[`../tina/test/draw-browser.mjs`](../tina/test/draw-browser.mjs) builds and runs its programs.
