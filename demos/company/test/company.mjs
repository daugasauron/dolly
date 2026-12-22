// The stand-ins and an example's gateway on free ports, as a test uses them. The gateway's
// configuration is the example's own, with its services' addresses moved to the stand-ins'.
import { spawn } from "node:child_process";
import { readFile, writeFile } from "node:fs/promises";
import { join, resolve } from "node:path";

const here = resolve(import.meta.dirname, "..");
export const keys = { LLM_KEY: "llm-standin", GITHUB_TOKEN: "github-standin", ATLASSIAN_USER: "workspace@corp.example", ATLASSIAN_TOKEN: "atlassian-standin" };

export async function company({ example, folder, site, personHeader, modelUrl }) {
  const children = [];
  // A server of ours: its address, once it says it, and all it said since.
  const serve = (script, args, env) => new Promise((done, reject) => {
    const child = spawn("python3", [join(here, script), ...args], { env: { ...process.env, PORT: "0", ...env }, stdio: ["ignore", "pipe", "pipe"] });
    const server = { said: "" };
    children.push(child);
    const read = bytes => {
      server.said += bytes;
      server.origin ??= /http:\/\/127\.0\.0\.1:\d+(?=\/\n)/.exec(server.said)?.[0];
      if (server.origin) done(server);
    };
    child.stdout.on("data", read);
    child.stderr.on("data", read);
    child.on("exit", status => reject(new Error(`${script} ended with ${status}: ${server.said}`)));
  });
  const close = () => { for (const child of children) child.kill(); };
  try {
    const services = await serve("standins.py", [join(folder, "state"), ...modelUrl ? ["--model-url", modelUrl] : []], {});
    const configuration = JSON.parse(await readFile(join(here, example, "gateway.json"), "utf8"));
    for (const service of configuration.services) service.to = service.to.replace(/^http:\/\/127\.0\.0\.1:9121/, services.origin);
    const file = join(folder, "gateway.json");
    await writeFile(file, JSON.stringify({ ...configuration, site, person_header: personHeader }));
    const gateway = await serve("gateway.py", [file], keys);
    return { gateway: gateway.origin, log: () => gateway.said, heard: () => services.said.split("\n").filter(line => / HTTP\/1\.\d" /.test(line)), close };
  } catch (error) {
    close();
    throw error;
  }
}
