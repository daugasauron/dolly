# A sandbox in your product

For people who put a sandbox into a product of their own: what is allowed out and who decides it, where a key may
stand, what is kept, and how you update.

## The first five minutes

You need [Node](https://nodejs.org) 22 or later and Chrome. This makes a sandbox with a coding agent, builds it, and
opens it once to see that it starts. The address is a stand-in for your model's, which speaks OpenAI's chat completions:

```sh
npx -y @daugasauron/dolly-build init assistant git --model our-model@https://llm.example.com/v1
cd assistant
npm run build
npm run check
```

`site/` is now the whole sandbox, as plain files. Four things to know before you go on:

- **Everything in `site/` is public** to whoever can open the page. Never put a key there.
- **The sandbox can ask only the addresses in `Dollyfile-assistant`**, here your model's. The page enforces that,
  outside the sandbox. What a request may do at such an address, your server decides.
- **It keeps nothing after a reload**, unless you turn saving on.
- **Your page needs two headers** to show it in a frame (below). If your page cannot send them, open the sandbox by a link.

What the agent is for, its files, its skills and its tools: [the README's example](https://github.com/daugasauron/dolly#a-complete-example).

## Put it into your page

The build writes `site/`: plain files, no server of ours. Serve it under your product's own address, such as
`/assistant/`, and show it in a frame:

```html
<iframe src="/assistant/" style="border:0;width:100%;height:600px"></iframe>
```

The page around it, and the sandbox's, must both come with these two headers. Without them it says
`cross-origin isolation is required`, and does not start:

```
Cross-Origin-Opener-Policy: same-origin
Cross-Origin-Embedder-Policy: require-corp
```

With the second one, your page loads pictures, scripts and frames of other addresses only if those allow it
(`Cross-Origin-Resource-Policy`, or CORS). Try it on your page first. If that is not possible, open the sandbox
by a link, in a tab of its own: then only its own files need the headers.

From another address than your page's, the frame needs `allow="cross-origin-isolated"`, and the sandbox's files
`Cross-Origin-Resource-Policy: cross-origin`. That started in Chrome and WebKit, not in Firefox.

To start it in an element of your page, without a frame, see [Embedding](embedding.md).

## What is allowed out, and who decides

| Who | Decides | Where |
| --- | --- | --- |
| You, when you build | Which addresses the sandbox may ask, with which methods and key headers | `HTTP` rows of the recipe |
| Your gateway or API | What a request may do there: whose account, which records, how often | your server |
| The person | Which files go in, and which come out | a click each time |
| The agent | Nothing of this. Instructions and skills are advice to it | |

- The page checks every request, outside the sandbox. Nothing the agent runs can change the rows.
- Whoever can change the files of `site/` on your server can change the rows. Guard them as you do your product's.
- With no `HTTP` row, no request leaves the sandbox. `npm run build` prints the requests a sandbox may make: read that list.
- Allow your own gateway, not a model provider's address. The sandbox can send what it knows to any address on the
  list, under anyone's key.
- Decide on your server what a request may do. The agent can send any request the rows admit, also one your page
  never would, and a document it reads can talk it into that.

## Where a key may stand

| | |
| --- | --- |
| In your gateway or API | Yes. It adds the key to a request after the request has left the browser |
| Typed into the page by the person (`/login`) | For a key of their own. The agent and all it runs can read it, and a save keeps it |
| A short-lived token of the signed-in person | Like a typed key: give it only the rights the agent may use |
| In the recipe, or anywhere under `public/` | Never. Everyone who opens the page can read it. The build stops at a key it recognizes, but does not know every kind |

Requests carry no cookies, so a sign-in of your product does not reach your API by itself. The
[company guide](company.md) has a gateway that signs people in and holds the keys, with its code.

## What stays after a reload

Nothing, unless you say so: each load is a fresh start with the files of `public/`.

- `REQUIRES HOST snapshot@0` in the recipe gives the page a line with Save. It says what a save holds, and
  saves by itself if the person wants that; the plain address opens the last save (the README's "Keep the work"). Your
  own page can save with `await window.dolly.saveSession("work")`; `?session=work` opens that save.
- A save is in that browser, on that computer, not encrypted, until the site's data is cleared. You get no copy.
  Pages at the same address share their saves.
- A save has all files, also what the person typed into `/login`. It has no running programs.
- A saved sandbox opens as it was: later changes to `public/` or the recipe do not reach it. The page says so, and brings
  its files into the new version with one click (`?recover=work`).

What must not be lost belongs on your server, sent there through an `HTTP` row, or downloaded.

## How you update

Your own changes: change the files, `npm run build`, `npm run check`, upload. Saves still open.

A new version of Dolly, with the name of your sandbox for `my-agent`:

```sh
npm install --save-exact @daugasauron/dolly-build@latest
npx dolly-build add my-agent
npm run build
npm run check
```

- Nothing updates by itself: the versions are fixed in `package.json` and the recipe. Keep both in Git, with
  `package-lock.json`. To go back, take the earlier commit and build it.
- Upload the folder with the 16 letters and digits and `image/dist/packs/` first, then the rest, `index.html` last.
  Delete the old folder some days later, for tabs that are still open. The cache headers are in
  [Dolly from npm](npm.md#the-site).
- A save opens only in the version of Dolly that made it. After the update the page offers to take its files into a
  fresh start, in `/workspace/recovered-NAME`: `/workspace` and the home folder, not programs installed since.
  The old save is not deleted.
- `init`'s page files are yours, so an update does not change them. To compare, run `init` in an empty folder.

## Before you give it to people

1. `npm run check -- --ask "..."` with your real gateway, and read the answer.
2. Ask the agent to fetch an address that is not on your list. The page shows that it refused.
3. Look through `site/` as a stranger would: everything there is public to whoever can open the page.
4. Open it in the browsers your people use, on their computers. Chrome and Firefox are tested with every version;
   Safari and phones are not.
