// One-off: aretha's test/NAME.mojo built and run in a session, headless (the CPU) or with an adapter
// (`window`). Usage: node build/dc-probe/run-aretha.mjs BROWSER NAME [window]
import { readdirSync } from "node:fs";
import { demoTest } from "../../demos/browser.mjs";
import { workbench } from "../../test/browser.mjs";
const [browser = "chromium", test = "operations", mode] = process.argv.slice(2);
const fixtures = { "test.mojo": `build/dc-probe/old/test/${test}.mojo` };
const files = [];
for (const lib of ["aretha"]) for (const name of readdirSync(`build/dc-probe/old/${lib}/${lib}`).filter(n => n.endsWith(".mojo"))) {
  fixtures[`${lib}-${name}`] = `build/dc-probe/old/${lib}/${lib}/${name}`;
  files.push([`${lib}-${name}`, `/tmp/t/${lib}/${lib}/${name}`]);
}
await demoTest(`aretha ${test}`, { image: "system", server: { fixtures }, browser, webgpu: mode === "window" && "window", timeout: 1_800_000 },
  async ({ server, open }) => {
  const { submit, text } = await open({ ...await workbench(["gpu"], ["max"]),
    policy: { rules: [{ origin: server.origin, pathPrefix: "/fixture/", methods: ["GET"] }] } });
  const fetches = files.map(([name, path]) => `curl -fsS ${server.origin}/fixture/${name} -o ${path}`).join(" && ");
  const built = await submit(`mkdir -p /tmp/t/aretha/aretha /tmp/t/tina/tina && ${fetches} && curl -fsS ${server.origin}/fixture/test.mojo -o /tmp/t/test.mojo && cd /tmp/t && mojo build -I aretha -I tina test.mojo -o test > /tmp/build.log 2>&1`);
  console.log("build status", built);
  if (built !== 0) await submit("tail -15 /tmp/build.log");
  else await submit("/tmp/t/test > /tmp/run.log 2>&1; echo RUN=$?; tail -12 /tmp/run.log");
  console.log((await text()).split("\n").slice(-14).join("\n"));
});
