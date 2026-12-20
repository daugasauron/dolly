// cher on a phone-sized page with touch (Chrome's Pixel 7): a window (120 by 80) is the whole screen
// from its opening, a phone's screen being narrow; the bar's workspaces take a finger beside their
// numbers (2, then 1), and a finger held on the bar opens the leader's tiles; and the keys for
// fingers. A swipe up from the
// bottom edge opens the leader's panel as tiles (its keys file's w, c and q, and back); a tap on c opens
// the cher group's and m makes window one the whole screen, the group staying begun; a swipe to the
// right goes back to the leader's tiles; w, then 2, shows workspace 2 (window two told it is shown)
// and the panel ends; the page's keys button, there once a finger has touched, opens it again, and a
// tap beside the tiles ends it. On
// the CPU into the display's frames. Usage: [DOLLY_BROWSER=firefox] node demos/cher/test/cher-touch-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { demoTest } from "../../browser.mjs";
import { phone, phoneContext, workbench } from "../../../test/browser.mjs";
import { buildManagers, fetchManagers, managerFixtures, managerPackages, tinaFlags } from "./managers.mjs";

const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));
const fixtures = { ...managerFixtures, "window.c": "demos/cher/test/window.c" };
const keys = ["leader C-;", "place two 2", "F1 workspace 1 # one", "leader+w group workspace", "workspace+1-9 workspace",
  "leader+c group cher stay", "cher+m align max # whole screen", "cher+f fullscreen # full", "leader+q close # close"];
const red = [0xff, 0x40, 0x40], blue = [0x40, 0x60, 0xff];

for (const browser of browsers) await demoTest("cher by touch", { image: "system", server: { fixtures }, browser, timeout: 300_000 },
  async ({ server, open }) => {
    const { page, submit, text } = await open({ ...await workbench(["aretha", "gpu", "touch", "clipboard"], managerPackages),
      device: phoneContext(browser), policy: { rules: [{ origin: server.origin, pathPrefix: "/fixture/", methods: ["GET"] }] } });
    assert.equal(await submit(`${fetchManagers(server.origin)} && mkdir -p /tmp/ws/test /tmp/home/.config/cher && ` +
      `curl -fsS ${server.origin}/fixture/window.c -o /tmp/ws/test/window.c`), 0, await text());
    assert.equal(await submit(`(${buildManagers(["cher"])} && cc ${tinaFlags} /tmp/ws/test/window.c -o /tmp/ws/window && ` +
      `cc -O2 ${tinaFlags} -I /tmp/ws /tmp/ws/bar.c /tmp/ws/text.c -o /tmp/ws/bar) > /tmp/build.log 2>&1`),
      0, await text());
    assert.equal(await submit(`printf '%s\\n' ${keys.map(line => `'${line}'`).join(" ")} > /tmp/home/.config/cher/keys`), 0, await text());
    const ended = submit("export DOLLY_WINDOWS=/dev/win; HOME=/tmp/home /tmp/ws/cher & cher=$!; /tmp/ws/bar & bar=$!; " +
      "/tmp/ws/window one ff4040 120 80 /tmp/ws/one.log & one=$!; until test -e /dev/win/1; do sleep 0.1; done; " +
      "/tmp/ws/window two 4060ff 120 80 /tmp/ws/two.log & two=$!; wait $one; wait $two; kill $bar $cher; wait $cher; true");
    ended.catch(() => {});
    await page.waitForFunction(() => __dolly.transport.graphicsActive() && Number(document.documentElement.dataset.frameSequence) > 10,
      undefined, { timeout: 60_000, polling: 100 });
    // The page's note that the browser gave no GPU lies over the frame's bottom, where the tiles are.
    await page.evaluate(() => { const note = document.querySelector("#gpu-status"); if (note) note.hidden = true; });
    await sleep(1000);
    // The frame's size and place on the page: again once the page's bar (its keys button) takes its row.
    let width, height, box;
    const measure = async () => {
      ({ width, height } = await page.evaluate(() => ({ width: document.querySelector("#display").width, height: document.querySelector("#display").height })));
      box = await page.evaluate(() => {
        const canvas = document.querySelector("#display"), bounds = canvas.getBoundingClientRect();
        const scale = Math.min(bounds.width / canvas.width, bounds.height / canvas.height);
        return { left: bounds.left + (bounds.width - canvas.width * scale) / 2, top: bounds.top + (bounds.height - canvas.height * scale) / 2, scale };
      });
    };
    await measure();
    const at = (x, y) => [box.left + x * box.scale, box.top + y * box.scale];
    // The panel's tiles, raised (#3a3a3a): rectangles found in a screenshot, in the frame's pixels.
    const tiles = async () => {
      const png = (await page.screenshot({ scale: "css", clip: { x: box.left, y: box.top, width: width * box.scale, height: height * box.scale } })).toString("base64");
      return page.evaluate(async ([png, scale]) => {
        const image = new Image();
        image.src = `data:image/png;base64,${png}`;
        await image.decode();
        const context = Object.assign(document.createElement("canvas"), { width: image.width, height: image.height }).getContext("2d");
        context.drawImage(image, 0, 0);
        const { data } = context.getImageData(0, 0, image.width, image.height);
        const raised = (x, y) => [0x3a, 0x3a, 0x3a].every((value, channel) => Math.abs(data[(y * image.width + x) * 4 + channel] - value) < 6);
        const found = [];
        for (let y = 0; y < image.height; y++) {
          for (let x = 0; x < image.width; x++) {
            if (!raised(x, y) || found.some(r => x >= r.x && x < r.x + r.width && y >= r.y && y < r.y + r.height)) continue;
            let right = x, bottom = y;
            while (right < image.width && raised(right, y)) right++;
            while (bottom < image.height && raised(x, bottom)) bottom++;
            if (right - x > 20 && bottom - y > 20) found.push({ x, y, width: right - x, height: bottom - y });
          }
        }
        return found.map(r => ({ x: (r.x + r.width / 2) / scale, y: (r.y + r.height / 2) / scale }));
      }, [png, box.scale]);
    };
    const { fingers, tap, press } = await phone(browser, page);
    const swipe = async (from, to) => {
      const [start, end] = [at(...from), at(...to)];
      await fingers("touchStart", [start]);
      for (let step = 1; step <= 8; step++) {
        await fingers("touchMove", [[start[0] + (end[0] - start[0]) * step / 8, start[1] + (end[1] - start[1]) * step / 8]]);
        await sleep(16);
      }
      await fingers("touchEnd", [end]);
      await sleep(600);
    };
    const tapAt = async point => { await tap(at(point.x, point.y)); await sleep(600); };
    const count = async (expected, what) => {
      for (let tried = 0; ; tried++) {
        const found = await tiles();
        if (found.length === expected) return found;
        if (tried >= 30) await page.screenshot({ path: `build/cher-touch-${browser}.png` });
        assert.ok(tried < 30, `${what}: ${found.length} tiles, not ${expected}`);
        await sleep(200);
      }
    };
    const colour = async (x, y) => {
      const png = (await page.screenshot({ scale: "css", clip: { x: at(x, y)[0], y: at(x, y)[1], width: 1, height: 1 } })).toString("base64");
      return page.evaluate(async png => {
        const image = new Image();
        image.src = `data:image/png;base64,${png}`;
        await image.decode();
        const context = Object.assign(document.createElement("canvas"), { width: 1, height: 1 }).getContext("2d");
        context.drawImage(image, 0, 0);
        return [...context.getImageData(0, 0, 1, 1).data.subarray(0, 3)];
      }, png);
    };
    // Window one the whole screen as it opens: its red at the left edge, which its own 120 pixels at
    // cher's cascade (x 40) would not reach.
    for (let tried = 0; !(await colour(4, height / 2)).every((value, i) => Math.abs(value - red[i]) <= 24); tried++) {
      assert.ok(tried < 30, `window one the whole screen from its opening: ${await colour(4, height / 2)}`);
      await sleep(200);
    }
    // The bar's workspaces, 1 and 2 at its left (24 rows): a finger beside 2 (outside the number, inside
    // its reach) shows window two; one left of 1, window one again. The first finger brings the page's
    // keys button, which moves the frame before the finger lifts: well inside the reach (24 CSS
    // pixels; 2 ends near x 39).
    const shows = async (expected, what) => {
      for (let tried = 0; !(await colour(4, height / 2)).every((value, i) => Math.abs(value - expected[i]) <= 24); tried++) {
        assert.ok(tried < 30, `${what}: ${await colour(4, height / 2)}`);
        await sleep(200);
      }
    };
    await sleep(1000);  // The bar reads cher's state four times a second: 2 there by then.
    await tapAt({ x: 48, y: 12 });
    await shows(blue, "workspace 2 by a finger beside the bar's 2");
    // The page's keys button, there since that first finger, took its row: the frame measured again.
    await page.locator("#buttons button", { hasText: /^keys$/ }).waitFor();
    await sleep(1000);
    await measure();
    await tapAt({ x: 2, y: 12 });
    await shows(red, "workspace 1 by a finger beside the bar's 1");
    // A finger held on the bar's empty right: the leader's tiles; a tap beside them ends them.
    const held = at(width - 40, 12);
    await fingers("touchStart", [held]);
    await sleep(800);
    await fingers("touchEnd", [held]);
    await count(4, "the leader's tiles by a finger held on the bar");
    await tapAt({ x: width / 2, y: height / 3 });
    await count(0, "the panel after a tap beside the held finger's tiles");
    // Up from the bottom edge: the leader's tiles, w and c and back.
    await swipe([width / 2, height - 6], [width / 2, height / 2]);
    await page.locator("#buttons button", { hasText: /^keys$/ }).waitFor();
    await sleep(1000);
    await measure();
    const leader = await count(4, "the leader's tiles");
    // c, then m: window one the whole screen, the cher group's tiles (m, f, back) still up.
    await tapAt(leader[1]);
    const group = await count(3, "the cher group's tiles");
    await tapAt(group[0]);
    for (let tried = 0; !(await colour(width / 2, height / 4)).every((value, i) => Math.abs(value - red[i]) <= 24); tried++) {
      assert.ok(tried < 30, `window one the whole screen: ${await colour(width / 2, height / 4)}`);
      await sleep(200);
    }
    await count(3, "the cher group's tiles, staying");
    // To the right: back to the leader's; w, then 2: workspace 2, the panel ended.
    await swipe([width / 4, height - 40], [width * 3 / 4, height - 40]);
    const back = await count(4, "the leader's tiles after a swipe back");
    await tapAt(back[0]);
    const spaces = await count(10, "the workspaces' tiles, 1 to 9 and back");
    await tapAt(spaces[1]);
    await count(0, "the panel after a workspace");
    // The page's keys button: the leader's tiles; a tap beside them ends them.
    await press("keys");
    await count(4, "the leader's tiles by the page's button");
    await tapAt({ x: width / 2, y: height / 3 });
    await count(0, "the panel after a tap beside it");
    // Each window closed by the leader's q: on workspace 2, then on 1.
    await page.keyboard.press("Control+;");
    await page.keyboard.press("q");
    await page.keyboard.press("F1");
    await page.keyboard.press("Control+;");
    await page.keyboard.press("q");
    assert.equal(await ended, 0, await text());
    assert.equal(await submit("grep -q 'shown 1' /tmp/ws/two.log"), 0, await text());
    console.log(`cher by touch ${browser}: tiles by a swipe and by the page's button, a group staying, back by a swipe, a workspace`);
  });
