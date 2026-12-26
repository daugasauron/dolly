// Serves the creature's own page at /play/, on this checkout and its built image: DOLLY_PORT=9606 node demos/creature/serve.mjs
import { resolve } from "node:path";
import { startCheckoutServer } from "../../scripts/serve-checkout.mjs";

const files = new Map(["index.html", "main.mjs", "page.css", "start-wide.webp", "start-high.webp"].map(name => [`/play/${name}`, `demos/creature/public/${name}`]));
export const server = await startCheckoutServer(resolve(import.meta.dirname, "../.."), "creature", { port: Number(process.env.DOLLY_PORT ?? 8080), files,
  // The page's own links are relative to /play/.
  async handle(request, response, path, headers) {
    if (path !== "/play" || new URL(request.url, "http://localhost").pathname.endsWith("/")) return false;
    response.writeHead(308, { ...headers, location: "/play/" }).end();
    return true;
  } });
console.log(`The creature: ${server.origin}/play/`);
