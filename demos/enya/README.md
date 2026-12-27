# enya

cher's launcher, the leader's Space: a whitney window in Mojo ([`enya.mojo`](enya.mojo)), centred over the screen
without a frame (`popup enya`), and gone once it has opened something or loses the focus. What it finds
as a name is typed ([`finder.mojo`](finder.mojo)):

- the open windows, from cher's state file: Enter goes there;
- the applications that are here, desktop entries of `/usr/share/applications`: Enter opens one;
- what `amy list` has and is not here, with its size where `cher-apps` knows it: Enter fetches it, its line
  showing how far amy is, and opens it. Control+x, or the word `stop` in the line, ends it: a package is then whole or
  not there. One install is fetched at a time; another says what it waits for.
- what `cher-apps` knows and the site does not offer, said so.

With nothing typed, Left and Right, or a tap, show the programs, the tools, the languages or the libraries instead, by the
guide's groups; the line under the list says how the one chosen is used.
The terminal that opens for a package without a window says it too, and has the example in its history: the up arrow, then Enter.

Several words find what all of them describe (`image editor`), also by words that are not shown
(`/usr/share/amy/guide`, the package `amy-guide`), unless the line begins with a command that is here, which then runs.
A name typed nearly right finds what it is near.

How a package's program is opened comes from `cher-apps`'s list, its name and picture from
`amy-categories`; an image without them has enya without sizes and pictures. enya itself installs nothing:
[`start`](start) runs `amy`, so an install goes on when enya closes, and a program that ends at once with an
error has a terminal that shows what it said.

- `enya`: the launcher.
- `amy-guide`: what the packages are for and how each is used, by groups

Tests: [`test/face.mojo`](test/face.mojo), natively, what is found and how it looks, as pictures;
[`test/enya-browser.mjs`](test/enya-browser.mjs), in a browser. [`test/words.txt`](test/words.txt) says which program a word
finds first, here and in [the house](../shakira/README.md) alike ([`words.mjs`](test/words.mjs) tells how it is run). [`guide.test.mjs`](guide.test.mjs) holds the guide against the
recipes: a package without a row fails it; [`test/guide-browser.mjs`](test/guide-browser.mjs) runs every example.
[`guide.mjs`](guide.mjs) writes its megabytes.
