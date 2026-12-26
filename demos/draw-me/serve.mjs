// Serves the own page of Draw me at /draw-me/, on this checkout and its built image: DOLLY_PORT=9607 node demos/draw-me/serve.mjs
import { resolve } from "node:path";
import { startCheckoutServer } from "../../scripts/serve-checkout.mjs";
import { handle } from "./play.mjs";

const server = await startCheckoutServer(resolve(import.meta.dirname, "../.."), "draw-me", { port: Number(process.env.DOLLY_PORT ?? 8080), handle });
console.log(`Draw me: ${server.origin}/draw-me/`);
