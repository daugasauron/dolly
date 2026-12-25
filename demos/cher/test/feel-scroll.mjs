// How native scrolling feels, measured on the screen, as feel-measure.mjs measures a drag: a terminal in cher at URL (cher's own
// image) shows rows whose colour says their number, a column of the X screen is captured 120 times a second, and each capture says
// to the pixel where the text stands. The plays: `touchpad` (small pixel deltas, 120 a second), `wheel` (a notch every 250 ms) and
// `finger` (a drag that lifts in motion). For each:
// - places: how many places the text was seen at, and the share of refresh intervals with a new one while it moved;
// - gaps: between two places (median, 95th percentile, worst), and `late`: gaps over one and a half intervals;
// - step: the way between two places (median, worst), in pixels;
// - first: from each play's first input to the first new place; after: how long it still moved after the last input.
// A measuring tool, in no suite: it asserts nothing.
//   DISPLAY=:N node demos/cher/test/feel-scroll.mjs firefox|chromium URL OUT
// FEEL_FIREFOX is the program to start as Firefox, where the installed one cannot.
import { spawn } from "node:child_process";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { chromium, firefox } from "playwright-core";
import { phone } from "../../../test/browser.mjs";

const [browserName, url, out] = process.argv.slice(2);
if (!["firefox", "chromium"].includes(browserName) || !url || !out) throw new Error("usage: DISPLAY=:N node feel-scroll.mjs firefox|chromium URL OUT");
const display = process.env.DISPLAY;
if (!display || display === ":1" || display === ":1.0") throw new Error("feel-scroll: a private X display (never the owner's :1)");
const now = () => performance.timeOrigin + performance.now();
const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));
const load = () => readFileSync("/proc/loadavg", "utf8").split(" ").slice(0, 3).join(" ");
const refresh = 1000 / 60, [width, height] = [1600, 900], column = 700;

// Row N is the colour (8 * (N % 30), 8 * (N / 30), 200), so a boundary between two rows on the screen gives the text's place.
const rowOf = (pixels, y) => {
  const [r, g, b] = pixels.subarray(y * 6, y * 6 + 3);
  return Math.abs(b - 200) < 5 ? Math.round(g / 8) * 30 + Math.round(r / 8) : null;
};
let cell = 0;  // A row's height, from the first capture that shows two boundaries.
function placeOf(pixels) {
  const edges = [];
  for (let y = 1; y < pixels.length / 6 && edges.length < 6; y++) {
    const [above, below] = [rowOf(pixels, y - 1), rowOf(pixels, y)];
    if (above !== null && below === above + 1) edges.push([y, below]);
  }
  if (edges.length < 2) return null;
  cell ||= (edges.at(-1)[0] - edges[0][0]) / (edges.at(-1)[1] - edges[0][1]);
  return Math.round(edges[1][1] * cell - edges[1][0]);
}

const at = (sorted, p) => sorted.length ? sorted[Math.min(sorted.length - 1, Math.floor(sorted.length * p))] : null;
const round = value => value === null || value === undefined ? null : Math.round(value * 10) / 10;
function analyse(frames, inputs) {
  const [first, last] = [inputs[0], inputs.at(-1)], places = [];
  for (const frame of frames) {
    if (frame.place !== null && places.at(-1)?.place !== frame.place) places.push(frame);
  }
  const moving = places.filter(place => place.t >= first);  // The first of `places` is where it stood.
  const gaps = [], steps = [];
  for (let i = 1; i < moving.length; i++) {
    gaps.push(moving[i].t - moving[i - 1].t);
    steps.push(Math.abs(moving[i].place - moving[i - 1].place));
  }
  const late = gaps.filter(gap => gap > 1.5 * refresh).length, spent = moving.length ? moving.at(-1).t - moving[0].t : 0;
  gaps.sort((a, b) => a - b);
  steps.sort((a, b) => a - b);
  return { places: moving.length, share: round(100 * Math.min(1, moving.length / (spent / refresh + 1))), late,
    gaps: [at(gaps, 0.5), at(gaps, 0.95), at(gaps, 1)].map(round), step: [at(steps, 0.5), at(steps, 1)].map(round),
    first: round(moving[0]?.t - first), after: round(moving.at(-1)?.t - last), way: moving.length ? moving.at(-1).place - places[0].place : 0 };
}

process.env.TMPDIR = new URL("../../../build/firefox-tmp", import.meta.url).pathname;
mkdirSync(process.env.TMPDIR, { recursive: true });
const browser = browserName === "firefox"
  ? await firefox.launch({ channel: "moz-firefox", executablePath: process.env.FEEL_FIREFOX, headless: false,
    firefoxUserPrefs: { "dom.webgpu.enabled": true, "dom.webgpu.allow-present-without-readback": false } })
  : await chromium.launch({ channel: "chrome", headless: false, args: ["--no-sandbox", "--ozone-platform=x11",
    "--enable-unsafe-webgpu", "--use-angle=vulkan", "--enable-features=Vulkan,VulkanFromANGLE"] });
const before = load();
try {
  const page = await browser.newPage({ viewport: { width, height } });
  await page.goto(url);
  await page.waitForFunction(() => (globalThis.__dolly?.gpu?.stats?.presents ?? 0) > 0, null, { timeout: 240_000, polling: 200 });
  // The newest capture's column, and all of them while a play runs.
  let newest = null, taken = null, pending = Buffer.alloc(0);
  const size = height * 6;
  const capture = spawn("ffmpeg", ["-loglevel", "error", "-f", "x11grab", "-draw_mouse", "0", "-framerate", "120", "-video_size", `2x${height}`,
    "-i", `${display}+${column},0`, "-f", "rawvideo", "-pix_fmt", "rgb24", "-flush_packets", "1", "pipe:1"]);
  capture.stdout.on("data", chunk => {
    const t = now();
    pending = Buffer.concat([pending, chunk]);
    for (; pending.length >= size; pending = pending.subarray(size)) {
      newest = placeOf(pending.subarray(0, size));
      taken?.push({ t, place: newest });
    }
  });
  await sleep(1500);
  for (const key of ["`", "w", "1"]) await page.keyboard.press(key);
  await sleep(500);
  await page.keyboard.type("for n in $(seq 1 600); do printf '\\033[48;2;%d;%d;200m\\033[K\\033[0m\\n' $((n % 30 * 8)) $((n / 30 * 8)); done");
  await page.keyboard.press("Enter");
  for (const end = Date.now() + 60_000; newest === null; await sleep(100)) {
    if (Date.now() > end) { await page.screenshot({ path: `${out}-lost.png` }); throw new Error("feel-scroll: the rows never showed on the screen"); }
  }
  for (let last = null; last !== newest; await sleep(1000)) last = newest;
  await page.screenshot({ path: `${out}.png` });
  await page.mouse.move(column, height / 2);
  const { fingers } = await phone(browserName, page);
  // Each input at its time, as a device sends it, whether the page has answered the one before or not.
  const paced = async (count, every, act) => {
    const inputs = [], sent = [], start = now();
    for (let n = 0; n < count; n++) {
      await sleep(Math.max(0, start + n * every - now()));
      inputs.push(now());
      sent.push(act(n));
    }
    const answered = Promise.all(sent).then(() => round(now() - inputs.at(-1)));
    return { inputs, answered };
  };
  const plays = {
    touchpad: () => paced(240, 1000 / 120, n => page.mouse.wheel(0, n < 120 ? -5 : -2)),
    wheel: () => paced(8, 250, () => page.mouse.wheel(0, -120)),
    finger: async () => {
      await fingers("touchStart", [[column, 300]]);
      const sent = await paced(24, 1000 / 60, n => fingers("touchMove", [[column, 300 + (n + 1) * 14]]));
      await fingers("touchEnd", [[column, 300 + 24 * 14]]);
      return sent;
    },
  };
  const results = {}, all = {};
  for (const [name, play] of Object.entries(plays)) {
    taken = [];
    await sleep(300);
    const { inputs, answered } = await play();
    const behind = await answered;  // ms after the last input until the page had answered all.
    await sleep(2500);
    results[name] = { ...analyse(taken, inputs), behind };
    all[name] = { inputs, frames: taken };
    taken = null;
    console.log(`feel-scroll ${browserName} ${name} ${JSON.stringify(results[name])}`);
  }
  capture.kill("SIGTERM");
  writeFileSync(`${out}.json`, JSON.stringify({ browser: browserName, url, load: [before, load()], cell, results, all }));
  console.log(`feel-scroll ${browserName} rows of ${cell} px, load ${before} / ${load()}`);
} finally {
  await browser.close();
}
