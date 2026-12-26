# Nothing tells a newcomer how to build an image of their own without the coding agent, though it takes one minute

- STATUS: CLOSED
- PRIORITY: 200
- TAGS: audit,npm,docs,dollyfile,parked

## State

Found by following docs/npm.md, docs/dollyfile.md and the packages' own READMEs in an empty folder, 24 December 2026, at main 069e5a4c0, with the 0.1.11 packages and Chrome. Nothing is changed. Of round/0.1.12 (edf841846) only the text was read: it drops the pointer to a section that does not exist and describes a site's folders, but still gives no such way.

## The finding

docs/npm.md promises "an image of your own" and `init` gives one with Pi in it. For a small sandbox from a Dollyfile, without Pi, one meets these in turn:

1. docs/dollyfile.md's example has `FROM /Dollyfile-system-build <sha256>`. Copied as it is: `invalid FROM`. No document says where the number comes from. With a number: `no installed package holds /Dollyfile-system-build at that pin`; that image is not published on npm, so the example cannot work there at all.
2. The README of `dolly-image-default` gives the right row and points to "A recipe on an image" in dolly-build's README. There is no such section (scripts/package-npm.mjs:178; gone on the round).
3. With that row the build stops at `public/index.html: the page of the site (dolly-build init writes one)`. But `init`'s page is Pi's.
4. With docs/embedding.md's page, which is the natural one to take, the build passes and the page stays empty without a word: it imports from `./node_modules/@daugasauron/...`, and the site has `./dolly/` and `./image/`.
5. The build says `/bin/amy uses packages@0: add REQUIRES HOST packages@0`, for a program the person did not choose.

The way that works, tried: a recipe of 6 lines with any 64 digits as the pin; `npx dolly-build add hello`, which writes the true pin and all host rows and installs what is missing; the guide's page with its two imports changed; `npx dolly-build Dollyfile-hello hello`. It built in 8 seconds, the site is 8.3 MB, and it was a terminal 2.2 seconds after opening. `add` is described only as the way to install more tools, so nobody finds this.

## Ways to reconcile

1. (Recommended) A section "An image without Pi" in docs/npm.md with exactly these four things to copy, and the link to it from docs/dollyfile.md and the image packages' READMEs. docs/dollyfile.md's example starts from a published image and says that `add` fills in the pin. Text only, rebuilds nothing.
2. `dolly-build init NAME --bare` (or whatever it is called) writes that recipe and that page. Better to use, one more thing to keep; scripts/dolly-build.mjs and one template page, rebuilds no image. It could follow once the text has shown that people want it.

## Done when

Someone with an empty folder and docs/npm.md alone has a terminal of their own recipe, without Pi, and has typed no number.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
