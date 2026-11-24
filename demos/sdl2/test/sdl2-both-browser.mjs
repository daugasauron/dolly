// One build of an SDL program over the sdl2-x11 package draws on Dolly's
// display when no X server is named, and is a window of the X server DISPLAY
// names. Usage: node demos/sdl2/test/sdl2-both-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { demoTest, framePoint, installProbe, waitForDisplay } from "../../browser.mjs";

const libraries = "-L/usr/lib/sdl2-x11 -lSDL2 -lXcursor -lXrandr -lXi -lXfixes -lXrender -lXext -lX11 -lxcb -lXau -ldolly-sockets -lm";
// The program's four quarters at the display's top left, in a display of this size.
const quarters = ([width, height]) => {
  const canvas = document.querySelector("canvas");
  if (canvas.width !== width || canvas.height !== height) return false;
  const context = displaySnapshot.getContext("2d");
  return JSON.stringify([[80, 60], [240, 60], [80, 180], [240, 180]].map(([x, y]) => [...context.getImageData(x, y, 1, 1).data]))
    === "[[255,0,0,255],[0,255,0,255],[0,0,255,255],[255,255,255,255]]";
};

for (const browser of browsers) await demoTest("sdl2 both", { browser, image: "sdl2-x11", timeout: 600_000,
  server: { fixtures: { "sdl2-both.c": "demos/sdl2/test/fixtures/sdl2-both.c" } } }, async ({ server, open }) => {
  const { page, run, start } = await open({ ...await installProbe("curl", "sdl2-x11", "xorg-server"),
    policy: { rules: [{ origin: server.origin, pathPrefix: "/fixture/", methods: ["GET"] }] } });
  await run(`cd /tmp && curl -fsS ${server.origin}/fixture/sdl2-both.c -o both.c && cc -O1 -I/usr/include/sdl2-x11/SDL2 both.c -o both ${libraries}`);

  let both = start("/tmp/both /tmp/alone");
  await waitForDisplay(page, quarters, [320, 240]);
  await page.keyboard.press("Escape");
  assert.equal(await both.done, 0);
  await run("test \"$(cat /tmp/alone)\" = dolly");

  both = start("Xsdl :0 -screen 640x480 -nolock -dumbSched -s 0 & server=$!; until test -e /tmp/.X11-unix/X0; do sleep 0.1; done; " +
    "DISPLAY=:0 /tmp/both /tmp/window; status=$?; kill $server; wait $server; test $status = 0");
  await waitForDisplay(page, quarters, [640, 480]);
  // Without a window manager a key is the window's the pointer is in.
  await page.mouse.move(...await framePoint(page, 80, 60));
  await page.keyboard.press("Escape");
  assert.equal(await both.done, 0);
  await run("test \"$(cat /tmp/window)\" = x11");
});
