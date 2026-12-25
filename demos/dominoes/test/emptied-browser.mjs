// A name falls; a swipe that only begins on "Empty floor" leaves it, a press empties it, and "Bring it back" lets it fall on to its end.
import assert from "node:assert/strict";
import { demoTest, shellPrompt } from "../../browser.mjs";

await demoTest("dominoes emptied", { image: "dominoes", webgpu: "window", browser: process.env.DOLLY_BROWSER ?? "chromium", timeout: 280_000 }, async ({ open }) => {
  const { page, prompt, run, start, text } = await open({ prompt: null, viewport: { width: 640, height: 400 } });
  const drawn = () => page.waitForFunction(() => {  // Its picture: the display is its own before it reads keys.
    const picture = document.querySelector("#gpu-display");
    return __dolly.transport.graphicsActive() && picture?.checkVisibility() && picture.width === 640 && picture.height === 400;
  }, null, { timeout: 60_000 });
  await drawn();
  await page.keyboard.press("F10");
  await prompt(shellPrompt);

  const empty = [423, 362], back = [316, 286];
  const falling = start("dominoes -r -n Zoë > /tmp/name");
  await drawn();
  await page.waitForTimeout(5000);
  await page.mouse.move(...empty), await page.mouse.down();
  await page.mouse.move(empty[0], 150, { steps: 10 }), await page.mouse.up();
  await page.waitForTimeout(3000);
  assert.equal(falling.status, null, "it ended at the swipe");
  await page.mouse.click(...empty, { delay: 100 });
  await page.waitForTimeout(50_000);                       // longer than the chain takes: emptied, it waits
  assert.equal(falling.status, null, "the press did not empty the floor");
  await page.mouse.click(...back, { delay: 100 });
  const from = Date.now();
  assert.equal(await falling.done, 0);
  console.log(`the rest of the chain took ${((Date.now() - from) / 1000).toFixed(1)} s`);  // Near 50, the wait above shows nothing.
  await run("clear; cat /tmp/name");
  assert.match(await text(), /dominoes: All 3741 lie\./);
});
