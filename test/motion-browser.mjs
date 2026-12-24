// motion@0: a phone's page asks its user before anything listens to the device's orientation; after
// Allow a program reads the turn from /dev/motion, and nothing listens once it has closed the file or
// while the page is hidden. A program that ends while it asks takes its question with it. After No (also
// when nena@0 has switched the module off and on), where no sensor answers, on a device no finger
// touches (a desktop) and without the module an open fails, and so does that of a process beside the
// foreground program.
// Chromium's orientation is DevTools' override; in Firefox the events are dispatched by the test.
// Usage: node test/motion-browser.mjs [chromium|firefox ...]
import assert from "node:assert/strict";
import { browserTest, composed, phoneContext } from "./browser.mjs";

// Counts the page's listeners from its document's start.
function countListeners() {
  globalThis.orientationListeners = 0;
  const { addEventListener, removeEventListener } = EventTarget.prototype, held = new Set();
  EventTarget.prototype.addEventListener = function (type, listener, ...rest) {
    if (type.startsWith("deviceorientation")) orientationListeners = held.add(listener).size;
    return addEventListener.call(this, type, listener, ...rest);
  };
  EventTarget.prototype.removeEventListener = function (type, listener, ...rest) {
    if (type.startsWith("deviceorientation") && held.delete(listener)) orientationListeners = held.size;
    return removeEventListener.call(this, type, listener, ...rest);
  };
}

await browserTest("motion", { image: "system", timeout: 300_000, launch: { firefox: { "dom.maxtouchpoints.testing.value": 5 } } }, async ({ name, open }) => {
  async function opened(hosts, context, packages = []) {
    const image = await composed(hosts, packages, { base: "system" });
    const session = await open({ ...image, context, async setup(page) {
      await image.setup(page);
      await page.addInitScript(countListeners);
      // The preference that gives Firefox's phone its touch points gives them to its desktop too.
      if (!context.hasTouch) await page.addInitScript(() => Object.defineProperty(Navigator.prototype, "maxTouchPoints", { get: () => 0 }));
    } });
    const { page, submit, text } = session;
    const cdp = name === "chromium" && await page.context().newCDPSession(page);
    return { ...session, cdp,
      listeners: () => page.evaluate(() => orientationListeners),
      listening: count => page.waitForFunction(count => orientationListeners === count, count),
      question: page.locator("#motion-question"),
      run: async (command, status = 0) => assert.equal(await submit(command), status, await text()),
      hold: (alpha, beta, gamma) => cdp ? cdp.send("DeviceOrientation.setDeviceOrientationOverride", { alpha, beta, gamma })
        : page.evaluate(angles => window.dispatchEvent(new DeviceOrientationEvent("deviceorientation", angles)), { alpha, beta, gamma }) };
  }
  // The page takes no answer in its question's first half second.
  async function answer({ page, question }, label) {
    await question.waitFor();
    await page.waitForTimeout(600);
    await question.locator("button", { hasText: label }).click();
  }

  const phone = await opened(["motion"], phoneContext(name));
  const { page, submit, run, listeners, listening, question, hold, text } = phone;
  assert.equal(await listeners(), 0);
  assert.equal(await question.count(), 0, "nothing is asked before a program opens the file");
  await run("(sleep 0.4; cat /dev/motion 2>/dev/null) & foreground /bin/sleep 1.5");
  assert.equal(await question.count(), 0, "a process beside the foreground program is refused");

  // A question withdrawn with its program gives the focus back.
  const leaving = submit("foreground /bin/slop -c 'exec 3< /dev/motion; sleep 4'");
  leaving.catch(() => {});
  await question.locator("button", { hasText: "Allow" }).focus();
  assert.equal(await leaving, 0, await text());
  await page.waitForFunction(() => document.activeElement.id === "keyboard" && !document.querySelector("#motion-question"));

  const reading = submit("head -n 2 /dev/motion > /tmp/turns");
  reading.catch(() => {});
  await question.waitFor();
  await page.screenshot({ path: `build/motion-${name}-question.png` });
  await hold(0, 90, 0);
  assert.equal(await listeners(), 0, "nothing listens before the answer");
  await answer(phone, "Allow");
  await listening(1);
  assert.equal(await question.count(), 0);
  // Upright; then leaned back by ten degrees: sin 5 and cos 5 about x.
  await hold(0, 90, 0);
  await page.waitForTimeout(200);
  await hold(0, 80, 0);
  assert.equal(await reading, 0, await text());
  await listening(0);
  await run("cat /tmp/turns");
  assert.match(await text(), /^-?0 -?0 -?0 1000\n-87 -?0 -?0 996$/m);

  // Allowed once a page: a second program is given turns at once, and none while the page is hidden.
  const shown = visible => page.evaluate(visible => {
    Object.defineProperty(document, "visibilityState", { configurable: true, get: () => visible ? "visible" : "hidden" });
    document.dispatchEvent(new Event("visibilitychange"));
  }, visible);
  const again = submit("head -n 1 /dev/motion");
  again.catch(() => {});
  await listening(1);
  assert.equal(await question.count(), 0);
  await shown(false);
  await listening(0);
  await shown(true);
  await listening(1);
  await hold(0, 90, 0);
  assert.equal(await again, 0);
  await listening(0);

  // No: the reader is at the file's end, and the file does not open again on this page.
  const refused = await opened(["motion", "nena"], phoneContext(name), ["nena"]);
  const waiting = refused.submit("cat /dev/motion");
  waiting.catch(() => {});
  await refused.question.waitFor();
  await page.waitForTimeout(600);
  // By keyboard, once it has the focus: a key the program took would press no button.
  await refused.question.locator("button", { hasText: "Allow" }).focus();
  await refused.page.keyboard.press("Tab");
  await refused.page.keyboard.press("Enter");
  assert.equal(await waiting, 0);
  assert.equal(await refused.page.evaluate(() => document.activeElement.id), "keyboard");
  await refused.run("cat /dev/motion 2>/dev/null", 1);
  assert.deepEqual([await refused.listeners(), await refused.question.count()], [0, 0]);

  // The No is the page's: the module switched off and on again asks nothing.
  await refused.run("nena disable motion && nena enable motion");
  await refused.run("cat /dev/motion 2>/dev/null", 1);
  assert.deepEqual([await refused.listeners(), await refused.question.count()], [0, 0]);

  // Allowed, and no sensor answers: the reader learns that there is none.
  const still = await opened(["motion"], phoneContext(name));
  const hoping = still.submit("cat /dev/motion");
  hoping.catch(() => {});
  await answer(still, "Allow");
  assert.equal(await hoping, 0);
  await still.run("cat /dev/motion 2>/dev/null", 1);
  assert.equal(await still.listeners(), 0);

  for (const [hosts, context] of [[[], phoneContext(name)], [["motion"], {}]]) {
    const without = await opened(hosts, context);
    await without.run("cat /dev/motion 2>/dev/null", 1);
    assert.deepEqual([await without.listeners(), await without.question.count()], [0, 0]);
  }
});
