// [DOLLY_BROWSER=firefox] node demos/babel/test/furor-browser.mjs [wall|ball|post|piano|storeys]: on this machine's GPU, in a window on DISPLAY: the first blow finds the screen, a bell brings a piano, and it all goes back.
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest, shellPrompt } from "../../browser.mjs";
import { patient } from "./patient.mjs";

const [browser] = browsers, part = process.argv[2], plays = name => !part || part === name;
const launch = browser === "firefox" ? { "dom.webgpu.allow-present-without-readback": false } : undefined;
await demoTest("furor", { image: "furor", webgpu: "window", browser, launch, timeout: 600_000 }, async ({ open }) => {
  const session = await open({ prompt: null, viewport: { width: 1280, height: 720 } }), { page } = session, { run, shows } = patient(session);
  await delay(8000), await page.keyboard.press("q"), await shows(shellPrompt);
  const play = async (how, flags = "") => {
    // Read from a file: the terminal gives only what still stands on its screen.
    const played = run(`clear; furor ${flags} 2>/tmp/told; grep -e 'ended with' -e 'met nothing' /tmp/told; tail -n 12 /tmp/told`);
    await delay(5000), await how(), await page.keyboard.press("q"), await played;
    const line = await shows(/(\d+) blows, (\d+) cells, (\d+) bodies/), [, blows, cells, bodies] = line.map(Number);
    const storeys = Number((await shows(/(\d+) storeys down/))[1]);
    return { blows, cells, bodies, storeys, told: line.input.replace(/\n/g, "") };
  };
  // The programs run from the package itself, and their picture stands on the wall: amber and yellow dots, and other ones a second later.
  // Why 20,000: in four pictures from the seat a lit wall gave 39,300 to 56,200 dots and all else in view at most 152; without the wall in view it was 16 and 39.
  const dots = async () => page.evaluate(async png => {
    const image = await createImageBitmap(new Blob([Uint8Array.from(atob(png), c => c.charCodeAt(0))])), { width, height } = image, half = height >> 1;
    const pen = new OffscreenCanvas(width, half).getContext("2d"); pen.drawImage(image, 0, 0);
    const { data } = pen.getImageData(0, 0, width, half); const lit = [];
    for (let i = 0; i < data.length; i += 4) if (data[i] > 90 && data[i] > 1.1 * data[i + 1] && data[i] > 4 * data[i + 2]) lit.push([i, data[i + 1]]);
    return lit;
  }, (await page.screenshot()).toString("base64"));
  const typed = async line => { await page.keyboard.type(line), await page.keyboard.press("Enter"), await delay(3000); };
  if (plays("wall")) {
    const seen = [], runs = await play(async () => { await delay(3000), seen.push(await dots()), await delay(1000), seen.push(await dots()); }, "-v");
    for (const name of ["flight", "amber"]) assert.match(runs.told, new RegExp(`machines: ${name}, process [1-9]\\d*, in [\\d.]+ MB, out [1-9]`), `${name} runs and writes`);
    const later = new Map(seen[1]), other = seen[0].filter(([at, green]) => Math.abs((later.get(at) ?? 0) - green) > 40).length;
    assert(seen[0].length > 20_000, `${seen[0].length} lit dots on the wall`), assert(other > 2_000, `${other} of them another colour a second later`);
  }
  const strike = async () => (await page.mouse.click(640, 360), await delay(1500)), rest = (await play(() => delay(1000))).cells;
  if (plays("wall")) {
    const first = await play(async () => { await page.keyboard.press("1"), await delay(900), await strike(); }, "-v");
    assert.doesNotMatch(first.told, /met nothing/, "he steps up to the screen and hits it"), assert(first.cells > rest, `${first.cells} cells after the first blow`);
  }
  if (plays("ball")) {
    // The first press brings the ball in through the wall he looks at; held on it, a second one opens more.
    const once = await play(async () => { await page.mouse.click(640, 360), await delay(4000); });
    assert(once.cells > rest + 300, `${once.cells} cells after the ball came, ${rest} at first`);
    const twice = await play(async () => { await page.mouse.click(640, 360), await delay(4000), await page.mouse.move(400, 360, { steps: 10 }), await page.mouse.down(), await delay(1500), await page.mouse.up(), await delay(1500), await page.keyboard.press("r"), await delay(9000); });
    assert.equal(twice.cells, rest, "the walls stand again");
  }
  if (plays("post")) {
    // Held on the post in the wall at his right, the ball strikes it till it gives, and the slab over it comes down.
    const at_post = async (x = 1040) => { await page.mouse.click(640, 360), await delay(4000), await page.mouse.move(x, 360, { steps: 16 }), await delay(300), await page.mouse.down(), await delay(6000), await page.mouse.up(), await delay(2500); };
    const gone = async () => Number((await shows(/(\d+) posts gone/))[1]);
    const fell = await play(() => at_post()); assert.equal(await gone(), 1, "the post gives way"), assert(fell.cells > rest + 1000, `${fell.cells} cells after the slab came down, ${rest} at first`);
    await play(() => at_post(384)); assert((await gone()) >= 1, "the post in the corner beside the window gives way");
    const stands = await play(async () => { await at_post(), await page.keyboard.press("r"), await delay(12_000); });
    assert.equal(await gone(), 0, "the post stands again"), assert.equal(stands.cells, rest, "slab and walls are whole");
  }
  if (plays("piano")) {
    const rung = await play(async () => { await page.keyboard.press("7"), await delay(900), await strike(), await delay(3500); });
    assert.equal(rung.blows > 0, true), assert(rung.cells > rest + 200, `${rung.cells} cells, ${rest} at first`);
    const back = await play(async () => { await page.keyboard.press("7"), await delay(900), await strike(), await delay(1500), await page.keyboard.press("r"), await delay(9000); });
    assert.equal(back.blows, 0), assert.equal(back.cells, rest, "the room is put back");
    console.log(`furor: ${rung.cells} cells in ${rung.bodies} bodies after a piano; put back, ${back.cells}`);
    // A program killed at the desk bursts its machine; after a piano all is put back, and both programs run again and the wall moves.
    // Until then the wall shows its last picture, and the film running backwards moves things before it: so it has to move five times in a row.
    const moves = async () => { const seen = await dots(), later = new Map((await delay(500), await dots())); return seen.length > 20_000 && seen.filter(([at, green]) => Math.abs((later.get(at) ?? 0) - green) > 40).length > 2_000; };
    const { told } = await play(async () => {
      await page.keyboard.press("4"), await delay(900), await page.mouse.click(640, 360), await delay(900), await page.keyboard.press("Enter"), await delay(1500), await typed("kill $(grep 'g amber' /proc/processes | cut -d ' ' -f 1)"), await page.keyboard.press("Tab"), await delay(900);
      await page.keyboard.press("7"), await delay(900), await strike(), await delay(3500), await page.keyboard.press("r");
      const from = Date.now(); for (let row = 0; row < 5; row = await moves() ? row + 1 : 0) assert(Date.now() - from < 60_000, "the wall stands still a minute after R");
      await delay(8000);
    }, "-v");
    const after = told.split("amber has ended with 143").at(-1); assert.notEqual(after, told, "amber is killed");
    for (const name of ["flight", "amber"]) assert.match(after, new RegExp(`machines: ${name}, process [1-9]\\d*, in [\\d.]+ MB, out [1-9]`), `${name} runs again after R`);
  }
  if (plays("storeys")) {
    // The third piano goes through the floor, and he who rang for it too; there it is whole again when it is put back.
    const down = async () => { await page.keyboard.press("7"), await delay(900); for (let i = 0; i < 5; i++) await strike(), await delay(4000); await delay(15_000); }; // Two more than it takes: one that comes too early is lost, one too many is only the lower office's first.
    const below = await play(down);
    assert.equal(below.storeys, 1, "one storey down"), assert(below.cells > rest + 200, `${below.cells} cells there`);
    const whole = await play(async () => { await down(), await page.keyboard.press("r"), await delay(15_000); });
    assert.deepEqual([whole.storeys, whole.blows], [1, 0]), assert.equal(whole.cells, rest, "the lower office is put back");
  }
  if (plays("wall")) {
    // The saw in the hand: the first press with the ball's remote would break the desk. There another program goes into a machine; one killed there bursts its machine, and the one that writes to it dies of its pipe.
    const { told } = await play(async () => {
      await page.keyboard.press("4"), await delay(900), await page.mouse.click(640, 360), await delay(900), await page.keyboard.press("Enter"), await delay(1500);
      await typed("echo cat > right"), await typed("kill $(grep 'g cat' /proc/processes | cut -d ' ' -f 1)"), await delay(3000), await page.keyboard.press("Tab"), await delay(900);
    }, "-v");
    assert.match(told, /cat has ended with 143/), assert.match(told, /flight has ended with 141/);
  }
});
