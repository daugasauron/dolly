#!/usr/bin/env node

import { readFile, readlink } from "node:fs/promises";
import { createServer } from "node:http";
import { basename, extname, resolve } from "node:path";
import { pathToFileURL } from "node:url";
import { sha256 } from "./sha256.mjs";
import { releaseVersion, robotsText, rootPaths } from "./release-layout.mjs";

export const mimeTypes = new Map([
  [".html", "text/html; charset=utf-8"],
  [".css", "text/css; charset=utf-8"],
  [".md", "text/markdown; charset=utf-8"],
  [".txt", "text/plain; charset=utf-8"],
  [".wat", "text/plain; charset=utf-8"],
  [".h", "text/plain; charset=utf-8"],
  [".c", "text/plain; charset=utf-8"],
  [".cpp", "text/plain; charset=utf-8"],
  [".patch", "text/plain; charset=utf-8"],
  [".py", "text/plain; charset=utf-8"],
  [".json", "application/json; charset=utf-8"],
  [".sh", "text/plain; charset=utf-8"],
  [".js", "text/javascript; charset=utf-8"],
  [".mjs", "text/javascript; charset=utf-8"],
  [".wasm", "application/wasm"],
  [".woff", "font/woff"],
  [".svg", "image/svg+xml"],
  [".woff2", "font/woff2"],
  [".png", "image/png"],
  [".mp4", "video/mp4"],
]);
export const isolationHeaders = {
  "cross-origin-opener-policy": "same-origin",
  "cross-origin-embedder-policy": "require-corp",
  "cross-origin-resource-policy": "same-origin",
  "cache-control": "no-store",
};
const releaseDigest = /^[0-9a-f]{64}$/;
// The site's Content-Security-Policy, as Pages and this server send it: the
// strict policy of docs/embedding.md, with the inline styles of its menu and
// lists, and every destination its default HTTP policy admits.
export const siteContentSecurityPolicy = "default-src 'self'; script-src 'self' 'wasm-unsafe-eval' blob:; " +
  "worker-src 'self' blob:; img-src 'self' blob:; style-src 'self' 'unsafe-inline'; connect-src *; " +
  "object-src 'none'; base-uri 'none'; frame-ancestors 'self'";

// Serves RELEASES/current as it would be deployed: / leads to its version (rootPaths), the
// release's files are under /vX.Y.Z/, robots.txt speaks for that version, and
// every other path is 404. A candidate keeps its version while it changes, so
// a file is cached only as its digest: the browser asks again each time and
// keeps what it has while the digest is the same (ETag). dist/ and the source
// checkout are build inputs, never the running app.
export function createReleaseServer(releases) {
  let current;
  async function release() {
    const digest = await readlink(resolve(releases, "current"));
    if (current?.digest === digest) return current;
    if (!releaseDigest.test(digest)) throw new Error("invalid release ID");
    const manifest = await readFile(resolve(releases, digest, "release/files.sha256"), "utf8");
    if (sha256(manifest) !== digest) throw new Error("release manifest changed");
    const files = new Map();
    for (const row of manifest.trimEnd().split("\n")) {
      const match = /^([0-9a-f]{64})  (.+)$/.exec(row);
      if (!match || /[\\\0]/.test(match[2]) ||
          match[2].split("/").some(part => !part || part === "." || part === "..") ||
          files.has(match[2])) throw new Error("invalid release file manifest");
      files.set(match[2], match[1]);
    }
    const version = await readFile(resolve(releases, digest, "page/version.mjs"));
    if (sha256(version) !== files.get("page/version.mjs")) throw new Error("published file changed");
    return current = { digest, files, base: `/${releaseVersion(version.toString())}/` };
  }
  return createServer(async (request, response) => {
    try {
      if (!["GET", "HEAD"].includes(request.method)) throw new Error("unsupported method");
      const { digest, files, base } = await release();
      const path = decodeURIComponent(new URL(request.url, "http://127.0.0.1").pathname);
      if (rootPaths(file => files.has(file)).includes(path.slice(1))) {
        response.writeHead(302, { ...isolationHeaders, location: base + path.slice(1) }).end();
        return;
      }
      if (path === "/robots.txt") {
        const about = await readFile(resolve(releases, digest, "llms.txt"));
        if (sha256(about) !== files.get("llms.txt")) throw new Error("published file changed");
        response.writeHead(200, { ...isolationHeaders, "content-type": mimeTypes.get(".txt") });
        response.end(robotsText(about.toString(), [base.slice(1, -1)]));
        return;
      }
      // A directory's address ends in a slash, as its page's relative links expect: the version's too.
      if (`${path}/` === base) {
        response.writeHead(308, { ...isolationHeaders, location: base }).end();
        return;
      }
      if (!path.startsWith(base)) throw new Error("unversioned path");
      const relative = path.slice(base.length), page = `${relative}${relative && !relative.endsWith("/") ? "/" : ""}index.html`;
      const file = files.has(relative) ? relative : page;
      if (!files.has(file)) throw new Error("not published");
      if (file === page && !path.endsWith("/")) {
        response.writeHead(308, { ...isolationHeaders, location: `${path}/` }).end();
        return;
      }
      const etag = `"${files.get(file)}"`;
      if (request.headers["if-none-match"] === etag) {
        response.writeHead(304, { ...isolationHeaders, "cache-control": "no-cache", etag }).end();
        return;
      }
      const body = await readFile(resolve(releases, digest, file));
      if (sha256(body) !== files.get(file)) throw new Error("published file changed");
      const headers = {
        ...isolationHeaders, "cache-control": "no-cache", etag, "content-security-policy": siteContentSecurityPolicy,
        "content-type": /^Dollyfile(?:-|$)/.test(basename(file)) ? "text/plain; charset=utf-8" :
          mimeTypes.get(extname(file)) ?? "application/octet-stream", "accept-ranges": "bytes",
      };
      // A video plays from ranges, as the hosts of a deployment serve them.
      const range = /^bytes=(\d*)-(\d*)$/.exec(request.headers.range ?? "");
      if (range && (range[1] || range[2])) {
        const start = range[1] ? Number(range[1]) : Math.max(0, body.length - Number(range[2]));
        const end = range[1] && range[2] ? Math.min(Number(range[2]), body.length - 1) : body.length - 1;
        if (start > end) {
          response.writeHead(416, { ...isolationHeaders, "content-range": `bytes */${body.length}` }).end();
          return;
        }
        response.writeHead(206, { ...headers, "content-range": `bytes ${start}-${end}/${body.length}`,
          "content-length": end + 1 - start });
        response.end(request.method === "HEAD" ? undefined : body.subarray(start, end + 1));
        return;
      }
      response.writeHead(200, { ...headers, "content-length": body.length });
      response.end(request.method === "HEAD" ? undefined : body);
    } catch {
      response.writeHead(404, isolationHeaders).end("not found");
    }
  });
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const releases = process.argv[2] ? resolve(process.argv[2]) : resolve(import.meta.dirname, "../build/releases");
  try {
    if (!releaseDigest.test(await readlink(resolve(releases, "current")))) throw new Error("invalid current release");
  } catch {
    throw new Error("No published Dolly app. Run bash scripts/package-pages.sh after building; failed builds leave it untouched.");
  }
  const server = createReleaseServer(releases);
  server.listen(Number(process.env.DOLLY_PORT ?? 8080), "127.0.0.1", () => {
    console.log(`dolly: http://127.0.0.1:${server.address().port}/`);
  });
}
