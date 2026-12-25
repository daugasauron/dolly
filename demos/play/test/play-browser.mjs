// play in a session, under solo: a clip of three colours, two seconds each with a tone, made there by
// FFmpeg. The first colour is shown and by itself gives way to the second; 7 goes to the third and 0 back;
// a pause holds the first; q ends the program.
// Usage: [DOLLY_BROWSER=firefox] node demos/play/test/play-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest } from "../../browser.mjs";
import { pixels, until, windowSession } from "../../cher/test/windows.mjs";

const red = [200, 40, 40], green = [40, 200, 40], blue = [40, 40, 200];
const source = "color=0xC82828:s=320x240:r=25:d=2[a];color=0x28C828:s=320x240:r=25:d=2[b];color=0x2828C8:s=320x240:r=25:d=2[c];[a][b][c]concat=n=3";

for (const browser of browsers) await demoTest("play", { image: "system", browser, timeout: 300_000 }, async ({ server, open }) => {
  const { page, submit, text } = await open(await windowSession(server, ["max", "whitney-fonts", "ffmpeg", "play"], ["audio"]));
  assert.equal(await submit(`ffmpeg -v error -f lavfi -i '${source}' -f lavfi -i sine=duration=6 -g 5 -c:v mpeg4 -q:v 2 -c:a flac /tmp/clip.mkv`), 0, await text());
  const ended = submit("export DOLLY_WINDOWS=/dev/win; solo & solo=$!; play /tmp/clip.mkv; s=$?; kill $solo; wait $solo; test $s = 0");
  ended.catch(() => {});
  const shown = colour => async () => (await pixels(page, [colour]))[0] > 20_000;
  await until("the first colour", shown(red), 60_000);
  await until("the second, in its time", shown(green));
  await page.keyboard.press("7");
  await until("the third, by a key", shown(blue));
  await page.keyboard.press("0");
  await until("the first again", shown(red));
  await page.keyboard.press("Space");
  await delay(3000);
  assert.ok(await shown(red)(), "a pause holds the picture");
  await page.keyboard.press("q");
  assert.equal(await ended, 0, await text());
});
