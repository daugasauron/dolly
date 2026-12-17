// adele, cher's file browser and picker (demos/adele), under solo: `adele pick` over a folder of a
// subfolder and two files picks the file the keys reach (j j Enter: folders come first), two marked
// with --multiple (space, space, Enter), the one / finds, and nothing (status 1) where q cancels.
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
  const pick = async (flags, keys) => {
    const ended = submit(`export DOLLY_WINDOWS=/dev/win; solo > /tmp/solo.out 2>&1 & s=$!; adele pick ${flags} /tmp/files > /tmp/picked; ` +
      "echo $? > /tmp/status; kill $s; wait $s; true");
    ended.catch(() => {});
    await page.waitForFunction(() => __dolly.transport.graphicsActive() && Number(document.documentElement.dataset.frameSequence) > 2,
      undefined, { timeout: 120_000, polling: 100 });
    await sleep(1500);
    for (const key of keys) {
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
  console.log(`adele ${browser}: picked by keys, by marks, by a find; cancelled`);
});
