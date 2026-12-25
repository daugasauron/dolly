// A program sees every key and tap, so it can ask for a file just before the user's next one. No key or press meant for
// the program opens the browser's file dialog, whose file goes to the program at once: not while the user types or
// clicks on through twenty of the page's dialogs, not a key held since before. A user who waits a moment chooses by
// keyboard or by mouse, and Escape says no at once.
// Usage: node test/upload-keys-browser.mjs [chromium|firefox|webkit ...]
import assert from "node:assert/strict";
import { answerable, browserTest, workbench } from "./browser.mjs";
import { UPLOAD_CANCEL_QUIET_MILLISECONDS } from "../host/upload/transport.mjs";

const SHOWINGS = 20;

await browserTest("upload keys", { image: "system", timeout: 240_000 }, async ({ name, open }) => {
  const { page, submit, text } = await open(await workbench());
  const picker = page.locator("#file-upload[open]"), field = picker.locator("input");
  let opened = 0;
  page.on("filechooser", () => { opened++; });
  await page.evaluate(() => {
    globalThis.showings = 0;
    new MutationObserver(records => { showings += records.flatMap(({ addedNodes }) => [...addedNodes]).filter(({ id }) => id === "file-upload").length; })
      .observe(document.querySelector("#keyboard").parentElement, { childList: true });
  });
  // What is typed beside a dialog waits for the terminal's next reader: cat takes it, not the shell.
  async function typedAway(status) {
    await page.keyboard.press("Enter");
    await page.keyboard.press("Control+d");
    assert.equal(await status, 0, await text());
  }
  const shows = () => page.evaluate(() => showings);
  // One dialog after the other, each for a second: the program that asked ends, and another asks soon.
  async function through(what, press) {
    await page.evaluate(() => { showings = 0; });
    let presses = 0;
    const status = submit(`for n in $(seq ${SHOWINGS}); do upload /tmp/chosen & asking=$!; sleep 1; kill $asking; wait $asking; sleep 0.3; done; cat > /dev/null`);
    status.catch(() => {});
    while (!opened && (await shows() < SHOWINGS || await picker.count())) { await press(presses++); await page.waitForTimeout(40); }
    console.log(`upload keys: ${name}, ${what}: ${presses} presses, ${await shows()} dialogs, the browser's file dialog ${opened} times`);
    assert.equal(opened, 0, `${what} opened the browser's file dialog`);
    await typedAway(status);
    assert.equal(await shows(), SHOWINGS);
  }
  const typed = ["l", "Tab", "Enter", "Space", "s", "Enter", "Tab", "Space"];
  await through("typing on", count => page.keyboard.press(typed[count % typed.length]));

  // Where the file field stands, once it has been seen.
  const looking = submit("upload /tmp/chosen");
  await picker.waitFor();
  const { x, y, height } = await field.boundingBox();
  assert.equal(await page.evaluate(() => document.activeElement.id), "file-upload", "a control has the focus");
  await page.keyboard.press("Escape");
  assert.equal(await looking, 1);
  await page.waitForTimeout(UPLOAD_CANCEL_QUIET_MILLISECONDS);
  await through("clicking on", () => page.mouse.click(x + 40, y + height / 2));

  // A key held since before the dialog came, let go long after, with the focus on the field.
  for (const [key, repeats] of [["Space", false], ["Space", true], ["Enter", true]]) {
    const status = submit("upload /tmp/chosen; cat > /dev/null");
    status.catch(() => {});
    await page.keyboard.down(key);
    await field.focus();
    for (let count = 0; count < 20; count++) {
      if (repeats) await page.keyboard.down(key);
      await page.waitForTimeout(50);
    }
    await page.keyboard.up(key);
    await page.waitForTimeout(200);
    assert.equal(opened, 0, `${key} held opened the browser's file dialog`);
    await page.keyboard.press("Escape");
    await picker.waitFor({ state: "detached" });
    await typedAway(status);
    await page.waitForTimeout(UPLOAD_CANCEL_QUIET_MILLISECONDS);
  }

  // Someone who waits a moment.
  const choices = {
    async keyboard() {
      await page.keyboard.press("Tab");
      assert.equal(await field.evaluate(input => input === document.activeElement), true, "Tab leads to the field");
      await answerable(page);
      await page.keyboard.press("Enter");
    },
    mouse: () => field.click(),
  };
  for (const [way, choose] of Object.entries(choices)) {
    const status = submit(`upload /tmp/by-${way}`);
    await picker.waitFor();
    await answerable(page);
    const [chooser] = await Promise.all([page.waitForEvent("filechooser", { timeout: 10_000 }), choose()]);
    await chooser.setFiles({ name: "note.txt", mimeType: "text/plain", buffer: Buffer.from(way) });
    assert.equal(await status, 0, await text());
    assert.equal(await submit(`test "$(cat /tmp/by-${way})" = ${way}`), 0);
  }
});
