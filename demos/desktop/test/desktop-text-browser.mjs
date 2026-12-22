// X clients read the text a US keyboard's keys cannot type, as a program holding the lease does
// (demos/sdl2/test/sdl2-browser.mjs): é and an emoji typed with a key, an input method's
// composition and the page's text reach the command line of Ghostty's shell on the desktop, each
// once, and a dead key or a key an input method takes types nothing there. So does a composition
// of more new characters than the X server has spare keys to bind them to (demos/x11/xsdl/sdl.c).
// Then keys typed at once after a click that moves the focus reach the window clicked, the first among
// them: IceWM's click to focus is a passive grab whose pointer the server holds until IceWM lets it go,
// after it has set the focus, and the server holds the keyboard with it (demos/x11/xorg-server-dolly.patch).
// Two Ghostty windows, a click into one and a command typed with no pause, then into the other, five
// times each; the page's shell reads what each wrote.
// Usage: [DOLLY_BROWSER=firefox] node demos/desktop/test/desktop-text-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { demoTest, shellPrompt } from "../../browser.mjs";
import { compose } from "../../../test/browser.mjs";
import { at, click, ghostty, near, openDesktop, sleep, text, type, until } from "./gpu-desktop.mjs";

// The iroha: forty-seven kana, each once.
const iroha = "いろはにほへとちりぬるをわかよたれそつねならむうゐのおくやまけふこえてあさきゆめみしゑひもせす";

for (const browser of browsers) await demoTest("desktop text", { image: "desktop", timeout: 600_000, browser }, async ({ open }) => {
  const { page, run, prompt } = await openDesktop(open, browser);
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

  // The first Ghostty opened at the top left, the second opens at the bottom right; these are each one's own.
  const first = [150, 400], second = [1200, 700];
  const press = async point => {
    await page.mouse.move(...await at(page, ...point));
    await page.mouse.down();
    await page.mouse.up();
  };
  const right = [830, 300, 760, 580], stars = await near(page, right, text);
  await page.keyboard.press("Control+Alt+Enter");
  await until(page, browser, async () => await near(page, right, text) > stars + 50, 60, "the second Ghostty's window");
  await sleep(2000);
  for (let round = 1; round <= 5; round++) {
    await press(first);
    await type(page, `echo a${round} >> /tmp/a\n`);
    await press(second);
    await type(page, `echo b${round} >> /tmp/b\n`);
  }
  await sleep(1000);
  // A key gone to the other window would wait on its command line and spoil the server's end.
  await page.keyboard.press("Control+u");
  await click(page, first);
  await page.keyboard.press("Control+u");
  await type(page, "kill $(cat /tmp/.X0-pid)\n");
  await prompt(shellPrompt);
  await run(`cat /tmp/text; printf '%s\\n' 'aB!é😀xx日本語 ✓' '${iroha}' | cmp - /tmp/text`);
  await run("test \"$(cat /tmp/a /tmp/b | tr '\\n' ' ')\" = 'a1 a2 a3 a4 a5 b1 b2 b3 b4 b5 '");
});
