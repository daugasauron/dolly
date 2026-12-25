// Text beyond a US keyboard's, typed at once into an X window whose program reads its keys a second late
// (late-keys.c): every character arrives as itself, and Enter after them. The first text has more
// different characters than the X server has spare keys; a window that answers no pings gets fewer.
// Usage: [DOLLY_BROWSER=firefox] node demos/x11/test/x11-text-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { demoTest, waitForDisplay } from "../../browser.mjs";
import { workbench } from "../../../test/browser.mjs";

const different = count => String.fromCodePoint(...Array.from({ length: count }, (_, index) => 0x4e00 + index));

for (const browser of browsers) await demoTest("text in an X window", { image: "system", browser, timeout: 300_000,
  server: { fixtures: { "late-keys.c": "demos/x11/test/late-keys.c" } } }, async ({ server, open }) => {
  const { page, run, start } = await open({ ...await workbench(["audio", "touch"], ["x11-libs", "xorg-server"]),
    policy: { rules: [{ origin: server.origin, pathPrefix: "/fixture/", methods: ["GET"] }] } });
  await run(`curl -fsS ${server.origin}/fixture/late-keys.c -o /tmp/late-keys.c && cc /tmp/late-keys.c -lX11 -lxcb -lXau -o /tmp/late-keys`);
  for (const [option, text] of [["", different(300)], ["silent", different(60)]]) {
    const typed = start("Xsdl :0 -screen 640x480 -nolock 2> /tmp/xsdl.log & server=$!; until test -e /tmp/.X11-unix/X0; do sleep 0.1; done; " +
      `DISPLAY=:0 /tmp/late-keys ${option} > /tmp/typed; status=$?; kill $server; wait $server; test $status = 0`);
    await waitForDisplay(page, () => displaySnapshot.getContext("2d").getImageData(100, 100, 1, 1).data[0] === 255);
    assert.equal(await page.evaluate(text => __dolly.input(text), text), true);
    await page.keyboard.press("Enter");
    await typed.done;
    assert.equal(typed.status, 0);
    await run(`printf '%s\\n' '${text}' | cmp - /tmp/typed`);
  }
});
