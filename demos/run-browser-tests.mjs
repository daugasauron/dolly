// Runs the demos' browser tests in headless Chrome: npm run test:demos
// [-- DEMO...]. A demo's tests are every *-browser.mjs in a test/ directory of
// it. DISPLAY is not passed on, so no test opens a window on the desktop of
// whoever runs this.
//
//   node demos/run-browser-tests.mjs --display=:N[,:M...] [--lock=FILE[,FILE...]] [DEMO...]
// runs instead the tests that need a GPU window, those of `display` below, one
// at a time on each X display named, the longest first (`longestDisplay`), each
// under flock(1) on its display's FILE when given, so that nothing else uses
// that display while it runs; those of `busy` on the first display alone, and those of `quiet` on
// it after all the others.
//
// The tests run `limit` side by side, those of `longest` first and in its order,
// since the run is as long as its longest test; they were measured so. Those of
// `alone` run after them, one at a time.
//
// A test that needs what such a run cannot give is not started: it is named
// below with what it needs, printed as skipped and counted, never as passed.
// A test that finds its own need unmet says "skipped: needs ..." and exits
// with status 77, which counts the same.
import { existsSync, readdirSync } from "node:fs";
import { runSideBySide } from "../test/side-by-side.mjs";

// Six: every test passed so beside the GPU stage's tests on 16 cores (9 December 2026, 25 minutes;
// 37 at four, 89 with two thirds of them one after another).
const limit = 6;
// Each over 90 s alone in round 10o of 0.1.10 (8 December 2026), the longest first.
const longest = ["rts/test/rts-browser.mjs", "cyndi/test/cyndi-browser.mjs", "libc-test/test/libc-test-browser.mjs", "desktop/test/desktop-category-apps-browser.mjs",
  "ocaml/test/fixpoint-browser.mjs", "wine/test/wine-browser.mjs", "python/test/python-browser.mjs",
  "zero-ad/test/0ad-multiplayer-browser.mjs", "desktop/test/desktop-browser.mjs", "ladybird/test/ladybird-window-browser.mjs",
  "lean/test/lean-browser.mjs", "tools/test/amy-browser.mjs", "rust/test/rust-browser.mjs",
  "xonotic/test/xonotic-browser.mjs", "llvm/test/llvm-browser.mjs", "studio/test/studio-browser.mjs", "zig/test/zig-llvm-browser.mjs",
  "pi/test/ask-user-browser.mjs", "go/test/go-browser.mjs"];
// Beside other tests its second tab's slopshare.dev was "Unable to connect", in 2 of 3 runs (9 December 2026).
const alone = ["ladybird/test/ladybird-app-browser.mjs"];
const both = "a GPU window on a hardware adapter, in Chrome and the installed Firefox";
const display = new Map([
  ["blender/test/blender-gpu-browser.mjs", both],
  ["deckcraft/test/deckcraft-gpu-browser.mjs", both],
  ["deep-hedger/test/deep-hedger-browser.mjs", both],
  ["desktop/test/desktop-airtime-browser.mjs", both],
  ["desktop/test/desktop-blender-browser.mjs", both],
  ["desktop/test/desktop-category-apps-browser.mjs", "a GPU window in Chrome"],
  ["desktop/test/desktop-clipboard-browser.mjs", both],
  ["desktop/test/desktop-donna-browser.mjs", both],
  ["desktop/test/desktop-donna-wine-browser.mjs", both],
  ["desktop/test/desktop-focus-keys-browser.mjs", both],
  ["desktop/test/desktop-games-browser.mjs", both],
  ["desktop/test/desktop-gpu-window-browser.mjs", both],
  ["desktop/test/desktop-xonotic-browser.mjs", both],
  ["desktop/test/desktop-zero-ad-browser.mjs", both],
  ["godot/test/godot-flyover-browser.mjs", both],
  ["godot/test/godot-flyover-touch-browser.mjs", both],
  ["godot/test/godot-gpu-browser.mjs", both],
  ["gridcraft/test/gridcraft-gpu-browser.mjs", both],
  ["home-planner/test/home-planner-browser.mjs", both],
  ["local-llm/test/local-llm-browser.mjs", both],
  ["local-llm/test/local-source-browser.mjs", "a GPU window in the installed Firefox"],
  ["mojo/test/mojo-browser.mjs", both],
  ["photocraft/test/photocraft-gpu-browser.mjs", both],
  ["photocraft/test/photocraft-touch-browser.mjs", "a GPU window on a hardware adapter, in Chrome"],
  ["pi-gpui/test/pi-gpui-browser.mjs", both],
  ["slopyard/test/slopyard-browser.mjs", "a GPU window"],
  ["cher/test/sdl-cher-browser.mjs", both],
  ["cher/test/cher-browser.mjs", both],
  ["cher/test/phone-shell-browser.mjs", both],
  ["cher/test/surface-browser.mjs", both],
  ["cher/test/spaces-browser.mjs", both],
  ["cher/test/workspaces-browser.mjs", both],
  ["cher/test/nest-browser.mjs", both],
  ["ladybird/test/ladybird-whitney-browser.mjs", both],
  ["landing/test/landing-gpu-browser.mjs", both],
  ["wordcraft/test/wordcraft-gpu-browser.mjs", both],
  ["xonotic/test/xonotic-browser.mjs", "a GPU window in Chrome"],
  ["zero-ad/test/0ad-graphics-browser.mjs", "a GPU window"],
  ["zero-ad/test/0ad-menu-browser.mjs", "a GPU window"],
]);
// Each over 3 minutes on :148 in round 10o of 0.1.10 (8 December 2026), the longest first.
const longestDisplay = ["desktop/test/desktop-xonotic-browser.mjs", "local-llm/test/local-llm-browser.mjs", "xonotic/test/xonotic-browser.mjs",
  "godot/test/godot-flyover-browser.mjs", "deep-hedger/test/deep-hedger-browser.mjs", "desktop/test/desktop-zero-ad-browser.mjs",
  "desktop/test/desktop-clipboard-browser.mjs", "godot/test/godot-gpu-browser.mjs", "photocraft/test/photocraft-gpu-browser.mjs"];
// These keep the GPU busy (42 to 67% of it through round 10o's runs; no other test over 7%, but
// godot-flyover-touch's 25%): one at a time, on the first display. Two at once starved
// godot-flyover's flight of frames (9 December 2026: its nose rose 70 degrees in 3 s, not 80).
const busy = ["local-llm/test/local-llm-browser.mjs", "deep-hedger/test/deep-hedger-browser.mjs", "godot/test/godot-flyover-touch-browser.mjs"];
// godot-flyover counts the frames that took over twice the median (at most 300 of some 1,700).
// Beside desktop-xonotic and desktop-zero-ad on the other displays, Chrome's were 235 to 419
// (rounds 11b to 11e); with nothing beside it, at most 19. It runs last, alone.
const quiet = ["godot/test/godot-flyover-browser.mjs"];
// Display tests that also run here, on their software path alone.
const withoutDisplayToo = ["desktop/test/desktop-category-apps-browser.mjs", "local-llm/test/local-source-browser.mjs", "xonotic/test/xonotic-browser.mjs"];
const onDemand = new Map([
  ["ladybird/test/ladybird-sites-browser.mjs", "twenty-three sites of the internet to answer, each in two browsers: it is run on demand"],
  ["zero-ad/test/0ad-large-match-browser.mjs", "a GPU window for thirty minutes: it is run on demand"],
]);

const options = Object.fromEntries(process.argv.slice(2).filter(word => word.startsWith("--"))
  .map(word => word.slice(2).split("=")));
const named = process.argv.slice(2).filter(word => !word.startsWith("--"));
const root = new URL(".", import.meta.url).pathname;
const tests = demo => !existsSync(root + demo) ? [] : readdirSync(root + demo, { recursive: true })
  .filter(path => /(?:^|\/)test\/[^/]+-browser\.mjs$/.test(path)).sort().map(path => `${demo}/${path}`);
const first = options.display ? longestDisplay : longest;
const place = test => first.includes(test) ? first.indexOf(test) : first.length;
const demos = named.length ? named
  : readdirSync(root, { withFileTypes: true }).filter(entry => entry.isDirectory()).map(entry => entry.name).sort();
const { DISPLAY, ...environment } = process.env;
const passed = [], skipped = [], failed = [], started = [];
for (const demo of demos) {
  const found = tests(demo);
  // A demo that was asked for by name has tests.
  if (!found.length && named.length && !options.display) failed.push(`${demo} (no browser test)`);
  for (const test of found) {
    if (options.display ? display.has(test) : !onDemand.has(test) && (!display.has(test) || withoutDisplayToo.includes(test))) {
      started.push(test);
      continue;
    }
    if (options.display) continue;
    console.log(`skipped: demos/${test} needs ${onDemand.get(test) ?? `${display.get(test)}: run with --display`}`);
    skipped.push(test);
  }
}
started.sort((left, right) => place(left) - place(right));
const locks = options.lock?.split(",") ?? [];
const statuses = await runSideBySide(started.map(test => root + test), options.display
  ? { slots: options.display.split(",").map((name, index) => ({ env: { ...environment, DISPLAY: name }, prefix: locks[index] ? ["flock", locks[index]] : [] })),
    busy: busy.map(test => root + test), alone: quiet.map(test => root + test) }
  : { limit, alone: alone.map(test => root + test), env: environment });
for (const [index, test] of started.entries()) (statuses[index] === 0 ? passed : statuses[index] === 77 ? skipped : failed).push(test);
console.log(`demo browser tests${options.display ? ` on ${options.display}` : ""}: ${passed.length} passed, ` +
  `${skipped.length} skipped, ${failed.length} failed${failed.length ? `: ${failed.join(" ")}` : ""}`);
process.exitCode = failed.length ? 1 : 0;
