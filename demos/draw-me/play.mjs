// The own page of Draw me at /draw-me/, for serve.mjs and the test.
import { readFile } from "node:fs/promises";

const files = { "": ["public/index.html", "text/html; charset=utf-8"], "/main.mjs": ["public/main.mjs", "text/javascript; charset=utf-8"], "/page.css": ["public/page.css", "text/css; charset=utf-8"] };
export async function handle(request, response, path, headers) {
  const file = path.startsWith("/draw-me") && files[path.slice(8)];
  if (!file) return false;
  // The page's own links are relative to /draw-me/.
  if (path === "/draw-me" && !new URL(request.url, "http://localhost").pathname.endsWith("/")) response.writeHead(308, { ...headers, location: "/draw-me/" }).end();
  else response.writeHead(200, { ...headers, "content-type": file[1] }).end(request.method === "HEAD" ? undefined : await readFile(new URL(file[0], import.meta.url)));
  return true;
}
