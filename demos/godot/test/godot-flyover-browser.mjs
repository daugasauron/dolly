// Voxel Flyover on gpu@0, on a real adapter, on the private X display DISPLAY names: Chrome on
// Vulkan, or the installed Firefox (docs/gpu.md). The front page lists godot-voxel-flyover among
// its applications, and its link starts the game on the page. Enter gives the player the board, a click the game the
// pointer, and the mouse then turns the view and leaves the heading; L gives the pointer back. A click again, and D
// turns the board right and W raises its nose to straight up, while the mouse turns the view down to the ground under
// it and round, which the Q that leaves the shell prints. In Chrome a second flight is played with fingers alone
// (Chrome's own touch events, CDP): a tap takes the board, the ring at the top right gives it back; the left thumb
// holds the stick up and to the right, so the board climbs and turns, while another finger drags the view, and two
// fingers moving apart zoom in. Then the game flies itself through a morning from before a chain's first cloud and
// reports: it flew through it, so the ground the script flies over is the ground the shaders draw on the sphere,
// and its frame has the sky along the top and a scene's worth of colours. Chrome shows its frames on the X display
// by copies (--disable-vulkan-surface): its Vulkan swapchain there shows a full-screen page at half the
// display's rate, whatever the page draws.
// Usage: [DOLLY_BROWSER=firefox] node demos/godot/test/godot-flyover-browser.mjs
import assert from "node:assert/strict";
import { chromium } from "playwright-core";
import { launchInstalledFirefox } from "../../../test/browser.mjs";
import { startBrowserServer } from "../../../test/browser-server.mjs";
import { browsers } from "../../browsers.mjs";

for (const name of browsers) {
  assert.ok(["chromium", "firefox"].includes(name));
  const server = await startBrowserServer(new URL("../../..", import.meta.url).pathname, "godot-voxel-flyover");
  const browser = name === "firefox"
    ? await launchInstalledFirefox()
    : await chromium.launch({ channel: "chrome", headless: false,
      args: ["--no-sandbox", "--ozone-platform=x11", "--enable-unsafe-webgpu", "--use-angle=vulkan", "--enable-features=Vulkan,VulkanFromANGLE",
        "--disable-vulkan-surface"] });
  const deadline = setTimeout(() => void browser.close(), 1_200_000);
  try {
    const page = await browser.newPage({ viewport: { width: 1600, height: 900 } }), errors = [];
    page.setDefaultTimeout(0);
    page.on("pageerror", error => errors.push(error.message));
    page.on("console", message => { if (message.text().startsWith("Dolly GPU:")) errors.push(message.text()); });
    // From the front page, where the application is listed.
    await page.goto(`${server.origin}/`);
    await page.locator('tr[data-image="godot-voxel-flyover"] th a').click();
    await page.waitForURL(`${server.origin}/godot-voxel-flyover/`);
    await page.waitForFunction(() => window.__dolly?.gpu?.active && __dolly.gpu.stats.frames > 120, null, { polling: 250, timeout: 300_000 });
    assert.equal(await page.evaluate(() => __dolly.gpu.isFallbackAdapter), false);
    // Enter takes the board, and the corgi's turn wears off. A person's click captures the pointer, the mouse moves
    // 300 pixels right, and L gives the pointer back: the game prints the heading and the view at each change of hands.
    const box = await page.locator("#display").boundingBox(), x = box.x + box.width / 2, y = box.y + box.height / 2;
    const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));
    const capture = async ([left, top] = [x, y]) => {
      await page.mouse.click(left, top);
      await page.waitForFunction(() => document.pointerLockElement?.id === "display", null, { timeout: 10_000 });
      await sleep(1000);
    };
    await page.keyboard.press("Enter");
    await sleep(3000);
    await capture();
    // The first motion after a capture the game leaves (Firefox reports a jump there), and Firefox gives quick moves
    // of the mouse as one motion: a small move first, then 30 of ten pixels, a frame apart, as a hand moves it.
    await page.mouse.move(x + 2, y);
    await sleep(300);
    for (let step = 1; step <= 30; step++) {
      await page.mouse.move(x + 2 + step * 10, y);
      await sleep(16);
    }
    await sleep(1000);
    await page.keyboard.press("l");
    await page.waitForFunction(() => document.pointerLockElement === null, null, { timeout: 10_000 });
    await sleep(1500);
    // A click again, at the page's top left corner, D held for two seconds, then W, which raises the nose to straight
    // up in some three seconds, held until the Q. Climbing so, the mouse goes down the page and then across it, ten
    // pixels a frame (Firefox moves it only within the page).
    const [left, top, bottom, end] = [box.x + 5, box.y + 5, box.y + box.height - 5, box.x + box.width - 5];
    await capture([left, top]);
    await page.keyboard.down("d");
    await sleep(2000);
    await page.keyboard.up("d");
    await page.keyboard.down("w");
    await sleep(4000);
    await page.mouse.move(left, top + 2);
    await sleep(300);
    for (let at = top + 12; at <= bottom; at += 10) {
      await page.mouse.move(left, at);
      await sleep(16);
    }
    for (let at = left + 10; at <= end; at += 10) {
      await page.mouse.move(at, bottom);
      await sleep(16);
    }
    await sleep(1000);
    await page.keyboard.press("q");
    await page.keyboard.up("w");
    await page.evaluate(() => __dolly.waitForInteractiveTerminal(/dolly:[^\n]*\$\s*$/, "shell"));
    const flight = await page.evaluate(() => __dolly.visibleTerminalText());
    const hands = [...flight.matchAll(/^FLYOVER helm (\d) pointer (\d) heading (-?\d+) pitch -?\d+ view (-?\d+) -?\d+$/gm)]
      .map(([, helm, pointer, heading, view]) => ({ helm, pointer, heading: Number(heading), view: Number(view) }));
    const [, helm, heading, pitch, round, under] = flight.match(/^FLYOVER flown \d+ clouds \d+ score \d+ helm (\d) high -?\d+ heading (-?\d+) pitch (-?\d+) view (-?\d+) (-?\d+) speed \d+ zoom [\d.]+ touches \d+$/m) ?? [];
    const turned = (from, to) => ((to - from) % 360 + 540) % 360 - 180;
    // The view turns 0.0035 radians a pixel of the motion the page is given: 60 degrees for the 300 pixels, less in
    // Firefox, which gave 216 of 240 pixels of moves on 2026-11-18. The heading the mouse leaves as it was.
    const taken = hands.find(change => change.pointer === "1"), freed = hands.slice(hands.indexOf(taken)).find(change => change.helm === "0");
    assert.ok(taken && freed && freed.view >= 40 && freed.view <= 65 && Math.abs(turned(taken.heading, freed.heading)) <= 2,
      `the mouse turns the view, not the heading: ${flight}`);
    // From the board taken again, D turns the heading right, 0.55 radians a second once the turn is in (some 60 degrees
    // for the two seconds); W raises the nose to straight up (89 whole degrees, as it nears 90). There the mouse's
    // way down the page (3.1 radians) turned the view from the nose to over 70 degrees below level, the ground under
    // the board, and its way across (5.6 radians) round 270 degrees and more (less in Firefox, as above): a finger
    // turns it all the way round (godot-flyover-touch-browser.mjs).
    const retaken = hands.slice(hands.indexOf(freed)).find(change => change.helm === "1"), right = retaken && turned(retaken.heading, Number(heading));
    assert.ok(helm === "1" && right >= 30 && right <= 90 && Number(pitch) >= 89,
      `D turns the board and W raises its nose to straight up: ${flight}`);
    assert.ok(Number(pitch) - Number(under) <= -70 && Number(round) >= 270,
      `climbing straight up, the mouse turns the view down to the ground and round: ${flight}`);
    assert.equal(await page.evaluate(() => document.pointerLockElement), null, "the pointer is the page's again once the game has quit");
    const run = async command => assert.equal(await page.evaluate(text => __dolly.submit(text), command), 0, command);
    if (name === "chromium") {
      await run("clear");
      const before = await page.evaluate(() => __dolly.gpu.stats?.frames ?? 0);
      const playing = page.evaluate(() => __dolly.submit("voxel-flyover"));
      // A failure below closes the browser under it: its error is the failure's, not this one's.
      playing.catch(() => {});
      await page.waitForFunction(before => __dolly.gpu.active && __dolly.gpu.stats.frames > before + 120, before, { polling: 250, timeout: 60_000 });
      // The frame in the page: the game's 1920 by 1080 fitted into the canvas.
      const canvas = await page.locator("#display").boundingBox(), wide = Math.min(canvas.width, canvas.height * 16 / 9), high = wide * 9 / 16;
      const at = (x, y) => [canvas.x + (canvas.width - wide) / 2 + wide * x, canvas.y + (canvas.height - high) / 2 + high * y];
      const cdp = await page.context().newCDPSession(page);
      // The fingers that are down, by their places in the page, in the order they went down.
      let down = 0;
      const fingers = async (...points) => {
        const type = points.length > down ? "touchStart" : points.length < down ? "touchEnd" : "touchMove";
        await cdp.send("Input.dispatchTouchEvent", { type, touchPoints: points.map(([x, y], id) => ({ x, y, id })) });
        down = points.length;
      };
      const tap = async point => { await fingers(point); await fingers(); await sleep(500); };
      await tap(at(0.5, 0.5));
      await tap([at(1, 0)[0] - high * 0.1, at(1, 0)[1] + high * 0.1]);
      await tap(at(0.5, 0.5));
      // The stick up and to the right for five seconds, and meanwhile a second finger drags the view.
      const thumb = at(0.2, 0.7), pushed = [thumb[0] + high * 0.08, thumb[1] - high * 0.1], gaze = at(0.7, 0.5);
      await fingers(thumb);
      for (let step = 1; step <= 5; step++) await fingers([thumb[0] + high * 0.016 * step, thumb[1] - high * 0.02 * step]);
      await sleep(2500);
      await fingers(pushed, gaze);
      for (let step = 1; step <= 10; step++) {
        await fingers(pushed, [gaze[0] + high * 0.04 * step, gaze[1]]);
        await sleep(40);
      }
      await sleep(2500);
      await fingers(pushed);
      await fingers();
      const one = at(0.6, 0.5), two = at(0.7, 0.5);
      await fingers(one, two);
      for (let step = 1; step <= 8; step++) {
        await fingers([one[0] - high * 0.03 * step, one[1]], [two[0] + high * 0.03 * step, two[1]]);
        await sleep(40);
      }
      await sleep(600);
      await page.keyboard.press("q");
      await fingers();
      assert.equal(await playing, 0);
      const report = await page.evaluate(() => __dolly.visibleTerminalText());
      const helms = [...report.matchAll(/^FLYOVER helm (\d) pointer 0 heading (-?\d+) /gm)];
      const [, helm, height, heading, view, zoom, touches] = report.match(
        /^FLYOVER flown \d+ clouds \d+ score \d+ helm (\d) high (-?\d+) heading (-?\d+) pitch -?\d+ view (-?\d+) -?\d+ speed \d+ zoom ([\d.]+) touches (\d+)$/m) ?? [];
      assert.ok(helms.slice(-3).map(([, helm]) => helm).join() === "1,0,1", `a tap takes the board and the ring gives it back: ${report}`);
      // The stick's push right turns the board (0.34 radians a second at its push, some 100 degrees in the five
      // seconds), its push up climbs it from some 50 units, the drag turned the view, and the fingers apart zoomed in from 1.
      const turn = turned(Number(helms.at(-1)[2]), Number(heading));
      assert.ok(helm === "1" && Number(height) > 120 && turn >= 40 && turn <= 160 && Math.abs(Number(view)) >= 5 && Number(zoom) < 0.95 && Number(touches) >= 7,
        `fingers fly the board: ${report}`);
      console.log(name, `fingers: high ${height} turned ${turn} view ${view} zoom ${zoom} touches ${touches}`);
    }
    await run("voxel-flyover -- --autopilot 10 --day 9 --cloud 1 > /tmp/flyover.out 2>&1");
    await run("! grep -qE 'refused a batch|SCRIPT ERROR|SHADER ERROR' /tmp/flyover.out");
    await run("clear; grep '^FLYOVER ' /tmp/flyover.out");
    const report = await page.evaluate(() => __dolly.visibleTerminalText());
    assert.match(report, /^FLYOVER adapter WebGPU forward_plus$/m);
    const [, clouds] = report.match(/^FLYOVER seconds .* clouds (\d+) score \d+ longest \d+$/m) ?? [];
    const [, sky, colours] = report.match(/^FLYOVER frame \d+x\d+ sky (\d+) colours (\d+)$/m) ?? [];
    // A frame low over the land had 500 colours and more; one that looked down through the haze after a chain that
    // climbed to 300 units had 65 (2026-11-18).
    assert.ok(Number(clouds) >= 1 && Number(sky) > 100 && Number(colours) > 60, `Voxel Flyover flies and draws: ${report}`);
    assert.deepEqual(errors, []);
    console.log(name, `view ${freed.view}, heading ${taken.heading} to ${freed.heading}, turned right ${right}, pitch ${pitch}, view there ${round} ${under}; clouds ${clouds} sky ${sky} colours ${colours}`);
    console.log(`godot-flyover: ${name} passed`);
  } finally {
    clearTimeout(deadline);
    await browser.close();
    await server.close();
  }
}
