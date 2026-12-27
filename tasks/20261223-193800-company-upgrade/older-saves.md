# Proposal for the version after 0.1.12: the page finds every older save

Not built. In 0.1.12 the company guide's page offers the files of one older save: the last one, whose name it keeps in
`localStorage`. A second save of an older version, or any save once that name has been overwritten or cleared, is still in the browser, but
nothing on the page says so.

- **Where**: `host/snapshot/session-store.mjs`, beside `loadOtherVersionsSession`, which already walks the stores of other versions:
  `listOtherVersionsSessions()`, giving each save's name, version, time and size without its bytes. About ten lines.
- **Who uses it**: the guide's `main.mjs` (after a fresh start, "Older work is here" with a link for each save, `?recover=NAME`), and the
  site's `/sessions`, which lists only its own version's.
- **What it rebuilds**: no image. It is a page file of the runtime package.
- **Open**: `?recover=NAME` takes the newest save of that name among all versions. Two versions with a save of the same name need the
  version in the address too.
- **Not proposed**: copying without a click. Where the files go (`/workspace/recovered-NAME`) is not where they were, so the person should know.
- **Test**: `demos/company/test/saves-browser.mjs` fakes one older version's store; a second one with another name covers the list.
