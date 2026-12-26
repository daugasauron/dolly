// Serves the own page of the models at /chat/, on this checkout and its built image: DOLLY_PORT=9608 node demos/chat/serve.mjs
import { resolve } from "node:path";
import { startCheckoutServer } from "../../scripts/serve-checkout.mjs";
import { handle } from "./play.mjs";

const server = await startCheckoutServer(resolve(import.meta.dirname, "../.."), "chat", { port: Number(process.env.DOLLY_PORT ?? 8080), handle });
console.log(`Models in this tab: ${server.origin}/chat/`);
