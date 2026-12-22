import assert from "node:assert/strict";
import { browserTest, composed, putFixture, shownColor } from "./browser.mjs";

// The presenter and the input ring: an idle terminal requests no animation
// frames (the presenter's, in the runtime Worker) and output wakes it; a burst of typed keys costs a frame a tick, not
// one a key; pointer motion is one record per frame, waits
// for a program that does not read and never takes a key's slot; a record the
// ring has no room for is counted, shown and marked in the ring where it was
// lost; when a foreground program ends the terminal keeps its pointer records,
// and the keys typed while that program's Worker retires reach the shell. A program that
// holds the display chooses among the page's own cursors by number; the page shows each and
// takes nothing else for one, and its frame, gray 0x60 in all four bytes, shows opaque.
const cursors = ["text", "default", "crosshair", "pointer", "none", "ns-resize", "ew-resize", "nwse-resize",
  "nesw-resize", "move", "wait", "progress", "not-allowed", "help"];
await browserTest("display", { image: "system" }, async ({ open }) => {
  // system with display's and input's clients, which the programs below call.
  const { page, submit, text, waitForText, waitForSelection } = await open(await composed(["display", "input"],
    ["libdolly-display", "libdolly-input"], { base: "system" }));
  const dataset = () => page.evaluate(() => ({ ...document.documentElement.dataset }));
  // A composed image runs in the site's build Worker.
  const runtime = page.workers().find(worker => /\/(?:dist\/dolly-runtime-worker|site\/build-worker)\.mjs$/.test(worker.url()));
  await runtime.evaluate(() => {
    const request = requestAnimationFrame.bind(self);
    self.animationFrameRequests = 0;
    self.requestAnimationFrame = callback => { animationFrameRequests++; return request(callback); };
  });
  const requests = () => runtime.evaluate(() => animationFrameRequests);
  const sleeping = submit("sleep 2; echo DISPLAY-WOKEN");
  await page.waitForTimeout(1000);
  const [idle, { frameSequence }] = [await requests(), await dataset()];
  await page.waitForTimeout(500);
  const requested = await requests() - idle;
  assert.equal(await sleeping, 0);
  assert.equal(requested, 0, "an idle terminal requested animation frames");
  await page.waitForFunction(frame => document.documentElement.dataset.frameSequence !== frame, frameSequence);

  // The echo of a burst of keys is drawn on the service ticks, 16 ms apart,
  // not once a key: a frame a key kept Slop slower than a script types and
  // overran the ring. Ctrl+U drops the line.
  const burst = await page.evaluate(async () => {
    const { inputTransport } = __dolly, started = performance.now();
    const published = () => Number(document.documentElement.dataset.frameSequence);
    const before = published();
    for (let key = 0; key < 100; key++) for (const action of [1, 0]) inputTransport.pushSyntheticKey("x", "KeyX", 0, action);
    while (!inputTransport.inputIdle()) await new Promise(resolve => setTimeout(resolve, 1));
    inputTransport.pushText("\x15");
    return { frames: published() - before, ticks: (performance.now() - started) / 16 };
  });
  assert.ok(burst.frames <= burst.ticks + 5, `${burst.frames} frames for the echo of 100 keys in ${Math.ceil(burst.ticks)} ticks`);

  const probe = "/tmp/display-ui";
  await putFixture(submit, `${probe}.c`, "test/fixtures/terminal-ui.c");
  assert.equal(await submit(`cc ${probe}.c -o ${probe}`), 0);
  // The probe holds the input lease for three seconds without reading, then
  // reports the key and motion records it finds, the distance they add up to,
  // after how many keys the page marked a loss and how many records it said
  // were lost.
  async function unread(burst) {
    const running = submit(`${probe} unread`);
    await page.waitForFunction(() => __dolly.inputTransport.leased());
    await burst();
    assert.equal(await running, 0);
    const [keys, motions, moved, marked, lost] = [...(await text())
      .matchAll(/DOLLY-UNREAD keys=(\d+) motions=(\d+) moved=(-?\d+) marked=(\d+) lost=(\d+)/g)].at(-1).slice(1).map(Number);
    return { keys, motions, moved, marked, lost };
  }
  const motion = count => page.evaluate(async count => {
    for (let sample = 0; sample < count; sample++) __dolly.inputTransport.pushPointerMotion({ movementX: 1.5, movementY: 0 });
    await new Promise(painted => requestAnimationFrame(() => requestAnimationFrame(painted)));
  }, count);
  const scrolls = count => page.evaluate(async count => {
    for (let record = 0; record < count; record++) if (!await __dolly.inputTransport.pushScroll(1, 1)) return false;
    return true;
  }, count);
  const press = async count => { for (let key = 0; key < count; key++) await page.keyboard.press("k"); };

  // Forty motions in a frame are two records: the first goes at once, the
  // rest at the next animation frame. With half the ring unread, later motion
  // waits on the page; the keys still arrive, and so does the motion, one
  // record, once the program reads.
  assert.deepEqual(await unread(async () => {
    await motion(40);
    assert.equal(await scrolls(130), true);
    await motion(40);
    await press(5);
  }), { keys: 10, motions: 3, moved: 120000, marked: 0, lost: 0 });
  assert.equal((await dataset()).inputDropped, undefined);

  // A full ring loses the key records it cannot take: each one is counted and
  // the page says so. The program reads one loss mark, after the last key
  // that arrived: there it lets go of the keys it holds.
  const { keys, marked, lost } = await unread(async () => {
    assert.equal(await scrolls(236), true);
    await press(20);
    assert.equal(await page.locator("#session-status").isVisible(), true);
  });
  const dropped = Number((await dataset()).inputDropped);
  assert.ok(dropped > 0 && keys + dropped === 40, `${keys} key records arrived and ${dropped} were reported dropped`);
  assert.deepEqual([marked, lost], [keys, 1], "one mark, where the first record was lost");

  // A large interactive program's Worker retires half a second after it exits.
  // Until then no foreground program is published, and the pointer is the
  // terminal's: a drag along the ruler the program printed is not dropped
  // with the program's unread input when the Worker retires.
  const retiring = submit(`foreground -i ${probe} retire`);
  const dragged = await page.evaluate(async () => {
    const { inputTransport, terminal } = __dolly, turn = () => new Promise(resolve => setTimeout(resolve, 4));
    while (terminal.foregroundPid() !== 0) await turn();
    const { paddingX, paddingY, cellWidth, cellHeight } = __dolly.transport.geometry(), y = Math.round(paddingY + cellHeight / 2);
    inputTransport.pushPointer(paddingX + cellWidth / 4, y, 1, {});
    let column = 0;
    do {
      column = column % 100 + 1;
      inputTransport.pushPointer(Math.round(paddingX + (column + 0.75) * cellWidth), y, 2, {});
      await turn();
    } while (terminal.foregroundPid() === 0);
    return column;
  });
  assert.equal(await retiring, 0);
  const ruler = "abcdefghijklmnopqrstuvwxyz".repeat(5).slice(0, dragged + 1);
  await waitForSelection(ruler);
  // Keys typed in that half second are the next reader's, not the unread
  // input of the program that exited: the shell runs the command.
  const retired = submit(`foreground -i ${probe} retire`);
  await page.evaluate(async () => {
    while (__dolly.terminal.foregroundPid() !== 0) await new Promise(resolve => setTimeout(resolve, 4));
    __dolly.inputTransport.pushText("echo TYPED-$((40 + 2))\r");
  });
  assert.equal(await retired, 0);
  await waitForText(/^TYPED-42$/m);
  assert.equal(await submit(`rm ${probe} ${probe}.c`), 0);

  await putFixture(submit, "/tmp/cursor.c", "test/fixtures/display-cursor.c");
  assert.equal(await submit("cc /tmp/cursor.c -o /tmp/cursor"), 0, await text());
  const showing = submit("/tmp/cursor");
  showing.catch(() => {}); // A failed check below closes the page; that check is the failure to report.
  // Painted once the page's last frame holds the program's gray.
  await page.evaluate(async () => {
    while ((await __dolly.frame())?.data[0] !== 0x60) await new Promise(resolve => setTimeout(resolve, 20));
  });
  const { x, y, width, height } = await page.locator("#display").boundingBox();
  const color = await shownColor(page, Math.round(x + width / 2), Math.round(y + height / 2));
  assert.ok(color.every(channel => Math.abs(channel - 0x60) <= 2), `the frame shows as ${color}`);
  await page.locator("#keyboard").focus();
  for (const [value, cursor] of cursors.entries()) {
    await page.waitForFunction(([value, cursor]) => __dolly.transport.cursorStyle() === value &&
      document.querySelector("#display").style.cursor === cursor, [value, cursor], { timeout: 5000, polling: 20 });
    await page.keyboard.press("n");
  }
  assert.equal(await showing, 0, await text());
  assert.match(await text(), /CURSORS-SHOWN/);
});
