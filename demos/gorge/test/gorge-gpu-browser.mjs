// gorge on gpu@0, on a real adapter, in a window on the private X display DISPLAY names: the canyon is made and shown
// without WebGPU errors, is walked by keys on a PC and by a thumb on a phone's screen with the least limits WebGPU
// allows, is made anew when its file is saved, and is left through the
// temple's door for the forest in the snow.
// Usage: [DOLLY_BROWSER=firefox] node demos/gorge/test/gorge-gpu-browser.mjs [phone] [things|play|next|hand|worlds|times|fingers|lying|early]
// With play: as one who comes to the page does it, by mouse and keys, from the street through the arch into the reef.
// With next: every world by the N key, and the tour.
// With hand: the temple is pulled nearer, its number is in the canyon's file, and is taken back; then the file's number is changed and the temple goes.
// With straight: only W (or, with fingers, only the thumb), from the start to the first lantern behind the gate. With sunrise: the same, with a picture every half second round the last lantern, when the view turns to the sun and back. With worlds: on foot from lantern to lantern through all six, back to the street, each lantern said with its second; with a world's name as well, that one alone and through its gate. It ends when nothing new was lit for a minute of the walk's own time.
// With fingers (upright) or lying: on a phone of 390 by 844 by touch alone: a lantern, the lamp, the next world, and through a gate by taps.
// With hurry: N again and again without waiting: each press leads on by itself. With slow: the street as on a card eight times slower, then in a small window.
// With full: as on a card on which other programs leave ever less room, and none; then with room again.
// With memory: what each world takes of the card at 1600 by 900 and at 2560 by 1440, alone and with the next one behind its gate.
// With whale: the reef, looking up, a picture every eight seconds while the whale goes once round.
// With early: who taps, clicks or walks while the picture that opens the street still stands is in the street all the same; with fingers as well, on the upright phone.
// With small as well: on the upright phone's screen, where one world is held at a time.
// With times: how fast each of the six is drawn at 1280 by 720 while one stands in it, the resolution left to itself.
// With things: a program of its own throws lamps and crates beside the running world, lines of text place more, and
// each process has its lantern.
import assert from "node:assert/strict";
import { devices } from "playwright-core";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest, heardAudio, meterAudio, shellPrompt } from "../../browser.mjs";

const words = process.argv.slice(2), [browser] = browsers, phone = words.includes("phone"), times = words.includes("times"), lying = words.includes("lying"), fingers = lying || words.includes("fingers");
const name = `gorge-${browser}${phone ? "-phone" : fingers ? lying ? "-lying" : "-upright" : words.includes("small") ? "-small" : ""}`;
const pixel = devices["Pixel 7"], desk = words.includes("sunrise") || words.includes("memory") ? { viewport: { width: 1600, height: 900 }, deviceScaleFactor: 1 } : { viewport: { width: 1280, height: 720 }, deviceScaleFactor: times ? 1 : 2 }; // 2560 by 1440, or half
const device = fingers || words.includes("small") ? { viewport: lying ? { width: 844, height: 390 } : { width: 390, height: 844 }, deviceScaleFactor: 3, hasTouch: true, isMobile: true } : !phone ? desk : browser === "chromium" ? pixel : { viewport: pixel.viewport, deviceScaleFactor: pixel.deviceScaleFactor, hasTouch: true };
await demoTest(name, { image: "gorge", webgpu: "window", browser, timeout: words.includes("worlds") ? 1_500_000 : 540_000 }, async ({ open }) => {
  const errors = [], opened = performance.now();
  let card;
  const { page, text, prompt, start, run } = await open({ prompt: null, device, setup: page => {
      if (words.includes("full") || words.includes("memory")) page.on("worker", worker => { if (worker.url().includes("/gpu/")) card = worker.evaluate(smallCard).then(() => worker); });
      if (words.includes("play")) page.addInitScript(meterAudio);
      page.on("pageerror", error => errors.push(error.message));
      page.on("console", message => { // a card that is full, with which it copes, is no error
        if (/GPU|WebGPU/.test(message.text()) && !/OUT_OF_DEVICE_MEMORY/.test(message.text())) errors.push(message.text()); });
    } });
  const picture = label => page.screenshot({ path: `build/${name}-${label}.png` });
  await page.waitForFunction(() => globalThis.__dolly?.transport?.graphicsActive());
  console.log(`the display after ${((performance.now() - opened) / 1000).toFixed(1)} s`);
  if (words.includes("things")) return things({ page, text, prompt, start, run, picture, errors });
  if (words.includes("play")) return play({ page, text, prompt, run, picture, errors });
  if (words.includes("hand")) return hand({ page, text, prompt, start, run, picture, errors });
  if (words.includes("next")) return next({ page, text, prompt, picture, errors });
  if (words.includes("straight")) return straight({ page, text, prompt, start, run, picture, errors });
  if (words.includes("hurry")) return hurry({ page, text, prompt, start, run, picture, errors });
  if (words.includes("full")) return full({ page, text, prompt, start, run, picture, errors, card: await card });
  if (words.includes("memory")) return memory({ page, prompt, start, run, text, errors, card: await card });
  if (words.includes("slow")) return slow({ page, text, prompt, start, run, picture, errors });
  if (words.includes("sunrise")) return sunrise({ page, text, prompt, start, run, errors });
  if (words.includes("whale")) return whale({ page, prompt, start, picture, errors });
  if (words.includes("early")) return early({ page, text, prompt, start, run, picture, errors });
  if (fingers) return byFingers({ page, text, prompt, start, run, picture, errors });
  if (times) return frameTimes({ page, text, prompt, start, run, errors });
  if (words.includes("worlds")) return worlds({ page, text, prompt, start, run, picture, errors });
  await delay(20_000);
  await picture("first");
  assert.deepEqual(errors, []);
  await page.keyboard.press("q");
  await prompt(shellPrompt);
  const said = await text();
  console.log(said.trim());
  assert.match(said, /the world after/);
  const settings = `${phone ? "GORGE_LIMITS=least " : ""}GORGE_SPEED=0 GORGE_SCALE=${phone ? 0.5 : 0.67}`;
  for (const [world, from] of [["canyon", 98], ["city", 30], ["reef", 30]]) {
    const running = start(`GORGE_GATES=0 GORGE_FROM=${from} ${settings} /bin/foreground /usr/bin/gorge ${world}`);
    await delay(16_000);
    await picture(world);
    await page.keyboard.press("q");
    assert.equal(await running.done, 0);
    await run("clear; cat /home/dolly/gorge/numbers");
    console.log(`${world}: ${(await text()).trim()}`);
  }
  // Another program changes the world's file while one stands in it: thin columns, and the pool two metres higher. It comes whole,
  // by its name: an empty file is a world without a sun, and an error.
  await run("clear");
  const mine = "/home/dolly/gorge/canyon.wgsl", change = "s/12.4, 0.78/12.4, 0.40/; s/@ water -0.17/@ water 1.6/";
  const changing = start(`slop -c "sleep 9; sed '${change}' /usr/share/gorge/canyon.wgsl > ${mine}.new; mv ${mine}.new ${mine}" & GORGE_GATES=0 GORGE_FROM=98 ${settings} /bin/foreground /usr/bin/gorge canyon`);
  await delay(24_000);
  await picture("changed");
  await page.keyboard.press("q");
  assert.equal(await changing.done, 0);
  console.log((await text()).trim());
  assert.match(await text(), /made again from/);
  // On its tour it goes through the temple's door into the snow, which was made meanwhile.
  await run(`clear; rm ${mine}`);
  const going = start(`${settings.replace("SPEED=0", "SPEED=1.5")} GORGE_FROM=124 /bin/foreground /usr/bin/gorge canyon`);
  await delay(12_000);
  await picture("gate");
  await delay(18_000);
  await picture("through");
  await page.keyboard.press("q");
  assert.equal(await going.done, 0);
  console.log((await text()).trim());
  assert.match(await text(), /through the gate into snow/);
  assert.deepEqual(errors, []);
});

async function play({ page, text, prompt, run, picture, errors }) {
  await delay(10_000);
  await picture("start");
  // One who holds W and nothing else ends in the reef, however long it takes to be made.
  await page.keyboard.down("w");
  for (let second = 5; second <= 85; second += 5) { await delay(5_000); await picture(`w-${second}`); }
  await page.keyboard.up("w");
  const { width, height } = page.viewportSize();
  const look = async x => { for (let i = 0; i < 40; i++) { await page.mouse.move(width / 2 + x * i / 40, height / 2); await delay(16); } };
  await page.mouse.click(width / 2, height / 2);
  await delay(500);
  await look(500);
  await picture("looked-right");
  // And one who runs on against the rock stays in the world.
  await page.keyboard.down("Shift");
  await page.keyboard.down("w");
  await delay(12_000);
  await page.keyboard.up("w");
  await page.keyboard.up("Shift");
  await picture("ran-at-the-rock");
  console.log(`heard: ${(await heardAudio(page)).map(x => x.toFixed(3))}`);
  await page.keyboard.press("q");
  await prompt(shellPrompt);
  const told = await text();
  console.log(told.trim());
  assert.match(told, /through the gate into reef/);
  await run("clear; cat ~/gorge/numbers");
  console.log((await text()).trim());
  assert.match(await text(), /frames a second/);
  assert.deepEqual(errors, []);
}

async function hand({ page, text, prompt, start, run, picture, errors }) {
  await delay(12_000);
  await page.keyboard.press("q");
  await prompt(shellPrompt);
  const file = "/home/dolly/gorge/canyon.wgsl", { width, height } = page.viewportSize();
  const cliff = async () => { await run(`clear; grep -c . ${file}; grep '^const CLIFF' ${file}`); return Number((await text()).match(/CLIFF = ([\d.]+)/)[1]); };
  const pull = async () => {
    await page.mouse.move(width / 2, height * 0.4); await delay(1_500); await picture("hand-before");
    await page.mouse.down(); await delay(300);
    for (let i = 1; i <= 60; i++) { await page.mouse.move(width / 2, height * (0.4 + 0.4 * i / 60)); await delay(33); if (i === 30) await picture("hand-half"); }
    await delay(1_000); await picture("hand-held");
    await page.mouse.up(); await delay(7_000); await picture("hand-after");
  };
  // The terminal is read once it has the screen again.
  const leave = async () => { await page.keyboard.press("q"); assert.equal(await running.done, 0); await page.waitForFunction(() => !globalThis.__dolly.transport.graphicsActive()); };
  await run("clear");
  let running = start("GORGE_GATES=0 GORGE_FROM=108 /bin/foreground /usr/bin/gorge canyon");
  await delay(16_000); await pull();
  await leave();
  const said = await text(); console.log(said.trim()); assert.match(said, /CLIFF: 134\.0 is [\d.]+ now/);
  const pulled = await cliff(); assert.ok(pulled < 131 && pulled > 90, `the cliff at ${pulled}`);
  // Once more, and back; meanwhile nothing was compiled.
  await run("clear"); running = start("GORGE_GATES=0 GORGE_FROM=100 /bin/foreground /usr/bin/gorge canyon");
  await delay(16_000); await page.mouse.move(width / 2, height * 0.45); await delay(1_500); await page.mouse.down(); await delay(300);
  for (let i = 1; i <= 30; i++) { await page.mouse.move(width / 2, height * (0.45 + 0.2 * i / 30)); await delay(33); }
  await delay(500); await page.mouse.up(); await delay(5_000); await page.keyboard.press("z"); await delay(5_000); await picture("hand-back");
  await leave();
  console.log((await text()).trim()); assert.match(await text(), / is [\d.]+ now/); assert.doesNotMatch(await text(), /made again/);
  assert.equal(await cliff(), pulled);
  // Pressed as the first picture comes, pulled and let go again before there is a hand: it is answered all the same.
  await run(`clear; cp /usr/share/gorge/canyon.wgsl ${file}`); running = start("GORGE_GATES=0 GORGE_FROM=108 /bin/foreground /usr/bin/gorge canyon");
  await page.waitForFunction(() => globalThis.__dolly.transport.graphicsActive()); await page.mouse.move(width / 2, height * 0.4); await page.mouse.down();
  for (let i = 1; i <= 15; i++) { await page.mouse.move(width / 2, height * (0.4 + 0.2 * i / 15)); await delay(33); }
  await page.mouse.up(); await picture("hand-early"); await delay(30_000); await picture("hand-early-after");
  await leave();
  console.log((await text()).trim()); const early = await cliff(); assert.ok(early < 131 && early > 90, `the cliff at ${early} after an early pull`);
  // The other way round: another program writes the number.
  await run("clear"); running = start(`slop -c "sleep 20; sed 's/^const CLIFF = [0-9.]*/const CLIFF = 126.0/' /usr/share/gorge/canyon.wgsl > ${file}.new; mv ${file}.new ${file}" & GORGE_GATES=0 GORGE_FROM=108 /bin/foreground /usr/bin/gorge canyon`);
  await delay(32_000); await picture("hand-file");
  await leave();
  console.log((await text()).trim()); assert.match(await text(), /its numbers from/);
  assert.deepEqual(errors, []);
}

async function next({ page, text, prompt, picture, errors }) {
  await delay(6_000);
  await page.keyboard.press("w");
  await picture("next-0");
  for (let n = 1; n < 8; n++) {
    await page.keyboard.press("n");
    await delay(7_000);
    if (n === 4) await page.keyboard.press("f");
    await page.keyboard.down("w");
    await delay(4_000);
    await page.keyboard.up("w");
    await picture(`next-${n}`);
  }
  await page.keyboard.press("t");
  await delay(5_000);
  await picture("t");
  await page.keyboard.press("q");
  await prompt(shellPrompt);
  console.log((await text()).trim());
  assert.deepEqual(errors, []);
}

async function hurry({ page, text, prompt, start, run, picture, errors }) {
  await delay(8_000);
  await page.keyboard.press("q");
  await prompt(shellPrompt);
  const going = start("/bin/foreground /usr/bin/gorge city > /tmp/hurry");
  await delay(14_000);
  for (let n = 1; n <= 5; n++) {
    await page.keyboard.press("n");
    await delay(1_000);
    await picture(`hurry-${n}`);
    await delay(6_000);
  }
  await delay(15_000);
  await picture("hurry-end");
  await page.keyboard.press("q");
  assert.equal(await going.done, 0);
  await run("clear; grep -E 'after N|the world after|behind' /tmp/hurry");
  const told = await text(), waits = [...told.matchAll(/on into \w+, ([\d.]+) s after N/g)].map(m => Number(m[1]));
  console.log(told.trim());
  assert.ok(waits.length >= 4, "a press leads on by itself");
  assert.deepEqual(errors, []);
}

async function slow({ page, text, prompt, start, run, picture, errors }) {
  await delay(8_000);
  await page.keyboard.press("q");
  await prompt(shellPrompt);
  for (const much of [1, 4, 8, 16]) {
    const going = start(`GORGE_SLOW=${much} GORGE_SPEED=0 GORGE_GATES=0 /bin/foreground /usr/bin/gorge city`);
    await delay(40_000);
    await picture(`slow-${much}`);
    if (much === 16) for (const [width, height] of [[1098, 650], [640, 400], [285, 434]]) { await page.setViewportSize({ width, height }); await delay(2_500); await picture(`slow-${width}`); }
    await page.keyboard.press("q");
    assert.equal(await going.done, 0);
    await run("clear; cat ~/gorge/numbers");
    console.log(`${much} times slower: ${(await text()).trim()}`);
  }
  assert.deepEqual(errors, []);
}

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

async function memory({ page, prompt, start, run, text, errors, card }) {
  await delay(6_000);
  await page.keyboard.press("q");
  await prompt(shellPrompt);
  const held = () => card.evaluate(() => Math.round(card.held / 1e6));
  for (const world of ["city", "reef", "canyon", "snow", "cave", "minster"]) {
    const row = [world];
    for (const gates of [0, 1]) {
      const going = start(`GORGE_SPEED=0 GORGE_SCALE=1 GORGE_GATES=${gates} /bin/foreground /usr/bin/gorge ${world}`);
      for (const [width, height] of [[1600, 900], [2560, 1440]]) {
        await page.setViewportSize({ width, height });
        await delay(width === 1600 ? gates ? 18_000 : 6_000 : 4_000);
        row.push(`${width}x${height}${gates ? " and the next" : ""}: ${await held()} MB`);
      }
      await page.keyboard.press("q");
      assert.equal(await going.done, 0);
    }
    console.log(row.join("  "));
  }
  assert.deepEqual(errors, []);
}

async function full({ page, text, prompt, start, run, picture, errors, card }) {
  const has = megabytes => card.evaluate(room => { card.room = room; card.most = card.held; card.refused = 0; }, megabytes * 1e6);
  const held = () => card.evaluate(() => `${Math.round(card.held / 1e6)} MB held, ${Math.round(card.most / 1e6)} at most, ${card.refused} refused`);
  await delay(8_000);
  await page.keyboard.press("q");
  await prompt(shellPrompt);
  // Room for two worlds, for one, for a coarser one, for a smaller picture of it, for the least.
  for (const room of [1e6, 1700, 700, 400, 250]) {
    await has(room);
    const going = start("GORGE_SPEED=0 /bin/foreground /usr/bin/gorge city > /tmp/full");
    await delay(21_000);
    await picture(`full-${room}`);
    const cost = await held();
    await page.keyboard.press("q");
    assert.equal(await going.done, 0, `with ${room} MB it goes on: ${errors.join("\n")}`);
    await run("clear; cat ~/gorge/numbers; grep -i memory /tmp/full; true");
    console.log(`with ${room} MB: ${cost}\n${(await text()).trim()}`);
  }
  // Another program takes the card's memory while one walks and the window grows: the street comes back, coarser.
  await has(1e6);
  const walk = start("/bin/foreground /usr/bin/gorge city > /tmp/full");
  await delay(25_000);
  await has(700);
  await page.setViewportSize({ width: 1400, height: 800 });
  await delay(15_000);
  await picture("full-grown");
  console.log(`grown: ${await held()}`);
  await page.keyboard.press("q");
  assert.equal(await walk.done, 0, "it goes on when the card is full in the middle of it");
  // Nothing at all: it says so in the picture's place, and goes on by itself when there is room.
  await has(20);
  const waits = start("/bin/foreground /usr/bin/gorge city > /tmp/full");
  await delay(12_000);
  await picture("full-none");
  await has(1e6);
  await delay(25_000);
  await picture("full-again");
  await page.keyboard.press("q");
  assert.equal(await waits.done, 0, "it waits for room and goes on");
  await run("clear; cat /tmp/full");
  const told = await text();
  console.log(told.trim());
  assert.match(told, /the world after/);
  assert.deepEqual(errors.filter(error => !/the test's card is full|nvalid/.test(error)), []);
}

// Who only walks straight on from the start: something has to happen within ten seconds.
async function straight({ page, text, prompt, start, run, picture, errors }) {
  await delay(8_000);
  await page.keyboard.press("q");
  await prompt(shellPrompt);
  const walk = start("/bin/foreground /usr/bin/gorge city > /tmp/straight");
  await delay(12_000);
  const hand = fingers && await page.context().newCDPSession(page), touch = (type, ...touchPoints) => hand.send("Input.dispatchTouchEvent", { type, touchPoints });
  if (fingers) {
    await touch("touchStart", { x: 90, y: 600 });
    for (let y = 590; y > 520; y -= 10) { await touch("touchMove", { x: 90, y }); await delay(16); }
  } else await page.keyboard.down("w");
  for (let n = 1; n <= 28; n++) { await delay(3_000); await picture(`straight-${n}`); }
  if (fingers) await touch("touchEnd"); else await page.keyboard.up("w");
  await page.keyboard.press("q");
  assert.equal(await walk.done, 0);
  await run("clear; cat ~/gorge/numbers");
  console.log((await text()).trim());
  await run("clear; grep -E 'lantern|no room|through' /tmp/straight");
  const told = await text();
  console.log(told.trim());
  assert.doesNotMatch(told, /no room/, "a part of the world is only there from afar");
  assert.ok(Number(told.match(/lantern 1 of 4 at ([\d.]+)/)?.[1]) < 22, told);
  assert.match(told, /lantern 4 of 4/, "who only walks sees the morning");
  assert.match(told, /through the gate into reef/, "and, shown the sunrise, goes on the way he went");
  assert.match(told, /reef: lantern 1 of 6/, "and as far as the first lantern behind the gate");
  assert.deepEqual(errors, []);
}
// The quickest turn there is, at the moment that counts: no picture of it may lack a part of the street.
async function sunrise({ page, text, prompt, start, run, errors }) {
  await delay(8_000);
  await page.keyboard.press("q");
  await prompt(shellPrompt);
  const walk = start("/bin/foreground /usr/bin/gorge city > /tmp/sunrise"), begun = performance.now();
  await delay(12_000);
  await page.keyboard.down("w");
  await delay(18_000);
  for (let n = 0; n < 70; n++) {
    const at = (performance.now() - begun) / 1000;
    await page.screenshot({ path: `build/${name}-sunrise-${String(n).padStart(2, "0")}-${at.toFixed(1)}.jpg`, type: "jpeg", quality: 85 });
    await delay(Math.max(0, 500 - (performance.now() - begun - at * 1000)));
  }
  await page.keyboard.up("w");
  await page.keyboard.press("q");
  assert.equal(await walk.done, 0);
  await run("clear; grep lantern /tmp/sunrise; cat ~/gorge/numbers");
  console.log((await text()).trim());
  assert.match(await text(), /lantern 4 of 4/);
  assert.deepEqual(errors, []);
}
async function whale({ page, prompt, start, picture, errors }) {
  await delay(8_000);
  await page.keyboard.press("q");
  await prompt(shellPrompt);
  const reef = start("GORGE_GATES=0 GORGE_SPEED=0 GORGE_FROM=42 /bin/foreground /usr/bin/gorge reef"), { width, height } = page.viewportSize();
  await delay(30_000);
  await page.mouse.click(width / 2, height / 2);
  await delay(500);
  for (let i = 1; i <= 40; i++) { await page.mouse.move(width / 2, height / 2 - 4.5 * i); await delay(16); }
  for (let n = 1; n <= 12; n++) { await delay(8_000); await picture(`whale-${n}`); }
  await page.keyboard.press("q");
  assert.equal(await reef.done, 0);
  assert.deepEqual(errors, []);
}
async function early({ page, text, prompt, start, run, picture, errors }) {
  const hand = await page.context().newCDPSession(page), { width, height } = page.viewportSize();
  const touch = (type, ...points) => hand.send("Input.dispatchTouchEvent", { type, touchPoints: points.map(([x, y], id) => ({ x, y, id })) });
  const act = async () => {
    if (!fingers) { await page.mouse.click(width / 2, height / 2); await page.keyboard.press("w"); return; }
    await touch("touchStart", [195, 420]); await delay(60); await touch("touchEnd");
  };
  const walks = async () => {
    if (!fingers) { await page.keyboard.down("w"); await delay(2_500); await page.keyboard.up("w"); return; }
    await touch("touchStart", [90, 600]);
    for (let y = 590; y > 520; y -= 10) { await touch("touchMove", [90, y]); await delay(16); }
    await delay(2_500); await touch("touchEnd");
  };
  // The street as the page opens it, touched again and again from the first moment; then once each, sooner and later.
  let running = null; const lost = [];
  for (const [n, moments] of [[0, 400, 800, 1_200, 1_600, 2_400, 3_200], [50], [300], [700], [1_200], [2_000]].entries()) {
    if (n) { await run("clear; rm -f /home/dolly/gorge/numbers"); running = start("GORGE_FROM=22 /bin/foreground /usr/bin/gorge city"); await page.waitForFunction(() => globalThis.__dolly?.transport?.graphicsActive()); }
    const begun = performance.now();
    for (const at of moments) { await delay(Math.max(0, at - (performance.now() - begun))); await act(); if (at === moments[0]) await picture(`early-${n}-still`); }
    await delay(9_000); await walks(); await delay(4_000); await picture(`early-${n}`);
    await page.keyboard.press("q");
    if (running) assert.equal(await running.done, 0); else await prompt(shellPrompt);
    await delay(1_000); // the terminal has the page again
    const said = await text(), at = await run("cat /home/dolly/gorge/numbers").then(() => text()).then(all => all.match(/at \[([-\d.]+), ([-\d.]+), ([-\d.]+)\]/)?.slice(1).map(Number));
    console.log(`touched at ${moments.join(", ")} ms: stands at ${at}; ${said.match(/something to look at.*/)?.[0] ?? ""}`);
    if (!at || at.some(Number.isNaN) || Math.abs(at[0]) > 8 || at[2] < 18 || at[2] > 150 || /nowhere/.test(said)) lost.push(moments);
  }
  assert.deepEqual(lost, [], "out of the street");
  assert.deepEqual(errors, []);
}

async function byFingers({ page, text, prompt, start, run, picture, errors }) {
  const { width, height } = page.viewportSize(), hand = await page.context().newCDPSession(page);
  const touch = (type, ...points) => hand.send("Input.dispatchTouchEvent", { type, touchPoints: points.map(([x, y], id) => ({ x, y, id })) });
  const tap = async (x, y) => { await touch("touchStart", [x, y]); await delay(60); await touch("touchEnd"); };
  const drag = async ([x, y], [dx, dy], held = 0) => {
    await touch("touchStart", [x, y]);
    for (let i = 1; i <= 12; i++) { await touch("touchMove", [x + dx * i / 12, y + dy * i / 12]); await delay(16); }
    await delay(held);
    if (held) await picture(`thumb-${Math.round(y)}`);
    await touch("touchEnd");
  };
  await picture("hint");
  await delay(7_000);
  await picture("told");
  await page.keyboard.press("q");
  await prompt(shellPrompt);
  const first = start("GORGE_SPEED=0 GORGE_FROM=44 /bin/foreground /usr/bin/gorge city > /tmp/fingers");
  await delay(9_000);
  await tap(30, 32); // the lamp
  await delay(1_500); // the page's row of keys has come, and the picture is lower
  await picture("lamp");
  await drag([width * 0.75, height * 0.5], [-54, 0]);
  await drag([width * 0.2, height * 0.7], [0, -95], 1_700);
  await delay(1_000);
  await picture("lantern");
  await drag([width * 0.75, height * 0.5], [54, 0]);
  await delay(17_500); // who lights none for so long is shown where the next is
  await picture("mark");
  await drag([width * 0.75, height * 0.5], [-250, 0]);
  await drag([width * 0.75, height * 0.5], [-250, 0]);
  await delay(500);
  await picture("mark-aside");
  await tap(width - 136, 32); // the next world
  await delay(6_000);
  await picture("reef");
  await tap(width / 2, height * 0.62);
  await delay(3_000);
  await picture("reef-tapped");
  await page.keyboard.press("q");
  assert.equal(await first.done, 0);
  const second = start("GORGE_SPEED=0 GORGE_FROM=146 /bin/foreground /usr/bin/gorge city >> /tmp/fingers");
  await delay(16_000);
  await picture("before-gate");
  for (let n = 0; n < 12; n++) { await tap(width / 2, height * 0.6); await delay(2_000); } // the world behind it takes its time on a busy card
  await picture("through-by-taps");
  await tap(width - 41, 32); // the last button leaves, at the second tap
  await delay(700);
  await picture("leave");
  let left = false; second.done.then(() => { left = true; }, () => { left = true; });
  for (let n = 0; n < 8 && !left; n++) { await tap(width - 41, 32); await delay(1_500); } // the picture above may have taken longer than the button waits
  assert.equal(await second.done, 0);
  await run("clear; grep -E 'lantern|into' /tmp/fingers");
  const told = await text();
  console.log(told.trim());
  assert.match(told, /city: lantern 1 of 4/);
  assert.match(told, /on into reef/);
  assert.match(told, /through the gate into reef/);
  assert.deepEqual(errors, []);
}

async function frameTimes({ page, text, prompt, start, run, errors }) {
  await delay(3_000);
  await page.keyboard.press("q");
  await prompt(shellPrompt);
  for (const world of ["city", "reef", "canyon", "snow", "cave", "minster"]) {
    const running = start(`GORGE_SPEED=0 /bin/foreground /usr/bin/gorge ${world}`);
    await delay(26_000); // its light and its resolution settle first
    await page.keyboard.press("q");
    assert.equal(await running.done, 0);
    await run("clear; cat /home/dolly/gorge/numbers");
    console.log(`${world}: ${(await text()).trim()}`);
  }
  assert.deepEqual(errors, []);
}

async function worlds({ page, text, prompt, start, run, picture, errors }) {
  const all = ["city", "reef", "canyon", "snow", "cave", "minster"], one = all.findIndex(world => words.includes(world)), from = Math.max(one, 0);
  const round = Array.from({ length: one < 0 ? 7 : 2 }, (_, n) => all[(from + n) % 6]);
  // It walks by itself, as a player's keys would move it: to each bell, and through each gate as it opens.
  await delay(3_000);
  await page.keyboard.press("q");
  await prompt(shellPrompt);
  const running = start(`GORGE_ALONE=${round.length - 1} /bin/foreground /usr/bin/gorge ${round[0]} > /tmp/round`);
  // It leaves by itself when it has seen the end, or has found nothing new for a minute: a minute of the walk, however slow the computer is.
  let home = false; running.done.then(() => { home = true; }, () => { home = true; });
  for (let n = 1; !home; n++) { await delay(1_000); if (!home && n % 15 === 0) await picture(`alone-${n / 15}`); } // each picture halts the walk for up to three seconds
  assert.equal(await running.done, 0);
  // Each lantern with its second, each gate, and what the card had no room for, a few lines at a time: the terminal shows no more.
  let told = "";
  for (const from of [1, 21, 41]) { await run(`clear; grep -E ': lantern|through the gate|stands behind|no memory|nothing new|ahead' /tmp/round | sed -n '${from},${from + 19}p'`); told += `${(await text()).trim()}\n`; }
  console.log(told);
  for (const world of round.slice(1)) assert.match(told, new RegExp(`through the gate into ${world}`));
  for (const world of round.slice(0, -1)) assert.match(told, new RegExp(`${world}: lantern (\\d) of \\1 `));
  assert.deepEqual(errors, []);
}

async function things({ page, text, prompt, start, run, picture, errors }) {
  await delay(9_000);
  await page.keyboard.press("q");
  await prompt(shellPrompt);
  await run("cd ~");
  const still = `GORGE_GATES=0 GORGE_SPEED=0 GORGE_SCALE=${phone ? 0.5 : 0.67} ${phone ? "GORGE_LIMITS=least " : ""}/bin/foreground /usr/bin/gorge`;
  const during = async (command, from, world, label, seconds) => {
    await run("clear; rm -f gorge/things.txt");
    const running = start(`${command.map(one => `slop -c "${one}" & `).join("")}GORGE_FROM=${from} ${still} ${world}`);
    await delay(seconds * 1000);
    await picture(label);
    await delay(1_500);
    await picture(`${label}-later`);
    await page.keyboard.press("q");
    assert.equal(await running.done, 0);
    await delay(6_000); // what ran beside it has ended
    await run("cat gorge/numbers gorge/errors; true");
    console.log(`${label}: ${(await text()).trim()}`);
  };
  // The street with the lanterns of what runs.
  const lanterns = "sleep 40; timeout 28 /usr/share/gorge/processes 42";
  await during([lanterns], 42, "city", "processes", 52);
  await during([], 118, "city", "sea", 40);
  await during([], 142, "city", "two", 40);
  await during(["sleep 30; throw 400 16"], 112, "canyon", "thrown", 41);
  await during(["sleep 30; for z in 60 63 66 69 72 75; do echo lantern on \\$z 1 >> gorge/things.txt; done; echo crate on 61 -0.6 yaw 0.4 >> gorge/things.txt"], 56, "canyon", "lanterns", 38);
  assert.deepEqual(errors, []);
}
