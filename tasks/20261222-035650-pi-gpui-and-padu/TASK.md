# Pi GPUI and Padu, two native interfaces for Pi, on cher and whitney

- STATUS: CLOSED
- PRIORITY: 200
- TAGS: pi,cher,whitney,rust,packages,owner,0.1.11,parked

The owner, 22 December 2026: "I want to add Pi GPUI and Padu pi agent wrappers as amy packages that
works natively on the cher/whitney stack. Start specialized opus5.6 agents for these. I want that
included in the release."

So 0.1.11 waits for them. The candidate of ca6ac9516 (d633db86, https://rc.local:9443) stays
publishable as it is, if the owner prefers to publish it and take these in the next version.

- Pi GPUI: https://github.com/bytesbay/pi-gpui (548588cf, 0.2.38, MIT), Rust on crates.io's gpui
  0.2.2 (blade on Linux); runs the installed `pi --mode rpc`.
- Padu: https://github.com/wisnuwiry/padu (fbe97a38, GPL-3.0, a fork of Waku), Rust on
  bezel-gpui 0.3.21 (wgpu on Linux), 929 locked crates, a daemon and SQLite; its Pi driver runs
  `pi --mode rpc --approve`.

One piece is shared and missing: GPUI's platform and renderer on whitney (its C ABI: window, records,
images, textured triangles, clipboard), no X, no Wayland, no blade or wgpu. It lives in demos/gpui,
made by the Pi GPUI agent on feature/gpui; Padu's adapts it to its gpui version.

## Done when

- `amy install pi-gpui` and `amy install padu` in a session of cher: each opens as a cher window from
  the launcher, the landing's tile and its command, starts Pi, sends a prompt to a (scripted) model,
  streams the answer and a tool call, resizes, takes keys, pointer, scroll and copy and paste, and
  closes without leaving a process.
- Unsupported parts (updates, notifications, the browser) say so instead of failing.
- A test each, 10 times alone in Chrome and Firefox; licences and sources shipped; READMEs.
- The packages in amy's categories, the landing, npm and the domain; a round with them passes.

The same round takes fix/cher-history (Codex, 22 December): cher, phone-shell and the terminal kept
every frame's time and sorted them all each 100 frames, 95 to 144 ms after four hours at 60 a second;
now the last hundred only. The apps here stay open for hours. The task's images rebuild cher's anyway.

Also fix/thread-start-waiter (1297fa161, Codex): each thread left a wait on its parked Worker for ever; Padu
and Pi GPUI start threads all day. The page's code only. In Firefox 155, 80,000 threads start and join in
one process in 12.7 s with it and 43.1 s without (one shared machine: illustrative). Counted on two
parked Workers after 4,000 starts, in both browsers: without it 4,000 waits armed and none settled, with
it all 4,000 settled (~/dev/auto/codex/memory/threads.md).

Pi GPUI, milestone 1 (22 December, 13:32): built natively, its real first screen and a scripted
conversation with pi 1.10 (a prompt, a bash call, a streamed answer with code and a table) drawn
through whitney's own C ABI on its CPU path, with no change to whitney. A transcript's scroll 1.4 to 3 ms
natively. The app type-checks for wasm64; its first build inside Dolly runs. The agent expects most of
a day of iterations after the build links. Picture: work/evidence-pi-gpui-m1.png.

Padu, milestone 1 (22 December): its real first screen natively through whitney's calls (86 MB, 46
threads). Inside Dolly its daemon and Pi driver build (465 s) and hold a scripted conversation with
`pi --mode rpc` in Chrome and Firefox, one run each. Not yet in Dolly: the window, the daemon's socket,
SQLite, the terminal. Risks: threads (a page allows 384) and drawing speed, unmeasured. Left out, Dolly
having no sockets: remote daemons, tunnels, its MCP server. No analytics, no updater. It carries
provider logos (trademarks), upstream's own. The agent expects it good within the day.

Pi GPUI in Dolly (22 December, 14:13): built inside Dolly in 751 s (5.0 GB at most, a 32.4 MB
snapshot), it opens as a window of cher with Pi 1.10 ready, headless Chrome, CPU path. Not tried yet: a
conversation there, the GPU, Firefox, frame times. The third-party crates are now an image of their own,
so a change of the app recompiles three crates. Picture: work/evidence-pi-gpui-in-cher.png.

Codex, on Pi GPUI's image of 5143b6a77 in cher (CPU path, windows at full size, Chromium): 100 scripted
model turns in a row, 808 edits in its message field checked by pixels, the app and Pi ended cleanly, a
staged Git file intact. It predates the restored conversation.

Pi GPUI ff420110c (22 December, built in Dolly in 286 s, 26.6 MB): a tool's row is its name in words and one
telling argument, never JSON; the rest behind its expander. The conversation test on that image, CPU path, one
run each: Chrome passed (median frame 14.9 ms, 95% under 44.6, worst 328, load about 20); Firefox failed at
close and reopen, cause not yet proven. Open: that, 10 of 10 in both, the GPU path, frames with a long conversation.

Padu, milestone 2 (22 December, feature/padu 322d8a363; Chrome, CPU path, single runs seen in pictures): the
app built in Dolly (508 s over its dependencies, peak 7.2 GB, an 86.3 MB snapshot) opens in cher; tour, project,
prompt, tool call, streamed answer, second start and clean closes work. A command typed into its terminal is
not echoed, and its window test has not passed. Likely cause: Rust's `polling` waits with POLLRDNORM alone,
which libc/musl/src/dolly/descriptors.c:229 does not map (confirmed in the source); Padu patches the crate, and
its running build shows whether that was it. libc's own fix waits for the next libc batch: task
libc-poll-rdnorm, on Padu's branch. Memory: Padu 291 MB and its daemon 283 MB by /proc/memory. Not tried: the
GPU path, Firefox's window, copy and paste, `amy install padu`.

Pi GPUI, 16:07: the ten runs on ff420110c's image were stopped after six passes in Chrome and six in Firefox
(CPU path, load 15 to 35; median frame 14 to 24 ms, 95% under 26 to 69), the seventh of each cut short, for a
real fault: the app gave Pi 10 s to answer `pi --version`, and on a loaded machine Pi takes longer, so the message
field never came. The workspace met it twice, Pi GPUI once in Firefox. Fixed in the source (the version read from
Pi's package file, no limit on the start, "Starting pi..." shown meanwhile); the image is building, and the ten
runs start over on it.

Pi GPUI d8615720e (image 09637295): the limit on Pi's start is gone, checked natively with a Pi that takes 13 s,
and one run in each browser passed. The test now waits for the first app's pid to end with status 0 and a second
app with another pid. The first Firefox failure at reopening remains likely the old test's fault, not proven: it
kept no pids. Ten runs in each browser started over on this image.

Padu, 16:25 (its build of 16:17): the whole window test passed once in Chrome and once in Firefox, on the CPU and
on the GPU path: prompt, tool call, copy and paste, its terminal, maximize, a second start, a clean close. The
`polling` patch brought the terminal back, so libc's POLLRDNORM gap is confirmed as its cause. A frame takes 4.8 to
7.3 ms at the median, 12 to 19 at 95%. `amy install padu` works (Chrome, CPU, once). Upstream's own tests, natively:
1,151 pass, 2 fail (settings pages the port hides; a newer Git than this machine's). Open: the final build,
opening it from enya, 10 of 10 on each path, the first start without a key, the GPL's source offer, a phone.

Pi GPUI d8615720e (image 09637295): the conversation test passed 10 of 10 in Chrome and 10 of 10 in Firefox on the
CPU path, two at once, load 9 to 21; median frame 11 to 18 ms, 95% under 18 to 39. The GPU path passed once in
each (8.5 and 8.9 ms; 95% under 36 and 22). This image ships unless a better one follows.
Its worst frames took 150 to 510 ms. One trace: of 257 ms, 208 compile text shaping plans, which cosmic-text
0.14.2 makes anew for every word and a later version keeps. The cache is backported and building; it is kept
only if it shortens that frame and leaves the text the same to the pixel. Open: that, 100 turns, the GPU path ten times.

Padu's shipping build (76.4 MB), 22 December: opens from amy-gui after a click on install, and from enya by name and
by the arrow keys, once each in Chrome and Firefox (CPU path), and closes with no process left; now a test,
padu-launch-browser.mjs. The runs of ten are on. amy-gui's categories do not list Padu or Pi GPUI: the X desktop
shares them, and there neither has cher. Both are in amy-gui's list of every package, on the landing and in cher.

Padu's build of feature/padu 742a6c247 passed its window test 10 of 10 in Chrome and in Firefox on the CPU path and once each
on the GPU path, and is not to ship: in its own terminal Ctrl+U, Ctrl+L and Ctrl+D act as Padu's shortcuts, and after
Ctrl+L the keys go to the prompt, so that the next shell command was sent to the agent (found by its agent, 17:55).
Being fixed in padu.patch: a focused terminal gets every key but the chord that closes it. The tens start over. The
first start without an account leads to a sign-in in the terminal; a real account and key are not tried.

Pi GPUI, 18:00: the shaping cache is accepted (image 67730612b3651dc7). Five alternating runs of each image: the worst
frame of 100 turns scrolled 103 ms before, 66 after (medians), opened 168 and 136 with overlapping ranges; 100 pictures
in Latin, Japanese, Arabic, Hebrew, Greek, Cyrillic and emoji without a differing pixel. It ships if its tens pass, else
09637295c96a91c8 does. Its remaining frames near 300 ms: 20261222-090033-http-admission-blocks-kernel.

Padu's terminal mended: a0cdf582b, in round/22. A focused terminal has every key but Alt+T, which hides it and brings it
back; its border is amber while it has the keys. The window test names each of 19 keys by its bytes and counts the
model's turns; it fails on the build before, at Ctrl+U. It passed once in each browser on the CPU path; the tens run
again. Not shown by the test: a browser tab may keep Ctrl+W, Ctrl+N and Ctrl+T for itself, as with every terminal in a tab.

Pi GPUI ships as 67730612b3651dc7 (8ff3315ba, in round/22): its window test 10 of 10 on the CPU and on the GPU path, in
Chrome and Firefox. Worst frame of a run 28 to 79 ms on the CPU, 25 to 104 on the GPU. On the card Chrome's slow frames
are slower than Firefox's (95% under 22 to 39 ms against 6 to 12); why is not known. Its install from a cher session
and its start from the launcher are being tested.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
