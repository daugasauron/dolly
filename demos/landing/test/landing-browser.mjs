// The landing as a visitor meets it, on a desktop's page and a phone's (Chrome's Pixel 7), from the
// image's own route: cher, the bar and home's tiles come up with no key pressed; the Terminal tile
// opens a terminal, framed over home on a desktop and on a workspace of its own on a phone, whose
// tab the bar shows; the Python tile (a click, or a
// finger's tap on the phone) fetches Python (amy, with nena enabling what it needs), then Python runs
// what is typed at its prompt; a tile whose program ended is ready again with home shown, and opens
// again fetching nothing, on its own workspace on a phone though home is shown by then; the page's
// links are listed by href, a name the page does not list and an
// address are refused, and a link named (by the command, or a tap on its tile) is offered by the page
// and opened only by a click there, in a new tab. Prints what it measured: the bytes and seconds to
// the first frame and to home, and each tile's time to open.
// With `webkit` (never by default) the browser is WebKit with an iPhone's room for shared memory
// (test/browser.mjs), and the memory Python then holds (/proc/memory) is printed.
// Usage: node demos/landing/test/landing-browser.mjs [chromium|firefox|webkit ...]
import assert from "node:assert/strict";
import { delay } from "../../browser.mjs";
import { browserTest, phone, phoneContext } from "../../../test/browser.mjs";
import { arrive, fetched, home, mebibytes, noCard, openTile, seconds, shell, tiles, until } from "./landing.mjs";

for (const device of ["desktop", "phone"]) {
  await browserTest(`landing on a ${device}`, { image: "landing", launch: noCard, timeout: 600_000 }, async ({ name: browser, server, open }) => {
    const started = Date.now(), fetchedBefore = fetched(server).all;
    const { page } = await open({ prompt: null, context: device === "phone" ? phoneContext(browser) : { viewport: { width: 1280, height: 800 } } });
    const { box, homeTab, measured } = await arrive(page, started, server, fetchedBefore);
    assert.equal((await tiles(page)).Terminal.state, "open");
    // On a phone each window is a workspace; on a desktop they open framed over home.
    const narrow = device === "phone";
    assert.match((await shell(page, "cat /tmp/cher/tabs/*")).output, / Terminal$/m);
    if (narrow) assert.match((await shell(page, "cat /tmp/cher/state")).output, /^shown 2$/m);
    await home(page, homeTab);

    const fingers = device === "phone" ? await phone(browser, page) : null;
    const before = fetched(server).all;
    // Timed from the tap: a tile further down is first brought up by a drag.
    await openTile(page, box, "Python", fingers);
    let asked = Date.now();
    let python;
    await until("Python fetched and open", async () => {
      python = (await tiles(page)).Python;
      assert.notEqual(python.state, "failed", `Python's tile failed: ${python.why}`);
      return python.state === "open";
    }, 300_000).catch(error => { throw new Error(`${error.message}: its tile ${JSON.stringify(python)}`); });
    measured["Python fetched and opened (s)"] = seconds(Date.now() - asked);
    measured["Python fetched (MiB)"] = mebibytes(fetched(server).all - before);
    // The tile says open once the program starts, before its window is there.
    if (narrow) await until("Python's workspace shown", async () => /^shown 3$/m.test((await shell(page, "cat /tmp/cher/state")).output));
    asked = Date.now();
    await delay(500);
    await page.keyboard.type("open('/tmp/landing/answer', 'w').write(str(6 * 7))\n", { delay: 10 });
    await until("Python's answer", async () => (await shell(page, "cat /tmp/landing/answer 2> /dev/null")).output === "42", 120_000);
    measured["Python answered (s)"] = seconds(Date.now() - asked);
    if (browser === "webkit") measured["memory with Python open"] = (await shell(page, "cat /proc/memory")).output.trim().split("\n").join("; ");
    await page.keyboard.type("exit()\n", { delay: 10 });
    await until("Python's tile ready again", async () => (await tiles(page)).Python.state === "ready");
    if (narrow) await until("home shown after Python", async () => /^shown 1$/m.test((await shell(page, "cat /tmp/cher/state")).output));
    const again = fetched(server).packs;
    await openTile(page, box, "Python", fingers);
    asked = Date.now();
    await until("Python open again", async () => (await tiles(page)).Python.state === "open");
    measured["Python opened again (s)"] = seconds(Date.now() - asked);
    assert.equal(fetched(server).packs - again, 0, "opening Python again fetched no pack");
    // Home at once, before Python's window is there: on a phone it still opens on its own
    // workspace, under home's.
    await home(page, homeTab);
    if (narrow) await until("Python's window on its workspace, home shown", async () =>
      /^workspaces 1 2 3\nshown 1$/m.test((await shell(page, "cat /tmp/cher/state")).output));

    const listed = await shell(page, "href");
    assert.equal(listed.status, 0, listed.errors);
    assert.match(listed.output, /^licences\tLicences and sources$/m);
    for (const name of ["elsewhere", "http://localhost:8000/", "javascript://example.com/%0aalert(1)"]) {
      assert.equal((await shell(page, `href '${name}'`)).status, 1, name);
      assert.equal(await page.evaluate(() => __dolly.hrefOffer), null, `${name} offers nothing`);
    }
    const tabs = page.context().pages().length;
    if (fingers) await openTile(page, box, "Licences and sources", fingers);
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
