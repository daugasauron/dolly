# Links in Pi GPUI open in a new browser tab, and the agent knows how to write them

- STATUS: OPEN
- PRIORITY: 330
- TAGS: release,workspace,pi,href

## The owner's words, 26 December 2026, about 09:16

> One more thing, I want links from pi GPUI in the workspace to work using the new host module so they open in a new tab. The agent should know how to write links in the output such that they are clickable and works.

## State, 26 December 2026

Today a link in Pi GPUI opens in Ladybird if that is installed, else it is copied. `href@0` opens only links the page listed by name: no byte of the guest reaches the URL (AGENTS.md: no value of the userspace reaches a sink that loads a URL). An agent's links are the guest's own words, so the owner's wish needs an exception, as narrow as this:

- A program sends an address (`POST https://href.dolly.invalid/`, the address as the body). The page parses it: http or https, no name or password in it, at most 2,048 bytes, not this computer (`localhost`, loopback: to a program that is Dolly itself) and not the page's own origin.
- The page shows its own note with the site's name and the whole address. Only the person's click on that note opens it, in a new tab, `noopener noreferrer`. It answers only to a press that began half a second after the last one, so a key or click meant for the program opens nothing; a new offer replaces the old and waits again.
- Only a page that says so gives this (an option of the embedding); the site does, for images that declare `href@0`.

So it is two clicks: the link, then the page's note. A single click would let any program open any address, with whatever it wrote into it, whenever the person clicks anywhere.

Around it:

- `href URL` is a program any image can install; `href NAME` stays.
- Pi GPUI asks `href` first, then Ladybird, then copies. A `localhost` link goes to Ladybird.
- Pi's instructions say how to write a link: `[text](https://...)` for the web, `[name](/workspace/file)` for a file, and that a server started in Dolly is seen in Dolly only.
- AGENTS.md, docs/browser-boundary.md and docs/embedding.md say the exception.

## 26 December, 09:35: written and tested against a hostile program

Branch `fix/links-outside`, f184d2958, on the release's f5c61a80b. Source tests: 574 of 574. `test/perimeter-browser.mjs` passes in Chrome and Firefox: a hostile program's wrong addresses get no note, an Enter or click too early opens nothing. That run used the branch's page and host files on the images of 549cc7cd7. Not built yet: `href`, Pi GPUI and the workspace with it; the try below follows the catalog.

## Done when

In the workspace on the landing page, in Chrome and Firefox and by finger: an agent's answer with a web link and a file link; the first opens in a new tab after the note, the second in a file tab. The perimeter test sends wrong addresses and gets no note.

The owner's whole message and the plan: 20261226-091200-owner-comments-release.

15:40, tried by the coordinator on the release's own images (cher, 1280x900, a scripted model): the agent is told how to write links,
and links in its answer are underlined. In cher the click failed ("No browser is installed here"): cher declares `href@0`, but the
program `href` came only with the landing page's desktop and the workspace. With `href` installed: Chrome and Firefox show the page's
note with the whole address, its click opens the new tab, and a file link opens the file beside the chat. One run each.

Mend on `fix/links-outside`: the package pi-gpui installs href. It rebuilds pi-gpui, workspace-session and workspace. New test
`demos/workspace/test/links-browser.mjs` clicks both kinds of link, on a PC and by finger at phone size; the earlier tests never clicked one.
A bare address without Markdown (https://...) is not a link in Pi GPUI; the agent's instructions ask for Markdown links.

15:49: be16ff015 on fix/links-outside handed to the release: source tests 574 of 574; the new link test passed once each in Chrome and Firefox, by mouse and by finger, on the workspace image that already had href. Still to do on the new images: the same test three times, pi-gpui-browser.mjs, and cher by hand.

16:26, agent R4 on the rebuilt workspace, href from its own package: links-browser.mjs passed three times of three, each in Chrome and Firefox, by mouse and by finger. Left: pi-gpui-browser.mjs on the new pi-gpui, and cher by hand.
