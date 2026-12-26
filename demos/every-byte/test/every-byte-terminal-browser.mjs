// every-byte's terminal in a session, typed into as a visitor does: a command longer than its row is edited in place; the wheel
// over it goes back through its output and leaves the plate alone; what is selected is copied; a shell that ends is followed by
// another; its cursor stands still, its letters have their grounds, and no word of the plate passes over them. Every check is
// made, and those that failed are told together.
// Usage: [DOLLY_BROWSER=firefox] node demos/every-byte/test/every-byte-terminal-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest, framePoint } from "../../browser.mjs";
import { until, windowSession } from "../../cher/test/windows.mjs";
import { shell } from "../../landing/test/landing.mjs";

const launch = { chromium: [], firefox: { "dom.webgpu.allow-present-without-readback": false, "dom.events.testing.asyncClipboard": true } };
const ground = [9, 10, 12], ink = [232, 227, 215], accent = [242, 212, 92], red = [240, 106, 106];
const prompt = "dolly:/workspace$ ";

for (const browser of browsers) await demoTest("every-byte's terminal", { image: "system", webgpu: "window", browser, launch: launch[browser], timeout: 280_000 }, async ({ server, open }) => {
  const { page, submit } = await open({ ...await windowSession(server, ["every-byte-build", "every-byte-tape", "whitney-fonts"], ["console", "dso", "threads"]),
    viewport: { width: 1280, height: 800 } });
  const said = async command => (await shell(page, command)).output;
  await said("cp $(command -v slop) /tmp/slop && taped /usr/lib/every-byte/tape.wasm /tmp/slop $(command -v seq)");
  submit("export DOLLY_WINDOWS=/dev/win; solo & SHELL=/tmp/slop every-byte 2> /tmp/errors; true").catch(() => {});

  const told = async () => {
    const state = await said("cat /tmp/every-byte/state 2> /dev/null"), numbers = name => state.match(new RegExp(`^${name} (.*)$`, "m"))?.[1].split(" ").map(Number) ?? [];
    const [x, y, wide, high, columns, rows] = numbers("terminal");
    return { x, y, wide, high, columns, rows, eye: numbers("eye").join(" "), cursor: numbers("cursor").join(" "), atPrompt: numbers("prompt")[0] === 1,
      commands: numbers("commands")[0], text: [...state.matchAll(/^row (.*)$/gm)].map(([, row]) => row) };
  };
  // The state is written a few times a second: until it says so.
  let last;
  const says = (what, check, timeout = 12_000) => until(what, async () => { last = await told(); return last.text.length && check(last) && last; }, timeout)
    .catch(error => { throw new Error(`${error.message}; there is\n${last.text.join("\n")}`); });
  const { keyboard, mouse } = page;
  const line = async text => { await keyboard.type(text, { delay: 15 }); await keyboard.press("Enter"); };
  // Fifty keys at once are more than the page keeps for a program that draws.
  const press = async (key, count) => { for (let n = 0; n < count; n++) await keyboard.press(key, { delay: 15 }); };
  // What stands from the only prompt on, its rows joined as the line they are.
  const typed = state => state.text.filter(row => row.startsWith(prompt)).length === 1 && state.text.slice(state.text.findIndex(row => row.startsWith(prompt))).join("").trimEnd();
  const empty = state => typed(state) === prompt.trimEnd() && state.text[0].startsWith(prompt);

  const at = await says("the prompt", empty, 90_000);
  const cell = (column, row) => framePoint(page, at.x + (column + 0.5) * at.wide, at.y + (row + 0.5) * at.high);
  // How much of these cells has the colour, from a screenshot: a picture shown straight from the graphics card is not in __dolly.frame().
  const part = async (colour, column, row, columns, rows) => {
    const [x, y] = await framePoint(page, at.x + column * at.wide, at.y + row * at.high);
    const [right, foot] = await framePoint(page, at.x + (column + columns) * at.wide, at.y + (row + rows) * at.high);
    const png = (await page.screenshot({ clip: { x, y, width: right - x, height: foot - y } })).toString("base64");
    return page.evaluate(async ([png, colour]) => {
      const image = Object.assign(new Image(), { src: `data:image/png;base64,${png}` });
      await image.decode();
      const context = new OffscreenCanvas(image.width, image.height).getContext("2d");
      context.drawImage(image, 0, 0);
      const { data } = context.getImageData(0, 0, image.width, image.height);
      let same = 0;
      for (let i = 0; i < data.length; i += 4) if (colour.every((value, channel) => Math.abs(data[i + channel] - value) <= 8)) same++;
      return same / (data.length / 4);
    }, [png, colour]);
  };
  const word = "0123456789".repeat(9);

  const checks = {
    async "a line longer than its row, shortened"() {
      await keyboard.type(`echo ${word}`, { delay: 15 });
      await press("Backspace", 3);
      await says("three letters less, and one line still", state => typed(state) === `${prompt}echo ${word.slice(0, -3)}`);
    },
    async "a line longer than its row, changed in the middle and given from its start"() {
      await keyboard.type(`echo ${word}`, { delay: 15 });
      await press("ArrowLeft", 60);
      await keyboard.type("A");
      await press("ArrowRight", 50);
      await keyboard.type("B");
      const changed = `${word.slice(0, 30)}A${word.slice(30, 80)}B${word.slice(80)}`;
      await says("two letters put in, each in its place", state => typed(state) === `${prompt}echo ${changed}`);
      await press("Home", 1);
      await says("the cursor at its start", state => state.cursor === `${prompt.length} 0`);
      await press("Enter", 1);
      const rows = text => text.padEnd(Math.ceil(text.length / at.columns) * at.columns);
      await says("the command and under it what it says, both whole", state => state.text.join("").startsWith(rows(`${prompt}echo ${changed}`) + rows(changed) + prompt));
    },
    async "a line longer than its row, brought back and emptied"() {
      await line(`echo ${word}`);
      await press("Control+l", 1);
      await says("an empty screen", empty);
      await press("ArrowUp", 1);
      await says("the command again", state => typed(state) === `${prompt}echo ${word}`);
      await press("Control+u", 1);
      await says("nothing of it left", empty);
    },
    async "a cursor that stands still"() {
      for (let n = 0; n < 12; n++, await delay(110)) assert.ok(await part(accent, prompt.length, 0, 1, 1) > 0.8, "the cursor is there at every look");
    },
    async "grounds behind the letters"() {
      await line(String.raw`printf '\033[7m      \033[0m\033[41m      \033[0m\n'`);
      const { text } = await says("the next prompt", state => state.text.filter(row => row.startsWith(prompt)).length === 2);
      const row = text.findLastIndex(row => row.startsWith(prompt)) - 1;
      assert.ok(await part(ink, 0, row, 6, 1) > 0.9, "turned round, the ground has the letters' colour");
      assert.ok(await part(red, 6, row, 6, 1) > 0.9, "a red ground");
    },
    async "no word of the plate over the terminal"() {
      const wide = "w".repeat(28); // Words end at the terminal's edge, their middle on it: only a wide one reaches over its rows.
      await line(`w=${wide}`);
      await press("Control+l", 1);
      await says("an empty screen", empty);
      await line("echo $w");
      await says("the word", state => state.text[1].trimEnd() === wide && state.atPrompt);
      for (let n = 0; n < 60; n++) assert.equal(await part(ground, 30, 0, at.columns - 30, at.rows), 1, "bare where no line reaches");
    },
    async "the wheel"() {
      await line("seq 1 200");
      const { eye } = await says("the last lines", state => state.text[at.rows - 2].trim() === "200");
      await mouse.move(...await cell(20, 3));
      await mouse.wheel(0, -400);
      await says("older lines", state => Number(state.text[1]) > 0 && Number(state.text[1]) < 190);
      assert.equal(last.eye, eye, "the plate stays as it was");
      await keyboard.type("x");
      await says("the newest lines, at a key", state => state.text[at.rows - 1].startsWith(`${prompt}x`));
      await mouse.move(...await framePoint(page, 900, 500));
      await mouse.wheel(0, -100);
      await says("the plate nearer, for the wheel over it", state => state.eye !== eye);
    },
    async "copied by selecting, and pasted"() {
      await line("echo pasted-ok");
      const { eye } = await says("the word", state => state.text[1].startsWith("pasted-ok"));
      await page.evaluate(() => { delete document.documentElement.dataset.clipboardCopy; });
      await mouse.move(...await cell(-0.4, 1)); // Ghostty leaves out a letter pressed past its middle.
      await mouse.down();
      await mouse.move(...await cell(8, 1), { steps: 6 });
      await mouse.move(...await cell(30, 1), { steps: 6 });
      await mouse.up();
      await page.waitForFunction(() => document.documentElement.dataset.clipboardCopy === "copied", null, { timeout: 12_000 });
      assert.equal((await said("cat /dev/clip")).trimEnd(), "pasted-ok");
      assert.equal((await told()).eye, eye, "a drag that begins on the terminal leaves the plate alone");
      await keyboard.type("echo ");
      await press("Control+Shift+V", 1);
      await says("the word pasted", state => state.text[2].startsWith(`${prompt}echo pasted-ok`));
    },
    async "a new shell after Ctrl+D and after exit"() {
      for (const leave of [() => press("Control+d", 1), () => line("exit")]) {
        await line("echo old");
        await says("the old shell's line", state => state.text.some(row => row.trimEnd() === "old") && state.atPrompt);
        await leave();
        const { commands } = await says("a new shell's empty screen", state => empty(state) && state.atPrompt);
        await line("seq 5 6");
        await says("it works, and the plate shows its command", state => state.text[2].trim() === "6" && state.commands === commands + 1 && state.atPrompt);
      }
    },
  };
  const failed = [];
  for (const [name, check] of Object.entries(checks)) {
    try {
      await press("Control+c", 1);
      await press("Control+l", 1);
      await says("an empty screen", empty);
      await check();
      console.log(`ok: ${name}`);
    } catch (error) {
      console.log(`failed: ${name}: ${error.message}`);
      failed.push(name);
    }
  }
  assert.deepEqual(failed, []);
  assert.equal(await said("cat /tmp/errors"), "");
});
