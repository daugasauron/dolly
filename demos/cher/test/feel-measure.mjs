// How native a drag feels, measured on the screen (tasks/20261217-003101-feel-harness): a window's
// title bar dragged by X's own pointer (feel-pointer.py, as a mouse's moves reach the browser) left
// and right along one screen row, that row captured from the X screen 120 times a second (ffmpeg
// x11grab), and from where the bar is in each capture:
// - N1: the share of refresh intervals in which the bar took a new place;
// - N2: the gaps between two places (median, 95th and 99th percentiles, worst);
// - N3: input to photon, how long before a place was shown the pointer was there.
// The target is cher's workspace 3 (ImGui's "Hello, world!" window) at URL, or `control`
// (feel-control.html: a bar drawn with WebGPU at the pointer, no code of Dolly's, the best this
// browser gives on this display). The page's own counters go beside (gpu@0's frames, its animation
// frames). A measuring tool, in no suite: it asserts nothing.
//   DISPLAY=:N node demos/cher/test/feel-measure.mjs firefox|chromium URL|control OUT
// FEEL_SECONDS (10), FEEL_SPEED (600 px/s) and FEEL_AMPLITUDE (400 px) shape the drag; FEEL_DEBUG
// counts the page's pointer events and grabs the screen halfway.
import { spawn, execFileSync } from "node:child_process";
import { createServer } from "node:http";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { chromium, firefox } from "playwright-core";

const [browserName, target, out] = process.argv.slice(2);
if (!["firefox", "chromium"].includes(browserName) || !target || !out) {
  throw new Error("usage: DISPLAY=:N node feel-measure.mjs firefox|chromium URL|control OUT");
}
const display = process.env.DISPLAY;
if (!display || display === ":1" || display === ":1.0") throw new Error("feel-measure: a private X display (never the owner's :1)");
const seconds = Number(process.env.FEEL_SECONDS ?? 10), speed = Number(process.env.FEEL_SPEED ?? 600);
const amplitude = Number(process.env.FEEL_AMPLITUDE ?? 400);
const title = [116, 102, 44];  // ImGui's TitleBgActive in Dolly's yellow (demos/whitney/imgui); the control's bar.
const refresh = 1000 / 60, captureRate = 120, moveRate = 125, rest = 1;
const here = new URL(".", import.meta.url);
const now = () => performance.timeOrigin + performance.now();
const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));
const load = () => readFileSync("/proc/loadavg", "utf8").split(" ").slice(0, 3).join(" ");
const near = (pixels, at) => title.every((value, channel) => Math.abs(pixels[at + channel] - value) <= 8);

// The bar's left edge in a row of RGB pixels: the first pixel of the title's colour that most of
// the next 20 share, or null.
function edgeOf(row) {
  for (let x = 0; x + 20 < row.length / 3; x++) {
    if (!near(row, x * 3)) continue;
    let alike = 0;
    for (let next = 1; next <= 20; next++) alike += near(row, (x + next) * 3);
    if (alike >= 15) return x;
  }
  return null;
}

// The whole X screen once, as a PPM: its width, height and RGB rows.
function screen() {
  const ppm = execFileSync("ffmpeg", ["-loglevel", "error", "-f", "x11grab", "-draw_mouse", "0", "-i", display,
    "-frames:v", "1", "-f", "image2pipe", "-vcodec", "ppm", "pipe:1"], { maxBuffer: 64 << 20 });
  const head = /^P6\s+(\d+)\s+(\d+)\s+255\s/.exec(ppm.toString("latin1", 0, 32));
  return { width: Number(head[1]), height: Number(head[2]), pixels: ppm.subarray(head[0].length) };
}

// The screen row through the middle of the bar (of the rows with most pixels of its colour; its
// top row is ImGui's resize edge, where a press resizes rather than moves) and its left edge.
function findBar() {
  const { width, height, pixels } = screen();
  const rowOf = y => pixels.subarray(y * width * 3, (y + 1) * width * 3);
  const counts = [];
  for (let y = 0; y < height; y++) {
    let count = 0;
    for (let x = 0; x < width; x++) count += near(rowOf(y), x * 3);
    counts.push(count);
  }
  const most = Math.max(...counts), first = counts.findIndex(count => count >= most * 0.8);
  if (most < 150) return null;
  let last = first;
  while (last + 1 < height && counts[last + 1] >= most * 0.8) last++;
  const y = Math.round((first + last) / 2);
  return { y, left: edgeOf(rowOf(y)), width };
}

async function untilBar(deadline) {
  for (const end = Date.now() + deadline; Date.now() < end; await sleep(250)) {
    const bar = findBar();
    if (bar?.left !== null && bar) return bar;
  }
  throw new Error("feel-measure: the bar never showed on the screen");
}

function serveControl() {
  const files = { "/": ["feel-control.html", "text/html"], "/feel-control.mjs": ["feel-control.mjs", "text/javascript"] };
  const server = createServer((request, response) => {
    const file = files[new URL(request.url, "http://x").pathname];
    if (!file) return response.writeHead(404).end();
    response.writeHead(200, { "content-type": file[1] }).end(readFileSync(new URL(file[0], here)));
  });
  return new Promise(resolve => server.listen(0, "127.0.0.1", () => resolve(server)));
}

const percentile = (sorted, p) => sorted.length ? sorted[Math.min(sorted.length - 1, Math.floor(sorted.length * p))] : null;
const round = value => value === null ? null : Math.round(value * 10) / 10;

function analyse(frames, moves) {
  const x0 = moves[0].x;
  const moving = moves.filter(move => move.x !== x0);
  const start = moving[0].t, end = moving.at(-1).t;
  // The turns: where the pointer's direction changed.
  const turns = [];
  for (let i = 1; i + 1 < moves.length; i++) {
    const before = moves[i].x - moves[i - 1].x, after = moves[i + 1].x - moves[i].x;
    if (before * after < 0 || (before !== 0 && after === 0) || (before === 0 && after !== 0)) turns.push(moves[i].t);
  }
  const nearTurn = t => turns.some(turn => Math.abs(t - turn) < 150);
  // The grab's offset: the bar's edge at rest less the pointer's x.
  const resting = frames.filter(frame => frame.t > start - 500 && frame.t < start && frame.edge !== null);
  const offset = resting.length ? resting.at(-1).edge - x0 : null;
  const places = [];
  for (const frame of frames) {
    if (frame.t < start || frame.t > end || frame.edge === null) continue;
    if (!places.length || places.at(-1).edge !== frame.edge) places.push({ t: frame.t, edge: frame.edge });
  }
  const gaps = [];
  for (let i = 1; i < places.length; i++) {
    if (!nearTurn(places[i].t) && !nearTurn(places[i - 1].t)) gaps.push(places[i].t - places[i - 1].t);
  }
  // Input to photon: the latest time before a place that the pointer crossed the x it shows.
  const lags = [];
  for (const place of offset === null ? [] : places) {
    if (nearTurn(place.t)) continue;
    const x = place.edge - offset;
    for (let i = moves.length - 1; i > 0; i--) {
      const [a, b] = [moves[i - 1], moves[i]];
      if (b.t > place.t || a.x === b.x || x < Math.min(a.x, b.x) || x > Math.max(a.x, b.x)) continue;
      lags.push(place.t - (a.t + (b.t - a.t) * (x - a.x) / (b.x - a.x)));
      break;
    }
  }
  gaps.sort((a, b) => a - b);
  lags.sort((a, b) => a - b);
  const intervals = (end - start) / refresh;
  return { seconds: round((end - start) / 1000), places: places.length, refreshes: Math.round(intervals),
    n1: round(100 * Math.min(1, places.length / intervals)),
    n2: { median: round(percentile(gaps, 0.5)), p95: round(percentile(gaps, 0.95)), p99: round(percentile(gaps, 0.99)), worst: round(gaps.at(-1) ?? null) },
    n3: { median: round(percentile(lags, 0.5)), p95: round(percentile(lags, 0.95)), samples: lags.length }, offset };
}

const control = target === "control" ? await serveControl() : null;
const url = control ? `http://127.0.0.1:${control.address().port}/` : target;
process.env.TMPDIR = new URL("../../../build/firefox-tmp", here).pathname;
mkdirSync(process.env.TMPDIR, { recursive: true });
// Firefox's WebGPU canvas shows on an X display without a GPU only when presented through a
// readback (dom.webgpu.allow-present-without-readback).
const browser = browserName === "firefox"
  ? await firefox.launch({ channel: "moz-firefox", headless: false,
    firefoxUserPrefs: { "dom.webgpu.enabled": true, "dom.webgpu.allow-present-without-readback": false } })
  : await chromium.launch({ channel: "chrome", headless: false, args: ["--no-sandbox", "--ozone-platform=x11",
    "--enable-unsafe-webgpu", "--use-angle=vulkan", "--enable-features=Vulkan,VulkanFromANGLE"] });
const loadBefore = load();
try {
  const page = await browser.newPage({ viewport: { width: 1600, height: 900 } });
  await page.goto(url);
  if (control) await page.waitForFunction(() => document.documentElement.dataset.ready === "1", null, { timeout: 60_000 });
  else {
    await page.waitForFunction(() => (globalThis.__dolly?.gpu?.stats?.frames ?? 0) > 10, null, { timeout: 240_000, polling: 200 });
    for (const key of ["`", "w", "3"]) await page.keyboard.press(key);
  }
  const bar = await untilBar(30_000);
  // FEEL_DEBUG: the pointer events the page gets, counted, to tell input lost from frames lost.
  if (process.env.FEEL_DEBUG) await page.evaluate(() => {
    globalThis.__events = {};
    for (const type of ["pointerdown", "pointermove", "pointerup"]) addEventListener(type, event => {
      const key = `${type}${event.buttons ? "+held" : ""}`;
      __events[key] = (__events[key] ?? 0) + 1;
    }, { capture: true });
  });
  await page.evaluate(() => {
    globalThis.__feel = [];
    const sample = () => {
      __feel.push([performance.timeOrigin + performance.now(), globalThis.__dolly?.gpu?.stats?.frames ?? 0]);
      requestAnimationFrame(sample);
    };
    requestAnimationFrame(sample);
  });
  // The row, 120 times a second, each capture timed as it arrives.
  const frames = [];
  const capture = spawn("ffmpeg", ["-loglevel", "error", "-f", "x11grab", "-draw_mouse", "0", "-framerate", String(captureRate),
    "-video_size", `${bar.width}x1`, "-i", `${display}+0,${bar.y}`, "-f", "rawvideo", "-pix_fmt", "rgb24", "-flush_packets", "1", "pipe:1"]);
  let pending = Buffer.alloc(0);
  const size = bar.width * 3;
  capture.stdout.on("data", chunk => {
    const t = now();
    pending = Buffer.concat([pending, chunk]);
    for (; pending.length >= size; pending = pending.subarray(size)) frames.push({ t, edge: edgeOf(pending.subarray(0, size)) });
  });
  while (!frames.length) await sleep(10);
  const moves = [];
  const pointer = spawn("python3", [new URL("feel-pointer.py", here).pathname, String(bar.left + 120), String(bar.y),
    String(seconds), String(speed), String(amplitude), String(moveRate), String(rest)]);
  let lines = "";
  pointer.stdout.on("data", chunk => {
    lines += chunk;
    for (let newline; (newline = lines.indexOf("\n")) >= 0; lines = lines.slice(newline + 1)) {
      const [t, x] = lines.slice(0, newline).split(" ").map(Number);
      moves.push({ t, x });
    }
  });
  // FEEL_DEBUG: the whole screen halfway through the drag.
  if (process.env.FEEL_DEBUG) setTimeout(() => execFileSync("ffmpeg", ["-loglevel", "error", "-y", "-f", "x11grab", "-draw_mouse", "1",
    "-i", display, "-frames:v", "1", `${out}-middle.png`]), (rest + seconds / 2) * 1000);
  await new Promise((resolve, reject) => pointer.on("exit", status => status === 0 ? resolve() : reject(new Error(`feel-pointer exited ${status}`))));
  capture.kill("SIGTERM");
  const counters = await page.evaluate(() => __feel);
  if (process.env.FEEL_DEBUG) console.error("feel-measure: the page's pointer events", JSON.stringify(await page.evaluate(() => __events)));
  const result = analyse(frames, moves);
  const during = counters.filter(([t]) => t >= moves[0].t && t <= moves.at(-1).t);
  const span = (during.at(-1)[0] - during[0][0]) / 1000;
  const summary = { browser: browserName, target: control ? "control" : target, display, load: `${loadBefore} / ${load()}`,
    commit: execFileSync("git", ["rev-parse", "--short", "HEAD"], { cwd: here.pathname }).toString().trim(), ...result,
    page: { animationFrames: round(during.length / span), gpuFrames: round((during.at(-1)[1] - during[0][1]) / span) } };
  writeFileSync(`${out}.json`, JSON.stringify({ summary, frames, moves, counters }));
  console.log(JSON.stringify(summary));
  console.log(`| ${summary.target === "control" ? "control" : "cher"} | ${browserName} | ${result.n1}% | ${result.n2.median} / ${result.n2.p95} / ` +
    `${result.n2.p99} / ${result.n2.worst} ms | ${result.n3.median} / ${result.n3.p95} ms | ${summary.page.animationFrames} / ` +
    `${summary.page.gpuFrames} | ${summary.load} |`);
} finally {
  await browser.close();
  control?.close();
}
