// Dear ImGui on whitney in a session: its backend (imgui/imgui_impl_whitney.cpp) and upstream's
// example's windows (imgui/main.cpp) built with libwhitney.a and the imgui package, under solo on the
// CPU path: the windows drawn as aretha's triangles (the clear colour, the focused window's title
// bar); a click on the "Demo Window" checkbox, through solo and the window's records, closes ImGui's
// demo window (the clear colour where it was); and the example's frames made and drawn.
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { demoTest } from "../../browser.mjs";
import { workbench } from "../../../test/browser.mjs";
import { buildManagers, fetchManagers, managerFixtures, managerPackages } from "../../cher/test/managers.mjs";

const whitney = ["__init__", "draw", "text", "window"];
const sources = ["glyphs.c", "abi.mojo", "whitney.h", "imgui/imgui_impl_whitney.h", "imgui/imgui_impl_whitney.cpp", "imgui/main.cpp"];
const fixtures = {
  ...managerFixtures,
  ...Object.fromEntries(whitney.map(name => [`whitney-${name}.mojo`, `demos/whitney/whitney/${name}.mojo`])),
  ...Object.fromEntries(sources.map(path => [path.replace("/", "-"), `demos/whitney/${path}`])),
};
const build = "cd /tmp/ws && cc -O2 -c -I . glyphs.c -o glyphs.o && " +
  "mojo build --emit object -I aretha -I tina -I whitney abi.mojo -o whitney.o && ar rcs libwhitney.a whitney.o glyphs.o && " +
  "c++ -O2 -I . -I tina -I /usr/include/imgui main.cpp imgui_impl_whitney.cpp tina/tina.o -L. -lwhitney -limgui -lmojo-rt -lmojo-gpu -lm " +
  "-o imgui-whitney; s=$?; cd /workspace; test $s = 0";
const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));
// ImGui's dark style in Dolly's yellow over the example's clear colour, the terminal's ground.
const clear = [38, 38, 38], title = [116, 102, 44];
// The "Demo Window" checkbox in the example's window, the window at the page's 1280 by 800.
const checkbox = [77, 113];

for (const browser of browsers) await demoTest("imgui on whitney", { image: "system", server: { fixtures }, browser, timeout: 900_000 },
  async ({ server, open }) => {
  const { page, submit, text } = await open({ ...await workbench(["aretha", "gpu", "clipboard", "audio", "touch"], [...managerPackages, "imgui"]),
    policy: { rules: [{ origin: server.origin, pathPrefix: "/fixture/", methods: ["GET"] }] } });
  const get = (name, path) => `curl -fsS ${server.origin}/fixture/${name} -o ${path}`;
  assert.equal(await submit(`${fetchManagers(server.origin)} && mkdir -p /tmp/ws/whitney/whitney && ` +
    [...whitney.map(name => get(`whitney-${name}.mojo`, `/tmp/ws/whitney/whitney/${name}.mojo`)),
      ...sources.map(path => get(path.replace("/", "-"), `/tmp/ws/${path.split("/").at(-1)}`))].join(" && ")), 0, await text());
  assert.equal(await submit(`${buildManagers(["solo"])} && ${build}`), 0, await text());
  // Its frames for 40 seconds, then it is ended.
  const ended = submit("export DOLLY_WINDOWS=/dev/win; /tmp/ws/solo & solo=$!; /tmp/ws/imgui-whitney & app=$!; " +
    "sleep 40; kill $app $solo; wait $app $solo; true");
  ended.catch(() => {});
  await page.waitForFunction(() => __dolly.transport.graphicsActive() && Number(document.documentElement.dataset.frameSequence) > 30,
    undefined, { timeout: 120_000, polling: 100 });
  const counts = async wanted => {
    const { left, top, width, height } = await page.evaluate(() => document.querySelector("#display").getBoundingClientRect().toJSON());
    const png = (await page.screenshot({ clip: { x: left, y: top, width, height } })).toString("base64");
    return page.evaluate(async ([png, wanted]) => {
      const image = new Image();
      image.src = `data:image/png;base64,${png}`;
      await image.decode();
      const context = Object.assign(document.createElement("canvas"), { width: image.width, height: image.height }).getContext("2d");
      context.drawImage(image, 0, 0);
      const { data } = context.getImageData(0, 0, image.width, image.height);
      return wanted.map(colour => {
        let count = 0;
        for (let at = 0; at < data.length; at += 4) if (colour.every((value, channel) => Math.abs(data[at + channel] - value) < 6)) count++;
        return count;
      });
    }, [png, wanted]);
  };
  let seen = [];
  for (const deadline = Date.now() + 60_000; (seen = await counts([clear, title]))[0] < 10000 || seen[1] < 300;) {
    assert.ok(Date.now() < deadline, `ImGui's windows not drawn: ${seen}`);
    await sleep(250);
  }
  const { left, top, scale } = await page.evaluate(() => {
    const canvas = document.querySelector("#display"), bounds = canvas.getBoundingClientRect();
    return { left: bounds.left, top: bounds.top, scale: bounds.width / canvas.width };
  });
  await page.mouse.click(left + checkbox[0] * scale, top + checkbox[1] * scale);
  // The demo window, some 550 by 680 pixels, gone.
  let cleared = 0;
  for (const deadline = Date.now() + 20_000; (cleared = (await counts([clear]))[0]) < seen[0] + 200_000;) {
    assert.ok(Date.now() < deadline, `the demo window not closed: the clear colour's ${seen[0]} then ${cleared} pixels`);
    await sleep(250);
  }
  console.log(`imgui on whitney ${browser}: clear colour ${seen[0]} pixels, a title bar's ${seen[1]}; after the click ${cleared}`);
  await ended;
  console.log(`imgui on whitney ${browser}: ${(await text()).match(/imgui-whitney: [^\n]*/g)?.at(-1) ?? "no report"}`);
});
