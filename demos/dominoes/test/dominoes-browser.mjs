// dominoes: walking, turning and the wheel move the eye as the program's own numbers say; a click sets a stone, a line a row,
// a click pushes it; all is set up again, one's own stones too, and then without them; the evening pushed once falls to its
// bell, and is heard; it draws at many sizes of the page, and while its edge is dragged.
// Usage: node demos/dominoes/test/dominoes-browser.mjs, in the browser DOLLY_BROWSER names or in both, on a display with a GPU.
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { composed } from "../../../test/browser.mjs";
import { delay, demoTest, shellPrompt } from "../../browser.mjs";

// In place of the browser's sound output, which a machine may lack: Dolly's own audio thread (host/audio/worklet.mjs) reads what
// the program sends, 128 frames at a time by the clock, and the loudest 2048 of them are kept, a channel each.
function silentOutput() {
  let Player;
  const thread = { AudioWorkletProcessor: class {}, registerProcessor: (name, player) => { Player = player; }, loudest: [0, 0] };
  Object.assign(globalThis, thread);
  globalThis.AudioContext = class extends EventTarget {
    state = "suspended"; destination = {};
    audioWorklet = { addModule: url => import(url) };
    async suspend() {}
    async resume() { this.state = "running", this.dispatchEvent(new Event("statechange")); }
  };
  globalThis.AudioWorkletNode = class {
    constructor(context, name, options) {
      const player = new Player(options), block = [new Float32Array(128), new Float32Array(128)], sums = [0, 0];
      let played = 0, began;
      setInterval(() => {
        if (context.state !== "running") return;
        for (began ??= performance.now(); played < (performance.now() - began) * 48; played += 128) {
          block.forEach(channel => channel.fill(0)), player.process([], [block]);
          block.forEach((channel, i) => { sums[i] += channel.reduce((sum, x) => sum + x * x, 0); });
          if (played % 2048 === 1920) sums.forEach((sum, i) => { loudest[i] = Math.max(loudest[i], Math.sqrt(sum / 2048)), sums[i] = 0; });
        }
      }, 5);
    }
    connect() {}
    disconnect() {}
  };
}

const width = 1280, height = 720;
// The program's picture is in #gpu-display, its width rounded up to a multiple of 32 (host/gpu/worker.mjs); the terminal's is in #display.
const shows = (page, width, height) => page.waitForFunction(([width, height]) => {
  const picture = document.querySelector("#gpu-display");
  return __dolly.transport.graphicsActive() && picture?.checkVisibility() && picture.width === Math.ceil(width / 32) * 32 && picture.height === height;
}, [width, height], { timeout: 60_000 });
for (const browser of browsers) await demoTest("dominoes", { image: "dominoes", webgpu: "window", browser, timeout: 600_000 }, async ({ open }) => {
  // The image as it is opens on the hall. The rest is played in its parts with a console (console@0), which reads what the program says.
  const viewport = { width, height }, alone = await open({ prompt: null, viewport });
  await shows(alone.page, width, height), await alone.page.keyboard.press("F10"), await alone.prompt(shellPrompt), await alone.page.context().close();
  const beside = await composed(["runtime", "display", "input", "touch", "gpu", "threads", "audio", "console"], ["core", "posix", "dominoes-build"],
    { setup: page => page.addInitScript(silentOutput) });
  const { page, run, start } = await open({ ...beside, viewport });
  await page.waitForFunction(() => typeof __dolly.openConsole === "function");
  const said = () => page.evaluate(async () => new Response((await __dolly.openConsole({ pipes: true, argv: ["/bin/slop", "-c", "cat /tmp/said"] })).output).text());
  const { keyboard, mouse } = page;
  // What the program says, until it answers: no step below waits a time and hopes.
  async function until(what, answer, limit = 30_000) {
    for (const since = Date.now(); ; await delay(100)) {
      const now = await said(), found = answer(now);
      if (found) return found;
      if (Date.now() - since > limit) throw new Error(`${what}: not within ${limit / 1000} s. It said: ${now.slice(-1500)}`);
    }
  }
  // Plays, leaves, and gives all the program said.
  async function played(play) {
    await run("rm -f /tmp/said");
    const going = start("dominoes > /tmp/said 2>&1");
    await until("the first picture", said => said.includes("first picture after")), await play(), await keyboard.press("F10");
    assert.equal(await going.done, 0);
    return said();
  }
  const place = /stands at ([^ ,]+),([^ ,]+),([^ ,]+), turned ([^ ,]+), down (\d\.\d\d)/g;
  const places = said => [...said.matchAll(place)].map(one => one.slice(1).map(Number));
  // Does something that moves the eye, and waits until it stands elsewhere.
  async function moves(what, act) {
    const before = String(places(await said()).at(-1));
    await act();
    return until(what, said => { const now = places(said).at(-1); return now && String(now) !== before && now; });
  }
  const hold = async (key, time = 700) => { await keyboard.down(key), await delay(time), await keyboard.up(key); };
  const look = async (x, y) => { await mouse.move(640, 360), await mouse.down({ button: "right" }), await mouse.move(640 + x, 360 + y, { steps: 12 }), await mouse.up({ button: "right" }); };
  const stand = said => [...said.matchAll(/(\d+) stones stand, (\d+) of them/g)].map(one => one.slice(1).map(Number));
  const lie = said => [...said.matchAll(/(\d+) of (\d+) lie, (\d+) of (\d+)/g)].map(one => one.slice(1).map(Number)).at(-1);

  // W and S go there and back along the look, D to its right; the button turns and the wheel comes down, never through the floor.
  await played(async () => {
    const turned = await moves("a look", () => look(-200, 60)), ahead = await moves("W", () => hold("w", 1400));
    const back = await moves("S", () => hold("s")), right = await moves("D", () => hold("d"));
    const near = await moves("the wheel", async () => { await mouse.move(640, 500); for (let i = 0; i < 40; i++) await mouse.wheel(0, -120), await delay(20); });
    const all = JSON.stringify({ turned, ahead, back, right, near }), along = [-Math.sin(turned[3]), -Math.cos(turned[3])];
    const went = (from, to) => { const x = to[0] - from[0], z = to[2] - from[2]; return { along: x * along[0] + z * along[1], aside: z * along[0] - x * along[1] }; };
    // A busy machine lets a key go late; an eye that has come to a wall by then has slid along it.
    const straight = (one, to) => Math.abs(one) < 0.3 || Math.abs(to[0]) > 88 || Math.abs(to[2]) > 58;
    const w = went(turned, ahead), s = went(ahead, back), d = went(back, right);
    assert.ok(w.along > 3 && straight(w.aside, ahead), `W went ahead: ${all}`);
    assert.ok(s.along < -3 && straight(s.aside, back), `S went back: ${all}`);
    assert.ok(d.aside > 3 && straight(d.along, right), `D went to the right: ${all}`);
    for (const one of [ahead, back, right]) assert.deepEqual([one[1], one[3], one[4]], [turned[1], turned[3], turned[4]], `walking keeps the height and the look: ${all}`);
    assert.ok(near[1] < right[1] && near[1] >= 1.6, `the wheel came down to the floor and not through it: ${all}`);
  });

  // A key held while the window is another's does not walk on: it stands though the key was never let go.
  await played(async () => {
    await moves("a lost window", async () => { await keyboard.down("w"), await delay(300), await page.evaluate(() => dispatchEvent(new Event("blur"))); });
    await keyboard.up("w");
  });

  // One stone, a row, pushed; all up again; then without them.
  let row;
  const built = await played(async () => {
    await moves("a look", () => look(-240, 60)), await mouse.click(640, 300);
    await mouse.move(380, 620), await mouse.down(), await mouse.move(640, 560, { steps: 12 }), await mouse.move(900, 620, { steps: 12 }), await mouse.up();
    row = Number((await until("a row", said => said.match(/a row of (\d+)/)))[1]);
    await mouse.click(382, 618);
    // The row falls; the stone beside it and the evening stand.
    await until(`the fall of a row of ${row}`, said => String(lie(said)) === String([row, 6953 + row, row, 1 + row]));
    for (const wanted of [[6953 + row, 1 + row], [6952, 0]]) await keyboard.press("r"), await until("all up again", said => String(stand(said).at(-1)) === String(wanted));
  });
  assert.ok(row >= 6, built);
  assert.deepEqual(stand(built), [[6952, 0], [6953 + row, 1 + row], [6952, 0]]);

  // The evening, to its end: the first stone glows left of the middle, and a row begun beside its first bend falls with it.
  await played(async () => {
    await mouse.move(width * 0.47, height * 0.60), await mouse.down(), await mouse.move(width * 0.8, height * 0.85, { steps: 24 }), await mouse.up();
    const own = Number((await until("a row", said => said.match(/a row of (\d+)/)))[1]);
    assert.ok(own > 4, `a row of ${own}`);
    await mouse.click(width * 0.34, height * 0.63);
    await until(`the evening's end, with a row of ${own}`, said => { const now = lie(said); return now && now[0] > 6912 + own && now[1] === 6952 + own && now[2] === own && now[3] === own; }, 200_000);
  });
  const heard = await page.evaluate(() => loudest);
  assert.ok(Math.min(...heard) > 0.01, `the loudest it sent: ${heard}`);

  // Sizes: its first picture fills one packet to the GPU, about, so where that is cut hangs on a few pixels (1098x650 ended it).
  for (const [width, height] of [[320, 240], [333, 251], [390, 844], [641, 401], [1024, 768], [1098, 648], [1098, 650], [1099, 651], [1366, 768], [1599, 899], [1920, 1080]]) {
    await page.setViewportSize({ width, height });
    const one = start("dominoes > /tmp/size 2>&1");
    await shows(page, width, height).catch(async error => { throw new Error(`${width}x${height}, status ${one.status}`, { cause: error }); });
    await keyboard.press("F10");
    assert.equal(await one.done, 0, `${width}x${height}`);
  }
  // The edge dragged while it runs: it lives, and ends at the last size.
  const dragged = start("dominoes > /tmp/dragged 2>&1");
  await shows(page, 1920, 1080);
  for (let i = 0; i < 60; i++) await page.setViewportSize({ width: 1500 - 14 * i, height: 900 - 8 * i }), await delay(50);
  await page.setViewportSize({ width: 640, height: 400 });
  await shows(page, 640, 400);
  assert.equal(dragged.status, null, "it ended while the edge was dragged");
  await keyboard.press("F10");
  assert.equal(await dragged.done, 0);
});
