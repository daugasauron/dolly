# Two of fifteen starts took 3.9 and 7.5 seconds; the cause is open

- STATUS: OPEN
- PRIORITY: 90
- TAGS: startup,site

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**What was to be done, and what stopped it.** A demo should show something within two seconds of being opened. Mostly it does; now and then it takes several, and nobody can say why from the program's side.

**Measured** (24 December, 14:06, Chrome, empty profile each time, page from this PC's own disk, nice 5, load 23 to 25, card alone; five starts each of shatter, marbles and pour; `scratch-08/log/starts.log`)

| | Page's own script done | First frame |
|---|---|---|
| thirteen starts | 0.5 to 1.1 s | 0.8 to 2.0 s |
| pour, third | 3.33 s | 3.89 s |
| marbles, fourth | 7.18 s | 7.52 s |

In both slow ones a single request was slow as well: `IosevkaTerm-SemiBold-page.woff`, 2.84 s and 6.61 s, otherwise 0.1 to 0.5 s. From the script's end to the first frame it took 0.3 to 0.6 s, as in the quick ones. So the time is lost before the program runs.

**Not known.** Whether the page waits for the font or whether both wait for the same thing. The source speaks against the first: `site/route.css` says `font-display: swap`, and no script at edf841846 asks for `document.fonts.load` or `ready`. A busy machine, or the checkout's server, could hold up both (guess). Two cases are few.

**Where.** `site/route.css`, line 3; the page's start in `site/`; `scripts/serve-checkout.mjs`.

**What it would unlock.** Every demo's first two seconds.

**Ways to do it.** First find out: fifty starts on a quiet machine, then the same with the font's request blocked. If the slow ones go away without the font, it can be preloaded or asked for later. If not, look at the server's log beside the browser's.

**How to know it's done.** Fifty starts in a row, none over two seconds on a quiet machine, or the cause named.
