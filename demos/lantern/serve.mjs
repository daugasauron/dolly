// Serves tina's lantern and knot beside their sources at /play/, on this checkout and its built image: DOLLY_PORT=8080 node demos/lantern/serve.mjs
import { resolve } from "node:path";
import { startCheckoutServer } from "../../scripts/serve-checkout.mjs";

const files = new Map(["index.html", "main.mjs", "page.css", "wide.jpg", "upright.jpg"].map(name => [`/play/${name}`, `demos/lantern/public/${name}`]));
const server = await startCheckoutServer(resolve(import.meta.dirname, "../.."), "lantern", { port: Number(process.env.DOLLY_PORT ?? 8080), files,
  // The page's own links are relative to /play/.
  async handle(request, response, path, headers) {
    if (path !== "/play" || new URL(request.url, "http://localhost").pathname.endsWith("/")) return false;
    response.writeHead(308, { ...headers, location: "play/" }).end();
    return true;
  } });
console.log(`The lantern: ${server.origin}/play/`);
