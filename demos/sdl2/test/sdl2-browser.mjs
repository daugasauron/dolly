// The sdl2 package installed on `system`: a source build, RGB565 presentation,
// text and key input, clicks, pointer presence and blur; on a phone's page two
// fingers, each a finger of its own. Usage: node demos/sdl2/test/sdl2-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { demoTest, framePoint, installProbe, waitForDisplay } from "../../browser.mjs";
import { compose, phone, phoneContext } from "../../../test/browser.mjs";

for (const browser of browsers) await demoTest("sdl2", { browser, image: "sdl2", timeout: 600_000,
  server: { fixtures: { "sdl2-probe.c": "demos/sdl2/test/fixtures/sdl2-probe.c" } } }, async ({ server, open }) => {
  const session = { ...await installProbe("curl", "sdl2"),
    policy: { rules: [{ origin: server.origin, pathPrefix: "/fixture/", methods: ["GET"] }] } };
  const build = `mkdir /tmp/dolly-sdl2 && cd /tmp/dolly-sdl2 && curl -fsS ${server.origin}/fixture/sdl2-probe.c -o probe.c && cc -O0 -I/usr/include/SDL2 probe.c -o probe -lSDL2 -lm`;
  const { page, run, start } = await open(session);
  // Keys with layout-specific text and repeats: Chrome's own key events; in Firefox Playwright's
  // keyboard (a repeated down is a repeat), and the page's key events for text off its layout.
  const cdp = browser === "chromium" && await page.context().newCDPSession(page);
  const held = { 8: "Shift", 2: "Control", 4: "Meta" };
  const key = async ({ modifiers = 0, ...event }) => {
    if (!cdp) {
      const combination = [...Object.entries(held).filter(([bit]) => modifiers & bit).map(([, name]) => name), event.code || event.key];
      if (!event.text || /^[\x20-\x7e]$/.test(event.text)) return page.keyboard.press(combination.join("+"));
      return page.evaluate(({ key, code }) => {
        const keyboard = document.querySelector("#keyboard");
        for (const type of ["keydown", "keyup"]) keyboard.dispatchEvent(new KeyboardEvent(type, { key, code, bubbles: true }));
      }, { key: event.text, code: event.code });
    }
    await cdp.send("Input.dispatchKeyEvent", { type: "keyDown", modifiers, ...event });
    await cdp.send("Input.dispatchKeyEvent", { type: "keyUp", modifiers, ...event, text: undefined });
  };
  const repeat = async () => {
    if (!cdp) {
      await page.keyboard.down("KeyX");
      await page.keyboard.down("KeyX");
      return page.keyboard.up("KeyX");
    }
    await cdp.send("Input.dispatchKeyEvent", { type: "keyDown", key: "x", code: "KeyX", text: "x" });
    await cdp.send("Input.dispatchKeyEvent", { type: "keyDown", key: "x", code: "KeyX", text: "x", autoRepeat: true });
    await cdp.send("Input.dispatchKeyEvent", { type: "keyUp", key: "x", code: "KeyX" });
  };
  const displayActive = () => page.waitForFunction(() => __dolly.transport.graphicsActive());
  await run(build);
  await run("./probe && ./probe");

  let probe = start("./probe input");
  await displayActive();
  await waitForDisplay(page, () => {
    const canvas = document.querySelector("canvas");
    if (canvas.width !== 320 || canvas.height !== 240) return false;
    const context = displaySnapshot.getContext("2d");
    return JSON.stringify([[80, 60], [240, 60], [80, 180], [240, 180]].map(([x, y]) => [...context.getImageData(x, y, 1, 1).data]))
      === "[[255,0,0,255],[0,255,0,255],[0,0,255,255],[255,255,255,255]]";
  });
  const quarter = await framePoint(page, 80, 60);
  await page.mouse.click(...quarter);
  await page.mouse.click(...quarter, { button: "right" });
  await key({ key: "a", code: "KeyA", windowsVirtualKeyCode: 65 });
  for (const [text, code, modifiers] of [["B", "KeyB", 8], ["!", "Digit1", 8], ["é", "KeyE", 0], ["😀", "", 0]]) {
    await key({ key: text, code, modifiers, text });
  }
  await repeat();
  // Shortcuts, dead keys and navigation produce no text (Playwright's keyboard has no dead key).
  for (const [name, code, modifiers] of [["d", "KeyD", 2], ["k", "KeyK", 4], ["Dead", "Quote", 0], ["ArrowLeft", "ArrowLeft", 0]]) {
    if (cdp || name !== "Dead") await key({ key: name, code, modifiers });
  }
  // An input method's composition, in the textarea the bar's Keyboard focuses on a phone: a key
  // pressed while composing types nothing, and the program reads the text it ends with alone.
  await page.locator("#keyboard").focus();
  await page.evaluate(() => {
    const keyboard = document.querySelector("#keyboard");
    keyboard.dispatchEvent(new KeyboardEvent("keydown", { key: "e", code: "KeyE", isComposing: true, bubbles: true }));
    keyboard.dispatchEvent(new KeyboardEvent("keyup", { key: "e", code: "KeyE", isComposing: true, bubbles: true }));
  });
  await compose(page, "日本語", ["にほんご", "日本"]);
  assert.equal(await page.evaluate(() => __dolly.input(" ✓")), true);
  await page.keyboard.press("Escape");
  assert.equal(await probe.done, 0);
  await page.waitForFunction(() => !__dolly.transport.graphicsActive());

  probe = start("./probe presence");
  await displayActive();
  for (const x of [100, -10, 100]) await page.mouse.move(x, 100);
  await page.keyboard.down("ArrowRight");
  await page.mouse.down();
  await page.evaluate(() => window.dispatchEvent(new Event("blur")));
  await page.keyboard.press("Escape");
  assert.equal(await probe.done, 0, "focus loss must release held keys and buttons");
  await page.mouse.up();
  await page.keyboard.up("ArrowRight");
  await run("cd / && rm -rf /tmp/dolly-sdl2");
  await page.close();

  const touched = await open({ ...session, device: phoneContext(browser) });
  await touched.run(build);
  probe = touched.start("./probe fingers");
  await touched.page.waitForFunction(() => __dolly.transport.graphicsActive() && document.querySelector("canvas").width === 320);
  const { fingers } = await phone(browser, touched.page);
  const apart = async spread => [await framePoint(touched.page, 160 - spread, 120), await framePoint(touched.page, 160 + spread, 120)];
  await fingers("touchStart", await apart(20));
  for (const spread of [40, 60, 80, 100]) await fingers("touchMove", await apart(spread));
  await fingers("touchEnd", await apart(100));
  assert.equal(await probe.done, 0, "two fingers");
});
