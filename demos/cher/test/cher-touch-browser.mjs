// cher on a phone-sized page with touch (Chrome's Pixel 7): a window (120 by 80) is the whole screen
// from its opening, a phone's screen being narrow; the bar's workspaces take a finger beside their
// numbers (2, then 1), and a finger held on the bar opens the leader's tiles; one that is pulled sideways in a window is
// that window's from its press to its lift, one pulled along the bar goes to the workspace beside, with the bar at the
// top and at the bottom; and the keys for fingers. A swipe up from the
// bottom edge opens the leader's panel as tiles (its keys file's w, c and q, and back); a tap on c opens
// the cher group's (align, for keys alone, has none) and f, twice, frames window one and makes it the
// whole screen again, the group staying begun; a swipe to the
// right goes back to the leader's tiles; w, then 2, shows workspace 2 (window two told it is shown)
// and the panel ends; the page's keys button, there once a finger has touched, opens it again, and a
// tap beside the tiles ends it. A finger whose window closes under it is no contact of the window beneath. On
// the CPU into the display's frames. Usage: [DOLLY_BROWSER=firefox] node demos/cher/test/cher-touch-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest, framePoint } from "../../browser.mjs";
import { phone, phoneContext } from "../../../test/browser.mjs";
import { buildWindow, drawing, frames, opened, pixels, shows, swipe, twoContacts, twoFingers, until, windowFixture, windowSession } from "./windows.mjs";

const keys = ["leader C-;", "place two 2", "F1 workspace 1 # one", "leader+w group workspace", "workspace+1-9 workspace",
  "leader+c group cher stay", "cher+ArrowLeft align left # left", "cher+m maximize # maximized", "cher+f fullscreen # full", "leader+q close # close"];
const red = [0xff, 0x40, 0x40], blue = [0x40, 0x60, 0xff], ground = [0x16, 0x16, 0x16], quiet = [0xb7, 0xb1, 0xa6];

// The middles of the panel's tiles in the frame: its raised (#3a3a3a) rectangles.
const raised = page => page.evaluate(async () => {
  const { data, width, height } = await __dolly.frame(), found = [];
  const raised = (x, y) => [0, 1, 2].every(channel => Math.abs(data[(y * width + x) * 4 + channel] - 0x3a) < 6);
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width; x++) {
      if (!raised(x, y) || found.some(r => x >= r.x && x < r.x + r.width && y >= r.y && y < r.y + r.height)) continue;
      let right = x, bottom = y;
      while (right < width && raised(right, y)) right++;
      while (bottom < height && raised(x, bottom)) bottom++;
      if (right - x > 40 && bottom - y > 40) found.push({ x, y, width: right - x, height: bottom - y });
    }
  }
  return found.map(r => [r.x + r.width / 2, r.y + r.height / 2]);
});

for (const browser of browsers) await demoTest("cher by touch", { image: "system", server: { fixtures: windowFixture }, browser, timeout: 300_000 },
  async ({ server, open }) => {
    const { page, submit, text } = await open({ ...await windowSession(server), device: phoneContext(browser) });
    assert.equal(await submit(`${buildWindow(server)} && mkdir -p /tmp/home/.config/cher && ` +
      `printf '%s\\n' ${keys.map(line => `'${line}'`).join(" ")} > /tmp/home/.config/cher/keys`), 0, await text());
    const ended = submit("export DOLLY_WINDOWS=/dev/win; HOME=/tmp/home cher & cher=$!; bar & bar=$!; " +
      `/tmp/ws/window one ff4040 120 80 /tmp/ws/one.log contacts & one=$!; ${opened(2)}; ` +
      "/tmp/ws/window two 4060ff 120 80 /tmp/ws/two.log & two=$!; wait $one; wait $two; kill $bar $cher; wait $cher; true");
    ended.catch(() => {});
    await drawing(page, 0);
    // The page's note that the browser gave no GPU lies over the frame's bottom, where the tiles are, and
    // takes the fingers there on its link; on a busy machine it comes after cher's first frames.
    await page.locator("#gpu-status").evaluate(note => { note.hidden = true; });
    const device = await phone(browser, page), { fingers, tap, press } = device;
    const size = () => page.evaluate(() => { const { width, height } = document.querySelector("#display"); return { width, height }; });
    const tapAt = async (x, y) => tap(await framePoint(page, x, y));
    const count = async (expected, what) => {
      let found;
      await until(`${what}: ${expected} tiles`, async () => (found = await raised(page)).length === expected)
        .catch(error => { throw new Error(`${error.message}, but ${found.length}`); });
      return found;
    };
    const failures = [];
    // One step after another: a failed one is noted and the next still runs, so that one run shows them all.
    const step = async (name, run) => {
      try { await run(); } catch (error) { failures.push(`${name}: ${error.message}`); console.log(`FAILED ${name}: ${error.message}`); }
    };
    const { height: whole } = await size();
    let { width, height } = await size();
    // Window one the whole screen as it opens: its red at the left edge, which its own 120 pixels at
    // cher's cascade (x 40) would not reach.
    await shows(page, 4, height / 2, red, "window one the whole screen from its opening");
    // The first finger brings the page's keys button once it has lifted, whose row makes the frame shorter:
    // the frame does not move under it.
    const middle = await framePoint(page, width / 2, height / 2), keysButton = page.locator("#buttons button", { hasText: /^keys$/ });
    await fingers("touchStart", [middle]);
    await delay(1000);
    assert.equal(await keysButton.count(), 0, "the page's keys button under the first finger");
    await fingers("touchEnd", [middle]);
    await keysButton.waitFor();
    await until("the frame above the page's buttons", async () => ({ width, height } = await size()).height < whole);
    const css = width / await page.evaluate(() => document.querySelector("#display").clientWidth), row = 22 * css;
    // Until the bar, from TOP on, has its "2 two" and after it window one's title, both its quiet grey on its ground: before window two
    // has opened the title stands where the 2 will, and before the bar has drawn, window one's red or black is there.
    const secondWorkspace = top => until("workspace 2 on the bar", async () => {
      const drawn = async (left, wide) => {
        const [grey, bar] = await pixels(page, [quiet, ground], { x: Math.round(left * css), y: Math.round(top), width: Math.round(wide * css), height: Math.round(16 * css) });
        return grey > 3 && bar > wide * 16 * css * css / 2;
      };
      return await drawn(120, 36) && await drawn(178, 24);
    });
    await step("the bar's workspaces", async () => {
      // The bar's workspaces, 1 and 2 after its "tap menu" (44 CSS pixels high; "2 two" is from x 123 to 153): a finger
      // beside it (outside the words, inside its reach, 24 CSS pixels) shows window two; one left of 1,
      // window one again.
      await secondWorkspace(14 * css);
      await tapAt(163 * css, row);
      await shows(page, 4, height / 2, blue, "workspace 2 by a finger beside the bar's 2");
      await tapAt(74 * css, row);
      await shows(page, 4, height / 2, red, "workspace 1 by a finger beside the bar's 1");
    });
    await step("two fingers", async () => {
      // Two fingers in window one, apart sideways, which one finger's drag would slide the workspaces by:
      // each a contact of its own, and the first lifted leaves the other going.
      await twoFingers(page, device, width, height);
      await shows(page, 4, height / 2, red, "window one still, after two fingers");
    });
    await step("the bar's menu, again and again where it was", async () => {
      // "tap menu", from x 10 to 66, is "menu" once it has been used: the word stays where it was, its place as wide as before.
      const end = () => page.evaluate(async ([across, down]) => {
        const { data, width } = await __dolly.frame();
        for (let x = across; x > 0; x--) for (let y = 0; y < down; y++) if (data[(y * width + x) * 4] > 0x80) return x;
      }, [Math.round(72 * css), Math.round(44 * css)]);
      const before = await end();
      for (const x of [50, 50, 14, 70]) {
        await tapAt(x * css, row);
        await count(4, `the leader's tiles by a finger at ${x} on the bar`);
        await delay(400);
        await tapAt(width / 2, height / 3);
        await count(0, "the panel after a tap beside it");
        await delay(400);
      }
      const after = await end();
      assert.ok(before > 40 * css && Math.abs(after - before) <= css, `"menu" ended at ${before}, and at ${after} once it was used`);
      await shows(page, 4, height / 2, red, "window one still, after the menu");
    });
    await step("a sideways pull in a window, and along the bar", async () => {
      // In the window it is the program's (its log is read at the end, between the keys g and h) and changes no
      // workspace; along the bar it does, there and back, and presses nothing.
      await page.keyboard.press("g");
      await swipe(page, fingers, [width * 0.8, height / 2], [width * 0.2, height / 2]);
      await page.keyboard.press("h");
      await delay(400);
      await shows(page, 4, height / 2, red, "window one still, after a sideways pull in it");
      await swipe(page, fingers, [width * 0.8, row], [width * 0.2, row]);
      await shows(page, 4, height / 2, blue, "workspace 2 by a swipe along the bar");
      await swipe(page, fingers, [width * 0.2, row], [width * 0.8, row]);
      await shows(page, 4, height / 2, red, "workspace 1 by a swipe back");
      await count(0, "no panel after the swipes");
      // Pulled off the bar's 2 into the window: no tap.
      await swipe(page, fingers, [138 * css, row], [138 * css, height / 2]);
      await delay(400);
      await shows(page, 4, height / 2, red, "window one still, after a finger pulled off the bar's 2");
    });
    await step("a finger held on the bar", async () => {
      // A finger held on the middle of the bar, where nothing is to press: the leader's tiles; a tap beside them ends them.
      const held = await framePoint(page, width / 2, row);
      await fingers("touchStart", [held]);
      await count(4, "the leader's tiles by a finger held on the bar");
      await fingers("touchEnd", [held]);
      await tapAt(width / 2, height / 3);
      await count(0, "the panel after a tap beside the held finger's tiles");
    });
    await step("the tiles", async () => {
      // Up from the bottom edge: the leader's tiles, w and c and back.
      await swipe(page, fingers, [width / 2, height - 6], [width / 2, height / 2]);
      const leader = await count(4, "the leader's tiles");
      await tapAt((leader[0][0] + leader[1][0]) / 2, leader[0][1]);
      await delay(300);
      await count(4, "the tiles after a tap between two of them");
      // c, then f twice: window one framed, then the whole screen again, the cher group's tiles (m, f, back) still up.
      // Placing a window by keys (align) is no finger's: it has no tile.
      await tapAt(...leader[1]);
      const group = await count(3, "the cher group's tiles");
      const redAtTheEdge = async () => (await pixels(page, [red], { x: 0, y: Math.round(height / 4), width: 8, height: 8 }))[0];
      await tapAt(...group[1]);
      await until("window one framed", async () => await redAtTheEdge() === 0);
      await count(3, "the cher group's tiles, staying");
      await tapAt(...group[1]);
      await until("window one the whole screen again", async () => await redAtTheEdge() === 64);
      await count(3, "the cher group's tiles, still there");
      // To the right: back to the leader's; w, then 2: workspace 2, the panel ended.
      await swipe(page, fingers, [width / 4, height - 40], [width * 3 / 4, height - 40]);
      const back = await count(4, "the leader's tiles after a swipe back");
      await tapAt(...back[0]);
      const spaces = await count(10, "the workspaces' tiles, 1 to 9 and back");
      await tapAt(...spaces[1]);
      await count(0, "the panel after a workspace");
      await shows(page, 4, height / 2, blue, "workspace 2 by its tile");
    });
    await step("the page's keys button", async () => {
      // The page's keys button: the leader's tiles; a tap beside them ends them.
      await press("keys");
      const before = await count(4, "the leader's tiles by the page's button");
      // The screen made shorter under them, as the page's buttons do after the first finger: the tiles and their words follow whole.
      const { width: across, height: down } = page.viewportSize(), { height: tall } = await size();
      await page.setViewportSize({ width: across, height: down - 60 });
      await until("the shorter frame", async () => (await size()).height < tall);
      const moved = tall - (await size()).height;
      await until("the tiles as far up as the frame's edge", async () =>
        JSON.stringify(await raised(page)) === JSON.stringify(before.map(([x, y]) => [x, y - moved])));
      await page.setViewportSize({ width: across, height: down });
      await until("the frame as it was", async () => (await size()).height === tall);
      await tapAt(width / 2, height / 3);
      await count(0, "the panel after a tap beside it");
    });
    await step("the bar's menu on a phone's side", async () => {
      const { width: across, height: down } = page.viewportSize(), upright = (await size()).height;
      await page.setViewportSize({ width: down, height: across });
      await until("the frame on its side", async () => (await size()).width > (await size()).height);
      await tapAt(40 * css, row);
      const tiles = await count(4, "the leader's tiles from the bar");
      await tapAt(...tiles[1]);
      await count(3, "the cher group's tiles by a tap");
      await page.setViewportSize({ width: across, height: down });
      await until("the frame upright", async () => (await size()).height === upright);
      await tapAt(width / 2, height / 4);
      await count(0, "the panel after a tap beside it");
    });
    // Each window closed by the leader's q: on workspace 2, then on 1.
    for (const key of ["Control+;", "q", "F1", "Control+;", "q"]) await page.keyboard.press(key);
    assert.equal(await ended, 0, await text());
    assert.equal(await submit("grep -q 'shown 1' /tmp/ws/two.log"), 0, await text());
    await step("the sideways pull's contact", async () => {
      assert.equal(await submit("clear; sed -n '/^key g/,/^key h/p' /tmp/ws/one.log | grep contact"), 0, await text());
      assert.deepEqual([...(await text()).matchAll(/^contact \d+ (.*)$/gm)].map(([, what]) => what), ["down first", "move first", "up first"]);
    });
    await step("the two fingers' contacts", () => twoContacts(submit, text, "/tmp/ws/one.log"));
    await step("a finger whose window closes under it", async () => {
      // One window over another, closed while a finger is down in it: the finger moves and lifts over the one
      // beneath, which hears only the next finger.
      const before = await frames(page);
      const uncovered = submit("HOME=/tmp/home cher & cher=$!; /tmp/ws/window beneath ff4040 120 80 /tmp/ws/beneath.log contacts & beneath=$!; " +
        `${opened(1)}; /tmp/ws/window over 4060ff 120 80 /tmp/ws/over.log & wait $beneath; kill $cher; wait $cher; true`);
      uncovered.catch(() => {});
      await drawing(page, before);
      ({ width, height } = await size());
      await shows(page, width / 2, height / 2, blue, "the window over the other");
      const [x, y] = await framePoint(page, width / 2, height / 2);
      await fingers("touchStart", [[x, y]]);
      for (const key of ["Control+;", "q"]) await page.keyboard.press(key);
      await shows(page, width / 2, height / 4, red, "the window beneath, the finger still down");
      await fingers("touchMove", [[x, y + 20]]);
      await fingers("touchEnd", [[x, y + 20]]);
      await tap([x, y]);
      for (const key of ["Control+;", "q"]) await page.keyboard.press(key);
      assert.equal(await uncovered, 0, await text());
      assert.equal(await submit("clear; grep contact /tmp/ws/beneath.log"), 0, await text());
      assert.deepEqual([...(await text()).matchAll(/^contact \d+ (.*)$/gm)].map(([, what]) => what), ["down first", "up first"]);
    });
    await step("the bar at the bottom", async () => {
      const before = await frames(page);
      const below = submit("echo 'bar bottom' >> /tmp/home/.config/cher/keys; HOME=/tmp/home cher & cher=$!; bar & bar=$!; " +
        `/tmp/ws/window one ff4040 120 80 /tmp/ws/one.log & one=$!; ${opened(2)}; ` +
        "/tmp/ws/window two 4060ff 120 80 /tmp/ws/two.log & two=$!; wait $one; wait $two; kill $bar $cher; wait $cher; true");
      below.catch(() => {});
      await drawing(page, before);
      ({ width, height } = await size());
      const low = height - row;
      await secondWorkspace(height - 30 * css);
      await shows(page, 4, height / 2, red, "window one over the bar");
      // Low on it, where a swipe up begins too: the first direction decides.
      await swipe(page, fingers, [width * 0.8, height - 6], [width * 0.2, height - 6]);
      await shows(page, 4, height / 2, blue, "workspace 2 by a swipe along the bar");
      await swipe(page, fingers, [width * 0.2, low], [width * 0.8, low]);
      await shows(page, 4, height / 2, red, "workspace 1 by a swipe back");
      await tapAt(138 * css, height - 6);
      await shows(page, 4, height / 2, blue, "workspace 2 by a tap low on the bar's 2");
      await swipe(page, fingers, [width / 2, height - 6], [width / 2, height / 2]);
      await count(4, "the leader's tiles by a swipe up from the bar");
      await tapAt(width / 2, height / 4);
      await count(0, "the panel after a tap beside it");
      for (const key of ["Control+;", "q", "F1", "Control+;", "q"]) await page.keyboard.press(key);
      assert.equal(await below, 0, await text());
    });
    assert.deepEqual(failures, []);
  });
