// Ladybird on whitney (ladybird-whitney, no Qt, no X) under cher: its window shows a served page and
// gives it keys, clicks and the wheel. The page writes what it received into its title, which the
// window carries (its ctl's state line on /dev/win); a page of one colour shows that colour on the
// canvas (whitney's BGRA image the right way round). Then the address line: Ctrl+L, an address
// typed, Enter, and the second page's title and blue. On gpu@0 with a real adapter, and on the CPU.
// Usage: [DOLLY_BROWSER=firefox] node demos/ladybird/test/ladybird-whitney-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { demoTest } from "../../browser.mjs";
import { workbench } from "../../../test/browser.mjs";

const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));
const fixtures = { "whitney-page.html": "demos/ladybird/test/fixtures/whitney-page.html",
  "whitney-second.html": "demos/ladybird/test/fixtures/whitney-second.html" };
const launch = { chromium: [], firefox: { "dom.webgpu.allow-present-without-readback": false } };

for (const browser of browsers) for (const adapter of [true, false]) await demoTest(adapter ? "ladybird on whitney" : "ladybird on whitney on the CPU",
  { image: "system", server: { fixtures }, webgpu: adapter && "window", browser, launch: adapter ? launch[browser] : undefined,
    timeout: 600_000 }, async ({ server, open }) => {
  const { page, submit, text } = await open({ ...await workbench(["gpu", "clipboard", "touch", "dso", "threads"], ["cher-build", "ladybird-whitney", "whitney-fonts"]),
    policy: { rules: [{ origin: server.origin, pathPrefix: "/fixture/", methods: ["GET"] }] } });
  // Ladybird under cher; the shell keeps each title the window takes (its ctl's state line) until the
  // second page's, at most two minutes, then prints them and ends them three seconds on (the second
  // page's blue still on the screen for the check below).
  // cher without the image's keys (~/.config/cher/keys places Ladybird on workspace 2): its window on the one shown.
  const ended = submit(`export DOLLY_WINDOWS=/dev/win; HOME=/tmp/cher-home cher > /tmp/cher.out 2>&1 & s=$!; ` +
    `ladybird ${server.origin}/fixture/whitney-page.html > /tmp/ladybird.out 2>&1 & l=$!; i=0; t=; seen=; ` +
    `while [ $i -lt 600 ]; do t=$(cut -d' ' -f7- /dev/win/[0-9]*/ctl 2>/dev/null); ` +
    `case "$t" in *scroll:true*) seen="$t";; second) break;; esac; sleep 0.2; i=$((i + 1)); done; ` +
    `echo "TITLE $seen"; echo "LAST $t"; sleep 3; kill $l $s; wait; test "$t" = second`);
  ended.catch(() => {});
  await page.waitForFunction(adapter => adapter ? !document.querySelector("#gpu-display").parentElement.hidden && __dolly.gpu.stats?.frames > 2
    : __dolly.transport.graphicsActive() && Number(document.documentElement.dataset.frameSequence) > 2, adapter, { timeout: 180_000, polling: 100 });
  const size = () => page.evaluate(adapter => adapter ? [__dolly.gpu.width, __dolly.gpu.height]
    : [document.querySelector("#display").width, document.querySelector("#display").height], adapter);
  const at = (x, y) => page.evaluate(([x, y, adapter]) => {
    const canvas = document.querySelector(adapter ? "#gpu-display" : "#display");
    const bounds = (adapter ? canvas.parentElement : canvas).getBoundingClientRect();
    const { width, height } = adapter ? __dolly.gpu : canvas, scale = Math.min(bounds.width / width, bounds.height / height);
    return [bounds.left + (bounds.width - width * scale) / 2 + x * scale, bounds.top + (bounds.height - height * scale) / 2 + y * scale];
  }, [x, y, adapter]);
  const colour = async (x, y) => {
    const [left, top] = await at(x, y);
    const png = (await page.screenshot({ clip: { x: left, y: top, width: 1, height: 1 } })).toString("base64");
    return page.evaluate(async png => {
      const image = new Image();
      image.src = `data:image/png;base64,${png}`;
      await image.decode();
      const context = Object.assign(document.createElement("canvas"), { width: 1, height: 1 }).getContext("2d");
      context.drawImage(image, 0, 0);
      return [...context.getImageData(0, 0, 1, 1).data.subarray(0, 3)];
    }, png);
  };
  const [width, height] = await size();
  // The page's red, below the chrome.
  for (let tried = 0; ; tried++) {
    const seen = await colour(width / 2, height / 2);
    if (Math.abs(seen[0] - 0xe0) <= 12 && seen[1] <= 0x30 && seen[2] <= 0x30) break;
    // The terminal is under cher's screen until the shell ends cher: its text comes after.
    if (tried >= 600) {
      await ended.catch(() => {});
      assert.fail(`the page's red never shown: ${seen} at ${width / 2},${height / 2} of ${width}x${height}; ${await text()}`);
    }
    await sleep(100);
  }
  // A click, a key and a notch of the wheel, each in the page's title.
  await page.mouse.click(...await at(width / 2, height / 2));
  await page.keyboard.press("KeyQ");
  for (let notch = 0; notch < 3; notch++) {
    await page.mouse.wheel(0, 200);
    await sleep(300);
  }
  // The address line: the second page typed into it.
  await sleep(1000);
  await page.keyboard.press("Control+KeyL");
  await page.keyboard.type(`${server.origin}/fixture/whitney-second.html`);
  await page.keyboard.press("Enter");
  for (let tried = 0; ; tried++) {
    const seen = await colour(width / 2, height / 2);
    if (seen[0] <= 0x30 && Math.abs(seen[1] - 0x50) <= 12 && Math.abs(seen[2] - 0xc0) <= 12) break;
    if (tried >= 600) {
      await ended.catch(() => {});
      assert.fail(`the second page's blue never shown: ${seen}; ${await text()}`);
    }
    await sleep(100);
  }
  assert.equal(await ended, 0, await text());
  const seen = (await text()).split("\n").reverse().find(line => line.startsWith("TITLE ")) ?? "";
  const [, viewport] = seen.match(/ready (\d+x\d+)/) ?? [];
  assert.ok(viewport, `the page's size: ${seen}`);
  assert.match(seen, /click:\d+,\d+:1/, "the click");
  assert.match(seen, /key:KeyQ:q/, "the key");
  console.log(`ladybird on whitney ${browser}${adapter ? "" : " on the CPU"}: the page red at ${width}x${height}, its viewport ${viewport}; ${seen}`);
});
