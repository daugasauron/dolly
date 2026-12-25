# enya

cher's launcher, the leader's Space: a whitney window in Mojo ([`enya.mojo`](enya.mojo)), centred over the screen
without a frame (`popup enya`), and gone once it has opened something or loses the focus. What it finds
as a name is typed ([`finder.mojo`](finder.mojo)):

- the open windows, from cher's state file: Enter goes there;
- the applications that are here, desktop entries of `/usr/share/applications`: Enter opens one;
- what `amy list` has and is not here, with its size where `cher-apps` knows it: Enter fetches it, its line
  showing how far amy is, and opens it.

How a package's program is opened comes from `cher-apps`'s list, its name and picture from
`amy-categories`; an image without them has enya without sizes and pictures. enya itself installs nothing:
[`start`](start) runs `amy`, so an install goes on when enya closes, and a program that ends at once with an
error has a terminal that shows what it said.

- `enya`: the launcher.

Tests: [`test/face.mojo`](test/face.mojo), natively, what is found and how it looks, as pictures;
[`test/enya-browser.mjs`](test/enya-browser.mjs), in a browser.
