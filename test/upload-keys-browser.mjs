// A program sees every key and tap, so it can ask for a file just before the user's next one. No key or press meant for
// the program opens the browser's file dialog, whose file goes to the program at once: not while the user types or
// clicks on through twenty of the page's dialogs, not a key held since before. A user who waits a moment chooses by
// keyboard or by mouse, and Escape says no at once.
// Usage: node test/upload-keys-browser.mjs [chromium|firefox|webkit ...]
import assert from "node:assert/strict";
import { answerable, browserTest, workbench } from "./browser.mjs";
import { UPLOAD_CANCEL_QUIET_MILLISECONDS } from "../host/upload/transport.mjs";

const SHOWINGS = 20;

await browserTest("upload keys", { image: "system", timeout: 280_000 }, async ({ name, open }) => {
  // A page for each part: what is typed beside a dialog is the terminal's, and its shell would run it before the next command.
  async function part(run) {
    const { page, submit, text } = await open(await workbench());
    const picker = page.locator("#file-upload[open]"), opened = [];
    page.on("filechooser", chooser => opened.push(chooser));
    // Its status is what the part looks at, if anything; the page may be closed before there is one.
    const asks = command => { const status = submit(command); status.catch(() => {}); return status; };
    await run({ page, picker, field: picker.locator("input"), opened, asks, text });
    await page.close();
  }
  // One dialog after the other, each for a second: the program that asked ends, and another asks soon.
  async function through({ page, picker, opened, asks }, what, press) {
    await page.evaluate(() => {
      globalThis.showings = 0;
      new MutationObserver(records => { showings += records.flatMap(({ addedNodes }) => [...addedNodes]).filter(({ id }) => id === "file-upload").length; })
        .observe(document.querySelector("#keyboard").parentElement, { childList: true });
    });
    const shows = () => page.evaluate(() => showings);
    let presses = 0;
    asks(`for n in $(seq ${SHOWINGS}); do upload /tmp/chosen & asking=$!; sleep 1; kill $asking; wait $asking; sleep 0.3; done`);
    while (!opened.length && (await shows() < SHOWINGS || await picker.count())) { await press(presses++); await page.waitForTimeout(40); }
    console.log(`upload keys: ${name}, ${what}: ${presses} presses, ${await shows()} dialogs, the browser's file dialog ${opened.length} times`);
    assert.equal(opened.length, 0, `${what} opened the browser's file dialog`);
  }

  const typed = ["l", "Tab", "Enter", "Space", "s", "Enter", "Tab", "Space"];
  await part(shown => through(shown, "typing on", count => shown.page.keyboard.press(typed[count % typed.length])));

  await part(async shown => {
    const { page, picker, field, asks } = shown;
    // Where the file field stands, once it has been seen.
    const looking = asks("upload /tmp/chosen");
    await picker.waitFor();
    const { x, y, height } = await field.boundingBox();
    assert.equal(await page.evaluate(() => document.activeElement.id), "file-upload", "a control has the focus");
    await page.keyboard.press("Escape");
    assert.equal(await looking, 1);
    await page.waitForTimeout(UPLOAD_CANCEL_QUIET_MILLISECONDS);
    await through(shown, "clicking on", () => page.mouse.click(x + 40, y + height / 2));
  });

  // A key held since before the dialog came, let go long after, with the focus on the field.
  for (const [key, repeats] of [["Space", false], ["Space", true], ["Enter", true]]) await part(async ({ page, picker, field, opened, asks }) => {
    asks("upload /tmp/chosen");
    await page.keyboard.down(key);
    await field.focus();
    for (let count = 0; count < 20; count++) {
      if (repeats) await page.keyboard.down(key);
      await page.waitForTimeout(50);
    }
    await page.keyboard.up(key);
    await page.waitForTimeout(200);
    assert.equal(opened.length, 0, `${key} held opened the browser's file dialog`);
    await page.keyboard.press("Escape");
    await picker.waitFor({ state: "detached" });
  });

  // Someone who waits a moment.
  await part(async ({ page, picker, field, asks, text }) => {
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
      const status = asks(`upload /tmp/by-${way}`);
      await picker.waitFor();
      await answerable(page);
      const [chooser] = await Promise.all([page.waitForEvent("filechooser", { timeout: 10_000 }), choose()]);
      await chooser.setFiles({ name: "note.txt", mimeType: "text/plain", buffer: Buffer.from(way) });
      assert.equal(await status, 0, await text());
      assert.equal(await asks(`test "$(cat /tmp/by-${way})" = ${way}`), 0);
    }
  });
});
