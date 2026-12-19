// The Mojo terminal in a session, under solo where there is no desktop, on aretha's CPU path (no
// adapter): built in the session with libghostty-vt from the ghostty build; its shell's prompt drawn
// on the page; the page's keys reach the shell through solo, the window and the pty (a command's
// output in a file); a screen scrolled by output (its rows moved, not drawn again) shows what the
// same screen painted whole shows; a row selected with the pointer is copied (/dev/clip, then the
// browser's clipboard) and pasted back into a command; `exit` ends the shell, the terminal, then solo.
import assert from "node:assert/strict";
import { demoTest } from "../../browser.mjs";
import { browsers } from "../../browsers.mjs";
import { workbench } from "../../../test/browser.mjs";
import { buildManagers, fetchManagers, managerFixtures, managerPackages } from "../../cher/test/managers.mjs";

const whitney = ["__init__", "draw", "text", "window"];
const terminal = ["ghostty.mojo", "keys.mojo", "mouse.mojo", "paint.mojo", "terminal.mojo", "terminal.c"];
const fixtures = {
  ...managerFixtures,
  ...Object.fromEntries(whitney.map(name => [`whitney-${name}.mojo`, `demos/whitney/whitney/${name}.mojo`])),
  "glyphs.c": "demos/whitney/glyphs.c",
  ...Object.fromEntries(terminal.map(name => [name, `demos/mojo-terminal/${name}`])),
};
const { default: catalog } = await import("../../../dist/dolly-images.json", { with: { type: "json" } });
const ghostty = catalog.images.find(definition => definition.image === "ghostty-build");
const pin = `/${ghostty.dollyfile} ${ghostty.sha256}`;
// libghostty-vt and its headers, as cyndi takes them.
const rows = [`COPY ${pin} /usr/lib/libghostty-vt.a /usr/lib/ghostty/libghostty-vt.a`, `COPY ${pin} /usr/include/ghostty /usr/lib/ghostty/ghostty`];
const build = "cd /tmp/ws && cc -O2 -c -I . glyphs.c -o glyphs.o && cc -O2 -c -I /usr/lib/ghostty terminal.c -o terminal.o && " +
  "mojo build -I aretha -I tina -I whitney -I . terminal.mojo -Xlinker glyphs.o -Xlinker terminal.o -Xlinker tina/tina.o " +
  "-Xlinker -L/usr/lib/ghostty -Xlinker -lghostty-vt -o terminal; status=$?; cd /workspace; test $status = 0";
// The terminal's text, the kernel's terminal's colour.
const ink = [0xe8, 0xe3, 0xd7];
// Firefox's clipboard testing pref lets the page read a paste without a prompt.
const launch = { chromium: [], firefox: { "dom.events.testing.asyncClipboard": true } };
const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));

for (const browser of browsers) await demoTest("mojo terminal", { image: "system", server: { fixtures }, browser, launch: launch[browser],
  timeout: 600_000 }, async ({ server, open }) => {
  const { page, submit, text } = await open({ ...await workbench(["aretha", "gpu", "clipboard"], [...managerPackages, "whitney-fonts"], { rows }),
    policy: { rules: [{ origin: server.origin, pathPrefix: "/fixture/", methods: ["GET"] }] } });
  const get = (name, path) => `curl -fsS ${server.origin}/fixture/${name} -o ${path}`;
  assert.equal(await submit(`${fetchManagers(server.origin)} && mkdir -p /tmp/ws/whitney/whitney && ` +
    [...whitney.map(name => get(`whitney-${name}.mojo`, `/tmp/ws/whitney/whitney/${name}.mojo`)), get("glyphs.c", "/tmp/ws/glyphs.c"),
      ...terminal.map(name => get(name, `/tmp/ws/${name}`))].join(" && ")), 0, await text());
  assert.equal(await submit(`${buildManagers(["solo"])} && ${build}`), 0, await text());
  const ended = submit("export DOLLY_WINDOWS=/dev/win; /tmp/ws/solo & solo=$!; /tmp/ws/terminal; status=$?; kill $solo; wait $solo; test $status = 0");
  ended.catch(() => {});
  await page.waitForFunction(() => __dolly.transport.graphicsActive() && Number(document.documentElement.dataset.frameSequence) > 2,
    undefined, { timeout: 120_000, polling: 100 });
  // The prompt, drawn: pixels of the text's colour in the frame's top rows.
  const drawn = async () => {
    const bounds = await page.evaluate(() => { const { left, top, width } = document.querySelector("#display").getBoundingClientRect(); return { left, top, width }; });
    const png = (await page.screenshot({ clip: { x: bounds.left, y: bounds.top, width: Math.min(bounds.width, 400), height: 60 } })).toString("base64");
    return page.evaluate(async ([png, colour]) => {
      const image = new Image();
      image.src = `data:image/png;base64,${png}`;
      await image.decode();
      const context = Object.assign(document.createElement("canvas"), { width: image.width, height: image.height }).getContext("2d");
      context.drawImage(image, 0, 0);
      const { data } = context.getImageData(0, 0, image.width, image.height);
      let count = 0;
      for (let at = 0; at < data.length; at += 4) if (colour.every((value, channel) => Math.abs(data[at + channel] - value) < 24)) count++;
      return count;
    }, [png, ink]);
  };
  for (const deadline = Date.now() + 60_000; await drawn() < 20;) {
    assert.ok(Date.now() < deadline, "the prompt was never drawn");
    await new Promise(resolve => setTimeout(resolve, 250));
  }
  await page.keyboard.type("echo $((6 * 7)) > /tmp/ws/answer");
  await page.keyboard.press("Enter");
  // Output that scrolls the screen many times, then the same screen painted whole: the font a pixel
  // larger and back.
  await page.keyboard.type("ls -R /usr | head -300");
  await page.keyboard.press("Enter");
  await sleep(3000);
  const screen = async () => {
    const { left, top, width, height } = await page.evaluate(() => document.querySelector("#display").getBoundingClientRect().toJSON());
    return (await page.screenshot({ clip: { x: left, y: top, width, height } })).toString("base64");
  };
  const scrolled = await screen();
  await page.keyboard.press("Control+Equal");
  await sleep(1500);
  assert.ok(scrolled !== await screen(), "the font's size did not change");
  await page.keyboard.press("Control+Minus");
  await sleep(1500);
  assert.ok(scrolled === await screen(), "the scrolled screen differs from the same screen painted whole");
  // A program mid-update (synchronized output, mode 2026) is never shown half drawn: a red block, then 0.4 s
  // later a blue one, in one hold; no screenshot shows the red without the blue. (Under load a screenshot can
  // come after the hold, which passes: the check can miss, never falsely fail.) A hold the program never
  // ends is let go after a second, as Ghostty's: the green block shows while the program still holds.
  // The pixels of each colour in the screen's top rows, from one screenshot.
  const pixels = async (...colours) => {
    const bounds = await page.evaluate(() => { const { left, top, width } = document.querySelector("#display").getBoundingClientRect(); return { left, top, width }; });
    const png = (await page.screenshot({ clip: { x: bounds.left, y: bounds.top, width: Math.min(bounds.width, 400), height: 60 } })).toString("base64");
    return page.evaluate(async ([png, colours]) => {
      const image = new Image();
      image.src = `data:image/png;base64,${png}`;
      await image.decode();
      const context = Object.assign(document.createElement("canvas"), { width: image.width, height: image.height }).getContext("2d");
      context.drawImage(image, 0, 0);
      const { data } = context.getImageData(0, 0, image.width, image.height);
      return colours.map(colour => {
        let count = 0;
        for (let at = 0; at < data.length; at += 4) if (colour.every((value, channel) => Math.abs(data[at + channel] - value) < 24)) count++;
        return count;
      });
    }, [png, colours]);
  };
  const [red, blue, green] = [[220, 0, 0], [0, 0, 220], [0, 200, 0]];
  await page.keyboard.type("printf '\\033[H\\033[2J\\033[?2026h\\033[48;2;220;0;0m        \\033[0m'; sleep 0.4; " +
    "printf '\\033[48;2;0;0;220m        \\033[0m\\033[?2026l\\n'");
  await page.keyboard.press("Enter");
  for (const until = Date.now() + 2000; Date.now() < until;) {
    const [reds, blues] = await pixels(red, blue);
    assert.ok(reds < 20 || blues > 20, "a held update was shown half drawn");
  }
  const [reds, blues] = await pixels(red, blue);
  assert.ok(reds > 20 && blues > 20, "the held update was not shown when its hold ended");
  await page.keyboard.type("printf '\\033[H\\033[2J\\033[?2026h\\033[48;2;0;200;0m        \\033[0m'; sleep 6; printf '\\033[?2026l'");
  await page.keyboard.press("Enter");
  for (const deadline = Date.now() + 3000; (await pixels(green))[0] < 20;) {
    assert.ok(Date.now() < deadline, "a hold the program never ended was not let go");
  }
  await sleep(4000);
  // A cursor that only moves, no cell written (Neovim's past a space typed in its command line), is
  // shown where it went: the accent's pixels on the top row's right, none at its start.
  const accent = [0xf2, 0xd4, 0x5c];
  const cursorSides = async () => {
    const bounds = await page.evaluate(() => { const { left, top, width } = document.querySelector("#display").getBoundingClientRect(); return { left, top, width }; });
    const png = (await page.screenshot({ clip: { x: bounds.left, y: bounds.top, width: Math.min(bounds.width, 400), height: 30 } })).toString("base64");
    return page.evaluate(async ([png, colour]) => {
      const image = new Image();
      image.src = `data:image/png;base64,${png}`;
      await image.decode();
      const context = Object.assign(document.createElement("canvas"), { width: image.width, height: image.height }).getContext("2d");
      context.drawImage(image, 0, 0);
      const { data } = context.getImageData(0, 0, image.width, image.height);
      const sides = [0, 0];
      for (let at = 0; at < data.length; at += 4) {
        if (!colour.every((value, channel) => Math.abs(data[at + channel] - value) < 24)) continue;
        const x = at / 4 % image.width;
        if (x < 100) sides[0]++;
        else if (x >= 200) sides[1]++;
      }
      return sides;
    }, [png, accent]);
  };
  await page.keyboard.type("printf '\\033[H\\033[2J'; sleep 0.5; printf '\\033[30C'; sleep 3");
  await page.keyboard.press("Enter");
  await sleep(2000);
  const [leftOfRow, rightOfRow] = await cursorSides();
  assert.ok(rightOfRow > 20 && leftOfRow < 20, `the cursor moved alone is not where it went: ${leftOfRow} at the row's start, ${rightOfRow} at 30`);
  await sleep(2000);
  // A word alone on the top row, selected along it with the pointer: copied to /dev/clip, which the
  // page offers to the browser's clipboard; then pasted into a command with the paste chord.
  await page.keyboard.type("printf '\\033[H\\033[2J'; echo pasted-ok");
  await page.keyboard.press("Enter");
  await sleep(1000);
  const at = (x, y) => page.evaluate(([x, y]) => {
    const canvas = document.querySelector("#display"), bounds = canvas.getBoundingClientRect();
    const scale = Math.min(bounds.width / canvas.width, bounds.height / canvas.height);
    return [bounds.left + (bounds.width - canvas.width * scale) / 2 + x * scale, bounds.top + (bounds.height - canvas.height * scale) / 2 + y * scale];
  }, [x, y]);
  await page.evaluate(() => { delete document.documentElement.dataset.clipboardCopy; });
  const [left, top] = await at(2, 6), [right] = await at(600, 6);
  await page.mouse.move(left, top);
  await page.mouse.down();
  await page.mouse.move(right, top, { steps: 8 });
  await page.mouse.up();
  await page.waitForFunction(() => document.documentElement.dataset.clipboardCopy === "copied");
  await page.keyboard.type("echo ");
  await page.keyboard.press("Control+Shift+V");
  await sleep(1000);
  await page.keyboard.type(" > /tmp/ws/pasted");
  await page.keyboard.press("Enter");
  await page.keyboard.type("exit");
  await page.keyboard.press("Enter");
  assert.equal(await ended, 0, await text());
  assert.equal(await submit("grep -qx 42 /tmp/ws/answer"), 0, await text());
  assert.equal(await submit("grep -qx pasted-ok /tmp/ws/pasted"), 0, await text());
  console.log(`mojo terminal ${browser}: drawn, keys to the shell, scrolled as painted whole, a copy and a paste, ended with it`);
});
