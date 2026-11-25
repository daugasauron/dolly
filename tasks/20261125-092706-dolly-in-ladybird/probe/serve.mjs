// Usage: node tasks/20261125-092706-dolly-in-ladybird/probe/serve.mjs PORT LOG
// Serves this checkout (Dolly's own page, the default image) with the probe pages under /probe/ and
// the kernel as /probe/kernel.wasm, to Ladybird running in another Dolly page: every response allows
// any origin, as the HTTP broker's fetch from that page needs. POST /probe-report appends its body to LOG.
import { appendFileSync, readdirSync } from "node:fs";
import { relative, resolve } from "node:path";
import { startCheckoutServer } from "../../../scripts/serve-checkout.mjs";

const [port, log] = [Number(process.argv[2]), process.argv[3]];
const projectDir = resolve(import.meta.dirname, "../../..");
const cors = { "access-control-allow-origin": "*", "access-control-allow-methods": "GET, POST, HEAD, OPTIONS",
  "access-control-allow-headers": "*", "access-control-expose-headers": "*", "cross-origin-resource-policy": "cross-origin" };
const files = new Map(readdirSync(import.meta.dirname).filter(name => name !== "serve.mjs")
  .map(name => [`/probe/${name}`, relative(projectDir, resolve(import.meta.dirname, name))]));
files.set("/probe/kernel.wasm", "dist/dolly.wasm");
async function handle(request, response, path, headers) {
  if (request.method === "OPTIONS") {
    response.writeHead(204, headers).end();
    return true;
  }
  if (path !== "/probe-report" || request.method !== "POST") return false;
  const chunks = [];
  for await (const chunk of request) chunks.push(chunk);
  appendFileSync(log, `${new Date().toISOString()} ${Buffer.concat(chunks)}\n`);
  response.writeHead(204, headers).end();
  return true;
}
const server = await startCheckoutServer(projectDir, "default", { port, files, responseHeaders: cors, handle });
console.log(`probe server ${server.origin}`);
