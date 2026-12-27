// A round over some images (DOLLY_BUILD_IMAGES, docs/development.md) has no others: which of those a test's
// text names as what it opens, installs, composes a session of or reads from dist/. Of a whole catalog, none.
import { readFile } from "node:fs/promises";
import { discoverImageDefinitions } from "../scripts/image-definitions.mjs";

const project = new URL("..", import.meta.url).pathname;
const built = new Set(JSON.parse(await readFile(`${project}/dist/dolly-images.json`, "utf8")).images.map(({ image }) => image));
const missing = new Set(process.env.DOLLY_BUILD_IMAGES
  ? (await discoverImageDefinitions(project)).map(({ image }) => image).filter(image => !built.has(image)) : []);
const quoted = text => [...text.matchAll(/"([a-z0-9.+-]+)"/g)].map(([, name]) => name);

export function leftOut(text) {
  const named = [
    ...[...text.matchAll(/amy install ([a-z0-9.+ -]+)/g)].flatMap(([, names]) => names.split(" ")),
    ...[...text.matchAll(/\bimage(?::| ===) "([^"]+)"/g)].map(([, name]) => name),
    ...[...text.matchAll(/\b(?:composed|installProbe)\(([^;]*)/g)].flatMap(([, names]) => quoted(names)),
    ...[...text.matchAll(/\bdolly-([a-z0-9.+-]+)-system[.-]snapshot/g)].map(([, name]) => name),
  ];
  return [...new Set(named)].filter(name => missing.has(name));
}
