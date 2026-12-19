// whitney's C ABI in a session: libwhitney.a built from its Mojo (abi.mojo), a C program on it
// (test/c-window.c) under solo on the CPU path: its fill, its gradient triangle, its textured quad's
// squares and its text on the page, and `q` ends it.
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { demoTest } from "../../browser.mjs";
import { workbench } from "../../../test/browser.mjs";
import { buildManagers, fetchManagers, managerFixtures, managerPackages } from "../../cher/test/managers.mjs";

const whitney = ["__init__", "draw", "text", "window"];
const fixtures = {
  ...managerFixtures,
  ...Object.fromEntries(whitney.map(name => [`whitney-${name}.mojo`, `demos/whitney/whitney/${name}.mojo`])),
  "glyphs.c": "demos/whitney/glyphs.c", "abi.mojo": "demos/whitney/abi.mojo", "whitney.h": "demos/whitney/whitney.h",
  "c-window.c": "demos/whitney/test/c-window.c",
};
const build = "cd /tmp/ws && cc -O2 -c -I . glyphs.c -o glyphs.o && " +
  "mojo build --emit object -I aretha -I tina -I whitney abi.mojo -o whitney.o && ar rcs libwhitney.a whitney.o glyphs.o && " +
  "cc -O2 -I . -I tina c-window.c tina/tina.o -L. -lwhitney -lmojo-rt -lmojo-gpu -lm -o c-window; s=$?; cd /workspace; test $s = 0";

for (const browser of browsers) await demoTest("whitney from C", { image: "system", server: { fixtures }, browser, timeout: 600_000 },
  async ({ server, open }) => {
  const { page, submit, text } = await open({ ...await workbench(["aretha", "gpu", "clipboard"], [...managerPackages, "whitney-fonts"]),
    policy: { rules: [{ origin: server.origin, pathPrefix: "/fixture/", methods: ["GET"] }] } });
  const get = (name, path) => `curl -fsS ${server.origin}/fixture/${name} -o ${path}`;
  assert.equal(await submit(`${fetchManagers(server.origin)} && mkdir -p /tmp/ws/whitney/whitney && ` +
    [...whitney.map(name => get(`whitney-${name}.mojo`, `/tmp/ws/whitney/whitney/${name}.mojo`)),
      ...["glyphs.c", "abi.mojo", "whitney.h", "c-window.c"].map(name => get(name, `/tmp/ws/${name}`))].join(" && ")), 0, await text());
  assert.equal(await submit(`${buildManagers(["solo"])} && ${build}`), 0, await text());
  const ended = submit("export DOLLY_WINDOWS=/dev/win; /tmp/ws/solo & solo=$!; /tmp/ws/c-window; s=$?; kill $solo; wait $solo; test $s = 0");
  ended.catch(() => {});
  await page.waitForFunction(() => __dolly.transport.graphicsActive() && Number(document.documentElement.dataset.frameSequence) > 2,
    undefined, { timeout: 120_000, polling: 100 });
  // The frame's colours somewhere on the page: the fill, the triangle's red corner's, both squares, the text's.
  const wanted = { fill: [0x1c, 0x3a, 0x5c], squares: [0x2f, 0x3a, 0xd4], other: [0x5c, 0xd4, 0x2f], text: [0x5c, 0xd4, 0xf2] };
  const seen = async () => {
    const { left, top, width, height } = await page.evaluate(() => document.querySelector("#display").getBoundingClientRect().toJSON());
    const png = (await page.screenshot({ clip: { x: left, y: top, width, height } })).toString("base64");
    return page.evaluate(async ([png, wanted]) => {
      const image = new Image();
      image.src = `data:image/png;base64,${png}`;
      await image.decode();
      const context = Object.assign(document.createElement("canvas"), { width: image.width, height: image.height }).getContext("2d");
      context.drawImage(image, 0, 0);
      const { data } = context.getImageData(0, 0, image.width, image.height);
      const counts = Object.fromEntries(Object.keys(wanted).map(name => [name, 0]));
      for (let at = 0; at < data.length; at += 4) {
        for (const [name, colour] of Object.entries(wanted)) {
          if (colour.every((value, channel) => Math.abs(data[at + channel] - value) < 12)) counts[name]++;
        }
      }
      return counts;
    }, [png, wanted]);
  };
  let counts = {};
  for (const deadline = Date.now() + 60_000; !Object.values(counts = await seen()).every(count => count > 20);) {
    assert.ok(Date.now() < deadline, `not all drawn: ${JSON.stringify(counts)}`);
    await new Promise(resolve => setTimeout(resolve, 250));
  }
  await page.keyboard.press("q");
  assert.equal(await ended, 0, await text());
  console.log(`whitney from C ${browser}: ${JSON.stringify(counts)}`);
});
