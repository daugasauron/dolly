// When the ENTRY process ends, the page says how in its own element over the
// display and offers a restart: after the last shell exits, after Ctrl+C ends
// a program, and after a program traps (which is not a page failure).
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { browserTest } from "./browser.mjs";
import { siteReference } from "../page/static-asset.mjs";

const { default: catalog } = await import("../dist/dolly-images.json", { with: { type: "json" } });
const hosts = (await readFile(new URL("../Dollyfile-system", import.meta.url), "utf8")).match(/^REQUIRES HOST .*$/gm);
const recipe = rows => ["DOLLY 8", "APPLICATION ending", ...hosts,
  `FROM ${siteReference("Dollyfile-system")} ${catalog.images.find(({ image }) => image === "system").sha256}`, ...rows, ""].join("\n");
const ended = async page => {
  await page.waitForFunction(() => ["exited", "failed"].includes(document.documentElement.dataset.dollyStatus), null, { timeout: 90_000 });
  return page.evaluate(() => ({ status: document.documentElement.dataset.dollyStatus,
    notice: document.querySelector("#image-ended")?.textContent ?? "",
    visible: document.querySelector("#image-ended")?.getBoundingClientRect().height > 0,
    log: document.querySelector("#bootstrap-log").hidden ? "" : document.querySelector("#bootstrap-log").textContent }));
};

await browserTest("ending", { image: "system", timeout: 300_000 }, async ({ name, browser, server, open }) => {
  // The page's element is smaller than the window, as an embedding's may be:
  // the notice is the element's, and its last frame stays above it.
  const { page } = await open({ setup: page => page.addInitScript(() => document.addEventListener("DOMContentLoaded", () =>
    document.head.append(Object.assign(document.createElement("style"),
      { textContent: "#terminal { position: absolute; left: 100px; top: 80px; width: 640px; height: 400px; }" })))) });
  await page.keyboard.type("exit 7\n");
  let end = await ended(page);
  assert.deepEqual([end.status, end.visible, end.log], ["exited", true, ""], end.notice);
  assert.match(end.notice, /\b7\b/);
  assert.deepEqual(await page.evaluate(() => {
    const [element, notice, frame] = ["#terminal", "#image-ended", "#display"].map(selector =>
      Object.fromEntries(Object.entries(document.querySelector(selector).getBoundingClientRect().toJSON())
        .map(([edge, value]) => [edge, Math.round(value)])));
    return [notice.left === element.left && notice.right === element.right && notice.bottom === element.bottom,
      frame.top === element.top && frame.bottom === notice.top];
  }), [true, true], "the notice lies outside the element or over the last frame");
  // The first link starts the image again.
  await page.locator("#image-ended a").first().click();
  await page.waitForFunction(() => document.documentElement.dataset.dollyStatus === "ready");
  assert.equal(await page.locator("#image-ended").count(), 0);
  await page.close();

  const custom = async rows => {
    const page = await browser.newPage();
    await page.addInitScript(source => sessionStorage.setItem("dolly-custom-source", source), recipe(rows));
    await page.goto(server.origin + "/custom/rebuild/");
    return page;
  };
  const loop = await custom(["FILE /etc/dolly/loop.slop", "    while :; do :; done", "ENTRY /bin/slop /etc/dolly/loop.slop"]);
  await loop.waitForFunction(() => globalThis.__dolly?.terminal.foregroundInterruptible(), null, { timeout: 90_000 });
  await loop.keyboard.press("Control+c");
  end = await ended(loop);
  assert.deepEqual([end.status, end.visible, end.log], ["exited", true, ""], end.notice);
  assert.match(end.notice, /SIGINT/);
  await loop.close();

  // The kernel's own endings: one browser shows them.
  if (name !== "chromium") return;
  // SIGKILL never reaches the program: the kernel ends the process itself, as
  // it ends one that Ctrl+C finds before its program has entered. A hundred
  // children that end so inside their own call first, each a call that ends
  // its caller, leave the runtime running.
  const killed = await custom(["FILE /etc/dolly/kill.slop", "    i=0",
    "    while [ $i -lt 100 ]; do sh -c 'kill -9 $$'; i=$((i+1)); done", "    kill -9 $$", "ENTRY /bin/slop /etc/dolly/kill.slop"]);
  end = await ended(killed);
  assert.deepEqual([end.status, end.visible, end.log], ["exited", true, ""], end.notice);
  assert.match(end.notice, /SIGKILL/);
  await killed.close();

  const trap = await custom(["FILE /tmp/trap.c", "    int main(void) { __builtin_trap(); }",
    "SLOP cc /tmp/trap.c -o /usr/bin/trap", "EXPORTS TOOL trap", "ENTRY /usr/bin/trap"]);
  end = await ended(trap);
  assert.deepEqual([end.status, end.visible, end.log], ["exited", true, ""], end.notice);
  assert.match(end.notice, /unreachable/);
});
