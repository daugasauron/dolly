// GridCraft and DeckCraft ask before they save over a file that would lose something (kept.rs): a GOV.UK
// workbook with grouped drawings, and an Apache POI presentation with dates on its notes pages, opened on
// gpu@0 on the private X display DISPLAY names. Escape writes nothing, the first button writes a copy that
// has the edit and leaves the file as it was, the second one writes the file; after that answer it does not
// ask again. The command line writes the same loss on stderr.
// Usage: [DOLLY_BROWSER=firefox] node demos/craft/test/kept-gpu-browser.mjs
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { shownShades } from "../../../test/browser.mjs";
import { delay, demoTest, shellPrompt } from "../../browser.mjs";
import { browsers } from "../../browsers.mjs";

const apps = [
  { app: "gridcraft", image: "gridcraft-sales", file: "transactions.xlsm", loses: "drawn shapes",
    url: "https://assets.publishing.service.gov.uk/media/5f8d9522e90e0727cb0fb193/Transaction__List.xlsm",
    sha256: "574ebe87927526efba8475e6cbba88f2daa3c97bbda2d4885a3a6c77b43a9501",
    edit: async page => { await page.keyboard.press("F5"); await delay(1500); await page.keyboard.type("AZ900", { delay: 30 });
      await page.keyboard.press("Enter"); await delay(1000); await page.keyboard.type("4711", { delay: 30 }); await page.keyboard.press("Enter"); },
    edited: file => `test "$(gridcraft-cli eval '=AZ900' --in '${file}')" = 4711` },
  { app: "deckcraft", image: "deckcraft-aurora", file: "comments.pptx", loses: "notes pages",
    url: "https://raw.githubusercontent.com/apache/poi/ecfbf38970c73cc48e33dab65238af509dfbe74a/test-data/slideshow/45545_Comment.pptx",
    sha256: "0295a51f63150e3ee680154d07dab88062ba2306030b790561f85436f3ded7c8",
    // Home's New Slide: its key, Ctrl+Shift+N, is Chrome's. The file has 11.
    edit: page => page.mouse.click(194, 92),
    edited: file => `test "$(deckcraft-cli info '${file}' | grep -c '"animations"')" = 12` },
];

for (const browser of browsers) for (const { app, image, file, loses, url, sha256, edit, edited } of apps) {
  const cached = execFileSync("bash", ["scripts/fetch-verified-file.sh", url, sha256, `.cache/company-files/${sha256}`], { encoding: "utf8" }).trim();
  // Firefox's frames are read back, as wordcraft-gpu-browser.mjs has them.
  const launch = browser === "firefox" ? { "dom.webgpu.allow-present-without-readback": false } : [];
  await demoTest(`${app} asks before a loss`, { image, browser, webgpu: "window", launch, timeout: 600_000,
    server: { fixtures: { [file]: cached } } }, async ({ open }) => {
    const errors = [];
    const { page, run, prompt } = await open({ prompt: null, viewport: { width: 1600, height: 900 }, setup: page => {
      page.on("pageerror", error => errors.push(error.message));
      page.on("console", message => { if (message.text().startsWith("Dolly GPU:")) errors.push(message.text()); });
    } });
    // The question is dark all over, the program's window with a document is not.
    const darkness = async () => (await shownShades(page, { x: 0, y: 0, width: 1600, height: 900 })).dark;
    const shows = async (question, what) => {
      for (const end = Date.now() + 120_000; (await darkness() > 0.95) !== question; await delay(250)) {
        if (Date.now() < end) continue;
        await page.screenshot({ path: `build/${app}-asks-${browser}-failed.png` });
        assert.fail(what);
      }
      await delay(1000);
    };
    const close = async () => {
      await page.keyboard.press("Control+Alt+w");
      await page.waitForFunction(() => !__dolly.gpu.active, null, { polling: 250 });
      await prompt(shellPrompt);
    };
    const opened = async () => {
      void page.evaluate(command => { __dolly.submit(command); }, `${app} ${file}`);
      await page.waitForFunction(() => __dolly.gpu.active, null, { polling: 250 });
      await shows(false, `${app} shows ${file}`);
      await delay(4000);
      // GridCraft's notice of what it skipped, DeckCraft's of a missing font.
      await page.keyboard.press("Escape");
      await delay(500);
      await edit(page);
      await delay(2000);
      await page.keyboard.press("Control+s");
      await shows(true, `${app} asks`);
    };
    const answer = async keys => {
      for (const key of keys) { await page.keyboard.press(key); await delay(300); }
      await shows(false, `${app} is back`);
      await delay(3000);
    };

    await shows(false, `${app} is open`);
    await close();
    await run("mkdir /tmp/kept && cd /tmp/kept");
    const sent = page.evaluate(command => __dolly.submit(command), `upload /tmp/kept/${file}`);
    await page.locator("#file-upload[open] input").setInputFiles(cached);
    assert.equal(await sent, 0);
    await run(`cp ${file} original`);
    await run(`${app}-cli convert ${file} converted.${file.split(".").pop()} 2>&1 | grep '^Not kept from .*${loses}'`);

    await opened();
    await page.screenshot({ path: `build/${app}-asks-${browser}.png` });
    await answer(["Escape"]);
    // GridCraft says that nothing was saved.
    await page.keyboard.press("Escape");
    await delay(1000);
    await page.keyboard.press("Control+s");
    await shows(true, `${app} asks again after no answer`);
    await answer(["Enter"]);
    await close();
    await run(`cmp ${file} original`);
    const copy = file.replace(".", " (copy).");
    await run(edited(copy));

    await opened();
    await answer(["Tab", "Enter"]);
    await page.keyboard.press("Control+s");
    await delay(4000);
    assert.ok(await darkness() < 0.95, `${app} asks once`);
    await close();
    await run(edited(file));
    assert.deepEqual(errors, [], "no WebGPU or page errors");
  });
}
