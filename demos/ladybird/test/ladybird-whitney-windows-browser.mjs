// Ladybird on whitney under cher, its windows: a click makes the page fullscreen, which gives the page
// the whole window (Ladybird's chrome hidden) and Escape gives the chrome back; then a second
// `ladybird` hands its address to the first and ends, and the first opens it in a second window
// (one profile, one process: two processes would lock its database). On the CPU's display.
// Usage: [DOLLY_BROWSER=firefox] node demos/ladybird/test/ladybird-whitney-windows-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { demoTest } from "../../browser.mjs";
import { waitForDisplay, workbench } from "../../../test/browser.mjs";

const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));
const fixtures = { "whitney-fullscreen.html": "demos/ladybird/test/fixtures/whitney-fullscreen.html",
  "whitney-second.html": "demos/ladybird/test/fixtures/whitney-second.html" };

for (const browser of browsers) await demoTest("ladybird on whitney, its windows",
  { image: "system", server: { fixtures }, browser, timeout: 600_000 }, async ({ server, open }) => {
  const { page, submit, text } = await open({ ...await workbench(["aretha", "gpu", "clipboard", "touch", "dso", "threads"], ["cher-build", "ladybird-whitney", "whitney-fonts"]),
    policy: { rules: [{ origin: server.origin, pathPrefix: "/fixture/", methods: ["GET"] }] } });
  // The shell keeps the page's titles until "back", at most three minutes, then runs the second
  // ladybird (ended after thirty seconds if it has not ended) and waits, at most a minute, for its
  // window; it prints what it saw and ends them.
  const titles = "cut -d' ' -f7- /dev/win/[0-9]*/ctl 2>/dev/null";
  const ended = submit(`export DOLLY_WINDOWS=/dev/win; HOME=/tmp/cher-home cher > /tmp/cher.out 2>&1 & s=$!; mkdir -p /tmp/lb; ` +
    `HOME=/tmp/lb ladybird ${server.origin}/fixture/whitney-fullscreen.html > /tmp/first.out 2>&1 & l=$!; i=0; ready=; full=; back=; ` +
    `while [ $i -lt 900 ]; do t=$(${titles}); case "$t" in ready:*) ready=$t;; full:*) full=$t;; back:*) back=$t; break;; esac; ` +
    `sleep 0.2; i=$((i + 1)); done; ` +
    `HOME=/tmp/lb ladybird ${server.origin}/fixture/whitney-second.html > /tmp/second.out 2>&1 & m=$!; ` +
    `(sleep 30; kill $m 2>/dev/null) & k=$!; wait $m; second=$?; kill $k 2>/dev/null; i=0; ` +
    `while [ $i -lt 300 ]; do case "$(${titles})" in *second*) break;; esac; sleep 0.2; i=$((i + 1)); done; ` +
    `echo "READY $ready"; echo "FULL $full"; echo "BACK $back"; echo "SECOND $second"; ` +
    `echo "WINDOWS $(ls -d /dev/win/[0-9]* | wc -l) $(${titles} | tr '\\n' '|')"; kill $l $s; wait; true`);
  ended.catch(() => {});
  // The page's red in the middle of the display, then a click there and, once it is fullscreen, Escape.
  await waitForDisplay(page, () => {
    const [r, g, b] = displaySnapshot.getContext("2d").getImageData(displaySnapshot.width / 2, displaySnapshot.height / 2, 1, 1).data;
    return Math.abs(r - 0xe0) <= 12 && g <= 0x30 && b <= 0x30;
  }, null, { timeout: 240_000 });
  await sleep(1000);
  const bounds = await page.evaluate(() => {
    const { left, top, width, height } = document.querySelector("#display").getBoundingClientRect();
    return { x: left + width / 2, y: top + height / 2 };
  });
  await page.mouse.click(bounds.x, bounds.y);
  await sleep(3000);
  await page.keyboard.press("Escape");
  await ended;
  const said = await text();
  const line = name => said.split("\n").reverse().find(line => line.startsWith(`${name} `))?.slice(name.length + 1) ?? "";
  const size = name => line(name).match(/:(\d+)x(\d+)/)?.slice(1).map(Number) ?? [0, 0];
  const [ready, full, back] = ["READY", "FULL", "BACK"].map(size);
  assert.ok(ready[1] > 0, `the page's first size: ${said}`);
  assert.ok(full[1] > ready[1] && full[0] >= ready[0], `fullscreen gives the page the chrome's rows too: ${ready} then ${full}; ${said}`);
  assert.deepEqual(back, ready, `Escape gives the chrome back: ${said}`);
  assert.equal(line("SECOND"), "0", `the second ladybird hands its address over and ends: ${said}`);
  assert.match(line("WINDOWS"), /^2 .*second/, `the first opens it in a second window: ${said}`);
  console.log(`ladybird on whitney, its windows ${browser}: ${ready.join("x")}, fullscreen ${full.join("x")}, back; ` +
    `a second ladybird in a second window`);
});
