// Text beyond a US keyboard's, typed at once into an X window whose program reads its keys a second late
// (late-keys.c): every character arrives as itself, and Ctrl+S, a letter and Enter after them. The text
// has more different characters than the X server has spare keys, but for a window that answers no pings.
// A program that hangs gets the rest of its text once it goes on; one that lost the keyboard meanwhile
// gives the next window none of it.
// Usage: [DOLLY_BROWSER=firefox] node demos/x11/test/x11-text-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { demoTest, framePoint, waitForDisplay } from "../../browser.mjs";
import { shell } from "../../landing/test/landing.mjs";
import { workbench } from "../../../test/browser.mjs";

const different = count => String.fromCodePoint(...Array.from({ length: count }, (_, index) => 0x4e00 + index));

for (const browser of browsers) await demoTest("text in an X window", { image: "system", browser, timeout: 300_000,
  server: { fixtures: { "late-keys.c": "demos/x11/test/late-keys.c" } } }, async ({ server, open }) => {
  const { page, run, start } = await open({ ...await workbench(["audio", "touch", "console"], ["x11-libs", "xorg-server"]),
    policy: { rules: [{ origin: server.origin, pathPrefix: "/fixture/", methods: ["GET"] }] } });
  await run(`curl -fsS ${server.origin}/fixture/late-keys.c -o /tmp/late-keys.c && cc /tmp/late-keys.c -lX11 -lxcb -lXau -o /tmp/late-keys`);
  const onServer = programs => {
    const command = start("rm -f /tmp/go /tmp/hung; Xsdl :0 -screen 640x480 -nolock 2> /tmp/xsdl.log & server=$!; until test -e /tmp/.X11-unix/X0; do sleep 0.1; done; " +
      `export DISPLAY=:0; ${programs}; kill $server; wait $server; true`);
    return { ended: async () => { await command.done; assert.equal(command.status, 0); } };
  };
  const shows = (x, colour) => waitForDisplay(page, ([x, colour]) =>
    displaySnapshot.getContext("2d").getImageData(x, 100, 1, 1).data.slice(0, 3).join() === colour, [x, colour]);
  const white = "255,255,255", green = "0,255,0";
  const input = async text => assert.equal(await page.evaluate(text => __dolly.input(text), text), true);

  for (const [kind, text] of [["", different(300)], ["silent", different(60)], ["hung", different(300)]]) {
    const session = onServer(`/tmp/late-keys 0 ${kind} > /tmp/typed`);
    await shows(100, white);
    await input(text);
    await page.keyboard.press("Control+KeyS");
    await page.keyboard.press("KeyX");
    await page.keyboard.press("Enter");
    if (kind === "hung") await shell(page, "until test -e /tmp/hung; do sleep 0.1; done; sleep 2; touch /tmp/go");
    await session.ended();
    await run(`printf '%s\\n' '${text}^sx' | cmp - /tmp/typed`);
  }

  const session = onServer("/tmp/late-keys 300 > /tmp/second & second=$!; sleep 4; /tmp/late-keys 0 hung > /tmp/first & first=$!; wait $second; touch /tmp/go; wait $first");
  await shows(400, white);
  await shows(100, white);
  await input(different(300));
  await page.keyboard.press("KeyX");
  await page.mouse.click(...await framePoint(page, 400, 100));
  await shows(400, green);
  await input("é日");
  await page.keyboard.press("Enter");
  await shows(400, "0,0,0");
  await page.mouse.click(...await framePoint(page, 100, 100));
  await shows(100, green);
  await input("é");
  await page.keyboard.press("Enter");
  await session.ended();
  await run("printf '%s\\n' 'é日' | cmp - /tmp/second");
  // The first window's presses until the keys ran out, but those whose keys the second's text took, and
  // what was typed once it had the keyboard again.
  const { output } = await shell(page, "cat /tmp/first"), first = [...output.trim()];
  assert.ok(first.length > 60 && first.length < 250, `${first.length} characters: ${output}`);
  assert.equal(first.slice(3, -1).join(""), [...different(first.length - 1)].slice(3).join(""));
  assert.equal(first.at(-1), "é");
  console.log(`text in an X window: ${first.length - 1} spare keys`);
});
