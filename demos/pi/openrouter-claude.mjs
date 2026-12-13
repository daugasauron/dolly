#!/usr/bin/env node
// node demos/pi/openrouter-claude.mjs REGISTRY: Pi's models.json for Claude on OpenRouter, from the
// catalog of the pi-ai in REGISTRY (prepare-pi-npm.mjs's directory). Pi asks OpenRouter's Messages
// API for Claude, with headers (anthropic-version, anthropic-dangerous-direct-browser-access) that
// OpenRouter's CORS answer does not allow, so a page refuses each such request before it leaves.
// Here each of those models goes to OpenRouter's chat completions instead, with Pi's own name,
// prices and limits, and the compat Pi gives Claude there (that of its models' ":batch" twins).
import { execFileSync } from "node:child_process";
import { readdirSync } from "node:fs";

const directory = `${process.argv[2]}/@earendil-works/pi-ai/-`;
const tarball = `${directory}/${readdirSync(directory).find(name => name.endsWith(".tgz"))}`;
const catalog = JSON.parse(execFileSync("tar", ["-xzOf", tarball, "package/dist/providers/data/openrouter.json"]));
const models = Object.values(catalog["anthropic-messages"]).map(({ type, provider, compat, ...model }) => ({
  ...model, api: "openai-completions", baseUrl: "https://openrouter.ai/api/v1",
  compat: { thinkingFormat: "openrouter", supportsStrictMode: true, cacheControlFormat: "anthropic", sendSessionAffinityHeaders: true },
}));
console.log(JSON.stringify({ providers: { openrouter: { models } } }, null, 2));
