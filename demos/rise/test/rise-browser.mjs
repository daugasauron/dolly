// Programs as cities, by a mouse and by a finger on a phone's screen: a load that rises by itself, Rebuild straight after it and
// in the middle of a build, a click that opens a file, a save that builds only what depends on it, an error and its mending.
// With `builds`, every project is compiled whole.
// Usage: DISPLAY=:N node demos/rise/test/rise-browser.mjs [mouse|finger|builds]; DOLLY_BROWSER chooses; RISE_SHOTS=DIR keeps pictures
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest } from "../../browser.mjs";
import { phone, phoneContext } from "../../../test/browser.mjs";
import { firstFrame, shell, until } from "../../landing/test/landing.mjs";

// solo gives rise the whole page: a point of its window, on the page.
const framePoint = (page, x, y) => page.evaluate(([x, y]) => {
  const canvas = document.querySelector("#gpu-display"), { left, top, width, height } = canvas.getBoundingClientRect();
  return [left + x * width / canvas.width, top + y * height / canvas.height];
}, [x, y]);
const hands = process.argv.length > 2 ? process.argv.slice(2) : ["mouse", "finger", "builds"];
for (const browser of browsers) for (const hand of hands) await demoTest(`rise, ${hand}`,
  { image: "rise", browser, webgpu: "window", timeout: 1_500_000 }, async ({ open }) => {
    const small = hand === "finger", { defaultBrowserType, ...device } = phoneContext(browser);
    const { page } = await open({ prompt: null, ...small ? { device } : { viewport: { width: 1600, height: 900 } } });
    const shot = async step => { if (process.env.RISE_SHOTS) await page.screenshot({ path: `${process.env.RISE_SHOTS}/${browser}-${hand}-${step}.png` }); };
    const state = async () => {
      const text = (await shell(page, "cat /tmp/rise/state")).output, [, how, done, all] = text.match(/^(replays|building|stands|failed) (\d+) of (\d+)$/m) ?? [];
      const houses = [...text.matchAll(/^house (-?\d+) (-?\d+) (\w+) (\d+) (.*)$/gm)].map(([, x, y, is, high, path]) => ({ x: Number(x), y: Number(y), is, high: Number(high), path }));
      return { text, project: text.match(/^project (\S+)/m)?.[1], how, done: Number(done), all: Number(all), houses, high: houses.reduce((sum, { high }) => sum + high, 0), open: text.match(/^open (.*)$/m)?.[1] };
    };
    // Waits as long as files are being compiled: a machine under load is slow, a build that stands still for 90 s is an error.
    const comes = async (what, check) => {
      for (let line, since = Date.now(); ; await delay(200)) {
        const now = await state();
        if (check(now)) return now;
        if (`${now.how} ${now.done}` !== line) line = `${now.how} ${now.done}`, since = Date.now();
        else if (Date.now() - since > 90_000) throw new Error(`never: ${what}, for 90 s "${line}"`);
      }
    };
    const finger = small && await phone(browser, page), press = at => small ? finger.tap(at) : page.mouse.click(...at);
    const button = async name => press(await framePoint(page, ...(await comes(`a button ${name}`, now => new RegExp(`^button .* ${name}$`, "m").test(now.text))).text.match(new RegExp(`^button (\\d+) (\\d+) ${name}$`, "m")).slice(1).map(Number)));
    const enter = async path => until(`${path} open`, async () => {
      const { houses, open: is } = await state(), house = houses.find(house => house.path === path);
      if (is === path) return true;
      if (house) await press(await framePoint(page, house.x, house.y + 2));
      await delay(2000);
    });
    const type = async text => {
      if (!small) return page.keyboard.type(text);
      await finger.press("Keyboard");
      await finger.insert(text);
    };
    const stands = all => comes("it to stand", now => now.how === "stands" && now.done === all);
    try {
      await firstFrame(page);
      const first = await comes("Git to rise by itself", now => now.project === "Git" && now.how === "replays" && now.done > 20);
      assert.equal(first.open, undefined, "something opened by itself");
      const higher = await comes("more of Git", now => now.done > first.done + 60);
      assert(higher.high > first.high, "no house rose");
      await shot("0-git");
      await button("Rebuild");
      const fallen = await comes("Git down, and its compilers at work", now => now.how === "building" && now.high < higher.high / 4);
      assert.equal(fallen.houses.filter(({ is }) => is === "waits" || is === "builds").length + fallen.done >= higher.all, true, "not every file waits");
      await comes("some of Git compiled here", now => now.done > 5);
      await shot("1-git-rebuilt");
      await button("Lua");
      await comes("Lua's record", now => now.project === "Lua" && now.how === "replays");
      const { all } = await comes("Lua to stand", now => now.how === "stands");
      assert.equal(all, 34);
      await delay(4000);
      assert.equal((await state()).how, "stands", "what stood was built again");
      await button("Rebuild");
      const middle = await comes("the middle of a build", now => now.how === "building" && now.done > 8);
      await button("Rebuild");
      await comes("all of it down again", now => now.how === "building" && now.done < middle.done);
      await stands(all);
      await shot("2-lua");
      await enter("lzio.h");
      await shot("3-open");
      if (small) {
        await type("/**/");
        await press(await framePoint(page, 200, 210));
        const saved = await comes("its readers compiled", now => now.how === "stands" && now.done < all && now.open !== "lzio.h");
        assert(saved.done > 0, "nothing was compiled for a header");
      } else {
        await type("int broken = ;");
        await page.keyboard.press("Control+S");
        const burns = await comes("the error in the file", now => now.how === "failed" && /^error lzio.h:1 /m.test(now.text));
        assert(burns.houses.some(({ path, is }) => path === "lzio.h" && is === "burns"));
        assert.equal(burns.open, "lzio.h");
        await shot("4-error");
        for (let left = 14; left > 0; --left) await page.keyboard.press("Backspace");
        await page.keyboard.press("Escape");
        const mended = await comes("the fire out", now => now.how === "stands" && !now.open);
        assert(mended.done > 0 && mended.done < all, `${mended.done} of ${all} files compiled for one header`);
        assert.equal((await shell(page, "head -c 2 /home/dolly/lua/lzio.h")).output.trim(), "/*");
        await enter("lzio.c");
        await type("/**/");
        await press(await framePoint(page, 40, 700));
        await comes("one file alone", now => now.how === "stands" && now.done === 1 && !now.open);
        const away = Math.max(...(await state()).houses.map(({ x }) => x)) - Math.min(...(await state()).houses.map(({ x }) => x));
        await page.mouse.move(...await framePoint(page, 800, 500));
        for (let i = 0; i < 5; ++i) await page.mouse.wheel(0, -120);
        await until("the city nearer, by the wheel", async () => { const xs = (await state()).houses.map(({ x }) => x); return Math.max(...xs) - Math.min(...xs) > away * 1.3; });
      }
      if (hand === "builds") for (const name of ["Lua", "QuickJS", "Ninja", "zstd", "jq", "Git"]) {
        await button(name);
        const { all } = await comes(`${name} to stand`, now => now.project === name && now.how === "stands");
        await shot(`5-${name}`);
        await button("Rebuild");
        await comes(`${name} down`, now => now.how === "building");
        const began = Date.now();
        await stands(all);
        console.log(`${name}: ${all} files in ${((Date.now() - began) / 1000).toFixed(0)} s`);
        await shot(`6-${name}`);
      }
    } catch (error) {
      await shot("failed");
      console.error((await shell(page, "grep -v ^house /tmp/rise/state; tail -n 20 /tmp/rise/log")).output);
      throw error;
    }
  });
