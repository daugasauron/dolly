// gpu@0 with the CPU taken from the browser: a program writing a GPU buffer as fast as gpu@0 takes
// it, beside a busy loop on each of the two CPUs this test and its browser run on, leaves the
// memory of the process that runs WebGPU bounded: the installed Firefox's parent (it has no GPU
// process), Chrome's GPU process. Firefox keeps each write's staging until the GPU work before it
// has run; with no bound on the writes in flight a starved parent grew past 10 GB (the home
// planner's boot on a loaded machine), and here by 1.6 GB in the 20 seconds (15 December 2026).
// Usage: node test/gpu-starved-browser.mjs [chromium|firefox], with DISPLAY naming a display with a
// hardware adapter.
import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { readFileSync, readdirSync } from "node:fs";
import { chromium } from "playwright-core";
import { launchInstalledFirefox, routeAttributes, workbench } from "./browser.mjs";
import { startBrowserServer } from "./browser-server.mjs";

const megabytes = pid => Number(readFileSync(`/proc/${pid}/status`, "utf8").match(/^VmRSS:\s*(\d+)/m)[1]) / 1024;

const parentOf = pid => readFileSync(`/proc/${pid}/status`, "utf8").match(/^PPid:\s*(\d+)/m)[1];
// The processes this one started, at any remove, whose command line has every one of WORDS and
// none of NOT.
const descendants = (words, not = []) => readdirSync("/proc").filter(pid => /^\d+$/.test(pid)).filter(pid => {
  try {
    const line = readFileSync(`/proc/${pid}/cmdline`, "utf8");
    if (!words.every(word => line.includes(word)) || not.some(word => line.includes(word))) return false;
    for (let up = parentOf(pid); up !== "0" && up !== "1"; up = parentOf(up)) if (up === String(process.pid)) return true;
    return false;
  } catch { return false; }
});

// The first two CPUs this process may run on: the test runs again pinned to them.
const allowed = readFileSync("/proc/self/status", "utf8").match(/^Cpus_allowed_list:\s*(.+)$/m)[1].split(",")
  .flatMap(part => { const [from, to = from] = part.split("-").map(Number); return Array.from({ length: to - from + 1 }, (_, i) => from + i); });
if (!process.env.DOLLY_GPU_STARVED) {
  const pinned = spawn("taskset", ["-c", allowed.slice(0, 2).join(","), process.execPath, ...process.argv.slice(1)],
    { stdio: "inherit", env: { ...process.env, DOLLY_GPU_STARVED: "1" } });
  process.exitCode = await new Promise(resolve => pinned.on("exit", code => resolve(code ?? 1)));
} else {
  await starved();
}

async function starved() {
  const firefox = process.argv[2] === "firefox";
  const projectDir = new URL("..", import.meta.url).pathname;
  const server = await startBrowserServer(projectDir, "system", { fixtures: { "gpu-flood.c": "test/fixtures/gpu-flood.c" } });
  // Firefox's launch makes a profile of its own in TMPDIR (launchInstalledFirefox sets it).
  const profiles = `${projectDir}build/firefox-tmp`;
  const before = new Set(readdirSync(profiles, { throwIfNoEntry: false }) ?? []);
  const browser = firefox ? await launchInstalledFirefox() : await chromium.launch({ channel: "chrome", headless: false,
    args: ["--no-sandbox", "--ozone-platform=x11", "--enable-unsafe-webgpu", "--use-angle=vulkan", "--enable-features=Vulkan,VulkanFromANGLE"] });
  const deadline = setTimeout(() => void browser.close(), 300_000);
  const loops = [];
  try {
    // Firefox's parent: of its new profile, not a content process; Chrome's GPU process.
    const profile = readdirSync(profiles).find(name => name.startsWith("playwright_firefoxdev_profile-") && !before.has(name));
    const [webgpu] = firefox ? descendants([profile], ["contentproc"]) : descendants(["--type=gpu-process"]);
    assert.ok(webgpu, "the browser's WebGPU process was not found");
    const page = await browser.newPage();
    await routeAttributes(page, { policy: { rules: [{ origin: server.origin, pathPrefix: "/fixture/", methods: ["GET"] }] } });
    const image = await workbench(["gpu"], ["libdolly-gpu"]);
    await image.setup(page);
    await page.goto(server.origin + image.path);
    await page.waitForFunction(() => ["ready", "failed"].includes(document.documentElement.dataset.dollyStatus), null, { timeout: 180_000 });
    assert.equal(await page.evaluate(() => document.documentElement.dataset.dollyStatus), "ready");
    await page.evaluate(() => __dolly.waitForInteractiveTerminal(/dolly:[^\n]*\$\s*$/, "shell"));
    const submit = command => page.evaluate(text => __dolly.submit(text), command);
    assert.equal(await submit(`curl -fsS ${server.origin}/fixture/gpu-flood.c -o /tmp/gpu-flood.c && ` +
      "cc -O2 /tmp/gpu-flood.c -ldolly-gpu -o /tmp/gpu-flood"), 0);
    // A busy loop on each CPU, while the program writes for 20 seconds.
    for (let loop = 0; loop < 2; loop++) loops.push(spawn("sh", ["-c", "while :; do :; done"], { stdio: "ignore" }));
    const start = megabytes(webgpu);
    let peak = start;
    const sampling = setInterval(() => { peak = Math.max(peak, megabytes(webgpu)); }, 250);
    const status = await submit("/tmp/gpu-flood 20");
    clearInterval(sampling);
    for (const loop of loops) loop.kill();
    assert.equal(status, 0);
    const written = Number((await page.evaluate(() => __dolly.visibleTerminalText())).match(/GPU flood MB (\d+)/)[1]);
    console.log(`gpu starved: ${firefox ? "firefox" : "chromium"} wrote ${written} MB in 20 s; ` +
      `its WebGPU process from ${start.toFixed(0)} MB to ${peak.toFixed(0)} MB`);
    assert.ok(written >= 1000, `only ${written} MB written`);
    assert.ok(peak - start < 512, `the WebGPU process grew by ${(peak - start).toFixed(0)} MB`);
  } finally {
    for (const loop of loops) loop.kill();
    clearTimeout(deadline);
    await browser.close();
    await server.close();
  }
}
