// One-off: whitney's threaded program (demos/whitney/test/threaded.cpp) built with Ladybird's flags and
// run under solo; argv: browser, "gpu" (the adapter, on DISPLAY) or "cpu".
import { demoTest } from "../../demos/browser.mjs";
import { workbench } from "../../test/browser.mjs";
import { buildManagers, fetchManagers, managerFixtures, managerPackages } from "../../demos/cher/test/managers.mjs";
const whitney = ["__init__", "draw", "text", "window"];
const fixtures = { ...managerFixtures, ...Object.fromEntries(whitney.map(name => [`whitney-${name}.mojo`, `demos/whitney/whitney/${name}.mojo`])),
  "glyphs.c": "demos/whitney/glyphs.c", "abi.mojo": "demos/whitney/abi.mojo", "whitney.h": "demos/whitney/whitney.h",
  "threaded.cpp": "demos/whitney/test/threaded.cpp" };
const build = "cd /tmp/ws && cc -O2 -c -I . glyphs.c -o glyphs.o && " +
  "mojo build --emit object -I aretha -I tina -I whitney abi.mojo -o whitney.o && ar rcs libwhitney.a whitney.o glyphs.o && " +
  "c++ -std=c++23 -pthread -fno-exceptions -O2 -I . threaded.cpp -L. -lwhitney -lmojo-rt -lmojo-gpu -lm -o threaded > /tmp/threaded-build.log 2>&1; " +
  "s=$?; cd /workspace; test $s = 0";
const [browser, path] = process.argv.slice(2);
await demoTest("whitney threaded", { image: "system", server: { fixtures }, browser, webgpu: path === "gpu" ? "window" : false, timeout: 900_000 },
  async ({ server, open }) => {
  const { submit, text } = await open({ ...await workbench(["gpu", "clipboard", "threads"], [...managerPackages, "whitney-fonts"]),
    policy: { rules: [{ origin: server.origin, pathPrefix: "/fixture/", methods: ["GET"] }] } });
  const get = (name, file) => `curl -fsS ${server.origin}/fixture/${name} -o ${file}`;
  console.log("fetch", await submit(`${fetchManagers(server.origin)} && mkdir -p /tmp/ws/whitney/whitney && ` +
    [...whitney.map(name => get(`whitney-${name}.mojo`, `/tmp/ws/whitney/whitney/${name}.mojo`)),
      ...["glyphs.c", "abi.mojo", "whitney.h", "threaded.cpp"].map(name => get(name, `/tmp/ws/${name}`))].join(" && ")));
  const built = await submit(`${buildManagers(["solo"])} && ${build}`);
  console.log("build", built);
  if (built !== 0) await submit("tail -20 /tmp/threaded-build.log");
  else await submit("export DOLLY_WINDOWS=/dev/win; /tmp/ws/solo & solo=$!; /tmp/ws/threaded > /tmp/t.log 2>&1; s=$?; kill $solo; wait $solo; cat /tmp/t.log; echo STATUS=$s");
  console.log((await text()).split("\n").slice(-25).join("\n"));
});
