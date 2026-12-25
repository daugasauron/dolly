# Three Firefox sessions at once never got past loading in 180 s

- STATUS: OPEN
- PRIORITY: 200
- TAGS: firefox,page

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

- STATUS: OPEN
- PRIORITY: 150
- TAGS: page,test,firefox,0.1.12

25 December 2026, R4. `demos/cher/test/cher-gpu-browser.mjs` in the installed Firefox 162.0.1 on the card, three at a time
at nice 10, on round/unlock's images: twelve green (103 to 150 s each), then all three of the fifth round red, "Timeout
180000ms exceeded" while the session opened. Cause not proven. The same test alone: 44 to 74 s, twelve of twelve.

- Started 19:17:50, given up 19:20:27, 19:21:07 and 19:21:31. Load 65 to 71. At 19:21:40 /proc/pressure/io: "some" 38 %,
  50 % and 45 % over 10 s, 60 s and 5 min, "full" 4 to 6 %; memory pressure 1 %. About 8 GB of disk went from 19:09 to
  19:19: about 6 GB of it was a command of mine that wrote its own output file into itself from 19:17 to 19:19.
- A first visit each, on a fresh profile on the disk (the installed Firefox's is made under the checkout's build/).
- Two pages stood after "reusing published imgui-whitney artifact"; the next image is ladybird-whitney, 197 MB, the
  session's largest. The third was slow and not stuck: "saved completed image artifact", a second kernel, "dolly:
  precompiled system restored" at the cut.
- Firefox's console names no error of the page's: only its own (no network for its settings, a missing pixbuf).
- Logs with that console: `work/swarm/scratch-R4/ffgpu/{a,b,c}-tree-cher-cher-gpu-browser-5.log`; the pages:
  `work/swarm/tree-cher/build/evidence/cher-on-the-GPU-firefox-1798194{027054,067199,091315}.png`.

It fits `r5-firefox-first-session-waits-for-the-disk.md` (about 2,240 fsyncs in one first start) and the red run of
sdl-cher there. To prove or rule out: the same three at a time beside steady writing, once with the profile on the disk
and once in memory (/dev/shm), with the page's last line and the write rate.

Done when the cause is shown that way and either mended or the tests' profile no longer waits for the disk.
