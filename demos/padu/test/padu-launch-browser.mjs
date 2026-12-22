// Padu as a user first meets it, in a session of cher without it: installed and opened by its tile in
// amy-gui, closed, then opened from enya by its name, and by the arrow in enya's list. Each time its
// window comes up and its daemon runs, and none of it is left once the window is closed.
// Usage: [DOLLY_BROWSER=firefox] node demos/padu/test/padu-launch-browser.mjs
import assert from "node:assert/strict";
import { createServer } from "node:http";
import { mkdir, readFile } from "node:fs/promises";
import { browsers } from "../../browsers.mjs";
import { demoTest } from "../../browser.mjs";
import { workbench } from "../../../test/browser.mjs";

const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));
const evidence = new URL("../../../build/evidence/padu/", import.meta.url).pathname;
await mkdir(evidence, { recursive: true });
const icon = await readFile(new URL("../../../build/padu-sources/padu/apps/web/public/padu.svg", import.meta.url), "utf8");

// What the session's shell says: the terminal cannot be read while windows are shown.
let pageOrigin, reports = [];
const reporter = createServer(async (request, response) => {
  const chunks = [];
  for await (const chunk of request) chunks.push(chunk);
  if (request.method === "POST") reports.push(Buffer.concat(chunks).toString());
  response.writeHead(200, { "access-control-allow-origin": pageOrigin, "access-control-allow-methods": "POST",
    "access-control-allow-headers": request.headers["access-control-request-headers"] ?? "" }).end();
});
await new Promise(resolve => reporter.listen(0, "127.0.0.1", resolve));
const origin = `http://127.0.0.1:${reporter.address().port}`;

for (const browser of browsers) await demoTest("padu launched", { image: "system", browser, timeout: 600_000 }, async ({ server, open }) => {
  pageOrigin = server.origin;
  reports = [];
  const { page, submit, text } = await open({ viewport: { width: 1280, height: 860 },
    ...await workbench(["aretha", "gpu", "clipboard", "touch", "threads", "html", "packages", "audio"],
      ["cher-build", "enya", "amy", "amy-gui", "amy-categories", "whitney-fonts"], { files: { "/home/dolly/padu.svg": icon } }),
    policy: { rules: [{ origin, path: "/report", methods: ["POST"] }] } });
  // "[p]adu": the search is a process too. The session's shell says when the daemon runs and is gone.
  const watch = name => `while ! grep -q '[p]adu-daemon' /proc/processes; do sleep 1; done; report ${name} OPENED; ` +
    `while grep -q '[p]adu' /proc/processes; do sleep 1; done; report ${name} GONE; `;
  // The tile alone, which the amy-categories package is to list.
  const ended = submit(`report() { curl -sS -d "$*" ${origin}/report; }; ` + "command -v padu && report INSTALLED-BEFORE; cp ~/padu.svg /usr/share/amy-categories/icons/ && printf 'Agents\\npadu | Padu\\n' > /usr/share/amy-categories/categories; " +
    `export DOLLY_WINDOWS=/dev/win; cher & cher=$!; ${["TILE", "NAME", "ARROW"].map(watch).join("")}kill $cher; wait; true`);
  ended.catch(() => {});
  const shot = step => page.screenshot({ path: `${evidence}${browser}-launch-${step}.png` });
  const says = async (what, seconds) => {
    for (const deadline = Date.now() + seconds * 1000; !reports.includes(what); await sleep(300))
      if (Date.now() > deadline) { await shot("failed"); assert.fail(`${what}, not after ${seconds} s: ${reports}`); }
  };
  const press = async (...keys) => { for (const key of keys) { await page.keyboard.press(key); await sleep(400); } };
  // cher's keys: the leader, then a for amy-gui, Space for enya, c then q to close a window.
  const close = () => press("Backquote", "c", "q", "Backquote");
  await sleep(8000);
  await press("Backquote", "a");
  await sleep(5000);
  await page.mouse.click(263, 113);
  await sleep(1000);
  await shot("1-tile");
  await page.mouse.click(744, 153);
  await says("TILE OPENED", 90);
  await sleep(6000);
  await shot("2-from-its-tile");
  await close();
  await says("TILE GONE", 30);
  await close();
  await press("Backquote", "Space");
  await sleep(1500);
  await page.keyboard.type("padu");
  await sleep(500);
  await shot("3-enya");
  await press("Enter");
  await says("NAME OPENED", 60);
  await sleep(6000);
  await shot("4-by-its-name");
  await close();
  await says("NAME GONE", 30);
  await press("Backquote", "Space");
  await sleep(1500);
  await shot("5-enya-list");
  await press("ArrowDown", "Enter");
  await says("ARROW OPENED", 60);
  await sleep(6000);
  await shot("6-by-the-arrow");
  await close();
  await says("ARROW GONE", 30);
  assert.equal(await ended, 0, await text());
  assert.ok(!reports.includes("INSTALLED-BEFORE"));
});
reporter.close();
