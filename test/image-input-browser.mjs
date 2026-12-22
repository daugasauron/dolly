import assert from "node:assert/strict";
import { browserTest } from "./browser.mjs";
import { buildRounds } from "./fixtures/image-build-browser.mjs";
import { largePublishedInput, LARGE_INPUT_BYTES, LARGE_INPUT_PATH } from "./fixtures/large-published-input.mjs";
import catalog from "../dist/dolly-images.json" with { type: "json" };
import { siteReference } from "../page/static-asset.mjs";
import systemMetadata from "../dist/dolly-system-system-snapshot.json" with { type: "json" };

// A build whose input is a published image over 512 MB, as fd's is the 527 MB
// rust-build: the page reads it from its packs and hands it to the build
// Worker, which copies a file of it into the image, itself over 512 MB; a
// second build, in Chrome, reads both from the image cache. Built first thing after the
// browser starts, as the catalog's build page does. The input stands in for
// ps, a package nothing else the build reads is built from.
const [system, ps] = ["system", "ps"].map(name => catalog.images.find(({ image }) => image === name));
const large = await largePublishedInput("ps");
const recipe = `DOLLY 8
APPLICATION large-input
${system.hostRequirements.map(module => `REQUIRES HOST ${module}\n`).join("")}FROM ${siteReference(system.dollyfile)} ${system.sha256}
COPY ${siteReference(ps.dollyfile)} ${ps.sha256} ${LARGE_INPUT_PATH} ${LARGE_INPUT_PATH}
ENTRY /bin/slop
`;
function handle(request, response, path, headers) {
  const served = large.files.get(path);
  if (!served) return false;
  response.writeHead(200, { ...headers, "content-type": served.type }).end(served.body);
  return true;
}

await browserTest("image input", { image: "system", server: { handle }, timeout: 600_000 }, async ({ name, browser, server }) => {
  const page = await browser.newPage();
  page.setDefaultTimeout(600_000);
  await page.goto(`${server.origin}/__dolly_build_page`);
  const [first, second] = await page.evaluate(buildRounds, [recipe, name === "chromium" ? 2 : 1]);
  assert.deepEqual(first.inputs, [systemMetadata.byteLength, large.byteLength].sort((left, right) => left - right));
  assert.ok(first.byteLength > LARGE_INPUT_BYTES && first.intact, "the built image holds the copied file");
  assert.ok(first.packsFetched > 0);
  if (second) assert.deepEqual(second, { ...first, packsFetched: 0 }, "the second build reads its inputs from the image cache");
  await page.close();
});
