// The Sleepers on their own page, from the first picture to the morning, on a real adapter and the private X display DISPLAY names:
// player.gd says where one would go now, and here the keys are pressed for it, or a thumb pushes.
// About four minutes each. Usage: [SHOTS=DIRECTORY] node demos/sleepers/test/sleepers-browser.mjs [chromium|firefox|phone ...]
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { chromium, devices } from "playwright-core";
import { launchInstalledFirefox } from "../../../test/browser.mjs";
import { delay, gpuWindow } from "../../browser.mjs";

if (!process.env.DISPLAY) { console.log("Sleepers: skipped, it needs WebGPU on a display"); process.exit(77); }
process.env.DOLLY_PORT ??= "0";
const { server } = await import("../serve.mjs");

// A way as the keys that are held for it.
function keys(page) {
  let held = new Set();
  return {
    async go(angle, far) {
      const shares = { w: Math.cos(angle), s: -Math.cos(angle), a: Math.sin(angle), d: -Math.sin(angle) };
      const wanted = new Set(far ? Object.keys(shares).filter(key => shares[key] > 0.38) : []);
      for (const key of held) if (!wanted.has(key)) await page.keyboard.up(key);
      for (const key of wanted) if (!held.has(key)) await page.keyboard.down(key);
      held = wanted;
    },
    hop: () => page.keyboard.press(" ", { delay: 60 }),
  };
}

// The same as a thumb on the left of an emulated phone, and a tap on the right.
async function thumb(page, { width, height }) {
  const session = await page.context().newCDPSession(page), rests = { x: 0.27 * width, y: 0.8 * height }, reach = 0.13 * width;
  const touch = (type, ...touchPoints) => session.send("Input.dispatchTouchEvent", { type, touchPoints });
  let down = false;
  const lift = async () => { if (down) await touch("touchEnd"); down = false; };
  return {
    async go(angle, far) {
      if (!far) return lift();
      if (!down) await touch("touchStart", rests);
      down = true;
      await touch("touchMove", { x: rests.x - Math.sin(angle) * reach, y: rests.y - Math.cos(angle) * reach });
    },
    async hop() { await lift(), await delay(30), await touch("touchStart", { x: 0.8 * width, y: 0.7 * height }), await delay(60), await touch("touchEnd"); },
  };
}

const read = path => readFileSync(new URL(path, import.meta.url), "utf8");
for (const name of process.argv.length > 2 ? process.argv.slice(2) : ["chromium", "firefox", "phone"]) {
  const phone = name === "phone", size = phone ? { width: 390, height: 844 } : { width: 1280, height: 800 };
  const browser = await (name === "firefox" ? launchInstalledFirefox() : chromium.launch({ channel: "chrome", headless: false, args: ["--no-sandbox", ...gpuWindow] }));
  try {
    const page = await (await browser.newContext({ ...phone && devices["Pixel 7"], viewport: size })).newPage();
    // The player's script beside the untouched game: Godot reads override.cfg after project.godot.
    const place = "/usr/share/sleepers/game", files = '"/tmp/words": ""', main = read("../public/main.mjs");
    assert.equal(main.split(files).length, 2);
    const added = { [`${place}/player.gd`]: read("player.gd"), [`${place}/override.cfg`]: `[autoload]\nPlayer="*res://player.gd"\n`, "/tmp/way": "" };
    await page.route("**/play/main.mjs", route => route.fulfill({ contentType: "text/javascript", headers: { "cross-origin-embedder-policy": "require-corp", "cross-origin-resource-policy": "same-origin" },
      body: main.replace(files, `${files}, ...${JSON.stringify(added)}`) }));
    await page.goto(`${server.origin}/play/`);
    await page.waitForFunction(() => document.body.classList.contains("there"), null, { timeout: 120_000 });
    let words = "", way = "0 0 0";
    await page.exposeFunction("heard", text => { words += text; });
    await page.exposeFunction("told", text => { way = text.trimEnd().split("\n").at(-1) || way; });
    await page.evaluate(() => {
      const follow = async (command, hand) => {
        const { output } = await __dolly.openConsole({ pipes: true, argv: ["/bin/slop", "-c", command] });
        for await (const part of output.pipeThrough(new TextDecoderStream())) await hand(part);
      };
      void follow("tail -n 999 -f /tmp/words", heard);
      void follow("while true; do cat /tmp/way; sleep 0.05; done", told);
    });
    const hands = phone ? await thumb(page, size) : keys(page);
    await hands.hop();
    const steps = ["wakes", "rides", "lights", "flies", "lighthouse", "morning", "lands"], end = Date.now() + 400_000;
    let hops = 0;
    while (steps.length) {
      assert(Date.now() < end, `${steps[0]} did not come:\n${words.slice(-2000)}`);
      if (words.includes(`PLAYED ${steps[0]},`)) {
        if (process.env.SHOTS) await page.screenshot({ path: `${process.env.SHOTS}/${name}-${steps[0]}.png` });
        steps.shift();
      }
      const [angle, far, hopped] = way.split(" ").map(Number);
      await hands.go(angle, far > 0.8);
      if (hopped > hops) { hops = hopped; await hands.hop(); }
      await delay(50);
    }
    const middles = [...words.matchAll(/^FRAMES .* middle ([\d.]+) ms/gm)].map(([, middle]) => middle);
    console.log(`Sleepers: ${name} passed, ${words.match(/PLAYED lands, .*/)[0]}; ms a frame, the middle of every 5 s: ${middles.join(" ")}`);
  } finally {
    await browser.close();
  }
}
await server.close();
process.exit(0);
