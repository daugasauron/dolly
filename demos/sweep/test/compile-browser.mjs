// Git's sources unpacked, compiled in the tab by Dolly's own compiler, linked and run, in a terminal under cher, while the city of its files
// shows it, on gpu@0 with a real adapter. A whole build; then the city alone, then two compilers. Pictures go to SHOTS.
// Usage: [DOLLY_BROWSER=firefox] [SHOTS=DIRECTORY] [PHONE=1] [MINUTES=40] node demos/sweep/test/compile-browser.mjs
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { browsers } from "../../browsers.mjs";
import { acceptDownload, delay, demoTest } from "../../browser.mjs";

const shots = process.env.SHOTS, phone = process.env.PHONE, most = Number(process.env.MINUTES ?? 40) * 60_000;
const size = phone ? { width: 412, height: 915 } : { width: Number(process.env.WIDTH ?? 1600), height: Number(process.env.HEIGHT ?? 900) };
for (const browser of browsers) await demoTest(`compile${phone ? " on a phone's screen" : ""}`, { image: "compile", webgpu: "window", browser,
  launch: { chromium: [], firefox: { "dom.webgpu.allow-present-without-readback": false } }[browser], timeout: most + 400_000 }, async ({ open }) => {
  const began = Date.now(), since = () => `${((Date.now() - began) / 1000).toFixed(1)} s`;
  const { page } = await open({ prompt: null, ...phone ? { device: { viewport: size, deviceScaleFactor: 2.625, hasTouch: true, isMobile: browser === "chromium" } } : { viewport: size } });
  page.on("console", message => console.log(`page: ${message.text()}`));
  const shot = async what => { if (shots) await page.screenshot({ path: `${shots}/compile-${browser}${phone ? "-phone" : ""}-${what}.png` }); };
  const presents = () => page.evaluate(() => __dolly.gpu.stats.presents);
  // What the image wrote down of its own times: the terminal hands the file to the page.
  const times = async () => {
    return readFileSync(await (await acceptDownload(page, () => page.keyboard.type("download /tmp/times\n", { delay: 20 }))).path(), "utf8");
  };
  try {
    console.log(`the page is open: ${since()}, at ${(Date.now() / 1000).toFixed(1)}`);
    await page.waitForFunction(() => globalThis.__dolly?.gpu, null, { timeout: 180_000, polling: 50 });
    console.log(`the runtime is there: ${since()}`);
    for (const one of await page.evaluate(() => performance.getEntriesByType("resource").filter(one => one.decodedBodySize > 4e6 || one.duration > 500)
      .map(one => `${one.name.split("/").at(-1)}: ${Math.round(one.startTime)} to ${Math.round(one.responseEnd)} ms, ${(one.decodedBodySize / 1e6).toFixed(1)} MB`))) console.log(one);
    await page.waitForFunction(() => __dolly.gpu.stats?.presents > 5, null, { timeout: 180_000, polling: 50 });
    console.log(`the first pictures: ${since()}, at ${(Date.now() / 1000).toFixed(1)}`);
    let shown = 0;
    for (const [seconds, what] of [[2, "1"], [5, "2"], [10, "3"], [20, "4"], [60, "5"]]) {
      await delay(seconds * 1000 - shown);
      shown = seconds * 1000;
      await shot(`${what}-after-${seconds}-s`);
    }
    // The build is over once nothing was drawn for a while: the city stands still.
    let before = await presents(), still = 0, turns = 0;
    while (still < 2 && Date.now() - began < most) {
      await delay(10_000);
      const now = await presents();
      still = now - before < 5 ? still + 1 : 0;
      before = now;
      if (++turns % 6 === 0) { await shot("6-later"); console.log(`${since()}: ${now} pictures`); }
    }
    await shot("7-whole");
    await page.mouse.click(size.width / 4, size.height * 0.8);
    console.log(`the whole build, seen until ${since()}\n${await times()}`);
    assert.match(await times(), /git version \d/, "the Git built here answers");
    // Flown through with the mouse, over the window that has not the keys; then all of it once more.
    const stood = await presents();
    await page.mouse.move(size.width * 0.75, size.height * 0.6); await page.mouse.down(); await page.mouse.move(size.width * 0.62, size.height * 0.5, { steps: 30 }); await page.mouse.up();
    for (let i = 0; i < 6; i++) { await page.mouse.wheel(0, -120); await delay(60); }
    await delay(1500);
    await shot("8-flown");
    assert.ok(await presents() > stood + 20, "the mouse turns the city");
    await page.mouse.click(size.width / 4, size.height * 0.8);
    await page.keyboard.type("./git init -q /tmp/r && ./git -C /tmp/r status\n", { delay: 20 });
    await delay(3000);
    await shot("9-git");
    await page.keyboard.type("again\n", { delay: 20 });
    await delay(12_000);
    await shot("10-again");
    await page.keyboard.press("Control+c");
    await delay(2000);
    const flown = await times();
    assert.match(flown, /git version \d/, "the Git built here answers");
    assert.doesNotMatch(flown, /failed/);
    assert.equal(flown.match(/make -j4/g)?.length, 2, "again builds it once more");
    if (!process.env.MEASURE) return;
    // The city alone, kept moving; then two compilers.
    await page.keyboard.type("echo $(date +%s) alone >> $SWEEP_TIMES; for i in 1 2 3 4 5 6 7 8 9 10; do echo tar r git.c >> $SEEN; echo tar r diff.c >> $SEEN; sleep 2; done\n", { delay: 20 });
    await delay(24_000);
    await page.keyboard.type("echo $(date +%s) two >> $SWEEP_TIMES; rm -r objects/builtin; make -j2 -f seen.mk > /tmp/two.log\n", { delay: 20 });
    await delay(30_000);
    await shot("11-two");
    await page.keyboard.press("Control+c");
    await delay(3000);
    const last = await times();
    console.log(last.slice(last.indexOf(" alone") - 10));
    assert.match(last, /\.\/git --version/, "Git was linked");
  } catch (error) { await shot("failed"); throw error; }
});
