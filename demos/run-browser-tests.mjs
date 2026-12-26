// Runs the demos' browser tests in headless Chrome: npm run test:demos
// [-- DEMO...]. A demo's tests are every *-browser.mjs in a test/ directory of
// it. DISPLAY is not passed on, so no test opens a window on the desktop of
// whoever runs this.
//
//   node demos/run-browser-tests.mjs --display=:N[,:M...] [--lock=FILE[,FILE...]] [DEMO...]
// runs instead the tests that need a GPU window, those of `display` below, one
// at a time on each X display named, the longest first (`longestDisplay`), each
// under flock(1) on its display's FILE when given, so that nothing else uses
// that display while it runs.
//
// The tests run `limit` side by side, those of `longest` first and in its order,
// since the run is as long as its longest test; they were measured so.
//
// A test that needs what such a run cannot give is not started: it is named
// below with what it needs, printed as skipped and counted, never as passed.
// A test that finds its own need unmet says "skipped: needs ..." and exits
// with status 77, which counts the same.
import { existsSync, readFileSync, readdirSync } from "node:fs";
import { runSideBySide } from "../test/side-by-side.mjs";
import { leftOut } from "../test/left-out.mjs";

// Six: every test passed so beside the GPU stage's tests on 16 cores (9 December 2026, 25 minutes;
// 37 at four, 89 with two thirds of them one after another).
const limit = 6;
// The longest first (their expected times of 22 December 2026, until a round measures them).
const longest = ["lean/test/lean-browser.mjs", "desktop/test/desktop-browser.mjs", "rust/test/rust-browser.mjs", "cyndi/test/cyndi-browser.mjs",
  "wine/test/wine-browser.mjs", "tools/test/amy-browser.mjs", "gtk-apps/test/gtk-apps-browser.mjs",
  "xonotic/test/xonotic-browser.mjs"];
const both = "a GPU window on a hardware adapter, in Chrome and the installed Firefox";
const chrome = "a GPU window on a hardware adapter, in Chrome";
const display = new Map([
  ["bell/test/bell-browser.mjs", both],
  ["windfield/test/windfield-browser.mjs", both],
  ["blender/test/blender-gpu-browser.mjs", both],
  ["creature/test/creature-browser.mjs", both],
  ["deckcraft/test/deckcraft-gpu-browser.mjs", chrome],
  ["deep-hedger/test/deep-hedger-browser.mjs", chrome],
  ["desktop/test/desktop-category-apps-browser.mjs", chrome],
  ["desktop/test/desktop-clipboard-browser.mjs", both],
  ["desktop/test/desktop-gpu-window-browser.mjs", both],
  ["godot/test/godot-gpu-browser.mjs", both],
  ["gorge/test/gorge-gpu-browser.mjs", both],
  ["gridcraft/test/gridcraft-gpu-browser.mjs", chrome],
  ["home-planner/test/home-planner-browser.mjs", chrome],
  ["local-llm/test/local-llm-browser.mjs", both],
  ["mojo/test/mojo-browser.mjs", both],
  ["padu/test/padu-browser.mjs", both],
  ["photocraft/test/photocraft-gpu-browser.mjs", chrome],
  ["pi-gpui/test/pi-gpui-browser.mjs", both],
  ["mariah/test/mariah-browser.mjs", both],
  ["mariah/test/mariah-desk-browser.mjs", both],
  ["pi/test/packages-browser.mjs", both],
  ["cher/test/cher-gpu-browser.mjs", both],
  ["cher/test/cher-again-browser.mjs", chrome],
  ["cher/test/solo-resize-browser.mjs", both],
  ["landing/test/landing-gpu-browser.mjs", both],
  ["sdl2/test/sdl2-turn-browser.mjs", both],
  ["draw-me/test/draw-me-browser.mjs", both],
  ["sleepers/test/sleepers-browser.mjs", both],
  ["whitney/test/whitney-gpu-browser.mjs", chrome],
  ["wordcraft/test/wordcraft-gpu-browser.mjs", both],
  ["xonotic/test/xonotic-browser.mjs", both],
  ["zero-ad/test/0ad-graphics-browser.mjs", both],
  ["dominoes/test/dominoes-browser.mjs", both],
  ["shakira/test/shakira-browser.mjs", both],
  ["rise/test/rise-browser.mjs", both],
  ["every-byte/test/every-byte-browser.mjs", both],
  ["every-byte/test/every-byte-terminal-browser.mjs", both],
  ["every-byte/test/every-byte-zoom-browser.mjs", both],
  ["chat/test/chat-browser.mjs", both],
  ["gravity/test/gravity-browser.mjs", both],
  ["tina/test/draw-browser.mjs", both],
  ["babel/test/furor-browser.mjs", both],
  ["world/test/sizes-browser.mjs", chrome],
  ["world/test/world-browser.mjs", both],
]);
// The longest first, as above.
const longestDisplay = ["local-llm/test/local-llm-browser.mjs", "desktop/test/desktop-clipboard-browser.mjs", "xonotic/test/xonotic-browser.mjs",
  "godot/test/godot-gpu-browser.mjs", "home-planner/test/home-planner-browser.mjs"];
// Display tests that also run here, on their software path alone.
const withoutDisplayToo = ["xonotic/test/xonotic-browser.mjs"];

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
const passed = [], skipped = [], failed = [], started = [], unproven = [];
for (const demo of demos) {
  const found = tests(demo);
  // A demo that was asked for by name has tests.
  if (!found.length && named.length && !options.display) failed.push(`${demo} (no browser test)`);
  for (const test of found) {
    if (options.display ? display.has(test) : !display.has(test) || withoutDisplayToo.includes(test)) {
      const needs = leftOut(readFileSync(root + test, "utf8"));
      if (needs.length) unproven.push(`${test} (${needs.join(", ")})`);
      else started.push(test);
      continue;
    }
    if (options.display) continue;
    console.log(`skipped: demos/${test} needs ${display.get(test)}: run with --display`);
    skipped.push(test);
  }
}
started.sort((left, right) => place(left) - place(right));
const locks = options.lock?.split(",") ?? [];
const statuses = await runSideBySide(started.map(test => root + test), options.display
  ? { slots: options.display.split(",").map((name, index) => ({ env: { ...environment, DISPLAY: name }, prefix: locks[index] ? ["flock", locks[index]] : [] })) }
  : { limit, env: environment });
for (const [index, test] of started.entries()) (statuses[index] === 0 ? passed : statuses[index] === 77 ? skipped : failed).push(test);
console.log(`demo browser tests${options.display ? ` on ${options.display}` : ""}: ${passed.length} passed, ` +
  `${skipped.length + unproven.length} skipped, ${failed.length} failed${failed.length ? `: ${failed.join(" ")}` : ""}`);
for (const test of unproven) console.log(`unproven, its images left out: ${test}`);
process.exitCode = failed.length ? 1 : 0;
