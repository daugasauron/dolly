// Existing SDL programs under cher, unchanged: their SDL opens a window of /dev/win where a manager
// runs (DOLLY_WINDOWS). Dear ImGui's SDL2 example (imgui-demo, demos/sdl2), and the X server (Xsdl, an
// SDL program) with the same example as its X client (imgui-x11). In each a click folds the example's
// "Hello, world!" window, and cher's close ends the program, as SDL's quit or as the X server asks its
// client (the server is ended after it, as cher's own start of an X program does); imgui-demo made fullscreen
// draws at the screen's size. On a phone's page two fingers in an SDL window are two of SDL's
// (sdl-fingers.c), whose first turns the view of a game that holds the pointer, on the page alone too, and a window that closes under a finger keeps none for the next (sdl-closes.c). Drawn on the CPU, as the landing's cher is; SDL's renderer always is.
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
  "X's imgui-x11": "Xsdl :0 -screen 1280x800 -nolock -dumbSched -s 0 & a=$!; until test -e /tmp/.X11-unix/X0; do sleep 0.1; done; DISPLAY=:0 imgui-x11; kill $a" };

const fixtures = { "sdl-fingers.c": "demos/cher/test/sdl-fingers.c", "sdl-closes.c": "demos/cher/test/sdl-closes.c" };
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
    // With a mouse the picture is the whole page, and none of the page's buttons stands under it.
    assert.deepEqual(await page.evaluate(() => {
      const canvas = document.querySelector("#display");
      return { buttons: [...document.querySelectorAll("#buttons button")].filter(button => button.checkVisibility()).length,
        picture: [canvas.clientWidth, canvas.clientHeight], within: [canvas.parentElement.clientWidth, canvas.parentElement.clientHeight] };
    }), { buttons: 0, picture: [viewport.width, viewport.height], within: [viewport.width, viewport.height] }, name);
    if (name === "imgui-demo") {
      await page.keyboard.press("F9");
      await shows(page, viewport.width - 40, viewport.height - 40, clear, "imgui-demo at the screen's size");
    }
    await page.keyboard.press("F10");
    assert.equal(await ended, 0, await text());
  }
  await page.close();

  const touched = await open({ ...await windowSession(server, ["sdl2"], ["audio"]), device: phoneContext(browser) });
  const compiled = async name => {
    assert.equal(await touched.submit(`curl -fsS ${server.origin}/fixture/sdl-${name}.c -o /tmp/${name}.c && ` +
      `cc -O0 -I/usr/include/SDL2 /tmp/${name}.c -o /tmp/${name} -lSDL2`), 0, await touched.text());
  };
  const under = async command => {
    const before = await frames(touched.page);
    const ended = touched.submit(`export DOLLY_WINDOWS=/dev/win; cher & cher=$!; ${command}; s=$?; kill $cher; wait $cher; test $s = 0`);
    ended.catch(() => {});
    await drawing(touched.page, before);
    return { ended };
  };
  const alone = async command => {
    const before = await frames(touched.page), ended = touched.submit(`unset DOLLY_WINDOWS; ${command}`);
    ended.catch(() => {});
    await drawing(touched.page, before);
    // Its 320 columns become the page's, and of the page's row of buttons only Save stays as it takes the fingers. A finger that
    // rests while the picture grows moves the held pointer (task a-finger-in-a-resize), so wait for the program's blue at full size.
    await touched.page.waitForFunction(() => {
      const canvas = document.querySelector("#display"), { width, height, clientWidth, clientHeight } = canvas, row = document.querySelector("#buttons");
      const left = [...row.querySelectorAll("button")].filter(button => button.checkVisibility()).map(button => button.textContent);
      if (left.join() !== "Save" || clientHeight !== canvas.parentElement.clientHeight - row.offsetHeight || width !== Math.round(clientWidth * devicePixelRatio) ||
        height !== Math.round(clientHeight * devicePixelRatio)) return false;
      const context = Object.assign(document.createElement("canvas"), { width: 1, height: 1 }).getContext("2d");
      context.drawImage(canvas, width / 2, height / 2, 1, 1, 0, 0, 1, 1);
      return [...context.getImageData(0, 0, 1, 1).data].join() === "64,96,255,255";
    });
    return { ended };
  };
  const size = () => touched.page.evaluate(() => { const { width, height } = document.querySelector("#display"); return [width, height]; });
  const { fingers, dispatched } = await phone(browser, touched.page);
  await compiled("fingers");
  await compiled("closes");
  for (const begin of [() => under("/tmp/fingers"), () => under("/tmp/fingers captured"), () => alone("/tmp/fingers captured")]) {
    const { ended } = await begin(), [width, height] = await size();
    await shows(touched.page, width / 2, height / 2, [0x40, 0x60, 0xff], "the SDL window");
    const apart = async spread => [await framePoint(touched.page, width / 2 - spread, height / 2), await framePoint(touched.page, width / 2 + spread, height / 2)];
    await fingers("touchStart", await apart(width / 10));
    for (const part of [8, 6, 4, 3]) await fingers("touchMove", await apart(width / part));
    await fingers("touchEnd", await apart(width / 3));
    assert.equal(await ended, 0, await touched.text());
  }
  const { ended } = await under("/tmp/closes"), [width, height] = await size();
  await shows(touched.page, width / 2, height / 2, [0x40, 0x60, 0xff], "the first SDL window");
  const [x, y] = await framePoint(touched.page, width / 2, height / 2);
  await dispatched("touchStart", [[x, y, 0]]);
  await shows(touched.page, width / 2, height / 2, [0xff, 0xa0, 0x20], "the second SDL window, the finger still down");
  await dispatched("touchMove", [[x, y + 20, 0]]);
  await dispatched("touchEnd", [[x, y + 20, 0]]);
  await dispatched("touchStart", [[x, y, 1]]);
  await dispatched("touchEnd", [[x, y, 1]]);
  assert.equal(await ended, 0, await touched.text());
  console.log((await touched.text()).match(/^(closed:|fingers \d).*/gm)?.join("\n"));
});
