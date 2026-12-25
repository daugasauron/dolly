// The forest's own page at /play/, for serve.mjs and the test.
import { readFile } from "node:fs/promises";

const files = { "": ["public/index.html", "text/html; charset=utf-8"], "/main.mjs": ["public/main.mjs", "text/javascript; charset=utf-8"], "/page.css": ["public/page.css", "text/css; charset=utf-8"],
  "/wide.jpg": ["public/wide.jpg", "image/jpeg"], "/upright.jpg": ["public/upright.jpg", "image/jpeg"],
  "/wide.webm": ["public/wide.webm", "video/webm"], "/upright.webm": ["public/upright.webm", "video/webm"] };
export async function handle(request, response, path, headers) {
  const file = path.startsWith("/play") && files[path.slice(5)];
  if (!file) return false;
  // The page's own links are relative to /play/.
  if (path === "/play" && !new URL(request.url, "http://localhost").pathname.endsWith("/")) response.writeHead(308, { ...headers, location: "/play/" }).end();
  else response.writeHead(200, { ...headers, "content-type": file[1] }).end(request.method === "HEAD" ? undefined : await readFile(new URL(file[0], import.meta.url)));
  return true;
}
