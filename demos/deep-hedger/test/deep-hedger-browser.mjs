// The deep hedger on gpu@0 with a real adapter: it starts, learns from the made-up chain until its own bids and asks
// lie near the quotes, meets them again once they are pulled up, says which quotes no futures can meet, and shows an option's hedge at a click. Its image holds no other chain.
// Usage: DISPLAY=:N node demos/deep-hedger/test/deep-hedger-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest, shellPrompt } from "../../browser.mjs";

for (const browser of browsers) await demoTest("deep-hedger", { image: "deep-hedger", webgpu: "window", browser, timeout: 900_000,
  launch: { chromium: [], firefox: { "dom.webgpu.allow-present-without-readback": false } }[browser] }, async ({ open }) => {
  const { page, prompt, run, start, text } = await open({ prompt: null, viewport: { width: 1600, height: 900 } });
  // The share of a box of the page near a colour, from a screenshot: the window is the card's, not a frame in Wasm.
  const share = async (clip, colour) => page.evaluate(async ([png, colour]) => {
    const image = await createImageBitmap(new Blob([Uint8Array.from(atob(png), byte => byte.charCodeAt(0))]));
    const context = new OffscreenCanvas(image.width, image.height).getContext("2d");
    context.drawImage(image, 0, 0);
    const { data } = context.getImageData(0, 0, image.width, image.height);
    let near = 0;
    for (let at = 0; at < data.length; at += 4) if (colour.every((value, channel) => Math.abs(data[at + channel] - value) < 24)) near++;
    return near * 4 / data.length;
  }, [(await page.screenshot({ clip })).toString("base64"), colour]);
  await page.waitForFunction(() => __dolly.transport.graphicsActive());
  const quotes = { x: 80, y: 450, width: 1500, height: 305 };
  const until = async (what, reached) => {
    for (const end = Date.now() + 240_000; !await reached(); await delay(1000)) assert(Date.now() < end, `never seen: ${what}`);
  };
  const drawn = async () => await share(quotes, [84, 168, 255]) > 0.002;
  await until("the model's bids are drawn", drawn);
  // Once more by hand, and the shell ends it: once the call is chosen, it waits until the pull has made the futures' usual
  // move grow, for as many steps as that takes. The terminal cannot be read meanwhile.
  await page.keyboard.press("q");
  await prompt(shellPrompt);
  const again = start("clear; rm /tmp/hedger/state; export DOLLY_WINDOWS=/dev/win; solo & manager=$!; hedger & shown=$!; " +
    "until grep -qs '^chosen [0-9]' /tmp/hedger/state; do sleep 1; done; cp /tmp/hedger/state /tmp/chosen; " +
    "until awk '{ now = FILENAME != \"/tmp/chosen\"; said[now, $1] = $2 } END { exit !(said[1, \"step\"] >= 20 && said[1, \"moved\"] == 1 && said[1, \"against\"] >= 0 && " +
    "said[1, \"usual\"] > 8.8 && said[1, \"usual\"] > said[0, \"usual\"]) }' /tmp/chosen /tmp/hedger/state; do sleep 1; done; " +
    "cp /tmp/hedger/state /tmp/grown; kill $shown $manager; wait $shown $manager; true");
  await page.waitForFunction(() => __dolly.transport.graphicsActive());
  await until("the model's bids are drawn again", drawn);
  const met = async () => await share(quotes, [255, 70, 120]) < 0.006;  // Red is how far its bids and asks miss.
  await until("the quotes met", met);
  const pull = async by => {  // The puts of 21 days, up.
    await page.mouse.move(1040, 690);
    await page.mouse.down();
    await page.mouse.move(1040, 690 - by, { steps: 20 });
    await page.mouse.up();
  };
  await pull(12);
  const from = Date.now();
  await until("the pulled quotes missed", async () => !await met());
  await until("the pulled quotes met", met);
  console.log(`deep-hedger: the pulled quotes met ${Math.round((Date.now() - from) / 1000)} s after the pull`);
  await pull(70);  // Dearer than those of 30 days: no futures can meet both, and the page says so.
  await page.mouse.click(1254, 500);  // A call of 30 days.
  await until("the futures' usual move grown by the pull", async () => again.status !== null);
  assert.equal(again.status, 0, await text());
  await run("cat /tmp/chosen /tmp/grown");
  console.log(await text());
  await run("ls /usr/share/hedger");
  assert.deepEqual((await text()).match(/\S+\.chain/g), ["MADE-UP.chain"]);
});
