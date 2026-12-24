import { readdir, readFile } from "node:fs/promises";
import { resolve } from "node:path";
import toolchain from "./cases/toolchain.json" with { type: "json" };
import { tarArchive } from "./fixtures/tar.mjs";
import { startCheckoutServer } from "../scripts/serve-checkout.mjs";

// sourceOverrides' entry for adapter mocks (test/fixtures/gpu-*.mjs, which wrap
// navigator.gpu) imported before the GPU Worker, whose own code is served as it
// ships: a weaker adapter than this machine's, for which no browser has a setting.
export async function gpuAdapterMocks(...fixtures) {
  const worker = await readFile(new URL("../host/gpu/worker.mjs", import.meta.url), "utf8");
  return ["/host/gpu/worker.mjs", fixtures.map(name => `import "/test/fixtures/${name}";\n`).join("") + worker];
}

// The catalog's record of an image. Where DOLLY_BUILD_IMAGES chose the images (a round over some,
// docs/development.md), a test of one that is not among them ends as skipped (status 77).
export async function catalogImage(projectDir, name) {
  const { images } = JSON.parse(await readFile(resolve(projectDir, "dist/dolly-images.json"), "utf8"));
  const definition = images.find(({ image }) => image === name);
  if (definition) return definition;
  if (!process.env.DOLLY_BUILD_IMAGES) throw new Error(`the catalog has no image ${name}`);
  console.log(`skipped: needs the image ${name}, which this round leaves out`);
  process.exit(77);
}

// The checkout server (scripts/serve-checkout.mjs, same arguments) plus test
// fixtures: the modules in test/fixtures/, sources under /fixture/ (fixtures:
// name -> checkout path) and the /fixture/ HTTP endpoints below.
export async function startBrowserServer(projectDir, image = "default", { fixtures = {}, handle, ...options } = {}) {
  const files = new Map();
  for (const name of await readdir(new URL("fixtures/", import.meta.url))) {
    if (name.endsWith(".mjs")) files.set(`/test/fixtures/${name}`, `test/fixtures/${name}`);
  }
  for (const [name, path] of Object.entries({ ...toolchain.fixtures, ...fixtures })) files.set(`/fixture/${name}`, path);
  for (const name of ["process-wrong-call", "process-wrong-start", "process-wrong-memory", "process-wrong-import"]) {
    files.set(`/fixture/${name}.wasm`, `build/${name}.wasm`);
  }
  let cancelledRequests = 0;
  async function handleFixture(request, response, path, headers) {
    if (await handle?.(request, response, path, headers)) return true;
    if (path === "/fixture/echo" && request.method === "POST") {
      response.writeHead(200, { ...headers, "content-type": "application/octet-stream" });
      request.pipe(response);
    } else if (!["GET", "HEAD"].includes(request.method)) {
      return false;
    } else if (path === "/fixture/http.txt") {
      response.writeHead(200, { ...headers, "content-type": "text/plain" });
      response.end(request.method === "HEAD" ? undefined : "FETCHED-THROUGH-BROWSER\n");
    } else if (path === "/fixture/large") {
      response.writeHead(200, { ...headers, "content-type": "application/octet-stream" });
      let remaining = 65 * 1024 * 1024 + 17;
      const chunk = Buffer.from(Uint8Array.from({ length: 65536 }, (_, i) => i & 255));
      const send = () => {
        while (remaining > 0 && !response.destroyed) {
          const length = Math.min(remaining, chunk.length);
          remaining -= length;
          if (!response.write(chunk.subarray(0, length))) { response.once("drain", send); return; }
        }
        if (!response.destroyed) response.end();
      };
      if (request.method === "HEAD") response.end(); else send();
    } else if (path === "/fixture/slow") {
      response.writeHead(200, { ...headers, "content-type": "text/plain" });
      response.write("waiting for cancellation\n");
      response.once("close", () => { cancelledRequests++; });
    } else if (path === "/fixture/root.tar") {
      response.writeHead(200, { ...headers, "content-type": "application/octet-stream" });
      response.end(request.method === "HEAD" ? undefined : Buffer.concat([
        tarArchive("./", Buffer.alloc(0), "5").subarray(0, 512),
        tarArchive("./dated/", Buffer.alloc(0), "5", 1000000000).subarray(0, 512),
        tarArchive("./dated/file", Buffer.from("root preserved"), "0", 1200000000),
      ]));
    } else return false;
    return true;
  }
  if (image && process.env.DOLLY_BUILD_IMAGES) await catalogImage(projectDir, image);
  const server = await startCheckoutServer(projectDir, image, { ...options, files, handle: handleFixture });
  return { ...server, get cancelledRequests() { return cancelledRequests; } };
}
