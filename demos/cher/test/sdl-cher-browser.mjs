// Existing SDL programs under cher, unchanged: their SDL opens a window of /dev/win where a manager
// runs (DOLLY_WINDOWS). Dear ImGui's SDL2 example (imgui-demo, demos/sdl2), and the X server (Xsdl, an
// SDL program) with the same example as its X client (imgui-x11). In each a click folds the example's
// "Hello, world!" window, and cher's close ends the program as SDL's quit; imgui-demo made fullscreen
// draws at the screen's size. On a phone's page two fingers in an SDL window are two of SDL's
// (sdl-fingers.c). Drawn on the CPU, as the landing's cher is; SDL's renderer always is.
// Usage: [DOLLY_BROWSER=firefox] node demos/cher/test/sdl-cher-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { demoTest, framePoint } from "../../browser.mjs";
import { phone, phoneContext } from "../../../test/browser.mjs";
import { click, drawing, frames, shows, windowSession } from "./windows.mjs";

// The example's clear colour, (0.45, 0.55, 0.60), and its windows' background over it.
const clear = [115, 140, 153], dark = [20, 22, 23];
// The example's window of 1280 by 800, where cher opens it (desk.mojo). In it, the fold arrow of
// "Hello, world!", which ImGui places at (60, 60), and a point of that window's background.
const [left, top] = [40, 64], arrow = [71, 69], inside = [350, 135];
const viewport = { width: 1600, height: 1000 };
const programs = { "imgui-demo": "imgui-demo & a=$!",
  "X's imgui-x11": "Xsdl :0 -screen 1280x800 -nolock -dumbSched -s 0 & a=$!; until test -e /tmp/.X11-unix/X0; do sleep 0.1; done; DISPLAY=:0 imgui-x11 &" };

const fixtures = { "sdl-fingers.c": "demos/cher/test/sdl-fingers.c" };
for (const browser of browsers) await demoTest("SDL programs under cher", { image: "system", server: { fixtures }, browser, timeout: 300_000 }, async ({ server, open }) => {
  const { page, submit, text } = await open({ ...await windowSession(server, ["imgui-sdl2", "xorg-server", "imgui-x11"], ["audio"]), viewport });
  assert.equal(await submit("mkdir -p /tmp/home/.config/cher && printf '%s\\n' 'F9 fullscreen' 'F10 close' > /tmp/home/.config/cher/keys"), 0);
  // ImGui keeps its windows' state, a fold too, in imgui.ini: each program begins without it.
  for (const [name, program] of Object.entries(programs)) {
    const before = await frames(page);
    const ended = submit(`rm -f imgui.ini; export DOLLY_WINDOWS=/dev/win; HOME=/tmp/home cher & cher=$!; ${program}${program.endsWith("&") ? "" : ";"} wait $a; kill $cher; wait $cher; true`);
    ended.catch(() => {});
    await drawing(page, before);
    await shows(page, left + 15, top + 300, clear, `${name}'s clear colour`);
    await shows(page, left + inside[0], top + inside[1], dark, `${name}'s window`);
    await click(page, left + arrow[0], top + arrow[1]);
    await shows(page, left + inside[0], top + inside[1], clear, `${name}'s window folded`);
    if (name === "imgui-demo") {
      await page.keyboard.press("F9");
      await shows(page, viewport.width - 40, viewport.height - 40, clear, "imgui-demo at the screen's size");
    }
    await page.keyboard.press("F10");
    assert.equal(await ended, 0, await text());
  }
  await page.close();

  const touched = await open({ ...await windowSession(server, ["sdl2"], ["audio"]), device: phoneContext(browser) });
  assert.equal(await touched.submit(`curl -fsS ${server.origin}/fixture/sdl-fingers.c -o /tmp/fingers.c && ` +
    "cc -O0 -I/usr/include/SDL2 /tmp/fingers.c -o /tmp/fingers -lSDL2"), 0, await touched.text());
  const probe = touched.submit("export DOLLY_WINDOWS=/dev/win; cher & cher=$!; /tmp/fingers; s=$?; kill $cher; wait $cher; test $s = 0");
  probe.catch(() => {});
  await drawing(touched.page, 0);
  const { width, height } = await touched.page.evaluate(() => { const { width, height } = document.querySelector("#display"); return { width, height }; });
  await shows(touched.page, width / 2, height / 2, [0x40, 0x60, 0xff], "the SDL window");
  const { fingers } = await phone(browser, touched.page);
  const apart = async spread => [await framePoint(touched.page, width / 2 - spread, height / 2), await framePoint(touched.page, width / 2 + spread, height / 2)];
  await fingers("touchStart", await apart(width / 10));
  for (const part of [8, 6, 4, 3]) await fingers("touchMove", await apart(width / part));
  await fingers("touchEnd", await apart(width / 3));
  assert.equal(await probe, 0, await touched.text());
});
