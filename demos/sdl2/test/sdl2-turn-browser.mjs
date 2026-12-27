// A finger or a mouse button that goes down as a program's frame changes its size is where it was on the screen, whether the program draws
// through SDL's window surface or on gpu@0: once the page shows the new frame, and while the page is too busy to have seen
// it (its one thread held from before the change, or from before the program's first frame). A program that has a new size and has not drawn at it yet still reads the
// finger wrong ("late"), which this prints and does not check.
// On a real graphics card and a window: Chrome's software adapter loses its device between these programs, headless
// Firefox has none. Usage: [DOLLY_BROWSER=firefox] node demos/sdl2/test/sdl2-turn-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { demoTest } from "../../browser.mjs";
import { phoneContext, workbench } from "../../../test/browser.mjs";

// One finger at two fifths of the frame's width and a quarter of its height, which starts the change, and a second there:
// "shown" once the page shows the new frame, else after MILLISECONDS, in which a "busy" page runs nothing else.
const twoFingers = async ([pointerType, mode, when, milliseconds]) => {
  const canvas = document.querySelector("#display"), shown = () => __dolly.gpu?.active ? __dolly.gpu : canvas;
  const until = async check => { while (!check()) await new Promise(resolve => setTimeout(resolve, 20)); };
  // The browser captures no pointer that it does not know, as a made event's.
  canvas.setPointerCapture = () => {};
  const finger = pointerId => {
    const box = canvas.getBoundingClientRect(), { width, height } = shown(), scale = Math.min(box.width / width, box.height / height);
    const at = { pointerId, pointerType, isPrimary: true, button: 0, bubbles: true, cancelable: true,
      clientX: box.left + box.width / 2 - width * scale * .1, clientY: box.top + box.height / 2 - height * scale * .25 };
    canvas.dispatchEvent(new PointerEvent("pointerdown", { ...at, buttons: 1, pressure: .5 }));
    canvas.dispatchEvent(new PointerEvent("pointerup", { ...at, buttons: 0, pressure: 0 }));
    return width;
  };
  await until(() => __dolly.touchTransport.lease() &&
    (mode === "open" || Boolean(__dolly.gpu?.active) === (mode === "gpu") && shown().width === 320));
  finger(40);
  const start = performance.now();
  if (when === "shown") await until(() => shown().width === 640);
  else if (when === "busy") while (performance.now() - start < milliseconds);
  else await new Promise(resolve => setTimeout(resolve, milliseconds));
  return finger(41);
};

for (const browser of browsers) await demoTest("sdl2 turn", { browser, image: "system", webgpu: "window", timeout: 300_000,
  server: { fixtures: { "sdl2-turn.c": "demos/sdl2/test/fixtures/sdl2-turn.c" } } }, async ({ server, open }) => {
  const { page, submit, text } = await open({ ...await workbench(["audio", "gpu", "touch"], ["sdl2", "libdolly-gpu"]), device: phoneContext(browser),
    policy: { rules: [{ origin: server.origin, pathPrefix: "/fixture/", methods: ["GET"] }] } });
  assert.equal(await submit(`curl -fsS ${server.origin}/fixture/sdl2-turn.c -o /tmp/turn.c && ` +
    "cc -I/usr/include/SDL2 /tmp/turn.c -o /tmp/turn -lSDL2 -ldolly-gpu"), 0, await text());
  const rows = [["surface", "shown"], ["surface", "busy", 3000], ["gpu", "shown"], ["gpu", "busy", 3000], ["open", "busy", 3000], ["late", "free", 1000]];
  for (const [pointer, mode, when, milliseconds] of ["touch", "mouse"].flatMap(pointer => rows.map(row => [pointer, ...row]))) {
    // The terminal's own frame again, not the one the program before left.
    await page.waitForFunction(() => !__dolly.gpu?.active && document.querySelector("#display").width !== 640);
    const ended = submit(`/tmp/turn ${mode}`);
    const early = ended.then(async status => { throw new Error(`${mode} ended with ${status} before its second finger:\n${await text()}`); });
    early.catch(() => {});
    const width = await Promise.race([page.evaluate(twoFingers, [pointer, mode, when, milliseconds]), early]);
    assert.equal(await ended, 0, await text());
    const read = (await text()).match(/down at [^\n]*/g).at(-1);
    console.log(`${pointer} ${mode}, the page ${when}, its frame ${width} wide: ${read}`);
    // The finger that opens it lands on the terminal's frame, whose size its window never had.
    if (mode === "open") assert.ok(read.endsWith(", then 0.400,0.250 of 640"), read);
    else if (mode !== "late") assert.equal(read, "down at 0.400,0.250 of 320, then 0.400,0.250 of 640");
  }
});
