// Serves the bell's own page at /play/, on this checkout and its built image: DOLLY_PORT=9608 node demos/bell/serve.mjs
import { resolve } from "node:path";
import { startCheckoutServer } from "../../scripts/serve-checkout.mjs";

const files = new Map([["index.html", "public/index.html"], ["main.mjs", "public/main.mjs"], ["first.mjs", "public/first.mjs"], ["worker.mjs", "public/worker.mjs"], ["count.mjs", "public/count.mjs"], ["page.css", "public/page.css"], ...["wide.webp", "wide.bin", "upright.webp", "upright.bin"].map(name => [name, `public/${name}`])]
  .map(([name, path]) => [`/play/${name}`, `demos/bell/${path}`]));
export const server = await startCheckoutServer(resolve(import.meta.dirname, "../.."), "bell", { port: Number(process.env.DOLLY_PORT ?? 8080), files,
  // The page's own links are relative to /play/.
  async handle(request, response, path, headers) {
    if (path !== "/play" || new URL(request.url, "http://localhost").pathname.endsWith("/")) return false;
    response.writeHead(308, { ...headers, location: "/play/" }).end();
    return true;
  } });
console.log(`The bell: ${server.origin}/play/`);
