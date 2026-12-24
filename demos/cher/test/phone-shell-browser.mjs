// A phone's window manager over /dev/win (demos/cher/phone-shell.mojo) on a phone-sized page with
// touch (Chrome's Pixel 7). The home screen is the launcher (launcher.c), a program of its own, the
// window the shell is told of by its title (-home launcher), whose tile starts its app, shown at the
// screen's size; a tap in it is its press, with the finger's contact, and two
// fingers are two contacts; a short swipe up from the
// bottom edge goes home, a long one to the switcher, whose cards show every app live; a card tapped
// is shown, swiped up it closes its app; a swipe in from the left edge is the app's back (the key
// BrowserBack); one along the bottom edge is the app before; the browser's Back and the shell's Back
// on the page's bar are the app's back as well. The page's bar keeps its Keyboard while the shell reads the fingers, so that an
// app can be typed into on a phone. On the CPU into the display's frames.
// Usage: [DOLLY_BROWSER=firefox] node demos/cher/test/phone-shell-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest, framePoint } from "../../browser.mjs";
import { phone, phoneContext } from "../../../test/browser.mjs";
import { buildWindow, facts, pixels, shows, swipe, twoContacts, twoFingers, until, windowFixture, windowSession } from "./windows.mjs";

const red = [0xff, 0x40, 0x40], blue = [0x40, 0x60, 0xff], home = [0x1c, 0x1c, 0x1c], firstTile = [0xf2, 0xd4, 0x5c];

for (const browser of browsers) await demoTest("phone shell", { image: "system", server: { fixtures: windowFixture }, browser, timeout: 300_000 },
  async ({ server, open }) => {
    const { page, submit, text } = await open({ ...await windowSession(server), device: phoneContext(browser) });
    assert.equal(await submit(buildWindow(server)), 0, await text());
    // The session: the shell and the launcher; when both apps have closed (each log's last line), they
    // are ended.
    const ended = submit("export DOLLY_WINDOWS=/dev/win; phone-shell -home launcher & shell=$!; " +
      "launcher '/tmp/ws/window one ff4040 64 64 /tmp/ws/one.log contacts' '/tmp/ws/window two 4060ff 64 64 /tmp/ws/two.log' & home=$!; " +
      "until grep -q '^frames' /tmp/ws/one.log 2> /dev/null && grep -q '^frames' /tmp/ws/two.log 2> /dev/null; do sleep 0.2; done; " +
      "kill $home $shell; wait $shell; true");
    ended.catch(() => {});
    const size = () => page.evaluate(() => { const { width, height } = document.querySelector("#display"); return { width, height }; });
    // The shell's Back on the page's bar, which takes its row below the frame: the frame's size after
    // it, once it has the shape of the room that the page gives it.
    await page.locator("#buttons button", { hasText: /^Back$/ }).waitFor();
    let width, height;
    await until("a frame of the page's shape", async () => {
      ({ width, height } = await size());
      const room = await page.evaluate(() => { const { clientWidth, clientHeight } = document.querySelector("#display"); return { clientWidth, clientHeight }; });
      return Math.abs(height - width * room.clientHeight / room.clientWidth) <= 2;
    });
    const device = await phone(browser, page), { fingers, tap, press } = device;
    const at = (x, y, colour, what) => shows(page, x, y, colour, what);
    const tapAt = async (x, y) => tap(await framePoint(page, x, y));
    const swiped = (from, to) => swipe(page, fingers, from, to);
    // The launcher's and shell.mojo's layout: tiles three to a row, 24 apart from 96 down; cards two to a row from 48.
    const tile = index => { const size = Math.floor((width - 24 * 4) / 3); return [24 + index % 3 * (size + 24) + size / 2, 96 + size / 2]; };
    const cardWidth = Math.floor((width - 24 * 3) / 2), cardHeight = Math.floor(cardWidth * height / width);
    const card = index => [24 + index % 2 * (cardWidth + 24) + cardWidth / 2, 48 + cardHeight / 2];
    const middle = [width / 2, height / 2], bottom = y => [width / 2, height - y];

    await until("the launcher's tiles", async () => (await pixels(page, [firstTile]))[0] > 2000);
    await tapAt(...tile(0));
    await at(...middle, red, "app one, from its tile");
    await tapAt(...middle);
    // A finger has been seen: on a phone (Chrome's Pixel 7; Firefox here is a desktop's, with a mouse
    // that hovers) the page shows its Keyboard beside the shell's Back.
    if (browser === "chromium") {
      await press("Keyboard");
      assert.equal(await page.evaluate(() => document.activeElement?.id), "keyboard", "the bar's Keyboard gives the phone's keyboard the focus");
    }
    await twoFingers(page, device, width, height);
    await at(...middle, red, "app one still, after two fingers");
    // A second finger still down in app one while another goes home is app one's until it lifts.
    const [first, second, from, to] = await Promise.all([[width / 3, height / 2], [width * 2 / 3, height / 2], bottom(16), bottom(200)].map(point => framePoint(page, ...point)));
    await device.dispatched("touchStart", [first, second]);
    await device.dispatched("touchEnd", [first]);
    await device.dispatched("touchStart", [[...from, 2]]);
    for (const part of [0.25, 0.5, 0.75, 1]) await device.dispatched("touchMove", [[to[0], from[1] + (to[1] - from[1]) * part, 2]]);
    await device.dispatched("touchEnd", [[...to, 2]]);
    await at(...middle, home, "the home screen, after a short swipe up");
    await device.dispatched("touchEnd", [[...second, 1]]);
    await tapAt(...tile(1));
    await at(...middle, blue, "app two, from its tile");
    await swiped(bottom(16), [width / 2, height * 0.4]);
    // The switcher: two, the app used last, then one.
    await at(...card(0), blue, "app two's card");
    await at(...card(1), red, "app one's card");
    await delay(1000);
    await tapAt(...card(1));
    await at(...middle, red, "app one, from its card");
    await swiped([4, height / 2], [300, height / 2]);
    // The browser's Back, once a finger has pressed: the app's back too, and the page stays.
    const address = page.url();
    await page.evaluate(() => history.back());
    await delay(1000);
    assert.equal(page.url(), address);
    await press("Back");
    await swiped([width / 2 - 200, height - 16], [width / 2 + 200, height - 16]);
    await at(...middle, blue, "app two, the app before, along the bottom edge");
    await swiped(bottom(16), [width / 2, height * 0.4]);
    await at(...card(0), blue, "the switcher again");
    // Each card swiped up closes its app: then the shell ends.
    for (const _ of [0, 1]) {
      await swiped(card(0), [card(0)[0], 60]);
      await delay(1000);
    }
    assert.equal(await ended, 0, await text());
    await twoContacts(submit, text, "/tmp/ws/one.log");
    assert.equal(await submit("test $(grep -c 'down further' /tmp/ws/one.log) = 2 && test $(grep -c 'up further' /tmp/ws/one.log) = 2"), 0,
      (await submit("clear; grep contact /tmp/ws/one.log"), await text()));
    // What the apps' logs hold.
    const count = (pattern, log) => `grep -c '${pattern}' /tmp/ws/${log}.log`;
    const fact = Object.fromEntries(Object.entries(await facts({ submit, text }, {
      size: count(`^size ${width} ${height}$`, "one"), press: count("^press [0-9-]* [0-9-]* [1-9]", "one"), back: count("^key BrowserBack$", "one"),
      hidden: count("^shown 0$", "one"), twoBack: count("^key BrowserBack$", "two"), twoPress: count("^press ", "two"), twoHidden: count("^shown 0$", "two"),
    })).map(([name, value]) => [name, Number(value)]));
    const logs = JSON.stringify(fact);
    assert.ok(fact.size >= 1 && fact.press >= 1, logs);
    assert.equal(fact.back, 3, logs);
    assert.ok(fact.twoBack === 0 && fact.twoPress === 0, logs);
    // Hidden apps were told so.
    assert.ok(fact.hidden >= 1 && fact.twoHidden >= 1, logs);
  });
