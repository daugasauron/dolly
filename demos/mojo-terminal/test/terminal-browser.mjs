// The Mojo terminal in a session, under solo where there is no desktop, on aretha's CPU path (no
// adapter): built in the session with libghostty-vt from the ghostty build; its shell's prompt drawn
// on the page; the page's keys reach the shell through solo, the window and the pty (a command's
// output in a file); `exit` ends the shell, the terminal, then solo.
import assert from "node:assert/strict";
import { demoTest } from "../../browser.mjs";
import { browsers } from "../../browsers.mjs";
import { workbench } from "../../../test/browser.mjs";
import { buildManagers, fetchManagers, managerFixtures, managerPackages } from "../../windows/test/managers.mjs";

const whitney = ["__init__", "draw", "text", "window"];
const terminal = ["ghostty.mojo", "keys.mojo", "paint.mojo", "terminal.mojo", "terminal.c"];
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
  "mojo build -I aretha -I tina -I whitney -I . terminal.mojo -Xlinker glyphs.o -Xlinker terminal.o " +
  "-Xlinker -L/usr/lib/ghostty -Xlinker -lghostty-vt -o terminal; status=$?; cd /workspace; test $status = 0";
// The site's palette: the terminal's text.
const yellow = [0xf2, 0xd4, 0x5c];

for (const browser of browsers) await demoTest("mojo terminal", { image: "system", server: { fixtures }, browser, timeout: 600_000 },
  async ({ server, open }) => {
  const { page, submit, text } = await open({ ...await workbench(["gpu", "clipboard"], managerPackages, { rows }),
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
    return page.evaluate(async ([png, yellow]) => {
      const image = new Image();
      image.src = `data:image/png;base64,${png}`;
      await image.decode();
      const context = Object.assign(document.createElement("canvas"), { width: image.width, height: image.height }).getContext("2d");
      context.drawImage(image, 0, 0);
      const { data } = context.getImageData(0, 0, image.width, image.height);
      let count = 0;
      for (let at = 0; at < data.length; at += 4) if (yellow.every((value, channel) => Math.abs(data[at + channel] - value) < 24)) count++;
      return count;
    }, [png, yellow]);
  };
  for (const deadline = Date.now() + 60_000; await drawn() < 20;) {
    assert.ok(Date.now() < deadline, "the prompt was never drawn");
    await new Promise(resolve => setTimeout(resolve, 250));
  }
  await page.keyboard.type("echo $((6 * 7)) > /tmp/ws/answer");
  await page.keyboard.press("Enter");
  await page.keyboard.type("exit");
  await page.keyboard.press("Enter");
  assert.equal(await ended, 0, await text());
  assert.equal(await submit("grep -qx 42 /tmp/ws/answer"), 0, await text());
  console.log(`mojo terminal ${browser}: drawn, keys to the shell, ended with it`);
});
