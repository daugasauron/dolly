// enya, cher's launcher (demos/enya), under solo, two scripts on the PATH: "zmrk" finds zz-mark-run (its
// letters in order), Tab puts its name in the line and "hello" follows, Enter runs it with that; "zzmark"
// finds both, the shorter first, and the down arrow then Enter runs zz-mark-walk; Escape runs nothing.
// Usage: [DOLLY_BROWSER=firefox] node demos/enya/test/enya-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { demoTest } from "../../browser.mjs";
import { workbench } from "../../../test/browser.mjs";

const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));

for (const browser of browsers) await demoTest("enya", { image: "system", browser, timeout: 300_000 }, async ({ open }) => {
  const { page, submit, text } = await open(await workbench(["aretha", "gpu", "clipboard", "touch"], ["cher-build", "enya", "whitney-fonts"]));
  assert.equal(await submit("mkdir -p /tmp/bin && printf '#!/bin/sh\\necho ran $* > /tmp/ran\\n' > /tmp/bin/zz-mark-run && " +
    "printf '#!/bin/sh\\necho walked > /tmp/ran\\n' > /tmp/bin/zz-mark-walk"), 0, await text());
  // enya under solo, the keys typed once its window is there; what ran, if anything.
  const launch = async keys => {
    const ended = submit("rm -f /tmp/ran; export DOLLY_WINDOWS=/dev/win PATH=/tmp/bin:$PATH; solo > /tmp/solo.out 2>&1 & s=$!; " +
      "enya; sleep 1; kill $s; wait $s; true");
    ended.catch(() => {});
    await page.waitForFunction(() => __dolly.transport.graphicsActive() && Number(document.documentElement.dataset.frameSequence) > 2,
      undefined, { timeout: 120_000, polling: 100 });
    await sleep(1500);
    for (const key of keys) {
      if (key.length > 1 && !/^[A-Z]/.test(key)) await page.keyboard.type(key);
      else await page.keyboard.press(key);
      await sleep(150);
    }
    assert.equal(await ended, 0, await text());
    await submit("clear; echo RAN $(cat /tmp/ran 2>/dev/null || echo nothing)");
    return (await text()).match(/RAN (.*)/)?.[1].trim();
  };
  assert.equal(await launch(["zmrk", "Tab", "hello", "Enter"]), "ran hello");
  assert.equal(await launch(["zzmark", "ArrowDown", "Enter"]), "walked");
  assert.equal(await launch(["zz", "Escape"]), "nothing");
  console.log(`enya ${browser}: found by letters in order, completed and run with an argument, chosen by an arrow; left`);
});
