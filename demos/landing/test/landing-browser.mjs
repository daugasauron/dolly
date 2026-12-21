// The landing as a visitor meets it, on a desktop's page and a phone's (Chrome's Pixel 7), from the
// image's own route: cher, the bar and home's tiles come up with no key pressed; the Terminal tile
// opens a terminal on a workspace of its own, whose tab the bar shows; the Python tile fetches Python
// (amy, with nena enabling what it needs), then Python runs what is typed at its prompt; a tile whose
// program ended is ready again and home is shown; the page's links are listed by href, a name the page
// does not list is refused, and a link named (by the command, and by a tap on its tile) is offered by
// the page and opened by a click there, in a new tab. Prints what it measured: the bytes and seconds
// to the first frame and to home, and each tile's time to open.
// Usage: [DOLLY_BROWSER=firefox] node demos/landing/test/landing-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest, frameBox } from "../../browser.mjs";
import { phone, phoneContext } from "../../../test/browser.mjs";

const accent = [0xf2, 0xd4, 0x5c];
const seconds = milliseconds => (milliseconds / 1000).toFixed(1);
const mebibytes = bytes => (bytes / 1024 / 1024).toFixed(1);

// The share of a box of the page (CSS pixels) that is near a colour, read from a screenshot.
async function share(page, clip, [red, green, blue]) {
  const png = (await page.screenshot({ clip })).toString("base64");
  return page.evaluate(async ([png, red, green, blue]) => {
    const image = new Image();
    image.src = `data:image/png;base64,${png}`;
    await image.decode();
    const context = Object.assign(document.createElement("canvas"), { width: image.width, height: image.height })
      .getContext("2d", { willReadFrequently: true });
    context.drawImage(image, 0, 0);
    const { data } = context.getImageData(0, 0, image.width, image.height);
    let near = 0;
    for (let i = 0; i < data.length; i += 4) {
      if (Math.abs(data[i] - red) < 24 && Math.abs(data[i + 1] - green) < 24 && Math.abs(data[i + 2] - blue) < 24) near++;
    }
    return near / (data.length / 4);
  }, [png, red, green, blue]);
}

async function until(what, check, timeout = 60_000) {
  for (const deadline = Date.now() + timeout; ;) {
    const value = await check();
    if (value) return value;
    if (Date.now() > deadline) throw new Error(`never: ${what}`);
    await delay(50);
  }
}

// A command by the shell on a console of the page's (console@0), once the session has enabled it.
const shell = (page, script) => page.evaluate(async script => {
  const handle = await __dolly.openConsole({ pipes: true, argv: ["/bin/slop", "-c", script] });
  const read = async stream => {
    const reader = stream.getReader(), decoder = new TextDecoder();
    let text = "";
    for (let chunk; !(chunk = await reader.read()).done;) text += decoder.decode(chunk.value, { stream: true });
    return text;
  };
  const output = read(handle.output), errors = read(handle.errors);
  await handle.endInput();
  return { output: await output, errors: await errors, status: await handle.exited };
}, script);

for (const browser of browsers) for (const device of ["desktop", "phone"]) {
  await demoTest(`landing on a ${device}`, { image: "landing", browser, timeout: 600_000 }, async ({ server, open }) => {
    // What the page has fetched, by the lengths the server declared.
    let fetched = 0;
    const started = Date.now();
    const { page } = await open({ prompt: null, ...device === "phone" ? { device: phoneContext(browser) } : {},
      setup: page => page.on("response", response => { fetched += Number(response.headers()["content-length"] ?? 0); }) });
    const measured = { "ENTRY started (s)": seconds(Date.now() - started) };
    await page.waitForFunction(() => __dolly.transport.graphicsActive() && Number(document.documentElement.dataset.frameSequence) > 0,
      undefined, { timeout: 60_000, polling: 20 });
    measured["first frame (s)"] = seconds(Date.now() - started);
    measured["first frame (MiB)"] = mebibytes(fetched);
    // Home is there once the lit tab of the bar and home's title are: the accent's colour in both.
    const box = await frameBox(page);
    const top = { x: box.x, y: box.y, width: box.width, height: Math.min(box.height, 120) };
    await until("home's title and the bar's lit tab", async () => await share(page, top, accent) > 0.01);
    measured["home shown (s)"] = seconds(Date.now() - started);
    measured["home shown (MiB)"] = mebibytes(fetched);

    // The Terminal tile, by its key: a workspace of its own, home's tab no longer the lit one.
    const homeTab = { x: box.x + 2, y: box.y + 2, width: 12, height: 8 };
    assert.ok(await share(page, homeTab, accent) > 0.9, "home's tab is lit");
    let asked = Date.now();
    await page.keyboard.press("t");
    await until("the terminal's workspace shown", async () => await share(page, homeTab, accent) < 0.1);
    measured["Terminal opened (s)"] = seconds(Date.now() - asked);
    // The session gives itself a console, as a visitor could: the test's own shell from here on.
    await delay(1000);
    await page.keyboard.type("nena enable console\n", { delay: 10 });
    await page.waitForFunction(() => typeof __dolly.openConsole === "function", undefined, { timeout: 30_000 });
    const tiles = async () => Object.fromEntries((await shell(page, "cat /tmp/landing/home")).output.trim().split("\n").map(line => {
      const [state, x, y, width, height, ...name] = line.split(" ");
      return [name.join(" "), { state, x: Number(x), y: Number(y), width: Number(width), height: Number(height) }];
    }));
    assert.equal((await tiles()).Terminal.state, "open");
    assert.match((await shell(page, "cat /tmp/landing/tabs")).output, /^2 Terminal$/m);
    assert.match((await shell(page, "cat /tmp/cher/state")).output, /^shown 2$/m);

    // Home again, by the leader's key; then Python, by a tap on its tile on the phone and its key on
    // the desktop: fetched, started on the next workspace, and what is typed there runs.
    await page.keyboard.press("`");
    await page.keyboard.press("h");
    await until("home shown again", async () => await share(page, homeTab, accent) > 0.9);
    const at = ({ x, y, width, height }) => [box.x + (x + width / 2) * box.scale, box.y + (y + height / 2) * box.scale];
    const fingers = device === "phone" ? await phone(browser, page) : null;
    const before = fetched;
    asked = Date.now();
    if (fingers) await fingers.tap(at((await tiles()).Python));
    else await page.keyboard.press("p");
    await until("Python fetched and open", async () => {
      const { state } = (await tiles()).Python;
      assert.notEqual(state, "failed", "Python's tile failed");
      return state === "open";
    }, 300_000);
    measured["Python fetched and opened (s)"] = seconds(Date.now() - asked);
    measured["Python fetched (MiB)"] = mebibytes(fetched - before);
    assert.match((await shell(page, "cat /tmp/cher/state")).output, /^shown 3$/m);
    asked = Date.now();
    await delay(500);
    await page.keyboard.type("open('/tmp/landing/answer', 'w').write(str(6 * 7))\n", { delay: 10 });
    await until("Python's answer", async () => (await shell(page, "cat /tmp/landing/answer 2> /dev/null")).output === "42", 120_000);
    measured["Python answered (s after its window)"] = seconds(Date.now() - asked);
    await page.keyboard.type("exit()\n", { delay: 10 });
    await until("Python's tile ready again", async () => (await tiles()).Python.state === "ready");
    await until("home shown after Python", async () => /^shown 1$/m.test((await shell(page, "cat /tmp/cher/state")).output));
    // A second opening fetches nothing.
    const again = fetched;
    asked = Date.now();
    await page.keyboard.press("p");
    await until("Python open again", async () => (await tiles()).Python.state === "open");
    measured["Python opened again (s)"] = seconds(Date.now() - asked);
    assert.ok(fetched - again < 64 * 1024, `opening Python again fetched ${fetched - again} bytes`);
    await page.keyboard.press("`");
    await page.keyboard.press("h");
    await until("home shown again", async () => await share(page, homeTab, accent) > 0.9);

    // The page's links: listed, one the page lacks refused, one named offered and opened by a click.
    const listed = await shell(page, "href");
    assert.equal(listed.status, 0, listed.errors);
    assert.match(listed.output, /^licences\tLicences and sources$/m);
    const refused = await shell(page, "href elsewhere");
    assert.equal(refused.status, 1);
    assert.equal(await page.evaluate(() => __dolly.hrefOffer), null, "a name the page does not list offers nothing");
    assert.equal((await shell(page, "href https://example.com/")).status, 1);
    assert.equal(await page.evaluate(() => __dolly.hrefOffer), null);
    const tabs = page.context().pages().length;
    if (fingers) await fingers.tap(at((await tiles())["Licences and sources"]));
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
