// Serves the forest's own page at /play/, on this checkout and its built image: DOLLY_PORT=9606 node demos/forest/serve.mjs
import { resolve } from "node:path";
import { startCheckoutServer } from "../../scripts/serve-checkout.mjs";
import { handle } from "./play.mjs";

const server = await startCheckoutServer(resolve(import.meta.dirname, "../.."), "forest", { port: Number(process.env.DOLLY_PORT ?? 8080), handle });
console.log(`The forest: ${server.origin}/play/`);
