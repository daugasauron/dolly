// gorge on gpu@0, on a real adapter, in a window on the private X display DISPLAY names: one walks as a player does, and
// where one gets is read from what the program says of every picture (GORGE_SAYS).
// Usage: [DOLLY_BROWSER=firefox] node demos/gorge/test/gorge-gpu-browser.mjs [itself|takes|walk|stuck|escape|mouse|fingers|lying|worlds|next|times|full|memory]
// itself [WORLD]: four minutes in which nobody does anything, from that world on: nowhere does it stand, and how long pictures take. takes: a key, a click and Space
//   have the walk at once and where one is; let go of, it goes on. In all other modes it is off (GORGE_STANDS).
// walk: in the canyon by mouse and keys: an even pace, along rock that stands in the way, a key held as the window loses
//   the keyboard, and through the temple's door. fingers (upright) and lying: by two thumbs on a phone of 390 by 844.
// stuck [82|91]: slantwise into the rock where one used to stand still, from both places or from one, and every stand told. escape: by the screen's own key. mouse: taken back after Escape ten times in every world, and
//   the look, which neither the taking nor a page that stands still for a while throws round.
// worlds: ten seconds against whatever is there in each of the six. next: every world by the N key.
// times: how fast each is drawn at 1280 by 720 while one stands and while one runs, the resolution left to itself.
// full: as on a card on which other programs leave ever less room, and none; then with room again.
// memory: what each world takes of the card at 1600 by 900 and at 2560 by 1440, alone and with the next one behind its gate.
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest, shellPrompt } from "../../browser.mjs";

const [mode = "walk", half] = process.argv.slice(2), [browser] = browsers, lying = mode === "lying", fingers = lying || mode === "fingers";
const name = `gorge-${browser}-${mode}`, all = ["city", "reef", "canyon", "snow", "cave", "minster"];
const device = fingers ? { viewport: lying ? { width: 844, height: 390 } : { width: 390, height: 844 }, deviceScaleFactor: 3, hasTouch: true, ...browser === "chromium" && { isMobile: true } }
  : { viewport: mode === "memory" ? { width: 1600, height: 900 } : { width: 1280, height: 720 }, deviceScaleFactor: 1 };
// Escape by XTest, in the largest window there is: without a window manager nobody has given it the keyboard.
const pressEscape = `
import ctypes, time
x = ctypes.CDLL("libX11.so.6"); t = ctypes.CDLL("libXtst.so.6"); x.XOpenDisplay.restype = ctypes.c_void_p; d = ctypes.c_void_p(x.XOpenDisplay(None)); L = ctypes.c_ulong
x.XDefaultRootWindow.restype = L; root = L(x.XDefaultRootWindow(d)); a, b, kids, n = L(), L(), ctypes.POINTER(L)(), ctypes.c_uint()
x.XQueryTree(d, root, ctypes.byref(a), ctypes.byref(b), ctypes.byref(kids), ctypes.byref(n)); best = (0, 0)
for i in range(n.value):
    r, v = L(), [ctypes.c_int() for _ in range(2)] + [ctypes.c_uint() for _ in range(4)]
    x.XGetGeometry(d, L(kids[i]), ctypes.byref(r), *map(ctypes.byref, v)); best = max(best, (v[2].value * v[3].value, kids[i]))
x.XSetInputFocus(d, L(best[1]), 1, 0); x.XSync(d, 0); time.sleep(0.3); key = x.XKeysymToKeycode(d, L(0xff1b))
for down in (1, 0): t.XTestFakeKeyEvent(d, key, down, 0); x.XSync(d, 0); time.sleep(0.06)
`;

await demoTest(name, { image: "gorge", webgpu: "window", browser, timeout: 540_000 }, async ({ open }) => {
  const errors = [];
  let card;
  const { page, text, prompt, start, run } = await open({ prompt: null, device, setup: page => {
      if (mode === "full" || mode === "memory") page.on("worker", worker => { if (worker.url().includes("/gpu/")) card = worker.evaluate(smallCard).then(() => worker); });
      page.on("pageerror", error => errors.push(error.message));
      page.on("console", message => { // a card that is full, with which it copes, is no error
        if (/GPU|WebGPU/.test(message.text()) && !/OUT_OF_DEVICE_MEMORY/.test(message.text())) errors.push(message.text()); });
    } });
  await page.waitForFunction(() => globalThis.__dolly?.transport?.graphicsActive());
  await delay(6_000);
  const { width, height } = page.viewportSize(), keys = page.keyboard;
  const picture = label => page.screenshot({ path: `build/${name}-${label}.png` });
  await picture("opens");
  const leave = async () => { await keys.press("Control+c"); await page.waitForFunction(() => !globalThis.__dolly.transport.graphicsActive()); };
  await leave();
  await prompt(shellPrompt);
  // Runs WORLD while DO plays in it, and gives what it said: every picture's time, world, eye, look and how long it took.
  const walked = async (world, settings, play, says = "/tmp/says") => {
    await run(`clear; rm -rf ${says}; mkdir -p ${says}`);
    const going = start(`GORGE_SAYS=${says} ${settings.includes("GORGE_GOES") ? "" : "GORGE_STANDS=1"} ${settings} /bin/foreground /usr/bin/gorge ${world} > ${says}/told`);
    await page.waitForFunction(() => globalThis.__dolly.transport.graphicsActive());
    await play();
    await delay(1_500); // its last pictures are written
    await leave();
    await going.done;
    await page.mouse.move(1, 1); // on the page, a late move of it would pull text()'s selection along
    // As many lines at a time as the screen holds: on a phone each takes two rows. None may be missing.
    await run(`clear; wc -l < ${says}/track`);
    const lines = Number((await text()).match(/^\s*(\d+)\s*$/m)[1]), { cols, rows } = await page.evaluate(() => globalThis.__dolly.transport.dimensions()), some = Math.min(24, Math.floor((rows - 2) / Math.ceil(80 / cols)));
    let track = "";
    for (let from = 1; from <= lines; from += some) {
      await run(`clear; sed -n '${from},${from + some - 1}p' ${says}/track`);
      const read = (await text()).split("\n").filter(line => /^\d+\.\d+ [a-z]+ (-?[\d.]+ ){7}[\d.]+$/.test(line.trim()));
      assert.equal(read.length, Math.min(some, lines - from + 1), "every line of the record is read");
      track += `${read.join("\n")}\n`;
    }
    return track.trim().split("\n").map(line => { const [time, world, ...rest] = line.trim().split(" "), [x, y, z, yaw, pitch, lapse, near, wants] = rest.map(Number); return { time: Number(time), world, x, y, z, yaw, pitch, lapse, near, wants }; });
  };
  const pace = (track, from, to) => { const a = track.find(p => p.time >= from), b = track.findLast(p => p.time <= to); return Math.hypot(b.x - a.x, b.z - a.z) / (b.time - a.time); };
  const parts = { itself, takes, walk, stuck, escape, mouse, thumbs, worlds, next, times, full, memory };
  await parts[fingers ? "thumbs" : mode]();
  assert.deepEqual(errors.filter(error => mode !== "full" || !/the test's card is full|nvalid/.test(error)), []);

  async function itself() {
    // The record is some fifteen thousand lines: awk tells the changes of world, every stand and every slow picture once one is on the way.
    const says = "/tmp/itself", world = half ?? "city";
    await run(`clear; rm -rf ${says}; mkdir -p ${says}`);
    const going = start(`GORGE_SAYS=${says} /bin/foreground /usr/bin/gorge ${world} > ${says}/told`);
    await page.waitForFunction(() => globalThis.__dolly.transport.graphicsActive());
    const until = performance.now() + 220_000; for (let n = 0; performance.now() < until; n++) { await delay(Math.min(50_000, until - performance.now())); await picture(n); }
    await leave(); await going.done; await page.mouse.move(1, 1);
    await run(`clear; awk '$2 != w { if (w) printf "%s %.0f s, stood %.2f s at z %.0f, longest %.0f ms at z %.0f, over 50 ms: %d\\n", w, $1 - b, m, mz, l * 1000, lz, n; w = $2; b = $1; m = l = n = 0; x = $3; z = $5; t = $1 } ($3 - x) ^ 2 + ($5 - z) ^ 2 > 0.01 { x = $3; z = $5; t = $1 } $1 > 6 { if ($1 - t > m) { m = $1 - t; mz = $5 } if ($8 > l) { l = $8; lz = $5 } if ($8 > 0.05) n++ } END { printf "%s %.0f s, stood %.2f s at z %.0f, longest %.0f ms at z %.0f, over 50 ms: %d\\n", w, $1 - b, m, mz, l * 1000, lz, n }' ${says}/track > ${says}/sum; cat ${says}/sum`);
    const told = (await text()).split("\n").filter(line => line.includes(" stood ") && !line.includes("awk")); console.log(told.join("\n"));
    await run(`clear; awk '{ k = int($1 / 5); n[k]++; if ($8 > 0.05) s[k]++; w[k] = $2; if (k > e) e = k } END { for (k = 0; k <= e; k++) printf "%d-%s:%d/%d ", k * 5, w[k], s[k], n[k] }' ${says}/track`); console.log("pictures over 50 ms of all, by five seconds:", (await text()).match(/\d+-[a-z]+:\d+\/\s*\d+/g).join(" "));
    await run(`clear; grep ' s: ' ${says}/told`); console.log((await text()).split("\n").filter(line => / s: /.test(line) && !line.includes("grep")).join("\n"));
    assert.ok(told.length >= 5, "it goes from world to world"); for (const line of told) assert.ok(Number(line.match(/stood ([\d.]+)/)[1]) <= 1, line);
  }
  async function takes() {
    const marks = {}, begun = performance.now(), mark = label => { marks[label] = (performance.now() - begun) / 1000; };
    const track = await walked("canyon", "GORGE_GOES=1 GORGE_FROM=60", async () => {
      await delay(9_000); await keys.down("w"); await delay(1_000); await keys.up("w"); mark("w-end"); // a key
      await delay(3_000); await keys.press("Space"); mark("space"); await delay(4_000); // its key begins it
      await page.mouse.click(width / 2, height / 2); await page.waitForFunction(() => document.pointerLockElement); mark("click"); await delay(3_000);
      await page.evaluate(() => document.exitPointerLock()); mark("escape"); await delay(4_000); // let go
      await keys.press("Space"); mark("off"); await delay(2_000); await keys.down("d"); await delay(600); await keys.up("d"); mark("d-end"); await delay(23_000); mark("still-off");
      await keys.press("Space"); mark("on"); await delay(4_000); await keys.down("s"); await delay(600); await keys.up("s"); mark("idle"); await delay(19_000); mark("nearly"); await delay(6_000); mark("again");
    });
    const ended = track.at(-1).time - (marks.again + 1.5), at = label => marks[label] + ended; // the clocks are joined at the end
    const went = (from, to) => { const a = track.find(p => p.time >= from), b = track.findLast(p => p.time <= to); return Math.hypot(b.x - a.x, b.z - a.z); };
    const steps = track.slice(1).map((p, i) => ({ far: Math.hypot(p.x - track[i].x, p.z - track[i].z) / Math.max(p.lapse, 0.016), turned: Math.abs(Math.atan2(Math.sin(p.yaw - track[i].yaw), Math.cos(p.yaw - track[i].yaw))) / Math.max(p.lapse, 0.016), time: p.time }));
    const quickest = Math.max(...steps.map(s => s.far)), turned = Math.max(...steps.map(s => s.turned));
    const seen = { "by itself": went(at("w-end") - 5, at("w-end") - 2), "after a key": went(at("w-end") + 0.6, at("space") - 0.2), "Space": went(at("space") + 1, at("click") - 0.2), "after a click": went(at("click") + 0.6, at("escape") - 0.2),
      "let go": went(at("escape") + 1, at("off") - 0.2), "Space again": went(at("off") + 0.8, at("off") + 1.8), "off for good": went(at("d-end") + 0.8, at("still-off")), "19 s after a key": went(at("idle") + 0.8, at("nearly")), "25 s after": went(at("nearly") + 2.5, at("again")) };
    console.log(Object.entries(seen).map(([label, far]) => `${label} ${far.toFixed(2)} m`).join(", "), `; ${quickest.toFixed(1)} m/s at most, turned ${turned.toFixed(2)} rad/s at most`);
    for (const label of ["by itself", "Space", "let go", "25 s after"]) assert.ok(seen[label] > 3, label); for (const label of ["after a key", "after a click", "Space again", "off for good", "19 s after a key"]) assert.ok(seen[label] < 0.15, label);
    assert.ok(quickest < 9, "no jump"); assert.ok(turned < 2, "no jerk of the look");
  }
  async function walk() {
    // The clock of the program and the test's are joined by the first step.
    let marks = {}; const begun = performance.now(), mark = label => { marks[label] = (performance.now() - begun) / 1000; };
    const track = await walked("canyon", "GORGE_FROM=60", async () => {
      await delay(9_000);
      await page.mouse.click(width / 2, height / 2);
      await page.waitForFunction(() => document.pointerLockElement);
      mark("w"); await keys.down("w"); await delay(4_000); mark("w-end"); await picture("walks");
      // Into the canyon's side, and on along it.
      for (let i = 1; i <= 20; i++) { await page.mouse.move(width / 2 + 18 * i, height / 2); await delay(16); }
      await delay(3_000); mark("side"); await delay(5_000); mark("side-end"); await picture("along-the-side");
      // The window loses the keyboard with the key still down: one stands.
      await page.evaluate(() => window.dispatchEvent(new Event("blur"))); await delay(700); mark("lost"); await delay(1_500); mark("lost-end");
      await keys.up("w");
      await page.evaluate(() => { document.exitPointerLock(); window.dispatchEvent(new Event("focus")); });
      await delay(1_600); // Chrome gives the mouse again only a while after Escape
      await page.mouse.click(width / 2, height / 2);
      await page.waitForFunction(() => document.pointerLockElement, null, { timeout: 5_000 });
    });
    const first = track.find((p, i) => i && Math.hypot(p.x - track[i - 1].x, p.z - track[i - 1].z) > 1e-3).time - marks.w, at = label => marks[label] + first;
    const straight = pace(track, at("w") + 0.6, at("w-end")), side = pace(track, at("side"), at("side-end")), lost = pace(track, at("lost"), at("lost-end"));
    console.log(`straight on ${straight.toFixed(2)} m/s, along the side ${side.toFixed(2)}, after the keyboard is lost ${lost.toFixed(2)}`);
    assert.ok(straight > 3 && straight < 3.6); assert.ok(side > 0.8, "one slides along rock"); assert.ok(lost < 0.02);
    const through = await walked("canyon", "GORGE_FROM=118", async () => { await delay(30_000); await keys.down("w"); await delay(12_000); await keys.up("w"); await picture("through"); });
    console.log(`through the door: ${through[0].z} to ${through.at(-1).world} ${through.at(-1).z}`);
    assert.equal(through.at(-1).world, "snow");
  }
  async function stuck() {
    const wrong = [];
    for (const from of half ? [Number(half)] : [82, 91]) for (const turn of [160, -160, 320, -320]) {
      const track = await walked("canyon", `GORGE_FROM=${from}`, async () => {
        await delay(9_000); await page.mouse.click(width / 2, height / 2); await page.waitForFunction(() => document.pointerLockElement);
        for (let i = 1; i <= 20; i++) { await page.mouse.move(width / 2 + turn / 20 * i, height / 2); await delay(16); }
        await keys.down("w"); await delay(9_000); await keys.up("w"); await delay(1_000);
        await keys.down("s"); await delay(1_500); await keys.up("s"); // wherever that led, one turns away and is out
      });
      const walks = track.filter(p => p.wants), first = walks[0].time, back = walks.findIndex((p, i) => i && p.time - walks[i - 1].time > 0.6), there = back < 0 ? walks : walks.slice(0, back);
      // Every stand of more than 0.3 s: from when to when, where, which way one looked, the field there and the slowest picture meanwhile.
      const stands = [];
      for (let i = 0; i < there.length;) { let j = i; while (j < there.length && Math.hypot(there[j].x - there[i].x, there[j].z - there[i].z) < 0.1) j++;
        const a = there[i], b = there[Math.min(j, there.length - 1)]; if (b.time - a.time > 0.3) stands.push({ a, long: b.time - a.time, slowest: Math.max(...there.slice(i, j + 1).map(p => p.lapse)) }); i = Math.max(j, i + 1); }
      const end = there.at(-1), away = back < 0 ? 0 : Math.max(...walks.slice(back).map(p => Math.hypot(p.x - end.x, p.z - end.z))), longest = Math.max(0, ...stands.map(s => s.long)), sorted = there.map(p => p.lapse).sort((a, b) => a - b);
      console.log(`from ${from}, turned ${turn} (${(there.at(-1).yaw - track[0].yaw).toFixed(2)}): ${(Math.hypot(end.x - walks[0].x, end.z - walks[0].z)).toFixed(1)} m in ${(end.time - first).toFixed(1)} s, stood ${longest.toFixed(1)} s at most, back ${away.toFixed(1)} m in 1.5 s; pictures ${(sorted[sorted.length >> 1] * 1000).toFixed(0)} ms, the longest ${(sorted.at(-1) * 1000).toFixed(0)}`);
      for (const { a, long, slowest } of stands) console.log(`  stood ${long.toFixed(2)} s from ${(a.time - first).toFixed(1)} s on at ${a.x} ${a.y} ${a.z}, looking ${a.yaw}, the field ${a.near}, the slowest picture ${(slowest * 1000).toFixed(0)} ms`);
      if (longest > 1 || away < 2) wrong.push(`from ${from}, turned ${turn}`);
    }
    assert.deepEqual(wrong, [], "one sticks");
  }
  // The key a visitor presses, from the screen's own keyboard: the browser takes it before any page does.
  async function escape() {
    const track = await walked("canyon", "GORGE_FROM=60", async () => {
      await delay(9_000); await page.mouse.click(width / 2, height / 2); await page.waitForFunction(() => document.pointerLockElement);
      await keys.down("w"); await delay(1_000); await keys.up("w");
      execFileSync("python3", ["-c", pressEscape]); await page.waitForFunction(() => !document.pointerLockElement, null, { timeout: 4_000 }); console.log("Escape let the mouse go");
      await delay(1_500); assert.ok(await page.evaluate(() => globalThis.__dolly.transport.graphicsActive()), "Escape does not leave");
      await page.mouse.click(width / 2, height / 2); await page.waitForFunction(() => document.pointerLockElement, null, { timeout: 4_000 }); console.log("one click took it again");
      await page.mouse.move(width / 2 + 60, height / 2); await page.mouse.move(width / 2 + 160, height / 2); await delay(300); await keys.down("w"); await delay(1_500); await keys.up("w");
    });
    const again = track.findLast(p => !p.wants && track.some(q => q.time > p.time && q.wants)); console.log(`then turned ${(track.at(-1).yaw - track[0].yaw).toFixed(2)} and walked ${Math.hypot(track.at(-1).x - again.x, track.at(-1).z - again.z).toFixed(1)} m`);
    assert.ok(track.at(-1).yaw - track[0].yaw > 0.1); assert.ok(Math.hypot(track.at(-1).x - again.x, track.at(-1).z - again.z) > 2);
  }
  async function mouse() {
    for (const world of half ? half.split(",") : all) {
      const track = await walked(world, "", async () => {
        await delay(9_000);
        for (let n = 0; n < 10; n++) {
          await page.mouse.move(width * (n % 2 ? 0.1 : 0.9), height * 0.3); // it comes from far off
          await page.mouse.click(width / 2, height / 2);
          await page.waitForFunction(() => document.pointerLockElement, null, { timeout: 4_000 });
          await delay(300);
          await page.evaluate(() => document.exitPointerLock()); // as Escape does, which no test can press in the browser's own window
          await page.waitForFunction(() => !document.pointerLockElement);
          await delay(1_400);
        }
        await page.mouse.click(width / 2, height / 2); await page.waitForFunction(() => document.pointerLockElement); await delay(300);
        for (let i = 1; i <= 4; i++) await page.mouse.move(width / 2 + 100 * i, height / 2);
        await page.evaluate(() => { const until = performance.now() + 700; while (performance.now() < until); }); // a page that stands still
        await delay(500);
      });
      const steps = track.slice(1).map((p, i) => Math.abs(p.yaw - track[i].yaw)), most = Math.max(...steps);
      console.log(`${world}: taken eleven times; the look turns ${most.toFixed(2)} at most from one picture to the next, ${Math.abs(track.at(-1).yaw - track[0].yaw).toFixed(2)} in all`);
      assert.ok(most <= 0.301, "the look jumps");
    }
  }
  async function thumbs() {
    const hand = await page.context().newCDPSession(page), touch = (type, ...points) => hand.send("Input.dispatchTouchEvent", { type, touchPoints: points.map(([x, y, id]) => ({ x, y, id })) });
    const track = await walked("city", "", async () => {
      await delay(9_000); await picture("told");
      const left = [width * 0.2, height * 0.7, 0], right = [width * 0.75, height * 0.6, 1];
      await touch("touchStart", left);
      for (let i = 1; i <= 10; i++) { await touch("touchMove", [left[0], left[1] - 5 * i, 0]); await delay(16); }
      await delay(1_500);
      await touch("touchStart", [left[0], left[1] - 50, 0], right); // the other thumb looks round meanwhile
      for (let i = 1; i <= 20; i++) { await touch("touchMove", [left[0], left[1] - 50, 0], [right[0] - 4 * i, right[1], 1]); await delay(16); }
      await picture("thumbs"); await delay(1_000); await touch("touchEnd");
      await delay(1_000);
      await touch("touchStart", [width - 50, 30, 0]); await delay(60); await touch("touchEnd"); // the next world
      await delay(12_000); await picture("next");
    });
    const [a] = track, street = track.filter(p => p.world === "city").at(-1);
    console.log(`${Math.hypot(street.x - a.x, street.z - a.z).toFixed(1)} m, turned ${(street.yaw - a.yaw).toFixed(2)}, then ${track.at(-1).world}`);
    assert.ok(Math.hypot(street.x - a.x, street.z - a.z) > 4); assert.ok(street.yaw - a.yaw > 0.3); assert.equal(track.at(-1).world, "reef");
  }
  async function worlds() {
    for (const world of all) {
      const track = await walked(world, "", async () => {
        await delay(9_000); await picture(world);
        for (const [key, turn] of [["w", "ArrowRight"], ["w", "ArrowLeft"], ["d", "ArrowRight"], ["a", "ArrowLeft"]]) {
          await keys.down("Shift"); await keys.down(key); await keys.down(turn); await delay(450); await keys.up(turn); await delay(2_000); await keys.up(key); await keys.up("Shift");
        }
        await picture(`${world}-after`);
      });
      const went = track.slice(1).map((p, i) => Math.hypot(p.x - track[i].x, p.z - track[i].z)), way = went.reduce((a, b) => a + b);
      const stepped = track.slice(1).map((p, i) => Math.abs(p.y - track[i].y) / p.lapse);
      console.log(`${world}: ${way.toFixed(1)} m in ten seconds against what is there; the eye ${Math.max(...stepped).toFixed(1)} m/s up or down at most`);
      assert.ok(way > 25, `${world}: one sticks`); assert.ok(Math.max(...stepped) < 8, `${world}: one jumps`);
    }
  }
  async function next() {
    const track = await walked("city", "", async () => { await delay(8_000); for (let n = 1; n <= 6; n++) { await keys.press("n"); await delay(9_000); await picture(`next-${n}`); } });
    const met = track.map(p => p.world).filter((world, i, worlds) => world !== worlds[i - 1]);
    console.log(met.join(" ")); assert.ok(met.length >= 5);
  }
  async function times() {
    for (const world of all) {
      const track = await walked(world, "", async () => { await delay(22_000); await keys.down("Shift"); await keys.down("w"); await delay(6_000); await keys.up("w"); await keys.up("Shift"); });
      const of = (from, to) => { const t = track.filter(p => p.time >= track.at(-1).time - from && p.time < track.at(-1).time - to).map(p => p.lapse * 1000).sort((a, b) => a - b), part = k => t[Math.floor(t.length * k)]?.toFixed(1); return `half ${part(0.5)} ms, 95 of a hundred ${part(0.95)}, 99 ${part(0.99)}, the longest ${t.at(-1)?.toFixed(1)}`; };
      await run("clear; cat /tmp/says/numbers");
      console.log(`${world}: stands: ${of(15, 8)}; runs: ${of(7.5, 1.5)}\n${(await text()).split("\n").slice(1, 4).join("\n")}`);
    }
  }
  async function memory() {
    const held = async () => Math.round(await (await card).evaluate(() => card.held) / 1e6);
    for (const world of all) {
      const row = [world];
      for (const [from, what] of [["GORGE_FROM=20", ""], ["GORGE_FROM=1000", " and the next"]]) await walked(world, from, async () => {
        for (const [width, height] of [[1600, 900], [2560, 1440]]) { await page.setViewportSize({ width, height }); await delay(what ? 20_000 : 6_000); row.push(`${width}x${height}${what}: ${await held()} MB`); }
      });
      console.log(row.join("  "));
    }
  }
  async function full() {
    const worker = await card, has = megabytes => worker.evaluate(room => { card.room = room; card.most = card.held; card.refused = 0; }, megabytes * 1e6);
    const held = () => worker.evaluate(() => `${Math.round(card.held / 1e6)} MB held, ${Math.round(card.most / 1e6)} at most, ${card.refused} refused`);
    // Room for two worlds, for one, for a coarser one, for a smaller picture of it, for the least.
    for (const room of [1e6, 1700, 700, 400, 250]) {
      await has(room);
      const track = await walked("city", "", async () => { await delay(21_000); await picture(`room-${room}`); console.log(`with ${room} MB: ${await held()}`); });
      assert.ok(track.length > 60, `with ${room} MB it goes on`);
    }
    // Another program takes the card's memory while one walks and the window grows: the street comes back, coarser.
    await has(1e6);
    const grown = await walked("city", "", async () => { await delay(20_000); await has(700); await page.setViewportSize({ width: 1400, height: 800 }); await delay(15_000); await picture("grown"); });
    assert.ok(grown.at(-1).time > 28, "it goes on when the card is full in the middle of it");
    // Nothing at all: it says so in the picture's place, and goes on by itself when there is room.
    await has(20);
    const waited = await walked("city", "", async () => { await delay(12_000); await picture("none"); await has(1e6); await delay(25_000); await picture("again"); });
    assert.ok(waited.length > 60, "it waits for room and goes on");
  }
});

// In the GPU's Worker: a card with card.room bytes for this page. What finds none is refused as WebGPU does it: the
// object is an invalid one, and the scope round it tells that there was no memory.
function smallCard() {
  const card = globalThis.card = { room: Infinity, held: 0, most: 0, refused: 0 }, scopes = [], device = GPUDevice.prototype;
  const { pushErrorScope, popErrorScope, createTexture, createBuffer } = device;
  const texel = { r8unorm: 1, r8snorm: 1, r32float: 4, rgba8unorm: 4, bgra8unorm: 4, depth32float: 4, rgba16float: 8 };
  const sizes = ({ size, mipLevelCount = 1, dimension, format }) => {
    const [width, height = 1, layers = 1] = Array.isArray(size) ? size : [size.width, size.height, size.depthOrArrayLayers];
    let bytes = 0;
    for (let mip = 0; mip < mipLevelCount; mip++) bytes += Math.max(width >> mip, 1) * Math.max(height >> mip, 1) * (dimension === "3d" ? Math.max(layers >> mip, 1) : layers) * (texel[format] ?? 4);
    return bytes;
  };
  const counted = (make, bytesOf, invalid) => function (descriptor) {
    const bytes = bytesOf(descriptor);
    if (card.held + bytes > card.room) {
      card.refused++;
      const scope = scopes.findLast(scope => scope.filter === "out-of-memory");
      if (scope) scope.refused = true;
      pushErrorScope.call(this, "validation");
      const object = make.call(this, { ...descriptor, ...invalid });
      popErrorScope.call(this);
      return object;
    }
    const object = make.call(this, descriptor);
    card.held += bytes; card.most = Math.max(card.most, card.held);
    const destroy = object.destroy.bind(object);
    let there = true;
    object.destroy = () => { if (there) card.held -= bytes; there = false; destroy(); };
    return object;
  };
  device.createTexture = counted(createTexture, sizes, { size: [0, 0, 0] });
  device.createBuffer = counted(createBuffer, descriptor => descriptor.size, { usage: 0 });
  device.pushErrorScope = function (filter) { scopes.push({ filter, refused: false }); return pushErrorScope.call(this, filter); };
  device.popErrorScope = function () {
    const { refused } = scopes.pop(), popped = popErrorScope.call(this);
    return popped.then(error => refused ? new GPUOutOfMemoryError("the test's card is full") : error); // in the order they were pushed
  };
}

