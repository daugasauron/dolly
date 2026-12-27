// Threads started and ended in turn, ten at once: fifteen processes of 1000, in Chrome or the
// installed Firefox on the private X display DISPLAY names. Each round's threads run on the eight
// Workers the last round's left and two new ones (page/process-supervisor.mjs parkedThreadWorkers):
// in Firefox 159 a Worker's new Worker() could wait for good while Workers it made ended, after a
// thousand threads or so (tasks/20261117-122407-godot-firefox-start). Then Chrome on Linux once
// more with its data limited to 6 GiB (prlimit), as its sandbox limits a renderer's on a machine of
// about that much memory: a threaded program gets what the browser commits, and its threads start
// (tasks/20261120-091037-photocraft-thread-eagain). Then with room for 2 GiB of memory and 100 MiB more, too
// little for its threads' Workers beside it: it gets less, and the page lives. Firefox sets its processes no such limit (the
// kernel's overcommit heuristic weighs each allocation alone, not their sum): under prlimit,
// Firefox 162's page, 3.4 GiB beside a threaded process, outgrows 6 GiB once the process has 4.
//   node test/thread-workers-browser.mjs chromium|firefox
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { chromium } from "playwright-core";
import { launchInstalledFirefox, putFixture } from "./browser.mjs";
import { startBrowserServer } from "./browser-server.mjs";

const [name = "chromium", limited] = process.argv.slice(2);
assert.ok(["chromium", "firefox"].includes(name));
const server = await startBrowserServer(new URL("..", import.meta.url).pathname, "system");
const browser = name === "firefox" ? await launchInstalledFirefox({ "dom.webgpu.enabled": false })
  : await chromium.launch({ channel: "chrome", headless: false, args: ["--no-sandbox", "--ozone-platform=x11"] });
// The page's process, the largest below this one, and the bytes of data that its limit counts.
function renderer() {
  const parents = new Map(), found = [];
  for (const line of execFileSync("ps", ["-eo", "pid=,ppid=,args="], { encoding: "utf8" }).split("\n")) {
    const [, pid, parent, command] = /^\s*(\d+)\s+(\d+)\s+(.*)$/.exec(line) ?? [];
    parents.set(pid, parent);
    if (command?.includes("--type=renderer")) found.push(pid);
  }
  const below = pid => pid === String(process.pid) || parents.has(pid) && below(parents.get(pid));
  return found.filter(below).map(pid => ({ pid, data: 1024 * Number(/^VmData:\s+(\d+)/m.exec(readFileSync(`/proc/${pid}/status`, "utf8"))[1]) }))
    .sort((a, b) => b.data - a.data)[0];
}
const deadline = setTimeout(() => void browser.close(), 300_000);
try {
  const page = await browser.newPage();
  page.setDefaultTimeout(0);
  await page.goto(`${server.origin}/system/`);
  await page.waitForFunction(() => window.__dolly?.waitForInteractiveTerminal, null, { polling: 250 });
  await page.evaluate(() => __dolly.waitForInteractiveTerminal(/dolly:[^\n]*\$\s*$/, "shell"));
  const submit = command => page.evaluate(text => __dolly.submit(text), command);
  const screen = () => page.evaluate(() => __dolly.visibleTerminalText());
  await putFixture(submit, "/tmp/churn.c", "test/fixtures/thread-churn.c");
  assert.equal(await submit("cc -O1 -pthread /tmp/churn.c -o /tmp/churn"), 0, await screen());
  const started = performance.now(), runs = limited ? 1 : 15;
  for (let run = 0; run < runs; run++) assert.equal(await submit("/tmp/churn 100 10"), 0, await screen());
  assert.match(await screen(), /^1000 threads started and ended$/m);
  if (limited) {
    const { pid, data } = renderer();
    execFileSync("prlimit", [`--pid=${pid}`, `--data=${data + 2148 * 2 ** 20}:`]);
    assert.equal(await submit("/tmp/churn 100 10"), 0, await screen());
  }
  console.log(`thread workers: ${name}${limited ? " with 6 GiB of data" : ""} passed, ${runs * 1000} threads in ` +
    `${((performance.now() - started) / 1000).toFixed(1)}s`);
} finally {
  clearTimeout(deadline);
  await browser.close();
  await server.close();
}
if (!limited && name === "chromium" && process.platform === "linux") {
  execFileSync("prlimit", [`--data=${6 * 2 ** 30}`, process.execPath, process.argv[1], name, "limited"], { stdio: "inherit" });
}
