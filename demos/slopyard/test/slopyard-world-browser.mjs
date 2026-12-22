// Slopyard's world without its window: in slopyard-build, the checkout's game sources and two C
// programs that include world.c: its physics, sensors and saves (slopyard-mechanics.c), and its
// catalog's Lua programs, their limits and what they may not reach (slopyard-controllers.c).
// Usage: node demos/slopyard/test/slopyard-world-browser.mjs
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdir, readFile } from "node:fs/promises";
import { demoTest } from "../../browser.mjs";

const root = new URL("../../../", import.meta.url).pathname, archive = `${root}build/slopyard-browser/source.tar`;
await mkdir(`${root}build/slopyard-browser`, { recursive: true });
execFileSync(process.execPath, ["scripts/build-source-tar.mjs", archive, "demos/slopyard/src", "/usr/src/dolly/slopyard"], { cwd: root });
const compile = (await readFile(new URL("../Dollyfile-slopyard-game", import.meta.url), "utf8")).match(/^SLOP (cc .*)$/m)[1];

await demoTest("slopyard world", { image: "slopyard-build" }, async ({ open }) => {
  const { page, run, start } = await open();
  const upload = async (path, destination) => {
    const running = start(`upload ${destination}`);
    await page.waitForSelector("#file-upload[open]");
    await page.locator("#file-upload input").setInputFiles(path);
    assert.equal(await running.done, 0);
  };
  await upload(archive, "/tmp/source.tar");
  await run("tar -xf /tmp/source.tar -C /");
  for (const name of ["mechanics", "controllers"]) {
    await upload(new URL(`fixtures/slopyard-${name}.c`, import.meta.url).pathname, "/tmp/fixture.c");
    await run(compile.replace("/usr/src/dolly/slopyard/main.c", "-I /usr/src/dolly/slopyard /tmp/fixture.c")
      .replace(" /usr/src/dolly/slopyard/world.c", "").replace("-o /usr/bin/slopyard", "-o /tmp/fixture"));
    await run("/tmp/fixture");
  }
});
