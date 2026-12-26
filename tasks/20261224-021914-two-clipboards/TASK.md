# One clipboard has two interfaces, and the older one refuses programs that the newer one serves

- STATUS: CLOSED
- PRIORITY: 180
- TAGS: audit,clipboard,architecture,core,parked

## State
Found by reading, 24 December 2026, at main e65e5edec (code as 069e5a4c0). Not run. Nothing is changed. Still so on round/0.1.12.

## The finding
`host/clipboard/kernel.c` offers the same 256 KiB of text twice:
- a lease: `dolly_clipboard_acquire`, `write`, `read`, `release`, four operations in the contract, for the foreground's descendants, one at a
  time, four deep (`:20-135`); others get EPERM or EBUSY;
- a file, `/dev/clip`, "any process reads or writes" (`:142` on), with no lease.

The lease protects nothing, since the file gives everyone what it guards. Its one effect of its own is `publish_holder` (`:38`): the page
then sends Ctrl+V as a chord after it has put the text there.

Who uses which: the lease by `clip` (`Dollyfile-clip:34`), Blender, Craft's arboard, cyndi, Godot, GTK 3, GTK 4, Qt, x11-clipboard; the file
by tina, whitney, Ladybird, GPUI, adele, the Mojo terminal. What it costs:
- `clip` fails where another program holds the lease; recorded for the desktop in task 20261209-172655 ("`clip` busy on the desktop",
  closed as not relevant), and so under cher, which holds it (`demos/cher/held.mojo`), unless `clip` is its descendant.
- Each lease user decides alone what a refused lease means: Blender, Godot and GTK keep a private clipboard and say nothing.
- Programs that hold only the lease API must be changed again to run in a window.
A third copy of the calls: `whitney_clip_read` and `write` (`demos/whitney/abi.mojo:95-125`) repeat `tina_clip_read` and `write`
(`demos/tina/tina.c:80-100`), whose header whitney.h includes.

## Ways to reconcile
1. Recommended, in two steps. Now, outside the core: ports read and write `/dev/clip`; the lease is taken only by who wants the paste chord, and
   its failure no longer loses the clipboard. `clip` becomes a write to `/dev/clip` in the next round (it is a core recipe).
2. In a later contract change: ACQUIRE and RELEASE stay as "who gets the paste chord", or become a flag of the input lease, which the same
   program always holds; WRITE (209) and READ (210) go, and with them half of client.c. Kernel and seed.

## Done when
`git grep -E 'dolly_clipboard_(read|write)' -- demos programs 'Dollyfile*'` finds nothing, and `echo x | clip` works in a terminal under cher.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
