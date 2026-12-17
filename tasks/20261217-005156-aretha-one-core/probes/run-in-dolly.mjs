// One-off: MAX's elementwise on Dolly's GPU device (gpu@0) and its CPU device, built and run in a session.
import { demoTest } from "../../demos/browser.mjs";
import { workbench } from "../../test/browser.mjs";
const fixtures = { "elementwise.mojo": `build/dc-probe/${process.argv[3] ?? "elementwise.mojo"}` };
await demoTest("device probe", { image: "system", server: { fixtures }, browser: process.argv[2] ?? "chromium", webgpu: "window", timeout: 900_000 },
  async ({ server, open }) => {
  const { submit, text } = await open({ ...await workbench(["gpu"], ["max"]),
    policy: { rules: [{ origin: server.origin, pathPrefix: "/fixture/", methods: ["GET"] }] } });
  const built = await submit(`curl -fsS ${server.origin}/fixture/elementwise.mojo -o /tmp/e.mojo && cd /tmp && mojo build e.mojo -o e > /tmp/build.log 2>&1`);
  console.log("build status", built);
  if (built !== 0) await submit("tail -15 /tmp/build.log");
  else await submit("/tmp/e > /tmp/run.log 2>&1; echo RUN=$?; tail -12 /tmp/run.log");
  console.log((await text()).split("\n").slice(-24).join("\n"));
});
