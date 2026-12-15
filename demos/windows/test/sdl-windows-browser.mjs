// Existing SDL programs under the window managers, unchanged: their SDL opens a window of /dev/win
// where a manager runs (DOLLY_WINDOWS). Dear ImGui's SDL2 example (imgui-demo, demos/sdl2): two
// under wm, one under the phone shell at the screen's size. The X server (Xsdl, an SDL program)
// under wm, with the same example as its X client (imgui-x11). In each a click or tap folds the
// example's "Hello, world!" window, and a close box or the switcher ends the program as SDL's quit.
// Usage: [DOLLY_BROWSER=firefox] node demos/windows/test/sdl-windows-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { demoTest } from "../../browser.mjs";
import { phone, phoneContext, workbench } from "../../../test/browser.mjs";

const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));
const fixtures = { "wm.c": "demos/windows/wm.c", "phone-shell.c": "demos/windows/phone-shell.c", "compose.c": "demos/windows/compose.c",
  "compose.h": "demos/windows/compose.h", "text.c": "demos/windows/text.c", "text.h": "demos/windows/text.h",
  "stb_truetype.h": "dist/static/default/stb_truetype.h", "win.h": "demos/windows/win.h", "launcher.c": "demos/windows/launcher.c" };
// Screenshots show gpu@0's canvas in Firefox only without its present without readback (gpu-desktop.mjs).
const launch = { chromium: [], firefox: { "dom.webgpu.allow-present-without-readback": false } };
// The example's clear colour, (0.45, 0.55, 0.60), and its windows' background over it.
const clear = [115, 140, 153], dark = [20, 22, 23];
// The fold arrow of its "Hello, world!" window, which ImGui places at (60, 60), and a point of that
// window's background, beside "Another Window": on a phone's screen too.
const arrow = [71, 69], inside = [350, 135];
// Each case a session's script: the manager, its programs, and the manager ended once they have.
const session = programs => `export DOLLY_WINDOWS=/dev/win; ${programs}`;
const cases = [
  { name: "imgui-demo under wm", shell: "wm", packages: ["imgui"],
    command: session("/tmp/ws/wm & wm=$!; imgui-demo & a=$!; until test -e /dev/win/1; do sleep 0.1; done; " +
      "imgui-demo & b=$!; wait $a; wait $b; kill $wm; wait $wm") },
  // On the phone the launcher starts it (its tile, the first), and a file says it has ended.
  { name: "imgui-demo under phone-shell", shell: "phone-shell", packages: ["imgui"],
    command: session("/tmp/ws/phone-shell -home launcher & shell=$!; /tmp/ws/launcher 'imgui-demo; touch /tmp/ws/ended' & home=$!; " +
      "until test -e /tmp/ws/ended; do sleep 0.2; done; kill $home $shell; wait $shell") },
  { name: "X under wm", shell: "wm", packages: ["xorg-server", "imgui-x11"],
    command: session("/tmp/ws/wm & wm=$!; Xsdl :0 -screen 1280x800 -nolock -dumbSched -s 0 & x=$!; " +
      "until test -e /tmp/.X11-unix/X0; do sleep 0.1; done; DISPLAY=:0 imgui-x11 & wait $x; kill $wm; wait $wm") },
];

for (const browser of browsers) for (const { name, shell, packages, command } of cases) await demoTest(name,
  { image: "system", server: { fixtures }, webgpu: "window", browser, launch: launch[browser], timeout: 300_000 }, async ({ server, open }) => {
  const { page, submit, text } = await open({ ...await workbench(["gpu", "touch", "audio", "clipboard"], ["libdolly-gpu", "libdolly-touch", "libdolly-clipboard", ...packages]),
    // wm's screen holds two windows of 1280 by 800 with their frames.
    ...shell === "phone-shell" ? { device: phoneContext(browser) } : { viewport: { width: 1600, height: 1000 } },
    policy: { rules: [{ origin: server.origin, pathPrefix: "/fixture/", methods: ["GET"] }] } });
  assert.equal(await submit(`mkdir -p /tmp/ws && ${Object.keys(fixtures).map(name => `curl -fsS ${server.origin}/fixture/${name} -o /tmp/ws/${name}`).join(" && ")}`),
    0, await text());
  assert.equal(await submit(shell === "wm" ? "cd /tmp/ws && cc wm.c compose.c text.c -ldolly-gpu -ldolly-input -ldolly-display -ldolly-clipboard -o wm; cd /workspace"
    : "cd /tmp/ws && cc phone-shell.c compose.c -ldolly-gpu -ldolly-input -ldolly-display -ldolly-touch -ldolly-clipboard -o phone-shell && " +
      "cc launcher.c text.c -o launcher; cd /workspace"), 0, await text());
  const ended = submit(command);
  ended.catch(() => {});
  await page.waitForFunction(() => !document.querySelector("#gpu-display").parentElement.hidden && __dolly.gpu.stats?.frames > 0,
    null, { timeout: 60_000, polling: 100 });
  if (shell === "phone-shell") await page.locator("#buttons button", { hasText: /^Back$/ }).waitFor();
  await sleep(1000);
  const { width, height } = await page.evaluate(() => ({ width: __dolly.gpu.width, height: __dolly.gpu.height }));
  // A point of the frame (gpu@0's surface) on the page, and its colour in a screenshot.
  const at = (x, y) => page.evaluate(([x, y]) => {
    const bounds = document.querySelector("#gpu-display").parentElement.getBoundingClientRect();
    const { width, height } = __dolly.gpu, scale = Math.min(bounds.width / width, bounds.height / height);
    return [bounds.left + (bounds.width - width * scale) / 2 + x * scale, bounds.top + (bounds.height - height * scale) / 2 + y * scale];
  }, [x, y]);
  const colour = async (x, y) => {
    const [left, top] = await at(x, y);
    const png = (await page.screenshot({ clip: { x: left, y: top, width: 1, height: 1 } })).toString("base64");
    return page.evaluate(async png => {
      const image = new Image();
      image.src = `data:image/png;base64,${png}`;
      await image.decode();
      const context = Object.assign(document.createElement("canvas"), { width: 1, height: 1 }).getContext("2d");
      context.drawImage(image, 0, 0);
      return [...context.getImageData(0, 0, 1, 1).data.subarray(0, 3)];
    }, png);
  };
  const shows = async (x, y, expected, what) => {
    for (let tried = 0; ; tried++) {
      const seen = await colour(x, y);
      if (seen.every((value, index) => Math.abs(value - expected[index]) <= 12)) return;
      assert.ok(tried < 100, `${what}: (${x}, ${y}) shows ${seen}`);
      await sleep(200);
    }
  };
  // The window is folded by its arrow: its background gives way to the clear colour.
  const fold = async ([left, top], click, what) => {
    await shows(left + inside[0], top + inside[1], dark, `${what}'s window`);
    await click(await at(left + arrow[0], top + arrow[1]));
    await shows(left + inside[0], top + inside[1], clear, `${what}'s window folded`);
  };
  if (shell === "wm") {
    // Windows open cascaded from (40, 62), 30 apart (wm.c); the example's window is 1280 by 800
    // (in X its screen, which SDL centres it on), its own windows from 60 to 1200 pixels in.
    const windows = name === "X under wm" ? [[40, 62]] : [[40, 62], [70, 92]];
    await shows(40 + 15, 62 + 300, clear, "the first window, left of the second");
    const top = windows.at(-1);
    await fold(top, point => page.mouse.click(...point), name);
    // The close box of the top window, then of the other: SDL's quit for each, then wm ends.
    for (const [x, y] of windows.reverse()) {
      await page.mouse.click(...await at(x + 1280 - 4 - 7, y - 22 + 4 + 7));
      await sleep(1500);
    }
  } else {
    const { fingers, tap } = await phone(browser, page);
    const swipe = async (from, to) => {
      const [start, end] = [await at(...from), await at(...to)];
      await fingers("touchStart", [start]);
      for (let step = 1; step <= 8; step++) {
        await fingers("touchMove", [[start[0] + (end[0] - start[0]) * step / 8, start[1] + (end[1] - start[1]) * step / 8]]);
        await sleep(16);
      }
      await fingers("touchEnd", [end]);
    };
    const size = Math.floor((width - 24 * 4) / 3);
    await tap(await at(24 + size / 2, 96 + size / 2));
    // At the screen's size: the clear colour in its bottom right corner, where a window of 1280 by
    // 800 scaled to the screen would show the shell's background.
    await shows(width - 40, height - 120, clear, "imgui-demo at the screen's size");
    await fold([0, 0], tap, name);
    // From the switcher, its card swiped up: SDL's quit, then the shell ends.
    await swipe([width / 2, height - 16], [width / 2, height * 0.4]);
    await sleep(1500);
    const cardWidth = Math.floor((width - 24 * 3) / 2), cardHeight = Math.floor(cardWidth * height / width);
    await swipe([24 + cardWidth / 2, 48 + cardHeight / 2], [24 + cardWidth / 2, 60]);
  }
  assert.equal(await ended, 0, await text());
  console.log(`${name}, ${browser}: ${(await text()).match(new RegExp(`${shell}: \\d+ frames[^\\n]*`))?.[0]}`);
});
