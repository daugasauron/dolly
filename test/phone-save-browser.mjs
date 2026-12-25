// A session saved and opened again with a finger alone: once one has touched the page, Save is the last button
// of the row below the image, which stays one line at 390 and 360 pixels. It opens the dialog with the name
// filled in and leaves the phone's keyboard closed; upright and sideways, the keyboard open too, the dialog lies
// within what is left of the screen, and its field and buttons can be reached. The save is in the list of saves,
// whose link opens it. A mouse has no such button, nor has an image without snapshot@0, nor a window smaller than
// the screen; one that fills it has.
// Usage: node test/phone-save-browser.mjs [chromium|firefox ...]
import assert from "node:assert/strict";
import { browserTest, composed, phone, phoneContext } from "./browser.mjs";

const upright = { width: 390, height: 844 };
const ready = frame => frame.waitForFunction(() => document.documentElement.dataset.dollyStatus === "ready", null, { timeout: 120_000 });
const row = frame => frame.evaluate(() => [...document.querySelectorAll("#buttons button")].filter(node => node.checkVisibility())
  .map(node => ({ label: node.textContent, ...node.getBoundingClientRect().toJSON() })));
const labels = async frame => (await row(frame)).map(({ label }) => label);

await browserTest("phone save", { image: "system", timeout: 400_000 }, async ({ name, browser, server, open }) => {
  const shot = (page, what) => process.env.DOLLY_SHOTS ? page.screenshot({ path: `${process.env.DOLLY_SHOTS}/${name}-${what}.png` }) : undefined;
  const context = await browser.newContext({ ...phoneContext(name), viewport: upright }), page = await context.newPage();
  await page.goto(`${server.origin}/system/`);
  await ready(page);
  const { tap, press } = await phone(name, page);
  // A tap where the element is: Firefox's dispatched events click nothing.
  const touch = async selector => {
    const node = page.locator(selector);
    await node.scrollIntoViewIfNeeded();
    const box = await node.boundingBox();
    await tap([box.x + box.width / 2, box.y + box.height / 2]);
    if (name !== "chromium") await node.evaluate(node => { node.focus(); node.click(); });
  };
  assert.deepEqual(await labels(page), []);
  await tap([195, 200]);
  await page.waitForFunction(() => document.querySelector("#buttons").checkVisibility());
  for (const width of [390, 360]) {
    await page.setViewportSize({ width, height: 844 });
    const buttons = await row(page);
    assert.equal(buttons.at(-1).label, "Save");
    assert.ok(buttons.every(({ top }) => top === buttons[0].top) && buttons.at(-1).right <= width, JSON.stringify(buttons));
    await shot(page, `row-${width}`);
  }

  assert.equal(await page.evaluate(() => __dolly.submit("echo kept > /workspace/kept")), 0);
  await press("Save");
  await page.waitForFunction(() => document.querySelector("#session-dialog").open);
  assert.equal(await page.evaluate(() => document.activeElement.id), "session-save");
  assert.equal(await page.inputValue("#session-name"), "system");
  // Upright and sideways, and what the phone's keyboard leaves of either.
  for (const [width, height] of [[390, 844], [390, 500], [360, 400], [844, 390], [844, 190]]) {
    await page.setViewportSize({ width, height });
    for (const id of ["session-name", "session-save", "session-close", "session-list"]) {
      const box = await page.locator(`#${id}`).evaluate(node => { node.scrollIntoView({ block: "nearest" }); return node.getBoundingClientRect().toJSON(); });
      assert.ok(box.left >= 0 && box.top >= 0 && box.right <= width && box.bottom <= height, `${id} at ${width}x${height}: ${JSON.stringify(box)}`);
      assert.ok(box.height >= 44, `${id} is ${box.height} high`);
    }
    await shot(page, `dialog-${width}x${height}`);
  }
  await page.setViewportSize(upright);
  // Closed, nothing is saved, and the button opens it again.
  await touch("#session-close");
  assert.equal(await page.evaluate(() => document.documentElement.dataset.session), undefined);
  await press("Save");
  await touch("#session-name");
  await page.fill("#session-name", "by-finger");
  await touch("#session-save");
  await page.waitForFunction(() => document.documentElement.dataset.sessionStatus === "saved");
  assert.equal(await page.evaluate(() => document.querySelector("#session-dialog").open), false);

  // The list of saves, and the save opened from it.
  await page.goto(`${server.origin}/sessions/`);
  await page.waitForFunction(() => document.documentElement.dataset.sessionsStatus === "ready");
  await shot(page, "sessions");
  assert.ok((await page.locator("#sessions li > a").boundingBox()).y < upright.height, "the saves are below the first screen");
  await touch("#sessions li > a");
  await page.waitForURL(/\/session\/\?name=by-finger$/);
  await ready(page);
  assert.equal(await page.evaluate(() => __dolly.submit("test \"$(cat /workspace/kept)\" = kept")), 0);

  // In a window smaller than the screen no Save, though the finger's keys are there; in one that fills it, Save.
  await page.goto(`${server.origin}/sessions/`);
  await page.evaluate(() => { document.body.innerHTML = '<iframe src="/system/" style="position:fixed;left:0;top:0;width:280px;height:400px;border:0"></iframe>'; });
  await page.waitForFunction(() => document.querySelector("iframe").contentDocument?.documentElement?.dataset.dollyStatus === "ready", null, { timeout: 120_000 });
  const frame = page.frames()[1];
  if (name === "chromium") await tap([100, 100]);
  else await frame.evaluate(() => { for (const type of ["pointerdown", "pointerup"]) document.querySelector("#display").dispatchEvent(new PointerEvent(type, { pointerId: 20, pointerType: "touch", isPrimary: true, clientX: 100, clientY: 100, bubbles: true })); });
  await frame.waitForFunction(() => document.querySelector("#buttons").checkVisibility());
  assert.equal((await labels(frame)).includes("Save"), false);
  await page.evaluate(() => { document.querySelector("iframe").style.width = "100%"; });
  await frame.waitForFunction(() => [...document.querySelectorAll("#buttons button")].some(node => node.textContent === "Save" && node.checkVisibility()));
  await context.close();

  // An image without snapshot@0.
  const without = await open({ ...await composed(["display", "input"], [], { base: "system-tools" }), context: phoneContext(name) });
  await (await phone(name, without.page)).tap([100, 200]);
  await without.page.waitForFunction(() => document.querySelector("#buttons").checkVisibility());
  assert.equal((await labels(without.page)).includes("Save"), false);

  // A mouse, on a page with snapshot@0.
  const desk = await browser.newPage();
  await desk.goto(`${server.origin}/system/`);
  await ready(desk);
  await desk.mouse.click(200, 200);
  await desk.waitForTimeout(300);
  assert.deepEqual(await labels(desk), []);
});
