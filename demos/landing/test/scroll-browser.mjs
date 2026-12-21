// Home's scroll by a finger, on a phone's page (Chrome's Pixel 7; Firefox with touch), from the
// landing's route. A finger is dragged by touch PointerEvents dispatched on the display's canvas
// each animation frame, as a touchscreen's come: the page follows it pixel for pixel (a tile's
// place in /tmp/landing/home moves by the finger's distance) and stays where a finger held still
// lifts; a flick glides on after the lift and stops; a finger set down during a glide stops it and
// opens nothing; a flick past the page's top springs back to it; a drag that begins on a tile does
// not open it, a tap does. In Chrome one real gesture (CDP's Input.synthesizeScrollGesture) scrolls
// too. Prints, for each drag: the delay from the move that crosses the page's 10 CSS pixels to the
// first new frame, the frames shown per display frame while the finger moves, the longest wait for
// a frame then, and how long frames came after the lift.
// Usage: node demos/landing/test/scroll-browser.mjs [chromium|firefox ...]
import assert from "node:assert/strict";
import { delay } from "../../browser.mjs";
import { browserTest, phoneContext } from "../../../test/browser.mjs";
import { accent, firstFrame, frameBox, home, share, shell, tiles, until } from "./landing.mjs";

// Home, and a console of the test's own: the Terminal, the first tile and the one selected, opened
// by Enter, where the session enables the console as a visitor could type it; then home again.
async function opened(page) {
  const homeTab = { x: 2, y: 2, width: 12, height: 8 };
  await firstFrame(page);
  await until("home's tab lit", async () => await share(page, homeTab, accent) > 0.9);
  await page.keyboard.press("Enter");
  await until("the terminal's workspace shown", async () => await share(page, homeTab, accent) < 0.1);
  await delay(1000);
  await page.keyboard.type("nena enable console\n", { delay: 10 });
  await page.waitForFunction(() => typeof __dolly.openConsole === "function", undefined, { timeout: 30_000 });
  // The page has the module's side a moment before the Worker has its own (landing.mjs's arrive).
  await until("a console that answers", () => Promise.race([shell(page, "true").then(({ status }) => status === 0), delay(2000).then(() => false)]));
  await home(page, homeTab);
  return homeTab;
}

// A finger on the display's canvas, a move each animation frame, as a touchscreen's: down at `from`
// (CSS pixels), `frames` moves to `to`, held still `hold` ms, lifted; then watched `after` ms. In
// the page, the times (performance.now()) of each move, each animation frame, each frame the
// display showed, the press and the lift.
const finger = (page, gesture) => page.evaluate(({ x, from, to, frames, hold, after }) => new Promise(resolve => {
  const canvas = document.querySelector("#display"), seen = { moves: [], ticks: [], shown: [], down: 0, lifted: 0 };
  const observer = new MutationObserver(records => records.forEach(() => seen.shown.push(performance.now())));
  observer.observe(document.documentElement, { attributes: true, attributeFilter: ["data-frame-sequence"] });
  const send = (type, y) => canvas.dispatchEvent(new PointerEvent(type, { pointerId: 41, pointerType: "touch", isPrimary: true,
    button: 0, buttons: type === "pointerup" ? 0 : 1, pressure: type === "pointerup" ? 0 : 0.5, clientX: x, clientY: y,
    bubbles: true, cancelable: true }));
  let step = 0;
  const tick = now => {
    seen.ticks.push(now);
    if (step === 0) send("pointerdown", from), seen.down = performance.now();
    else if (step <= frames) {
      const y = from + (to - from) * step / frames;
      send("pointermove", y);
      seen.moves.push([performance.now(), y]);
    } else if (!seen.lifted && performance.now() - (seen.moves.at(-1)?.[0] ?? seen.down) >= hold) {
      send("pointerup", to);
      seen.lifted = performance.now();
    } else if (seen.lifted && performance.now() - seen.lifted >= after) return observer.disconnect(), resolve(seen);
    step++;
    requestAnimationFrame(tick);
  };
  requestAnimationFrame(tick);
}), gesture);

// What a drag measured: from the move past the page's 10 CSS pixels (where the pointer's drag
// begins) to the first frame after it; the frames shown per animation frame from then to the last
// move; the longest wait for a frame in that time; and how long frames came after the lift.
function measure({ moves, ticks, shown, lifted }, from) {
  const crossed = moves.find(([, y]) => Math.abs(y - from) >= 10)[0], moved = moves.at(-1)[0];
  const first = shown.find(time => time > crossed) ?? Infinity, during = shown.filter(time => time >= first && time <= moved);
  let gap = first - crossed;
  for (let i = 1; i < during.length; i++) gap = Math.max(gap, during[i] - during[i - 1]);
  const frames = ticks.filter(time => time >= first && time <= moved).length;
  return { "first frame (ms)": Math.round(first - crossed), "frames per display frame": Number((during.length / Math.max(1, frames)).toFixed(2)),
    "longest gap (ms)": Math.round(gap), "moving after the lift (ms)": Math.round(Math.max(0, (shown.at(-1) ?? lifted) - lifted)) };
}

await browserTest("landing's scroll on a phone", { image: "landing", timeout: 600_000 }, async ({ name: browser, open }) => {
  const { page } = await open({ prompt: null, context: phoneContext(browser) });
  const homeTab = await opened(page);
  const box = await frameBox(page), state = async () => (await shell(page, "cat /tmp/cher/state")).output;
  // The frame's pixel under a CSS y, as the page reports the pointer's; a CSS y at a share of the frame.
  const frameY = y => Math.round((y - box.y) / box.scale), at = share => box.y + box.height * share;
  const x = box.x + box.width / 2, top = async () => (await tiles(page)).Terminal.y;
  // home's window lies under the bar, at the frame's bottom (/dev/win's ctl: ID W H ... TITLE): a
  // tile's middle on the page, from its place in the window.
  const windows = (await shell(page, "cat /dev/win/*/ctl")).output.split("\n").map(line => line.split(" "));
  const under = box.frame.height - Number(windows.find(fields => fields[6] === "home")[2]);
  const middle = tile => [box.x + (tile.x + tile.width / 2) * box.scale, box.y + (under + tile.y + tile.height / 2) * box.scale];
  // Still: no frame for half a second (home reads its icons after its first frame).
  const quiet = () => until("the display quiet", async () => {
    const before = await page.evaluate(() => document.documentElement.dataset.frameSequence);
    await delay(500);
    return before === await page.evaluate(() => document.documentElement.dataset.frameSequence);
  });
  // The Terminal tile's top once two reads 300 ms apart agree.
  const settled = async () => {
    for (let tries = 0, before = await top(); ; tries++) {
      await delay(300);
      const now = await top();
      if (now === before) return now;
      assert.ok(tries < 30, "the page still moves after ten seconds");
      before = now;
    }
  };
  const results = {};
  try {
    await quiet();

    // A slow drag up from the Terminal's tile, held still, lifted: the page follows the finger pixel
    // for pixel, stays where it lifts, and the tile is not opened.
    const terminal = (await tiles(page)).Terminal, [tileX, start] = middle(terminal);
    const end = Math.max(at(0.05), start - box.height * 0.3);
    const slow = await finger(page, { x: tileX, from: start, to: end, frames: 30, hold: 300, after: 300 });
    results.drag = measure(slow, start);
    // Ten times the frame times and delays measured on a loaded machine: a margin that never fails a run.
    assert.ok(results.drag["first frame (ms)"] < 150, `the first frame came ${results.drag["first frame (ms)"]} ms after the drag began`);
    assert.ok(results.drag["frames per display frame"] > 0.5, `${results.drag["frames per display frame"]} frames a display frame`);
    assert.ok(results.drag["longest gap (ms)"] < 250, `a ${results.drag["longest gap (ms)"]} ms wait for a frame`);
    assert.equal(await settled() - terminal.y, frameY(end) - frameY(start), "the page follows the finger pixel for pixel");
    assert.match(await state(), /^shown 1$/m, "a drag from a tile opens nothing");

    // A flick up: the page glides on after the lift, the way the finger went, and stops.
    await quiet();
    const thrown = await top(), flick = await finger(page, { x, from: at(0.7), to: at(0.45), frames: 6, hold: 0, after: 1500 });
    results.flick = measure(flick, at(0.7));
    const glided = thrown + frameY(at(0.45)) - frameY(at(0.7)) - await settled();
    results.flick["glide (CSS px)"] = Math.round(glided * box.scale);
    assert.ok(glided * box.scale > 100, `the flick glided ${glided} frame pixels`);

    // A flick back down; a finger set down during the glide stops it where it is, before it lifts
    // (no frame comes while it rests), and its tap opens nothing.
    await quiet();
    const back = await finger(page, { x, from: at(0.3), to: at(0.55), frames: 6, hold: 0, after: 150 });
    results["flick back"] = measure(back, at(0.3));
    assert.ok(back.shown.filter(time => time > back.lifted + 20).length >= 3, "the flick back glides");
    const rest = await finger(page, { x, from: at(0.5), to: at(0.5), frames: 0, hold: 400, after: 0 });
    const resting = rest.shown.filter(time => time > rest.down + 200 && time < rest.lifted).length;
    results["flick back"]["frames while a finger rests on it"] = resting;
    assert.ok(resting <= 2, `the glide went on under a resting finger: ${resting} frames`);
    const caught = await top();
    await delay(300);
    assert.equal(await top(), caught, "a finger set down stops the glide");
    assert.match(await state(), /^shown 1$/m, "the finger that stopped the glide opened nothing");
    assert.deepEqual(Object.entries(await tiles(page)).filter(([, tile]) => tile.state === "fetching").map(([name]) => name), []);

    // A flick far down: the page glides to its top, past it, and springs back to it.
    await quiet();
    results["to the top"] = { from: await top() };
    Object.assign(results["to the top"], measure(await finger(page, { x, from: at(0.15), to: at(0.85), frames: 8, hold: 0, after: 0 }), at(0.15)));
    results["to the top"].lifted = await top();
    assert.equal(results["to the top"].settled = await settled(), terminal.y, "past the page's top it springs back to it");

    // A tap on the Terminal's tile shows its workspace.
    await quiet();
    await finger(page, { x: tileX, from: start, to: start, frames: 0, hold: 60, after: 0 });
    await until("the terminal shown by a tap", async () => /^shown 2$/m.test(await state()));
    await home(page, homeTab);

    // One real gesture: Chrome's own touch events, a finger moved 300 CSS pixels up and held still.
    if (browser === "chromium") {
      await quiet();
      const cdp = await page.context().newCDPSession(page), was = await top();
      await page.evaluate(() => {
        globalThis.real = { moves: [], ticks: [], shown: [] };
        new MutationObserver(records => records.forEach(() => real.shown.push(performance.now())))
          .observe(document.documentElement, { attributes: true, attributeFilter: ["data-frame-sequence"] });
        addEventListener("pointermove", event => real.moves.push([performance.now(), event.clientY]), { capture: true });
        const tick = now => { real.ticks.push(now); requestAnimationFrame(tick); };
        requestAnimationFrame(tick);
      });
      await cdp.send("Input.synthesizeScrollGesture", { x, y: at(0.7), yDistance: -300, speed: 600, gestureSourceType: "touch" });
      await delay(500);
      results.real = measure(await page.evaluate(() => ({ ...real, lifted: performance.now() })), at(0.7));
      const moved = was - await settled();
      results.real["moved (CSS px)"] = Math.round(moved * box.scale);
      assert.ok(moved * box.scale > 250, `a real gesture of 300 CSS pixels moved the page ${moved * box.scale}`);
    }
  } finally {
    console.log(`landing's scroll, ${browser}: ${JSON.stringify(results)}`);
  }
});
