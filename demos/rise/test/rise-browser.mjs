// The city that is built of its own code: a number pulled in `height` moves every house at once and is compiled, broken code
// burns, a function that ends the program is taken out. Projects compiled in the tab, seen as they are: Lua stands; a header changed there has only its readers compiled again, an
// error is told with its line and mended, and a compiler started by itself is seen too. By a mouse, and by a finger on a phone's screen.
// Usage: DISPLAY=:N node demos/rise/test/rise-browser.mjs [mouse|finger]; DOLLY_BROWSER chooses; RISE_SHOTS=DIR keeps pictures
import assert from "node:assert/strict";
import { devices } from "playwright-core";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest } from "../../browser.mjs";
import { phone } from "../../../test/browser.mjs";
import { firstFrame, shell, until } from "../../landing/test/landing.mjs";

// The mean red and blue of the sky at the window's right edge, where no words are, from a screenshot: the card's picture is not in __dolly.frame().
async function sky(page) {
  const { width, height } = page.viewportSize();
  const png = (await page.screenshot({ clip: { x: width * 0.9, y: height * 0.22, width: width * 0.1, height: height * 0.05 } })).toString("base64");
  return page.evaluate(async png => {
    const image = new Image();
    image.src = `data:image/png;base64,${png}`;
    await image.decode();
    const context = Object.assign(document.createElement("canvas"), { width: image.width, height: image.height }).getContext("2d");
    context.drawImage(image, 0, 0);
    const { data } = context.getImageData(0, 0, image.width, image.height), mean = at => data.reduce((sum, value, i) => i % 4 === at ? sum + value : sum, 0) / (data.length / 4);
    return { red: mean(0), blue: mean(2) };
  }, png);
}

const hands = process.argv.length > 2 ? process.argv.slice(2) : ["mouse", "finger"];
for (const browser of browsers) for (const small of hands.map(hand => hand === "finger")) await demoTest(`rise ${small ? "by a finger, a phone's screen" : "by the mouse"}`,
  { image: "rise", browser, webgpu: "window", timeout: 900_000 }, async ({ open }) => {
    const { defaultBrowserType, isMobile, ...pixel } = devices["Pixel 7"];
    const { page } = await open({ prompt: null, ...small ? { device: browser === "chromium" ? { ...pixel, isMobile } : pixel } : { viewport: { width: 1600, height: 900 } } });
    const shot = async step => { if (process.env.RISE_SHOTS) await page.screenshot({ path: `${process.env.RISE_SHOTS}/${browser}-${small ? "phone" : "pc"}-${step}.png` }); };
    const state = async () => (await shell(page, "cat /tmp/rise/state")).output;
    const compiled = async () => Number((await state()).match(/(\d+) of/)?.[1]);
    // Waits as long as files are being compiled: a machine under load is slow, a build that stands still for 90 s is an error.
    const built = async (what, check) => {
      for (let line, since = Date.now(); !await check(); await delay(200)) {
        const now = (await state()).match(/^(building|stands|failed).*$/m)?.[0];
        if (now !== line) line = now, since = Date.now();
        else if (Date.now() - since > 90_000) throw new Error(`never: ${what}, for 90 s "${line}"`);
      }
    };
    try {
      await firstFrame(page);
      await page.evaluate(() => { globalThis.pressed = []; addEventListener("pointerdown", e => pressed.push([e.clientX, e.clientY, e.target.localName]), true); });
      // A point of rise's window on the page. The window is as wide as the display; the display's own height changes with the keys' bar.
      const point = async (line, across, down) => {
        const [x, y, wide] = (await shell(page, "grep ' rise$' /tmp/cher/state")).output.trim().split(" ").slice(4, 7).map(Number);
        const bounds = await page.evaluate(() => { const { left, top, width } = document.querySelector("#display").getBoundingClientRect(); return { left, top, width }; });
        const scale = bounds.width / wide;
        return [bounds.left + (x + across) * scale, bounds.top + (y + down) * scale];
      };
      const button = async name => point(...(await state()).match(new RegExp(`^button (\\d+) (\\d+) ${name}$`, "m")).map(Number));
      const finger = small && await phone(browser, page), press = point => small ? finger.tap(point) : page.mouse.click(...point);
      const pull = small ? { down: at => finger.fingers("touchStart", [at]), to: at => finger.fingers("touchMove", [at]), up: at => finger.fingers("touchEnd", [at]) }
        : { down: async at => { await page.mouse.move(...at); await page.mouse.down(); }, to: at => page.mouse.move(...at), up: () => page.mouse.up() };
      const number = async (nth, by) => {
        const from = await point(...[...(await state()).matchAll(/^number (\d+) (\d+) /gm)][nth].map(Number)), end = [from[0] + by, from[1]];
        await pull.down(from);
        for (let i = 1; i <= 20; ++i) await pull.to([from[0] + by * i / 20, from[1]]), await delay(60);
        return () => pull.up(end);
      };
      const highest = async () => Number((await state()).match(/^highest (\d+)/m)?.[1]);
      const taken = async what => { await built(what, async () => /taken in after [^0]|taken in after 0\.[^0]/.test(await state())); };
      await built("the city's code", async () => (await state()).includes("chosen height/height"));
      const low = await highest();
      const place = async () => (await shell(page, "grep ' rise$' /tmp/cher/state")).output.trim().split(" ").slice(4, 7);
      const before = await place();
      const letGo = await number(1, 80);
      await built("the houses to follow the hand", async () => await highest() > low * 1.5);
      await letGo();
      await taken("height.c");
      assert.deepEqual(await place(), before, "the pull moved the window");
      assert.doesNotMatch((await shell(page, "cat /home/dolly/city/height.c")).output, /7 \+ 13 /);
      await shot("0-height");
      await shell(page, "echo 'void ring(void) { for (int i = 0; i < 900; ++i) spark(at(i % 90, 150, i / 9), 2, light(2, 1, 0, 1), 0); }' >> /home/dolly/city/yours.c");
      await built("the new function's house and its lights", async () => Number((await state()).match(/lights (\d+)/)[1]) > 900);
      await shell(page, "cp /home/dolly/city/rain.c /tmp/rain.c && echo 'int broken = ;' >> /home/dolly/city/rain.c");
      await built("rain on fire", async () => (await state()).includes("burns rain/rain"));
      await shell(page, "cp /tmp/rain.c /home/dolly/city/rain.c");
      await built("no fire", async () => !(await state()).includes("burns"));
      await shell(page, "echo 'void falls(void) { __builtin_trap(); }' >> /home/dolly/city/birds.c");
      await built("the city again after its fall", async () => { const now = await state(); return now.includes("burns birds/") && /highest [1-9]/.test(now); });
      if (!small) {
        const away = async () => Number((await state()).match(/eye (\d+) away/)?.[1]), far = await away();
        await page.mouse.move(...await point(...(await state()).match(/^number (\d+) (\d+) /m).slice(1).map(Number)));
        await page.mouse.wheel(0, -400);
        await built("the eye to come nearer, the wheel turned over the code", async () => await away() < far * 0.9);
      }
      const lua = await button("Lua");
      await press(lua);
      await built("Lua to stand", async () => /project Lua[^]*stands/.test(await state()));
      const all = await compiled();
      assert.equal(all, 34);
      await until("the day over the finished town", async () => (await sky(page)).blue > 140, 30_000);
      await shot("1-lua");
      await shell(page, "touch /home/dolly/lua/lzio.h");
      await built("its readers alone", async () => { const done = await compiled(); return done > 0 && done < all && (await state()).includes("stands"); });
      await shell(page, "cd /home/dolly/lua && cp lstrlib.c /tmp/lstrlib.c && echo 'int broken = ;' >> lstrlib.c");
      await built("the error", async () => /failed[^]*error lstrlib.c:\d+ expected expression/.test(await state()));
      await shot("2-fire");
      await shell(page, "cp /tmp/lstrlib.c /home/dolly/lua/lstrlib.c");
      await built("it to stand again", async () => /stands/.test(await state()) && !(await state()).includes("burns"));
      await shell(page, "cd /home/dolly/lua && cp lzio.h /tmp/lzio.h && echo 'int broken = ;' >> lzio.h");
      await built("a header on fire", async () => (await state()).includes("burns lzio.h"));
      await shell(page, "cp /tmp/lzio.h /home/dolly/lua/lzio.h");
      await built("the fire out", async () => /stands/.test(await state()) && !(await state()).includes("burns"));
      await shell(page, "cd /home/dolly/lua && PATH=/tmp/seen-names:$PATH cc -c lzio.c -o /tmp/lzio.o");
      await built("one compile from a terminal", async () => (await state()).includes("stands 1 of 1"));
      const git = await button("Git");
      await press(git);
      await built("Git's city going up", async () => /project Git[^]*replays [1-9]\d* of [1-9]\d\d/.test(await state()));
      await until("the night over the building site", async () => { const { red, blue } = await sky(page); return blue > red + 10 && blue < 100; }, 60_000);
      await shot("3-git");
    } catch (error) {
      await shot("failed");
      console.error("the page got", JSON.stringify(await page.evaluate(() => globalThis.pressed)), "\n", (await shell(page, "cat /tmp/rise/state /tmp/cher/state")).output);
      throw error;
    }
  });
