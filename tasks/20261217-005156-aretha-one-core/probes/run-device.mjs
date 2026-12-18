// One-off: tina's test/device.mojo built and run in a session: on gpu@0 with an adapter
// (`window`) and on the CPU without one (`none`). Usage: node build/dc-probe/run-device.mjs BROWSER window|none
import { readdirSync } from "node:fs";
import { demoTest } from "../../demos/browser.mjs";
import { workbench } from "../../test/browser.mjs";
const names = readdirSync("demos/tina/tina").filter(name => name.endsWith(".mojo"));
const fixtures = { "device.mojo": "demos/tina/test/device.mojo" };
for (const name of names) fixtures[`tina-${name}`] = `demos/tina/tina/${name}`;
const browser = process.argv[2] ?? "chromium";
const adapter = process.argv[3] === "window";
await demoTest("tina device", { image: "system", server: { fixtures }, browser, webgpu: adapter && "window", timeout: 900_000 },
  async ({ server, open }) => {
  const { submit, text } = await open({ ...await workbench(["gpu"], ["max"]),
    policy: { rules: [{ origin: server.origin, pathPrefix: "/fixture/", methods: ["GET"] }] } });
  const fetches = names.map(name => `curl -fsS ${server.origin}/fixture/tina-${name} -o /tmp/t/tina/${name}`).join(" && ");
  const built = await submit(`mkdir -p /tmp/t/tina && ${fetches} && curl -fsS ${server.origin}/fixture/device.mojo -o /tmp/t/device.mojo && cd /tmp/t && mojo build -I . device.mojo -o device > /tmp/build.log 2>&1`);
  console.log("build status", built);
  if (built !== 0) await submit("tail -15 /tmp/build.log");
  else await submit("/tmp/t/device > /tmp/run.log 2>&1; echo RUN=$?; tail -12 /tmp/run.log");
  console.log((await text()).split("\n").slice(-16).join("\n"));
});
