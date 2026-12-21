# slopshare.dev launches straight into cher, Ladybird showing what Dolly is, on phone and PC

- STATUS: OPEN
- PRIORITY: 900
- TAGS: site,cher,ladybird,design,owner

## The owner (21 December 2026, about 18:45)

"I'm kind of thinking I want to reword the website completely to have more impact. Would be bool if
slopshare.dev launched directly into the cher environment with ladybird in a window that shows a
demo of what dolly actually is and how it works. Ideally it can be launched both on phone and PC.
I'm thinking it might be worth it to add a "href" as a separate host module that will open a link
from within dolly in a new tab. Have fable scetch this out thoroughly, I want it to be impressive
and showcase the system live at launch instead of the frontpage being a static html page. It's
important that its small in size so it launches quickly and it should work on phone and PC."

## Plan

1. A Fable sketch (SKETCH.md beside this file): what the front page loads and in what order, the
   bytes before the first frame on a phone and a PC (measured from the catalog), cher and Ladybird
   on whitney as they are, the demo document Ladybird shows, phone and PC input, and href.
2. href and AGENTS.md's hard constraint ("No value of the userspace reaches a browser sink that
   loads or runs code, markup or a URL"): the sketch designs it within the rule (the page owns the
   links; Dolly names one) or states the exact change the rule would need, for the owner.
3. The owner reads the sketch; then implementation tasks. Not for 0.1.11 (its candidate is in its
   round); the site's next version.

## The owner (about 18:50)

"I want to keep the demo videos page and the licence/source/tribute list as static HTML I just want
the landing page to be more eye catching."

So only the landing page becomes the live launch; the showcase (demo videos) and the licence,
source and tribute lists stay static HTML. Passed to the Fable sketch while it runs.

## The owner (about 19:00): implement it, further

"The result of the fable agent is a good start. I want fable to implement it but take it further.
The key I think is nena/amy, to keep the base image small but able to add stuff depending on what
the user is doing. Don't assume that the user knows anything about dolly. The cool thing here is
that its static files that runs in the phone at good speed, and familiar stuff works (python,
photoshop, word, excel.. whatever). Everything should be SNAPPY. Also, we have a good catalog of
showcases that it can link to."

The Fable agent continues as implementer: worktree work/landing, branch feature/landing from main;
quiet machine (edits only) until round21f and rc0111-chain11 end (about 21:00); no core changes;
tests 10x alone; never DISPLAY :1. Checkpoint: the first version booting from static files in
Chromium and Firefox, PC and phone, with measured bytes and seconds.

## Written, not yet built (21 December, 19:20; feature/landing, work/landing)

The machine is quiet until the release round ends, so this is source only: nothing is built or run.

- `landing` (demos/landing): cher, a bar of tabs and `home`, a screen of tiles in C on tina. A tile
  whose package the session lacks runs `amy install --progress` first (nena enables the modules the
  package needs) and shows the megabytes as they come, then runs its command: the terminal, Python
  and adele as windows of cher's on a workspace of their own; GridCraft, WordCraft, DeckCraft and
  PhotoCraft take the page (their winit platform holds the display's lease) until they quit.
  The base installs core, posix, amy, nena, cher-build, mojo-terminal and landing-home: 4.3 MiB of
  packs by the sketch's count, before home's own.
- What a tile fetches, by its INSTALL rows (round 21's catalog): Python 44.7 MiB (15.4 its own, 29
  the compiler pip builds with), GridCraft 25.7, WordCraft 42.8, DeckCraft 29.0, PhotoCraft 54.5
  (zenity's 3.7 in each), adele 0.2.
- `href@0` (host/href): page-only, a reserved origin of the HTTP broker as build@0's; the embedding
  lists the links (`boot()`'s `links`; the site's are site/links.json, the demo videos added by
  package-domain.mjs where the site has them). The image build ID's inputs are the seed and the
  process contracts (scripts/write-build-id.mjs): a manifest without either leaves it alone; to
  confirm with build:runtime once builds may run.
- whitney: its regular face falls back to the terminal's Iosevka Term (0.95 MiB, in every session
  with a display); the other faces were already read only when a glyph asked. The Nerd Font package
  (19.1 MiB) is no longer needed to start a whitney program.
- cher: `windows full` in its keys file opens each window as the screen under the bar, as a narrow
  screen already does.

Known before the first run: a Craft app on a phone has no way to quit (its close is Ctrl+Alt+W or
its menu); Ladybird's chrome names the Nerd Font for its icons; the site's root is still the menu
(the landing is /landing/).

## Read before the first run (21 December, 19:55; still unbuilt)

Found by reading the kernel and cher while the machine is quiet; each changes the first version:

- A lease passes only to a living descendant of its holder (host/display/kernel.c, host/input/kernel.c;
  a child whose shell ended has no parent). An application that draws the page itself must therefore
  descend from cher: `cher COMMAND` starts its command as its own child (text.c's manager_start), and
  the landing's ENTRY is `cher tabs & home`, with no shell or init script before it.
- touch@0's lease does not nest as the display's and input's do: while cher holds it, an
  application over cher gets no finger. A gap of the core's contract, written here and not
  changed. The landing's cher takes no fingers (`fingers off` in its keys): a finger is then input@0's
  pointer (a tap a click) for home and for the application alike. cher's finger panel is not there
  on the landing's phone; the bar's tabs, the tiles and the browser's Back are.
- cher on the GPU presents on gpu@0's one canvas, which a Craft app also presents on: the landing's
  cher draws on the CPU (~/.config/tina/device), through the display, whose lease the kernel covers.
  The start then waits for no adapter either.
- A Craft app had no way to quit on a phone: its winit platform now takes the browser's Back as its
  close (Ctrl+Alt+W's other spelling). The four apps and zenity rebuild for it (about 30 minutes
  each); until they do, the phone's GridCraft closes only by its menu.
- A covered cher that has something to show polls every millisecond (pace.mojo's flying present,
  never shown): home draws nothing while an application has the page, but the bar's clock does once
  a minute. To measure; the fix is cher's (the display's EAGAIN told apart from a busy frame).
- Ladybird's chrome and adele draw the Nerd Font's icons where the image has them, plain characters
  else; the landing has a Browser tile at a page about the system (demos/landing/tour.html).
- The domain's packaging (scripts/package-domain.mjs) makes the landing slopshare.dev's front page,
  with a line of ordinary links under it (videos, images, licences, changelog, the tribute), and
  moves the menu to images/. A checkout's root stays the menu: builds and tests load it.
