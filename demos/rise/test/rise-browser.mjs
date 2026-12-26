// Programs as cities, by a mouse and by a finger on a phone's screen: a load that rises by itself, Rebuild straight after it and
// in the middle of a build, a click that opens a file, its scrollbar, a save that builds only what depends on it, an error and
// its mending, and Try it, which runs what was compiled.
// By its name, a project is compiled whole, and what came of it is tried.
// Usage: DISPLAY=:N node demos/rise/test/rise-browser.mjs [mouse|finger|Git|Lua|...]; DOLLY_BROWSER chooses; RISE_SHOTS=DIR keeps pictures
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
// Each project's program, and what it says when it is tried.
const projects = { Git: ["git/git", "Peas beside the beans"], Lua: ["lua/lua", "125"], QuickJS: ["quickjs/qjs", "125"], Ninja: ["ninja/ninja", "compiled by the Ninja"],
  zstd: ["zstd/zstd", "zstd.h.zst"], jq: ["jq/jq", '"Neptune"'] };
const hands = process.argv.length > 2 ? process.argv.slice(2) : ["mouse", "finger", ...Object.keys(projects)];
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
    const says = (what, text) => comes(what, now => new RegExp(`^says .*${text}`, "m").test(now.text));
    const offered = async () => / Try it$/m.test((await state()).text);
    const enter = async path => until(`${path} open`, async () => {
      const { houses, open: is } = await state(), house = houses.find(house => house.path === path);
      if (is === path) return true;
      const at = house && await framePoint(page, house.x, house.y + 2), { width, height } = page.viewportSize();
      if (at && at[0] > 0 && at[0] < width && at[1] > 0 && at[1] < height) await press(at); // the eye may be elsewhere: it comes back
      await delay(1500);
      if (small || (await state()).open === path) return false;
      const from = await framePoint(page, 300, 300), to = await framePoint(page, 300, 500); // another house stands before it: seen from higher, and from farther
      await page.mouse.move(...from), await page.mouse.down(), await page.mouse.move(...to, { steps: 5 }), await page.mouse.up();
      await page.mouse.wheel(0, 240);
      await delay(2000);
    });
    const type = async text => {
      if (!small) return page.keyboard.type(text);
      // Firefox here has no touchscreen to the page, which shows no bar.
      if (await page.locator("#buttons button", { hasText: /^Keyboard$/ }).isVisible()) await finger.press("Keyboard");
      else await page.locator("#keyboard").focus();
      await finger.insert(text);
    };
    const stands = all => comes("it to stand", now => now.how === "stands" && now.done === all);
    try {
      await firstFrame(page);
      const first = await comes("Git to rise by itself", now => now.project === "Git" && now.how === "replays" && now.done > 20);
      assert.equal(first.open, undefined, "something opened by itself");
      if (projects[hand]) {
        const [program, words] = projects[hand];
        await button(hand);
        const { all } = await comes("its record told", now => now.project === hand && now.how === "stands");
        assert((await shell(page, `touch /tmp/before; test /home/dolly/${program} -nt /tmp/before`)).status, "the program is not of now yet");
        await button("Rebuild");
        await comes("all of it down", now => now.how === "building" && now.done < 9);
        const began = Date.now();
        const { done } = await comes("it to stand", now => now.how === "stands" && now.done > all * 0.9);
        console.log(`${hand}: ${done} files compiled in ${((Date.now() - began) / 1000).toFixed(0)} s`);
        assert.equal((await shell(page, `test /home/dolly/${program} -nt /tmp/before`)).status, 0, "the program is an old one");
        await shot("1-stands");
        await button("Try it");
        await says("what it does", words);
        await delay(1500);
        return shot("2-tried");
      }
      const higher = await comes("more of Git", now => now.done > first.done + 60);
      assert(higher.high > first.high, "no house rose");
      await shot("0-git");
      await button("Rebuild");
      await comes("Git down, and its compilers at work", now => now.how === "building" && now.high < higher.high / 4);
      await comes("some of Git compiled here", now => now.done > 5);
      await shot("1-git-rebuilt");
      await button("Lua");
      await comes("Lua's record", now => now.project === "Lua" && now.how === "replays");
      const { all } = await comes("Lua to stand", now => now.how === "stands");
      assert.equal(all, 34);
      await delay(4000);
      assert.equal((await state()).how, "stands", "what stood was built again");
      await button("Try it");
      await says("Lua's own prompt after its example", "125");
      await type("print(6 * 7)");
      await page.keyboard.press("Enter");
      await says("an answer to what was typed", "42$");
      await shot("2-tried");
      await button("Rebuild");
      const middle = await comes("the middle of a build", now => now.how === "building" && now.done > 8);
      assert(!/ Try it$/m.test(middle.text), "Try it while it is compiled");
      await button("Rebuild");
      await comes("all of it down again", now => now.how === "building" && now.done < middle.done);
      await stands(all);
      await shot("2-lua");
      await enter("lvm.c");
      const shown = async () => (await state()).text.match(/^lines (\d+)-(\d+) of (\d+)$/m).slice(1).map(Number);
      const grip = (await state()).text.match(/^bar (\d+) (\d+)-(\d+), the grip (\d+)-(\d+)$/m).slice(1).map(Number);
      const from = await framePoint(page, grip[0], (grip[3] + grip[4]) / 2), foot = await framePoint(page, small ? grip[0] : grip[0] - 200, grip[2]);
      if (small) {
        await finger.fingers("touchStart", [from]);
        for (let i = 1; i <= 8; ++i) await finger.fingers("touchMove", [[from[0], from[1] + (foot[1] - from[1]) * i / 8]]), await delay(20);
        await finger.fingers("touchEnd", [foot]);
      } else {
        await page.mouse.move(...from), await page.mouse.down();
        await page.mouse.move(...foot, { steps: 8 }), await page.mouse.up();
      }
      await until("the last line, by the scrollbar", async () => { const [, last, of] = await shown(); return last === of; });
      if (!small) {
        const [first] = await shown();
        await page.mouse.wheel(0, -600), await page.mouse.move(...from), await page.mouse.wheel(0, -600);
        await until("earlier lines, by the wheel", async () => (await shown())[0] < first - 10);
      }
      await button("close");
      await until("the panel gone", async () => !(await state()).open);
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
        assert.equal(await offered(), false, "Try it after a build that failed");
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
        await enter("lzio.c");
        await page.keyboard.press("Control+Home");
        await type('__attribute__((constructor)) static void hello(void) { __builtin_printf("changed here\\n"); }');
        await page.keyboard.press("Enter");
        await button("Try it");
        await says("the program as it was changed, run once it is compiled", "changed here");
        await button("close");
        const away = Math.max(...(await state()).houses.map(({ x }) => x)) - Math.min(...(await state()).houses.map(({ x }) => x));
        await page.mouse.move(...await framePoint(page, 800, 500));
        for (let i = 0; i < 5; ++i) await page.mouse.wheel(0, -120);
        await until("the city nearer, by the wheel", async () => { const xs = (await state()).houses.map(({ x }) => x); return Math.max(...xs) - Math.min(...xs) > away * 1.3; });
        await shell(page, "mv /usr/bin/make /usr/bin/make.away");
        await button("Rebuild");
        await comes("a build that cannot begin told as failed", now => now.how === "failed" && now.done === 0);
        await shot("5-no-make");
        await shell(page, "mv /usr/bin/make.away /usr/bin/make");
        await button("Rebuild");
        await stands(all);
      }
    } catch (error) {
      await shot("failed");
      console.error((await shell(page, "grep -v ^house /tmp/rise/state; tail -n 20 /tmp/rise/log")).output);
      throw error;
    }
  });
