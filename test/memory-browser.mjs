// The memory a page gives (host/runtime/runtime.mjs memorySettings): where it sets none, the kernel
// takes its 16 GiB and nothing limits a process, as always; as an iPhone (webkit), whose browser
// cannot give the kernel 16 GiB, the kernel takes 4 GiB, processes start with a 512 MiB limit, and
// /proc/memory shows the room for shared memories, iOS's 16 GiB (stated: measuring it by filling it
// left WebKit's buffers short). boot()'s `memory`
// reaches the kernel (/proc/memory) and the address limit (RLIMIT_AS) processes start with; prlimit
// runs a command with another, which its children inherit; a program without threads has an
// unshared memory, whose ceiling reserves nothing.
// Usage: node test/memory-browser.mjs [chromium|firefox|webkit ...] (webkit: as an iPhone, test/browser.mjs)
import assert from "node:assert/strict";
import { browserTest } from "./browser.mjs";

const defaults = {
  scarce: ["$1 == \"kernel\" && $3 == 4294967296", "$1 == \"limit\" && $2 == 536870912",
    "$1 == \"shared\" && $2 >= 15.5 * 2^30 && $2 <= 16 * 2^30 && $3 == 4294967296"],
  roomy: ["$1 == \"kernel\" && $3 == 17179869184", "$1 == \"limit\" && $2 == \"18446744073709551615\"",
    "$1 == \"shared\" && $2 == 0 && $3 == 17179869184"],
};
// A page of one's own that sets the memory (docs/embedding.md), its script a file.
const embedding = `<!doctype html><meta charset="utf-8"><link rel="icon" href="data:,">
<main id="dolly" style="position:fixed;inset:0"></main><script type="module" src="/memory-embed.mjs"></script>`;
const embeddingScript = `import { boot } from "/page/browser.mjs";
const modules = ["runtime", "display", "download", "input", "packages", "snapshot", "upload"].map(name => new URL("/host/" + name + "/module.json", location.href).href);
globalThis.__dolly = await boot(document.querySelector("#dolly"), { images: new URL("/", location.href).href, image: "default",
  modules, memory: { kernel: "2G", threads: "256M" } });`;
async function handle(request, response, path, headers) {
  const [type, body] = { "/memory-embed": ["text/html", embedding], "/memory-embed.mjs": ["text/javascript", embeddingScript] }[path] ?? [];
  if (body) response.writeHead(200, { ...headers, "content-type": type }).end(body);
  return body !== undefined;
}

// Each part in a browser of its own: WebKit's pages share one process and its cage, which a closed
// page gives back only later, so an iPhone's room is measured afresh.
await browserTest("memory", { image: "default" }, async ({ name, open }) => {
  const { submit } = await open();
  const scarce = name === "webkit", limit = scarce ? "536870912 bytes" : "unlimited";
  for (const line of defaults[scarce ? "scarce" : "roomy"]) {
    assert.equal(await submit(`awk '${line} { found = 1 } END { exit !found }' /proc/memory`), 0, line);
  }
  for (const [command, why] of [
    [`prlimit | grep -qx 'AS address space limit ${limit}'`, "a process's limit"],
    ["prlimit --as=1G prlimit | grep -qx 'AS address space limit 1073741824 bytes'", "a command's own limit"],
    ["prlimit --as=1G cat /proc/memory | grep -Eq '^[0-9]+ [0-9]+ 1073741824 unshared$'", "an unshared memory up to its limit"],
    ["prlimit --as=unlimited prlimit | grep -qx 'AS address space limit unlimited'", "no limit"],
  ]) assert.equal(await submit(command), 0, why);
});

await browserTest("memory settings", { image: "default", server: { handle } }, async ({ open }) => {
  // boot() resolves to the handle after the page says it is ready.
  const { page, submit } = await open({ path: "/memory-embed", prompt: null });
  await page.waitForFunction(() => globalThis.__dolly);
  await page.evaluate(() => __dolly.waitForInteractiveTerminal(/\$\s*$/, "shell"));
  for (const [command, why] of [
    ["grep -qx 'kernel [0-9]* 2147483648' /proc/memory", "the kernel's ceiling"],
    ["grep -qx 'limit 268435456' /proc/memory", "the limit processes start with"],
    ["prlimit | grep -qx 'AS address space limit 268435456 bytes'", "a process's limit"],
  ]) assert.equal(await submit(command), 0, why);
});
