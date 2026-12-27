# Two of fifteen starts took 3.9 and 7.5 seconds; the cause is open

- STATUS: CLOSED
- PRIORITY: 90
- TAGS: startup,site,parked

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

### A second demo, 25 December: the snow globe

**What was to be done:** the snow globe shows something within two seconds. **What stopped it:** some starts take 3 to 10 s, and
nothing the program does can shorten them.

**Measured** (25 December, 03:31, `scratch-03/st6.log`; Chrome, empty profile, 1600x900, real card, load 17 to 22), eight starts:

| | last of the page's requests ended | first picture |
|---|---|---|
| first start | 5.7 s | 9.1 s |
| second | 2.0 s | 3.3 s |
| the other six | 0.25 to 0.38 s | 1.5 to 2.1 s |

Times from the navigation, by screenshots, each up to half a second late. In both slow ones the slowest single request was again `IosevkaTerm-SemiBold-page.woff`.
Against that being the only cause: in another eight (03:41, `st7.log`) three pictures came after 3.9 to 4.9 s though the requests
had ended by 0.51 s. There the time goes between the page and the picture, and I do not know on what.

**What the program can do, and does now:** a still picture before its shaders are compiled. In six pairs in turn (03:49,
`bl10.log`, filmed by the browser) the first full picture came after 0.56 to 0.63 s in five and 1.84 s in one, without it after
0.91 to 1.33 s. That takes away the 0.35 s of compiling, not the seconds above.

**Not known:** whether the font delays the page or both wait for the same thing; a quiet machine was not to be had tonight.

**Learned on the way:** the first FRAME after a window's damage is sent at once (`demos/cher/pace.mojo`), so it does not say that
the picture is on the screen; the second does. Whoever shows a still picture and then blocks the card must wait for the second.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
