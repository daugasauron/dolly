// The page's controls on a phone: no pointer hovers and a finger has lifted. Chromium is Chrome's
// Pixel 7 with its own touch events (CDP); Firefox, which Playwright gives no phone, a touch
// context with a touchscreen's PointerEvents dispatched on the canvas.
// - At the shell, a tap gives the phone's keyboard the focus. What that keyboard writes reaches
//   the shell's line as it is typed: letters inserted without a key event, as Gboard writes them,
//   a word it replaces (autocorrect), characters a US keyboard lacks and an input method's
//   composition. The bar has the keys a phone's keyboard lacks: Tab completes, the arrows move,
//   Ctrl with the keyboard's c interrupts.
// - On a frame a program holding the lease draws, larger than the canvas as the X server's is
//   (test/fixtures/phone.c): a tap is the primary button where it landed, a finger held still the
//   secondary, a drag the primary's from where it began. Two fingers apart zoom the page's view of
//   the frame around them and a tap then lands on the frame's pixel shown under it, which stays in
//   view when the page gets shorter, as the phone's keyboard makes it. The bar's Keyboard focuses
//   the phone's keyboard, whose text the program reads as a US keyboard's keys, as text what that
//   keyboard lacks, a composition once it ends; Esc and Ctrl are keys too. The view is the whole
//   frame again when the program ends. Text put in at once, longer than the ring, arrives whole.
// Usage: node test/phone-browser.mjs [chromium|firefox ...]
import assert from "node:assert/strict";
import { browserTest, compose, composed, phone, phoneContext, putFixture } from "./browser.mjs";

const delay = milliseconds => new Promise(resolve => setTimeout(resolve, milliseconds));

await browserTest("phone", { image: "system", timeout: 400_000 }, async ({ name, open }) => {
  const image = await composed(["display", "input"], ["libdolly-display", "libdolly-input"], { base: "system" });
  const { page, submit, text, result, waitForText } = await open({ ...image, context: phoneContext(name) });
  const errors = [];
  page.on("pageerror", error => errors.push(error.message));
  const { cdp, fingers, tap, press, insert } = await phone(name, page);
  const bar = () => page.evaluate(() => [...document.querySelectorAll("#buttons button")].filter(node => node.checkVisibility())
    .map(node => node.textContent));
  // A replacement of what the phone's keyboard wrote last, as autocorrect makes (Chromium's input
  // method; in Firefox the textarea's input between the code-less Process keys Firefox sends then).
  async function replace(typed, corrected) {
    if (cdp) {
      await cdp.send("Input.imeSetComposition", { text: typed, selectionStart: typed.length, selectionEnd: typed.length });
      await cdp.send("Input.insertText", { text: corrected });
      return;
    }
    await page.evaluate(([typed, corrected]) => {
      const keyboard = document.querySelector("#keyboard");
      const process = type => keyboard.dispatchEvent(new KeyboardEvent(type, { key: "Process", keyCode: 229, bubbles: true, cancelable: true }));
      keyboard.value += typed;
      keyboard.dispatchEvent(new InputEvent("input", { inputType: "insertText", data: typed }));
      process("keydown");
      keyboard.value = keyboard.value.slice(0, -typed.length) + corrected;
      keyboard.dispatchEvent(new InputEvent("input", { inputType: "insertReplacementText" }));
      process("keyup");
    }, [typed, corrected]);
  }
  const line = async () => (await text()).split("\n").filter(Boolean).at(-1)?.trimEnd();
  const waitForLine = async expected => {
    for (let tries = 0; await line() !== expected; tries++) {
      if (tries === 100) assert.equal(await line(), expected);
      await delay(50);
    }
  };

  // The shell: a tap gives the phone's keyboard the focus and brings the bar's keys.
  const canvas = await page.locator("#display").boundingBox();
  await tap([canvas.x + canvas.width / 2, canvas.y + canvas.height / 3]);
  await page.waitForFunction(() => document.querySelector("#buttons")?.checkVisibility());
  assert.equal(await page.evaluate(() => document.activeElement.id), "keyboard");
  assert.deepEqual(await bar(), ["Esc", "Tab", "Ctrl", "←", "↑", "↓", "→", "Save"]);
  await insert("echo ab");
  await waitForLine("dolly:/workspace$ echo ab");
  await replace(" teh", " the ");
  await waitForLine("dolly:/workspace$ echo ab the");
  await press("←");
  await press("←");
  await insert("X");
  await waitForLine("dolly:/workspace$ echo ab thXe");
  await press("Ctrl");
  await insert("c");
  await waitForText(/echo ab thX\^C\nslop: status 130\ndolly:\/workspace\$\s*$/);
  await insert("ech");
  await press("Tab");
  await waitForLine("dolly:/workspace$ echo");
  // Characters a US keyboard lacks, and an input method's composition.
  assert.equal(await result(async () => {
    await insert(" é😀");
    await compose(page, "日本語", ["にほんご"]);
    await insert(" > /tmp/typed");
    await page.keyboard.press("Enter");
  }), 0, await text());
  assert.equal(await submit("test \"$(cat /tmp/typed)\" = é😀日本語"), 0, await text());

  // A program holding the lease, with a frame of 1600 by 900.
  await putFixture(submit, "/tmp/phone.c", "test/fixtures/phone.c");
  assert.equal(await submit("cc /tmp/phone.c -ldolly-display -ldolly-input -o /tmp/phone"), 0, await text());
  const running = submit("/tmp/phone 1600 900");
  running.catch(() => {});
  await page.waitForFunction(() => __dolly.inputTransport.leased() && document.querySelector("#display").width === 1600);
  await page.waitForFunction(() => [...document.querySelectorAll("#buttons button")].some(node => node.textContent === "Keyboard" &&
    node.checkVisibility()));
  // Where the page shows a frame pixel, as the browser lays out the canvas and its view.
  const shown = ([x, y]) => page.evaluate(([x, y]) => {
    const canvas = document.querySelector("#display"), box = canvas.getBoundingClientRect();
    const scale = Math.min(box.width / canvas.width, box.height / canvas.height);
    return [box.x + (box.width - canvas.width * scale) / 2 + x * scale, box.y + (box.height - canvas.height * scale) / 2 + y * scale];
  }, [x, y]);
  const view = () => page.evaluate(() => getComputedStyle(document.querySelector("#display")).transform);
  assert.equal(await view(), "none");
  await tap(await shown([400, 300]));
  await tap(await shown([800, 450]), 800);
  const from = await shown([200, 200]);
  await fingers("touchStart", [from]);
  for (let step = 1; step <= 6; step++) await fingers("touchMove", [[from[0] + step * 10, from[1]]]);
  await fingers("touchEnd", [[from[0] + 60, from[1]]]);
  // Two fingers 60 CSS pixels apart, then 220, around frame pixel 1000,450.
  const middle = await shown([1000, 450]);
  const apart = spread => [[middle[0] - spread / 2, middle[1]], [middle[0] + spread / 2, middle[1]]];
  await fingers("touchStart", apart(60));
  for (let spread = 80; spread <= 220; spread += 20) await fingers("touchMove", apart(spread));
  await fingers("touchEnd", apart(220));
  assert.notEqual(await view(), "none");
  const zoomed = await shown([1000, 450]);
  assert.ok(Math.hypot(zoomed[0] - middle[0], zoomed[1] - middle[1]) < 2, `the pinch moved its middle: ${middle} to ${zoomed}`);
  // A tap below the middle; the page made shorter, as the phone's keyboard makes it, keeps it in view.
  await tap(await shown([1050, 560]));
  const viewport = page.viewportSize();
  await page.setViewportSize({ width: viewport.width, height: 480 });
  let kept, height;
  for (let tries = 0; !(kept?.[1] > 0 && kept[1] < height); tries++) {
    if (tries === 50) assert.fail(`the point tapped is at ${kept}, outside the canvas ${height} high`);
    await delay(50);
    [kept, height] = [await shown([1050, 560]), await page.evaluate(() => document.querySelector("#display").clientHeight)];
  }
  await page.setViewportSize(viewport);
  await press("Keyboard");
  assert.equal(await page.evaluate(() => document.activeElement.id), "keyboard");
  await insert("Hi");
  await insert("é😀");
  await compose(page, "日本語", ["にほんご"]);
  await press("Esc");
  await press("Ctrl");
  await insert("a");
  await page.evaluate(() => __dolly.key("F10", "F10"));
  assert.equal(await running, 0, await text());
  await page.waitForFunction(() => getComputedStyle(document.querySelector("#display")).transform === "none");
  const output = await text();
  const records = output.split("\n").filter(line => /^(PRESS|RELEASE|KEY|TEXT) /.test(line));
  // Pixels within one of the expected: the page rounds the finger's position to the frame's pixel.
  const near = (line, [kind, button, x, y]) => {
    const match = /^(PRESS|RELEASE) (\d) (\d+),(\d+)$/.exec(line);
    return match && match[1] === kind && Number(match[2]) === button && Math.abs(match[3] - x) <= 1 && Math.abs(match[4] - y) <= 1;
  };
  const pointers = records.filter(line => /^(PRESS|RELEASE)/.test(line));
  const expected = [["PRESS", 0, 400, 300], ["RELEASE", 0, 400, 300], ["PRESS", 2, 800, 450], ["RELEASE", 2, 800, 450],
    ["PRESS", 0, 200, 200], ["RELEASE", 0, Math.round(200 + 60 / canvas.width * 1600), 200], ["PRESS", 0, 1050, 560], ["RELEASE", 0, 1050, 560]];
  assert.equal(pointers.length, expected.length, output);
  pointers.forEach((line, index) => assert.ok(near(line, expected[index]), `${line} is not ${expected[index]}\n${output}`));
  assert.deepEqual(records.filter(line => line.startsWith("KEY ")), ["KEY ShiftLeft 1", "KEY KeyH 1", "KEY KeyI 0", "KEY Escape 0",
    "KEY ControlLeft 2", "KEY KeyA 2"], output);
  assert.deepEqual(records.filter(line => line.startsWith('TEXT "')), ["é", "😀", "日", "本", "語"].map(text => `TEXT "${text}"`), output);

  // 5,000 characters put in at once, as dictation does, and Enter: each reaches a program that
  // stops reading for a second.
  const slow = submit("/tmp/phone 1600 900 slow");
  slow.catch(() => {});
  await page.waitForFunction(() => __dolly.inputTransport.leased() && document.querySelector("#display").width === 1600);
  await press("Keyboard");
  await insert("A sentence of 25 letters.".repeat(200));
  await page.keyboard.press("Enter");
  await page.evaluate(() => __dolly.key("F10", "F10"));
  assert.equal(await slow, 0, await text());
  await waitForText(/^KEYS 5001$/m);
  assert.deepEqual(errors, []);
});
