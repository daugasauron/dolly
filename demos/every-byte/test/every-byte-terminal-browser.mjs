// every-byte's terminal in a session, typed into as a visitor does: a command longer than its row is edited in place; the wheel
// over it goes back through its output and leaves the plate alone; what is selected is copied; a shell that ends is followed by
// another; its cursor stands still, its letters have their grounds, and no word of the plate passes over them.
// Usage: [DOLLY_BROWSER=firefox] node demos/every-byte/test/every-byte-terminal-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest, framePoint } from "../../browser.mjs";
import { pixels, until, windowSession } from "../../cher/test/windows.mjs";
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
    return { x, y, wide, high, columns, rows, cursor: numbers("cursor"), eye: numbers("eye").join(" "), at_prompt: numbers("prompt")[0] === 1,
      commands: numbers("commands")[0], text: [...state.matchAll(/^row (.*)$/gm)].map(([, row]) => row) };
  };
  // The state is written a few times a second: until it says so.
  const says = (what, check) => until(what, async () => { const state = await told(); return state.text.length && check(state) && state; }, 60_000);
  const { keyboard, mouse } = page;
  const line = async text => { await keyboard.type(text); await keyboard.press("Enter"); };
  const press = async (key, count) => { for (let n = 0; n < count; n++) await keyboard.press(key); };
  // What stands from the only prompt on, its rows joined as the line they are.
  const typed = state => state.text.filter(row => row.startsWith(prompt)).length === 1 && state.text.slice(state.text.findIndex(row => row.startsWith(prompt))).join("").trimEnd();
  const clear = async () => { await keyboard.press("Control+l"); return says("an empty screen", state => typed(state) === prompt.trimEnd() && state.at_prompt); };

  const at = await says("the prompt", state => typed(state) === prompt.trimEnd() && state.columns >= 60);
  const cell = (column, row) => framePoint(page, at.x + (column + 0.5) * at.wide, at.y + (row + 0.5) * at.high);
  const box = (column, row, columns, rows) => ({ x: at.x + column * at.wide, y: at.y + row * at.high, width: columns * at.wide, height: rows * at.high });
  const part = async (colour, ...cells) => { const where = box(...cells); return (await pixels(page, [colour], where))[0] / (where.width * where.height); };

  // A command longer than its row.
  const word = "0123456789".repeat(9);
  await keyboard.type(`echo ${word}`);
  await press("Backspace", 3);
  await says("three letters less, and one line still", state => typed(state) === `${prompt}echo ${word.slice(0, -3)}`);
  await press("ArrowLeft", 60);
  await keyboard.type("A");
  await press("ArrowRight", 50);
  await keyboard.type("B");
  const changed = `${word.slice(0, 27)}A${word.slice(27, 77)}B${word.slice(77, -3)}`;
  await says("two letters put in, each in its place", state => typed(state) === `${prompt}echo ${changed}`);
  await keyboard.press("Home");
  await keyboard.press("Enter");
  await says("the command and under it what it says, both whole", state => state.text.join("").startsWith(`${`${prompt}echo ${changed}`.padEnd(2 * at.columns)}${changed.padEnd(2 * at.columns)}${prompt}`));
  await clear();
  await keyboard.press("ArrowUp");
  await says("the command again", state => typed(state) === `${prompt}echo ${changed}`);
  await keyboard.press("Control+u");
  await says("the line emptied, nothing of it left", state => typed(state) === prompt.trimEnd());

  // The cursor stands still.
  for (let n = 0; n < 12; n++, await delay(110)) assert.ok(await part(accent, prompt.length, 0, 1, 1) > 0.8, "the cursor is there at every look");

  // Grounds.
  await clear();
  await line(String.raw`printf '\033[7m      \033[0m\033[41m      \033[0m\n'`);
  const grounds = await says("the grounds' row", state => state.text[2].startsWith(prompt));
  assert.equal(grounds.text[1].trim(), "");
  assert.ok(await part(ink, 0, 1, 6, 1) > 0.9, "turned round, the ground has the letters' colour");
  assert.ok(await part(red, 6, 1, 6, 1) > 0.9, "a red ground");

  // Its output, and nothing over it while the words of it fly.
  await line("seq 1 200");
  const last = await says("the last lines", state => state.text[at.rows - 2].trim() === "200" && state.at_prompt);
  for (let n = 0; n < 20; n++, await delay(100)) assert.equal(await part(ground, 30, 0, at.columns - 30, at.rows), 1, "no word over the terminal");
  await mouse.move(...await cell(20, 3));
  await mouse.wheel(0, -400);
  const back = await says("older lines", state => Number(state.text[1]) > 0 && Number(state.text[1]) < 190);
  assert.equal(back.eye, last.eye, "the plate stays as it was");
  await keyboard.type("x");
  await says("the newest lines, at a key", state => state.text[at.rows - 1].startsWith(`${prompt}x`));
  await keyboard.press("Backspace");
  await mouse.move(...await framePoint(page, 900, 500));
  await mouse.wheel(0, -100);
  const near = await says("the plate nearer, for the wheel over it", state => state.eye !== last.eye);

  // Selected, copied and pasted.
  await clear();
  await line("echo pasted-ok");
  await says("the word", state => state.text[1].startsWith("pasted-ok"));
  await page.evaluate(() => { delete document.documentElement.dataset.clipboardCopy; });
  await mouse.move(...await cell(0, 1));
  await mouse.down();
  await mouse.move(...await cell(8, 1), { steps: 6 });
  await mouse.move(...await cell(30, 1), { steps: 6 });
  await mouse.up();
  await page.waitForFunction(() => document.documentElement.dataset.clipboardCopy === "copied");
  assert.equal((await said("cat /dev/clip")).trimEnd(), "pasted-ok");
  assert.equal((await told()).eye, near.eye, "a drag that begins on the terminal leaves the plate alone");
  await keyboard.type("echo ");
  await keyboard.press("Control+Shift+V");
  await says("the word pasted", state => state.text[2].startsWith(`${prompt}echo pasted-ok`));
  await keyboard.press("Control+u");

  // A shell that ends.
  for (const [how, leave] of [["Ctrl+D", () => keyboard.press("Control+d")], ["exit", () => line("exit")]]) {
    await line("echo old");
    await says("the old shell's line", state => state.text.some(row => row.trimEnd() === "old") && state.at_prompt);
    await leave();
    await says(`a new shell after ${how}`, state => typed(state) === prompt.trimEnd() && state.text[0].startsWith(prompt) && state.at_prompt);
    const { commands } = await told();
    await line("seq 5 6");
    await says("it works, and the plate shows its command", state => state.text[2].trim() === "6" && state.commands === commands + 1 && state.at_prompt);
  }
  assert.equal(await said("cat /tmp/errors"), "");
});
