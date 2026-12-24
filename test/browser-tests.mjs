// Runs every core browser test (test/*-browser.mjs) and reports the failures;
// arguments (chromium, firefox) pass through to each test.
//   node test/browser-tests.mjs --display=:N [--lock=FILE] [chromium|firefox ...]
// runs instead the tests that need the installed browsers in a window (a hardware adapter, docs/gpu.md),
// once per browser (both by default), one after another on the X display :N (the first, of several
// named with commas), each under flock(1) on FILE (the first) when given, so that nothing else uses it.
import { readdirSync } from "node:fs";
import { runSideBySide } from "./side-by-side.mjs";

// A file keeps two cores busy and holds 1 to 3 GB. Measured on 16 cores beside
// a catalog build (2026-10-13): four side by side take 40% of the time of one
// after another. Six and eight take 10% and 16% less again and stretch every
// test by 23% and 38%; at eight the microphone test lost blocks of its recording.
const limit = 4;
// fs-growth fills 16 GiB of kernel memory and times its appends; session-large-file holds a file over 2 GiB.
const alone = ["fs-growth-browser.mjs", "session-large-file-browser.mjs"];
// Each over 4 minutes in round 10o of 0.1.10: begun first, so that none runs on after the others have ended.
const longest = ["npm-browser.mjs", "hostile-kernel-browser.mjs", "process-browser.mjs", "image-browser.mjs"];
// Of the whole catalog, its menu and its npm packages: not run when DOLLY_BUILD_IMAGES chose images.
const catalog = process.env.DOLLY_BUILD_IMAGES ? ["npm-browser.mjs", "site-browser.mjs"] : [];
const hardware = ["gpu-render-browser.mjs", "gpu-starved-browser.mjs", "pointer-browser.mjs", "thread-workers-browser.mjs"];

const started = performance.now();
const options = Object.fromEntries(process.argv.slice(2).filter(word => word.startsWith("--"))
  .map(word => word.slice(2).split("=")));
const browsers = process.argv.slice(2).filter(word => !word.startsWith("--"));
const path = name => `${import.meta.dirname}/${name}`;
const failed = [];
if (options.display) {
  const env = { ...process.env, DISPLAY: options.display.split(",")[0] }, prefix = options.lock ? ["flock", options.lock.split(",")[0]] : [];
  for (const browser of browsers.length ? browsers : ["chromium", "firefox"]) {
    const statuses = await runSideBySide(hardware.map(path), { limit: 1, alone: hardware.map(path), arguments: [browser], env, prefix });
    failed.push(...hardware.filter((name, index) => statuses[index] !== 0).map(name => `${name} ${browser}`));
  }
} else {
  const names = readdirSync(import.meta.dirname)
    .filter(name => name.endsWith("-browser.mjs") && !hardware.includes(name) && !catalog.includes(name)).sort()
    .sort((left, right) => longest.includes(right) - longest.includes(left) || longest.indexOf(left) - longest.indexOf(right));
  for (const name of hardware) console.log(`skipped: test/${name} needs the installed browsers in a window: run with --display`);
  for (const name of catalog) console.log(`skipped: test/${name} needs the whole catalog`);
  const statuses = await runSideBySide(names.map(path), { limit, alone: alone.map(path), arguments: browsers });
  // 77: it found its own need unmet and said so (catalogImage, test/browser-server.mjs).
  failed.push(...names.filter((name, index) => ![0, 77].includes(statuses[index])));
}
console.log(`browser tests${options.display ? ` on ${options.display}` : ""}: ` +
  `${failed.length ? `FAILED ${failed.join(", ")}` : "all passed"} in ${((performance.now() - started) / 1000).toFixed(0)}s`);
process.exitCode = failed.length ? 1 : 0;
