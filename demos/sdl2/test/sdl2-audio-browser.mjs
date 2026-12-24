// SDL's audio callback plays through audio@0: an SDL2 program's right-channel
// tone is heard on the right only, and a WAV SDL_mixer plays on the left on the
// left only. Firefox starts no sound on a machine without a sound server.
// Usage: [DOLLY_BROWSER=firefox] node demos/sdl2/test/sdl2-audio-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { demoTest, heardAudio, installProbe, meterAudio } from "../../browser.mjs";

for (const browser of browsers) await demoTest("sdl2 audio", { browser, image: "sdl2", timeout: 600_000,
  server: { fixtures: { "sdl2-tone.c": "demos/sdl2/test/fixtures/sdl2-tone.c",
    "sdl2-mixer-tone.c": "demos/sdl2/test/fixtures/sdl2-mixer-tone.c" } } }, async ({ server, open }) => {
  const probe = await installProbe("curl", "sdl2-mixer");
  const { page, run, text } = await open({ ...probe,
    policy: { rules: [{ origin: server.origin, pathPrefix: "/fixture/", methods: ["GET"] }] },
    setup: async page => { await probe.setup(page); await page.addInitScript(meterAudio); } });
  // Playback may wait for a user interaction; the page has one.
  await page.mouse.click(10, 10);
  await run(`curl -fsS ${server.origin}/fixture/sdl2-tone.c -o /tmp/tone.c && cc -O1 -I/usr/include/SDL2 /tmp/tone.c -o /tmp/tone -lSDL2 -lm`);
  await run("/tmp/tone > /tmp/tone.out");
  await run("grep -qx 'driver dolly' /tmp/tone.out");
  await page.waitForFunction(() => __dolly.audio.activeScopes === 0 && __dolly.audio.queuedFrames === 0);
  const heard = await heardAudio(page);
  // The tone's RMS is .35; each 1024-frame buffer the driver writes fills half of the
  // meter's 2048-sample window, so a buffer reads about half that.
  assert.ok(heard[0] < 1e-6 && heard[1] > .15, `Wrong stereo playback: ${heard}\n${await text()}`);
  // SDL_mixer's channel, through the same driver; its meters start afresh.
  await page.evaluate(() => { audioMeters.length = 0; });
  await run(`curl -fsS ${server.origin}/fixture/sdl2-mixer-tone.c -o /tmp/mixer.c && ` +
    "cc -O1 -I/usr/include/SDL2 /tmp/mixer.c -o /tmp/mixer -lSDL2_mixer -lSDL2 -lm && /tmp/mixer");
  await page.waitForFunction(() => __dolly.audio.activeScopes === 0 && __dolly.audio.queuedFrames === 0);
  const mixed = await heardAudio(page);
  assert.ok(mixed[0] > .15 && mixed[1] < 1e-6, `Wrong mixer playback: ${mixed}\n${await text()}`);
});
