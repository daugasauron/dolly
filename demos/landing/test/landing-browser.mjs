// The landing as a visitor meets it, on a desktop's page and a phone's (Chrome's Pixel 7), from the
// image's own route: cher, the bar and home's tiles come up with no key pressed; the Terminal tile
// opens a terminal on a workspace of its own, whose tab the bar shows; the Python tile (its key, or a
// finger's tap on the phone) fetches Python (amy, with nena enabling what it needs), then Python runs
// what is typed at its prompt; a tile whose program ended is ready again with home shown, and opens
// again fetching nothing, on its own workspace though home is shown by then; the page's links are listed by href, a name the page does not list and an
// address are refused, and a link named (by the command, or a tap on its tile) is offered by the page
// and opened only by a click there, in a new tab. Prints what it measured: the bytes and seconds to
// the first frame and to home, and each tile's time to open.
// With `webkit` (never by default) the browser is WebKit with an iPhone's room for shared memory
// (test/browser.mjs), and the memory Python then holds (/proc/memory) is printed.
// Usage: node demos/landing/test/landing-browser.mjs [chromium|firefox|webkit ...]
import assert from "node:assert/strict";
import { delay } from "../../browser.mjs";
import { browserTest, phone, phoneContext } from "../../../test/browser.mjs";
import { arrive, fetched, home, mebibytes, seconds, shell, tileAt, tiles, until } from "./landing.mjs";

for (const device of ["desktop", "phone"]) {
  await browserTest(`landing on a ${device}`, { image: "landing", timeout: 600_000 }, async ({ name: browser, server, open }) => {
    const started = Date.now();
    const { page } = await open({ prompt: null, context: device === "phone" ? phoneContext(browser) : { viewport: { width: 1280, height: 800 } } });
    const { box, homeTab, measured } = await arrive(page, started, server);
    assert.equal((await tiles(page)).Terminal.state, "open");
    assert.match((await shell(page, "cat /tmp/landing/tabs")).output, /^2 Terminal$/m);
    assert.match((await shell(page, "cat /tmp/cher/state")).output, /^shown 2$/m);
    await home(page, homeTab);

    // A phone's finger: a tap, and a drag that scrolls home.
    const fingers = device === "phone" ? await phone(browser, page) : null;
    const drag = async (from, to) => {
      await fingers.fingers("touchStart", [from]);
      for (let step = 1; step <= 8; step++) {
        await fingers.fingers("touchMove", [[from[0], from[1] + (to[1] - from[1]) * step / 8]]);
        await delay(16);
      }
      await fingers.fingers("touchEnd", [to]);
    };
    const before = fetched(server).all;
    let asked = Date.now();
    if (fingers) await fingers.tap(await tileAt(page, box, "Python", drag));
    else await page.keyboard.press("p");
    await until("Python fetched and open", async () => {
      const { state } = (await tiles(page)).Python;
      assert.notEqual(state, "failed", "Python's tile failed");
      return state === "open";
    }, 300_000);
    measured["Python fetched and opened (s)"] = seconds(Date.now() - asked);
    measured["Python fetched (MiB)"] = mebibytes(fetched(server).all - before);
    assert.match((await shell(page, "cat /tmp/cher/state")).output, /^shown 3$/m);
    asked = Date.now();
    await delay(500);
    await page.keyboard.type("open('/tmp/landing/answer', 'w').write(str(6 * 7))\n", { delay: 10 });
    await until("Python's answer", async () => (await shell(page, "cat /tmp/landing/answer 2> /dev/null")).output === "42", 120_000);
    measured["Python answered (s)"] = seconds(Date.now() - asked);
    if (browser === "webkit") measured["memory with Python open"] = (await shell(page, "cat /proc/memory")).output.trim().split("\n").join("; ");
    await page.keyboard.type("exit()\n", { delay: 10 });
    await until("Python's tile ready again", async () => (await tiles(page)).Python.state === "ready");
    await until("home shown after Python", async () => /^shown 1$/m.test((await shell(page, "cat /tmp/cher/state")).output));
    const again = fetched(server).packs;
    asked = Date.now();
    await page.keyboard.press("p");
    await until("Python open again", async () => (await tiles(page)).Python.state === "open");
    measured["Python opened again (s)"] = seconds(Date.now() - asked);
    assert.equal(fetched(server).packs - again, 0, "opening Python again fetched no pack");
    // Home at once, before Python's window is there: it still opens on its own workspace, under home's.
    await home(page, homeTab);
    await until("Python's window on its workspace, home shown", async () =>
      /^workspaces 1 2 3\nshown 1$/m.test((await shell(page, "cat /tmp/cher/state")).output));

    const listed = await shell(page, "href");
    assert.equal(listed.status, 0, listed.errors);
    assert.match(listed.output, /^licences\tLicences and sources$/m);
    for (const name of ["elsewhere", "https://example.com/"]) {
      assert.equal((await shell(page, `href ${name}`)).status, 1, name);
      assert.equal(await page.evaluate(() => __dolly.hrefOffer), null, `${name} offers nothing`);
    }
    const tabs = page.context().pages().length;
    if (fingers) await fingers.tap(await tileAt(page, box, "Licences and sources", drag));
    else assert.equal((await shell(page, "href licences")).status, 0);
    await page.waitForFunction(() => __dolly.hrefOffer !== null);
    assert.equal(await page.evaluate(() => __dolly.hrefOffer), `${server.origin}/licences/`);
    await delay(300);
    assert.equal(page.context().pages().length, tabs, "nothing opens before the click");
    const opened = page.context().waitForEvent("page");
    await page.locator("#href-offer a").click();
    assert.equal((await opened).url(), `${server.origin}/licences/`);
    await page.waitForFunction(() => __dolly.hrefOffer === null);
    console.log(`landing on a ${device}, ${browser}: ${JSON.stringify(measured)}`);
  });
}
