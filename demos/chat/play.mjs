// The own page of the models at /chat/, for serve.mjs and the test, which changes a file's text.
import { readFile } from "node:fs/promises";

const files = { "": ["public/index.html", "text/html; charset=utf-8"], "/main.mjs": ["public/main.mjs", "text/javascript; charset=utf-8"], "/models.json": ["public/models.json", "application/json; charset=utf-8"], "/page.css": ["public/page.css", "text/css; charset=utf-8"] };
export async function handle(request, response, path, headers, change = text => text) {
  const file = path.startsWith("/chat") && files[path.slice(5)];
  if (!file) return false;
  // The page's own links are relative to /chat/.
  if (path === "/chat" && !new URL(request.url, "http://localhost").pathname.endsWith("/")) response.writeHead(308, { ...headers, location: "/chat/" }).end();
  else response.writeHead(200, { ...headers, "content-type": file[1] }).end(request.method === "HEAD" ? undefined : change(await readFile(new URL(file[0], import.meta.url), "utf8")));
  return true;
}
