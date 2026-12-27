// janis-install's registry settings, run by Node with the system's sha512sum and gzip: a registry
// under a path that takes a token, as Artifactory, Nexus and GitLab serve one, whose metadata still
// names registry.npmjs.org for the tarballs, and a second one for a scope with a login.
import assert from "node:assert/strict";
import { execFile } from "node:child_process";
import { existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { createServer } from "node:http";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test from "node:test";
import { integrities, npmRegistry, registry } from "./fixtures/npm-registry.mjs";

const script = new URL("../janis-install.mjs", import.meta.url).pathname;
const login = `Basic ${Buffer.from("ci:pass:word").toString("base64")}`;

async function company(use) {
  const all = npmRegistry("/api/npm/all"), own = npmRegistry("/own"), credentials = [];
  const server = createServer(async (request, response) => {
    const { authorization } = request.headers, { url } = request;
    credentials.push([url, authorization]);
    if (authorization !== (url.startsWith("/own/") ? login : "Bearer secret")) return response.writeHead(401).end();
    if (!await all.handle(request, response, url, {}) && !await own.handle(request, response, url, {})) response.writeHead(404).end();
  });
  await new Promise(resolve => server.listen(0, "127.0.0.1", resolve));
  const folder = mkdtempSync(join(tmpdir(), "janis-install-test-")), host = `127.0.0.1:${server.address().port}`;
  const install = (npmrc, args, environment = {}) => {
    writeFileSync(join(folder, ".npmrc"), npmrc);
    return new Promise(resolve => execFile(process.execPath, [script, ...args.length ? ["--prefix", join(folder, "node_modules")] : [], ...args],
      { cwd: folder, env: { PATH: process.env.PATH, HOME: join(folder, "home"), ...environment } },
      (error, stdout, stderr) => resolve({ status: error?.code ?? 0, output: stdout + stderr })));
  };
  try { await use({ host, folder, install, credentials }); } finally {
    server.closeAllConnections();
    server.close();
    rmSync(folder, { recursive: true });
  }
}
const version = (folder, name) => JSON.parse(readFileSync(join(folder, "node_modules", name, "package.json"))).version;

test("a registry and a scope's come from .npmrc with their credentials", () => company(async ({ host, folder, install, credentials }) => {
  const npmrc = [`registry=http://${host}/api/npm/all/`, `//${host}/api/npm/all/:_authToken=\${NPM_TOKEN}`, "# a scope of its own",
    `@dolly:registry = "http://${host}/own"`, `//${host}/own/:username=ci`,
    `//${host}/own/:_password=${Buffer.from("pass:word").toString("base64")}`].join("\n");
  const { status, output } = await install(npmrc, ["dolly-left"], { NPM_TOKEN: "secret" });
  assert.equal(status, 0, output);
  assert.equal(version(folder, "dolly-left"), "1.0.0");
  assert.equal(version(folder, "@dolly/shared"), "1.0.0");
  assert.deepEqual(credentials.map(([url]) => url).sort(), ["/api/npm/all/dolly-left", "/api/npm/all/dolly-left/-/dolly-left-1.0.0.tgz",
    "/own/@dolly/shared", "/own/@dolly/shared/-/shared-1.0.0.tgz"]);
}));

test("the environment and --registry name the registry", () => company(async ({ host, folder, install }) => {
  const token = `//${host}/:_authToken=secret`, registry = `http://${host}/api/npm/all`;
  const named = await install(`registry=http://127.0.0.1:1\n${token}`, ["@dolly/shared@1.0.0"], { npm_config_registry: registry });
  assert.equal(named.status, 0, named.output);
  const option = await install(token, ["--registry", registry, "@dolly/shared@2.0.0"]);
  assert.equal(option.status, 0, option.output);
  assert.equal(version(folder, "@dolly/shared"), "2.0.0");
}));

test("a missing, wrong or unset token is named, and a token goes to its own path alone", () => company(async ({ host, install, credentials }) => {
  const registry = `registry=http://${host}/api/npm/all`;
  const missing = await install(`${registry}\n//${host}/other/:_authToken=secret`, ["dolly-left"]);
  assert.equal(missing.status, 1);
  assert.match(missing.output, /answered 401: .npmrc has no/);
  assert.deepEqual(credentials, [["/api/npm/all/dolly-left", undefined]]);
  assert.match((await install(`${registry}\n//${host}/api/npm/all/:_authToken=old`, ["dolly-left"])).output, /refused the token/);
  assert.match((await install(`${registry}\n//${host}/api/npm/all/:_authToken=\${NPM_TOKEN}`, ["dolly-left"])).output, /NPM_TOKEN is not set/);
}));

const asks = { dependencies: { "dolly-left": "^1.0.0" }, devDependencies: { "dolly-hello": "~1.1.0" }, optionalDependencies: { "dolly-darwin": "1.0.0" } };
const settings = host => `registry=http://${host}/api/npm/all\n//${host}/api/npm/all/:_authToken=secret`;

test("beside a package.json, what it asks for is installed, its commands in .bin", () => company(async ({ host, folder, install, credentials }) => {
  writeFileSync(join(folder, "package.json"), JSON.stringify(asks));
  const { status, output } = await install(settings(host), []);
  assert.equal(status, 0, output);
  assert.equal(version(folder, "dolly-hello"), "1.1.0");
  assert.match(output, /skipped optional dolly-darwin@1.0.0 \(for this project\)/);
  assert.match(readFileSync(join(folder, "node_modules/.bin/dolly-hello"), "utf8"), /node_modules\/dolly-hello\/bin\/hello.js/);
  const before = credentials.filter(([url]) => url.endsWith(".tgz")).length;
  assert.equal((await install(settings(host), [])).status, 0);
  assert.equal(credentials.filter(([url]) => url.endsWith(".tgz")).length, before);
}));

test("a lock file's versions are placed where it says, without metadata", () => company(async ({ host, folder, install, credentials }) => {
  const entry = (name, chosen, extra) => ({ version: chosen, integrity: integrities[`${name}@${chosen}`],
    resolved: `${registry}/${name}/-/${name.split("/").at(-1)}-${chosen}.tgz`, ...extra });
  const packages = { "": asks, "node_modules/@dolly/shared": entry("@dolly/shared", "2.0.0"), "node_modules/dolly-left": entry("dolly-left", "1.0.0"),
    "node_modules/dolly-left/node_modules/@dolly/shared": entry("@dolly/shared", "1.0.0"),
    "node_modules/dolly-darwin": entry("dolly-darwin", "1.0.0", { optional: true, os: ["darwin"] }) };
  writeFileSync(join(folder, "package.json"), JSON.stringify(asks));
  writeFileSync(join(folder, "package-lock.json"), JSON.stringify({ lockfileVersion: 3, packages }));
  const { status, output } = await install(settings(host), []);
  assert.equal(status, 0, output);
  assert.equal(version(folder, "@dolly/shared"), "2.0.0");
  assert.equal(version(folder, "dolly-left/node_modules/@dolly/shared"), "1.0.0");
  assert.ok(!existsSync(join(folder, "node_modules/dolly-darwin")));
  assert.ok(credentials.length === 3 && credentials.every(([url]) => url.endsWith(".tgz")));
  // A package that changed is replaced with what is inside it; the rest is left.
  writeFileSync(join(folder, "node_modules/dolly-left/package.json"), '{"version":"0.9.0"}');
  assert.equal((await install(settings(host), [])).status, 0);
  assert.equal(credentials.length, 5);
  assert.equal(version(folder, "dolly-left/node_modules/@dolly/shared"), "1.0.0");
}));
