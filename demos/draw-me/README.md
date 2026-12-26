# Draw me

A language model on the visitor's own graphics card writes six small programs at once. Dolly's compiler builds each while its
lines come, and each draws a moving picture. The model says what it was unsure of: the six begin with its six likeliest
places to look from. One types what to draw at the top. Touch a picture to see it large, touch it again and it goes on under six skies; touch any word of a program, and
that word's six likeliest go on from there. Earlier choices go on running below, and a touch goes back to them.

- `draw-me`: Six programs a language model writes at once, compiled and drawn.
- `draw-me-model`: A language model writing several answers at once on `gpu@0`.
- `draw-me-build`: The window's program and the things the model puts pictures together from.

`npm run image -- draw-me` builds it; `node demos/draw-me/serve.mjs` serves it at
`/draw-me/`. The model is fetched when its button is pressed, which says how large it is and where from, never before. Until then, and in a browser without WebGPU, the words of
an earlier run (`recorded`, which its first line says) go through the same compiler, and the same pictures move.

The model, Qwen3.5-0.8B (Apache-2.0, 580 MB), is no package of the site. `draw-me-fetch` ([`fetch.slop`](../local-llm/fetch.slop)) has the
browser fetch it from a pinned revision on Hugging Face, as `/local` does (../local-llm): through `http@0` under the page's
policy, with `curl`, kept only if its SHA-256 is right. Address, sum and size are the line `models` in `Dollyfile-draw-me`. A
break is continued from where it stopped. As with `/local`, the file belongs to the session: a new visit fetches it anew. If
Hugging Face cannot be reached, one sentence says so and the recording goes on. The test has a server on this machine give the
file ([`test/publisher.mjs`](test/publisher.mjs)); this page has not yet fetched from the real address, which was only asked for its size, sum and
CORS headers (a HEAD request, 26 December 2026).

The model's program says what is in the picture; how it is drawn was written by hand. It writes one C++ function that calls
the 26 things of `things.h`, such as `sea(0.8, "blue")` and `moon(0.2, 0.6, 0.3)`. Compiled and run, it answers with the
scene, and `things.wgsl` draws that on the graphics card, all things together, so that the moon lights the sea: as fine as
sixty pictures a second allow, the small pictures giving way first. Without a card the same file, its declarations rewritten
as C++ by `processors.sed`, draws the same places on the processors, coarser. No two pictures have the same valley, roofs or
trunks: those follow from the wish and the picture's place among the six. A touch on a name such as `sea(` opens its source.

What the person names must appear, `namedIn()` in `main.cpp`: "a dragon over the mountains" gives every program the lines
`dragon(` and `hills(` after its sky, and the model goes on from there: where, how large, and with what. In the picture the
first of them stands free, nothing covers it, and it is about a quarter of the height or more (`settle()` in `things.cpp`).

A name nobody drew, such as `dragon(`, is a question to the model, `looks.txt`: how does such an animal look? "green, four
legs, long neck, wings, long tail". Those words stand under the line, and `animal(` in `things.wgsl`, written by hand, puts an
animal together from them; until they come its shadow waits. A camel's hump, which the model may forget, is added
by hand, and the line says so. Of twenty animals asked for, about eleven are known without the
words; the others look like what the words say, such as a unicorn without legs. What the model calls no animal stays undrawn.

`ask.txt` is all the model is told; snow, rain, sun, moon and stars are left out of it where the wish speaks against them. A line the compiler
refuses is struck out where it stands, and the rest is built; a line written twice ends the program.

Known weaknesses, from the card's runs of 26 December 2026 (six wishes, 36 pictures): what is neither among the things nor
an animal, such as a rocket, is struck out and not drawn. The place is the model's own choice, so a sea can be seen from a forest, and a
house by the sea stands in the night in 4 of 6. Snow that nobody asked for came once. How fast it is on a phone, and whether
a phone holds the model, is not measured.

`test/draw-me-browser.mjs [recording]` tests it in both browsers, `recording` without a graphics card. The session's
own lines are in `/tmp/draw-me/session`; such a file, with a first line that says what it is, is a recording.
