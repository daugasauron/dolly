// X clients read the text a US keyboard's keys cannot type, as a program holding the lease does
// (demos/sdl2/test/sdl2-browser.mjs): é and an emoji typed with a key, an input method's
// composition and the page's text reach the command line of Ghostty's shell on the desktop, each
// once, and a dead key or a key an input method takes types nothing there. So does a composition
// of more new characters than the X server has spare keys to bind them to (demos/x11/xsdl/sdl.c).
// Usage: [DOLLY_BROWSER=firefox] node demos/desktop/test/desktop-text-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { demoTest, shellPrompt } from "../../browser.mjs";
import { compose } from "../../../test/browser.mjs";
import { click, closeStartBrowser, ghostty, taskbar, type, until } from "./gpu-desktop.mjs";

// The iroha: forty-seven kana, each once.
const iroha = "いろはにほへとちりぬるをわかよたれそつねならむうゐのおくやまけふこえてあさきゆめみしゑひもせす";

for (const browser of browsers) await demoTest("desktop text", { image: "desktop", timeout: 600_000, browser }, async ({ open }) => {
  const { page, run, prompt } = await open({ prompt: null, viewport: { width: 1600, height: 900 } });
  await page.waitForFunction(() => __dolly.inputTransport?.leased() && document.querySelector("#display").width === 1600,
    null, { timeout: 120_000, polling: 100 });
  await until(page, browser, () => taskbar(page), 120, "the desktop's taskbar");
  await closeStartBrowser(page, browser);
  await click(page, [1000, 450]);
  await ghostty(page, browser);
  await type(page, "printf '%s\\n' '");
  for (const chord of ["KeyA", "Shift+KeyB", "Shift+Digit1"]) await page.keyboard.press(chord);
  // A key with its own text beyond a US keyboard's: Chrome's key events; in Firefox the page's.
  const cdp = browser === "chromium" && await page.context().newCDPSession(page);
  const key = async event => {
    if (!cdp) return page.evaluate(({ key, code }) => {
      const keyboard = document.querySelector("#keyboard");
      for (const type of ["keydown", "keyup"]) keyboard.dispatchEvent(new KeyboardEvent(type, { key, code, bubbles: true }));
    }, event);
    await cdp.send("Input.dispatchKeyEvent", { type: "keyDown", ...event });
    await cdp.send("Input.dispatchKeyEvent", { type: "keyUp", ...event, text: undefined });
  };
  await key({ key: "é", code: "KeyE", text: "é" });
  await key({ key: "😀", code: "", text: "😀" });
  await type(page, "xx");
  // A dead key (Playwright's keyboard has none), and a key pressed while an input method composes.
  if (cdp) await key({ key: "Dead", code: "Quote" });
  await page.evaluate(() => {
    const keyboard = document.querySelector("#keyboard");
    for (const type of ["keydown", "keyup"]) keyboard.dispatchEvent(new KeyboardEvent(type, { key: "e", code: "KeyE", isComposing: true, bubbles: true }));
  });
  // Compositions in the textarea the bar's Keyboard focuses on a phone, and the page's text.
  await page.locator("#keyboard").focus();
  await compose(page, "日本語", ["にほんご", "日本"]);
  assert.equal(await page.evaluate(() => __dolly.input(" ✓")), true);
  await type(page, "' '");
  await compose(page, iroha, ["いろは"]);
  await type(page, "' > /tmp/text\n");
  await type(page, "kill $(cat /tmp/.X0-pid)\n");
  await prompt(shellPrompt);
  await run(`cat /tmp/text; printf '%s\\n' 'aB!é😀xx日本語 ✓' '${iroha}' | cmp - /tmp/text`);
});
