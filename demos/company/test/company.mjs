// The stand-ins and an example's gateway as a test uses them, in FOLDER: the gateway is the guide's (take.mjs),
// its configuration the example's own, with the services at the stand-ins' port and itself at PORT.
import { spawn } from "node:child_process";
import { readFile, writeFile } from "node:fs/promises";
import { join, resolve } from "node:path";
import { take } from "../take.mjs";

const here = resolve(import.meta.dirname, "..");

export async function company({ example, folder, site, port, personHeader, modelUrl }) {
  await take(example, folder);
  const children = [];
  // A server of ours, once it says its address, and all it says.
  const serve = (script, args) => new Promise((done, reject) => {
    const child = spawn("python3", [script, ...args], { env: { ...process.env, PORT: "0" }, stdio: ["ignore", "pipe", "pipe"] });
    const server = { said: "" };
    children.push(child);
    const read = bytes => {
      server.said += bytes;
      server.origin ??= /^http:\/\/[\w.]+:\d+(?=\/\n)/m.exec(server.said)?.[0];
      if (server.origin) done(server);
    };
    child.stdout.on("data", read);
    child.stderr.on("data", read);
    child.on("exit", status => reject(new Error(`${script} ended with ${status}: ${server.said}`)));
  });
  const close = () => Promise.all(children.filter(({ exitCode, signalCode }) => exitCode === null && signalCode === null).map(child => new Promise(done => child.once("exit", done).kill())));
  try {
    const services = await serve(join(here, "standins.py"), [join(folder, "state"), ...modelUrl ? ["--model-url", modelUrl] : []]);
    const configuration = JSON.parse(await readFile(join(here, example, "gateway.json"), "utf8"));
    for (const service of configuration.services) service.to = service.to.replace(/^http:\/\/127\.0\.0\.1:9121/, services.origin);
    await writeFile(join(folder, "gateway.json"), JSON.stringify({ ...configuration, site, port, ...personHeader ? { person_header: personHeader } : {} }));
    const gateway = await serve(join(folder, "gateway.py"), [join(folder, "gateway.json")]);
    return { gateway: `http://127.0.0.1:${port}`, host: new URL(configuration.address).host, log: () => gateway.said, close };
  } catch (error) {
    close();
    throw error;
  }
}

// A port nobody has now.
export async function freePort() {
  const { createServer } = await import("node:net"), server = createServer();
  await new Promise(done => server.listen(0, "127.0.0.1", done));
  const { port } = server.address();
  await new Promise(done => server.close(done));
  return port;
}
