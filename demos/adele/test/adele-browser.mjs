// adele, cher's file browser and picker (demos/adele), under solo: `adele pick` over a folder of a
// subfolder and two files picks the file the keys reach (j j Enter: folders come first), two marked
// with --multiple (space, space, Enter), the one / finds, and nothing (status 1) where q cancels; with
// the pointer, the third row clicked twice (selected, then picked), and its bar's last button (cancel).
// Usage: [DOLLY_BROWSER=firefox] node demos/adele/test/adele-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { demoTest } from "../../browser.mjs";
import { workbench } from "../../../test/browser.mjs";

const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));

for (const browser of browsers) await demoTest("adele", { image: "system", browser, timeout: 300_000 }, async ({ open }) => {
  const { page, submit, text } = await open(await workbench(["aretha", "gpu", "clipboard", "touch"], ["cher-build", "adele", "whitney-fonts"]));
  assert.equal(await submit("mkdir -p /tmp/files/sub && echo a > /tmp/files/a.txt && echo b > /tmp/files/b.txt"), 0, await text());
  // Each pick under solo, the keys typed once adele's window is there; its output and status kept.
  // The selected row's band and the bar's buttons are drawn raised (#363636): the window's rows and
  // buttons found in a screenshot of its canvas, in the page's pixels from the canvas's corner.
  const raised = async () => {
    const box = await page.evaluate(() => {
      const canvas = document.querySelector("#display"), bounds = canvas.getBoundingClientRect();
      const scale = Math.min(bounds.width / canvas.width, bounds.height / canvas.height);
      return { left: bounds.left + (bounds.width - canvas.width * scale) / 2, top: bounds.top + (bounds.height - canvas.height * scale) / 2,
        width: canvas.width * scale, height: canvas.height * scale };
    });
    const png = (await page.screenshot({ clip: { x: box.left, y: box.top, width: box.width, height: box.height } })).toString("base64");
    const found = await page.evaluate(async png => {
      const image = new Image();
      image.src = `data:image/png;base64,${png}`;
      await image.decode();
      const context = Object.assign(document.createElement("canvas"), { width: image.width, height: image.height }).getContext("2d");
      context.drawImage(image, 0, 0);
      const { data } = context.getImageData(0, 0, image.width, image.height);
      const isRaised = (x, y) => [0x36, 0x36, 0x36].every((value, channel) => Math.abs(data[(y * image.width + x) * 4 + channel] - value) < 6);
      // Runs of raised pixels down the middle column (the selected row) and along the bar's middle.
      const runs = (count, at) => {
        const found = [];
        for (let i = 0, start = -1; i <= count; i++) {
          const on = i < count && at(i);
          if (on && start < 0) start = i;
          if (!on && start >= 0) { found.push([start, i]); start = -1; }
        }
        return found;
      };
      const band = runs(image.height, y => isRaised(Math.floor(image.width / 2), y)).find(([a, b]) => b - a > 10);
      const buttons = band ? runs(image.width, x => isRaised(x, Math.floor(band[0] - (band[1] - band[0]) * 1.5))) : [];
      return { band, buttons };
    }, png);
    return { ...found, box };
  };
  const pick = async (flags, keys) => {
    const ended = submit(`export DOLLY_WINDOWS=/dev/win; solo > /tmp/solo.out 2>&1 & s=$!; adele pick ${flags} /tmp/files > /tmp/picked; ` +
      "echo $? > /tmp/status; kill $s; wait $s; true");
    ended.catch(() => {});
    await page.waitForFunction(() => __dolly.transport.graphicsActive() && Number(document.documentElement.dataset.frameSequence) > 2,
      undefined, { timeout: 120_000, polling: 100 });
    await sleep(1500);
    if (typeof keys === "function") await keys();
    for (const key of typeof keys === "function" ? [] : keys) {
      await page.keyboard.press(key);
      await sleep(150);
    }
    assert.equal(await ended, 0, await text());
    await submit("clear; echo STATUS $(cat /tmp/status); sed 's/^/PICKED /' /tmp/picked");
    const shown = await text();
    return { status: Number(shown.match(/STATUS (\d+)/)?.[1]), picked: [...shown.matchAll(/PICKED (\S+)/g)].map(match => match[1]) };
  };
  assert.deepEqual(await pick("", ["j", "j", "Enter"]), { status: 0, picked: ["/tmp/files/b.txt"] });
  assert.deepEqual(await pick("--multiple", ["j", "Space", "Space", "Enter"]), { status: 0, picked: ["/tmp/files/a.txt", "/tmp/files/b.txt"] });
  assert.deepEqual(await pick("", ["/", "b", ".", "Enter", "Enter"]), { status: 0, picked: ["/tmp/files/b.txt"] });
  assert.deepEqual(await pick("", ["q"]), { status: 1, picked: [] });
  // The pointer: the third row (b.txt) selected by a click, picked by a second; the last button cancels.
  const third = async () => {
    const { band, box } = await raised();
    assert.ok(band, "the selected row is drawn");
    const line = band[1] - band[0];
    const at = [box.left + box.width / 2, box.top + band[0] + 2 * line + line / 2];
    await page.mouse.click(...at);
    await sleep(500);
    await page.mouse.click(...at);
  };
  assert.deepEqual(await pick("", third), { status: 0, picked: ["/tmp/files/b.txt"] });
  const cancel = async () => {
    const { buttons, box } = await raised();
    assert.ok(buttons.length >= 5, `the bar's buttons: ${JSON.stringify(buttons)}`);
    const [left, right] = buttons[buttons.length - 1];
    const { band } = await raised();
    await page.mouse.click(box.left + (left + right) / 2, box.top + band[0] - (band[1] - band[0]) * 1.5);
  };
  assert.deepEqual(await pick("", cancel), { status: 1, picked: [] });
  console.log(`adele ${browser}: picked by keys, by marks, by a find, by clicks; cancelled by a key and by a button`);
});
