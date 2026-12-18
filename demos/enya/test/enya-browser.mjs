// enya, cher's launcher (demos/enya), under solo: two desktop entries ("Mark Run", whose Exec has a %U
// field code, and "Mark Walk") and a program on the PATH without one. "mrun" finds Mark Run by its
// name's letters in order, Tab puts its command in the line and "hello" follows, Enter runs it with
// that; "mark" finds both, the down arrow then Enter runs the second; the program without an entry is
// not offered; Escape runs nothing.
// Usage: [DOLLY_BROWSER=firefox] node demos/enya/test/enya-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { demoTest } from "../../browser.mjs";
import { workbench } from "../../../test/browser.mjs";

const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));

for (const browser of browsers) await demoTest("enya", { image: "system", browser, timeout: 300_000 }, async ({ open }) => {
  const { page, submit, text } = await open(await workbench(["aretha", "gpu", "clipboard", "touch"], ["cher-build", "enya", "whitney-fonts"]));
  assert.equal(await submit("mkdir -p /tmp/bin /usr/share/applications && " +
    "printf '#!/bin/sh\\necho ran $* > /tmp/ran\\n' > /tmp/bin/zz-mark-run && " +
    "printf '#!/bin/sh\\necho walked > /tmp/ran\\n' > /tmp/bin/zz-mark-walk && " +
    "printf '#!/bin/sh\\necho hidden > /tmp/ran\\n' > /tmp/bin/zz-mark-hidden && " +
    "printf '[Desktop Entry]\\nName=Mark Run\\nExec=zz-mark-run %%U\\n' > /usr/share/applications/zz-mark-run.desktop && " +
    "printf '[Desktop Entry]\\nName=Mark Walk\\nExec=zz-mark-walk\\n' > /usr/share/applications/zz-mark-walk.desktop"), 0, await text());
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
  assert.equal(await launch(["mrun", "Tab", "hello", "Enter"]), "ran hello");
  assert.equal(await launch(["mark", "ArrowDown", "Enter"]), "walked");
  assert.equal(await launch(["hidden", "Enter"]), "nothing");
  assert.equal(await launch(["mark", "Escape"]), "nothing");
  console.log(`enya ${browser}: entries found by letters in order, completed and run with an argument, chosen by an arrow; ` +
    "a program without an entry not offered; left");
});
