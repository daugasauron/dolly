// Demos' own pages from a packaged site (test/own-page.mjs): one written here over the default image, and
// each of demos/ whose image this checkout has built.
import { existsSync } from "node:fs";
import { mkdir, mkdtemp, readdir, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { resolve } from "node:path";
import { browserTest } from "./browser.mjs";
import { openOwnPage } from "./own-page.mjs";

const project = resolve(import.meta.dirname, "..");
await browserTest("demos' own pages", { timeout: 600_000 }, async ({ browser }) => {
  const demos = await mkdtemp(resolve(tmpdir(), "dolly-demos-")), folder = resolve(demos, "default/public");
  try {
    await mkdir(resolve(folder, "pictures"), { recursive: true });
    await writeFile(resolve(folder, "pictures/first.bin"), "a file below the page's folder");
    await writeFile(resolve(folder, "index.html"), '<!doctype html><main id="dolly"></main><script type="module" src="./main.mjs"></script>');
    await writeFile(resolve(folder, "main.mjs"), `import { hostManifests } from "../host/manifests.mjs";
import { boot } from "../page/browser.mjs";
await fetch("./pictures/first.bin");
await boot(document.getElementById("dolly"), { images: new URL("../", location.href).href, image: "default", modules: hostManifests.map(({ url }) => url) });`);
    await openOwnPage(browser, project, "default", demos);
  } finally { await rm(demos, { recursive: true, force: true }); }
  for (const image of await readdir(resolve(project, "demos"))) {
    if (!existsSync(resolve(project, "demos", image, "public/index.html"))) continue;
    const built = existsSync(resolve(project, `dist/dolly-${image}-system-snapshot.json`));
    if (built) await openOwnPage(browser, project, image);
    console.log(`${built ? "opened" : "skipped, its image is not built"}: demos/${image}/public`);
  }
});
