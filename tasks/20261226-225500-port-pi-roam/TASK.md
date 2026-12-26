# Port Pi Roam, Earendil's agent workspace

- STATUS: OPEN
- PRIORITY: 80
- TAGS: 0.1.12, pi

The owner, 26 December 2026, 22:49: "pi roam is completely wrong... you installed some random extension, I want the pi product GUI
thing they recently released... drop this pi roam extension completely."

What was packaged was `pi-roam` on npm, by w-winter, which hands a session to tmux. The product is Earendil's, public alpha of
21 December 2026: https://earendil.com/posts/pi-roam/. The mistake: two things of one name, and the name on npm was taken without asking
what the owner meant.

Read on the web on 26 December, by a reader of GitHub's pages; to be checked against the files:

- Source: `apps/roam` in github.com/earendil-works/pi (MIT), `@earendil-works/pi-roam` 1.12.0, tag v1.12.0 of 25 December.
- A server on the machine, a forked process for each session, and a web page; the desktop apps show the same page.
- HTTP and WebSockets (`/chord`) on 127.0.0.1:8799; the command speaks to the server over a Unix socket.
- Node 26.15.1 or newer; esbuild, quickjs-wasi, ws, shiki. The browser needs the Navigation API.
- Works without an Earendil account (`pi-roam login --link`), their Radius is optional. Runs on Pi Durable and Chord.

## Open, in this order

1. Does the server start in Janis: Node 26's parts that Janis lacks, `fork`, Unix sockets, HTTP and WebSocket servers, node:sqlite?
2. Where its page is shown. The tab's own browser cannot reach a port inside Dolly. Ladybird can, if it has the Navigation API, WebSockets and
   what else the page uses; `html@0` is the other way.
3. The first step that shows something: the server up in Dolly and its page in Ladybird, with the stand-in model.

Pi in Dolly is 1.10.0; 1.12.0 comes with this. Not for 0.1.11: nothing of it has been tried.
