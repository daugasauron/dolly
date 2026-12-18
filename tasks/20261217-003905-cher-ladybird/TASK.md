# cher's image: the terminal on workspace 1, Ladybird on whitney on workspace 2, judged by the harness

- STATUS: CLOSED
- PRIORITY: 648
- TAGS: cher,ladybird,whitney,performance


## State (17 December 2026, 16:13)

The owner, 14:00: "the next step now is to show ladybird on workspace 2 drawn with whitney". Done on
feature/cher-day (laneb-win e5dc6a954): cher's image installs ladybird-whitney and starts
`ladybird https://slopshare.dev` (REQUIRES HOST http@0, dso@0, threads@0 for it), its keys `place
Ladybird 2`, ImGui's example moved to workspace 3 (`place imgui-whitney 3`); built 16:09, served on
9157 for the owner. Ladybird's own test passes under cher in both browsers on gpu@0 and the CPU
(tasks/20261217-003904-ladybird-ui-dolly). Left: the owner's try; cher's browser tests with the new
image; the feel harness on Ladybird's scroll.
## State (17 December 2026, 09:40)

Not started. Step 6 of `work/fable-cher-plan/PLAN.md`; after
`tasks/20261217-003904-ladybird-ui-dolly`. Only `demos/cher` (the recipe, the keys file, a test).

## Why

The owner, 17 December: "The next step is to get ladybird running on whitney on workspace 2", in
the image they try at 9157: "workspace 1 is terminal, workspace 2 is ...", "nothing SDL related",
"The current setup with the top pane, keybinds etc is ok." And the goal it is judged by: "The goal
of the new mojo stack is that it feels native."

## Steps

1. `demos/cher/Dollyfile-cher`: `INSTALL` ladybird-whitney in place of imgui-whitney; the image
   gains `REQUIRES HOST` dso@0, threads@0 and http@0 (the browser's) and keeps the page's HTTP
   policy as `ladybird-browser` does; `init.slop` starts `ladybird` after the terminal. The home
   page as `demos/ladybird/Dollyfile-ladybird-browser` sets it (`newTabPageURL`:
   https://slopshare.dev/), if UI/Dolly reads that setting; else its first argument.
2. `demos/cher/keys`: `place Ladybird 2` in place of `place imgui-whitney 2` (cher places a
   window by its first title, `desk.mojo` `placed`: the frontend opens as "Ladybird" and takes
   the page's title after).
3. What the image must hold beside it, measured not assumed: the tab's memory with the browser
   and the terminal both up (Ladybird's Wasm is 165 to 223 MB and its helpers are threads: "threads
   are the tab limit", 25 November), gpu@0's scopes in use of its 8 (cher, the terminal, the
   browser), the image's size (78 MB today without the browser).
4. The harness on the image, quiet machine, Firefox and Chrome, three runs each, beside the
   control:
   - the scroll scenario on the long banded page: L2 (a notch to its first frame), L3 (steady
     scrolling: N1, N2), with WebContent's own paint time beside them;
   - L1: the stack's share of a frame, from the frontend's and cher's reports;
   - L4 and N6: a key in the address line; `` ` w 1 `` and `` ` w 2 `` spammed (the hidden
     workspace's window draws nothing while hidden, shows its last frame at once on the switch);
   - N4: frames drawn and presents per page frame; bytes to the GPU per frame.
5. Decide from the table, and write the order into
   `tasks/20261216-235134-cher-native-feel`'s State: `cher-pace` if more than 1.2 frames are
   drawn per frame shown; `cher-loop-calls` and `frame-descriptor` by cher's calls while waiting;
   the next cost by its stage. LibWeb's own paint is reported, not attacked here.
6. imgui-whitney leaves the image; its package stays (whitney's ImGui backend and its test).

## Verify

- `demos/cher/test/cher-ladybird-browser.mjs` (signals only): after boot the terminal's window is
  on workspace 1 and the browser's on 2 (the titles in `/dev/win/*/ctl`, cher's state by the
  keys' effect); `` ` w 2 ``, a key typed into a test page arrives (the page's title); `` ` w 1 ``,
  a key reaches the terminal (its screen's text); the browser draws no frame while hidden
  (its frame count before and after, from its report). 10 of 10 alone in each browser.
- The image's requirements list no display-only X or SDL package: `grep -c 'sdl\|xorg\|qt'` of
  its plan is 0.
- The table of step 4 is in this task, with tree, browser, display and load.

## Done when

http://127.0.0.1:9157/cher/ shows the terminal on workspace 1 and Ladybird on workspace 2 with a
page loaded, keys and the pointer work there, the test passes 10 of 10 in both browsers, and the
harness's table with the decisions of step 5 is written here for the owner to try it against.

## Closed (18 December 2026, 18:59)

Done: cher's image shows the terminal on workspace 1 and Ladybird on 2 (served on 9157), its tests pass 10 of 10 in both browsers; the harness's table is in feel-harness and gpu-newest-frame.
