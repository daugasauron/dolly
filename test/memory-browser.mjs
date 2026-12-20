// The memory a page gives (host/runtime/runtime.mjs memorySettings): where it sets none, the kernel
// takes its 16 GiB and nothing limits a process, as always; as an iPhone (webkit), whose browser
// cannot give the kernel 16 GiB, the kernel takes 4 GiB, processes start with a 512 MiB limit, and
// /proc/memory shows the room for shared memories, 16 GiB less WebKit's slide. A route's ?kernel-memory= and
// ?thread-memory= reach the kernel (/proc/memory) and the address limit (RLIMIT_AS) processes start
// with; prlimit runs a command with another, which its children inherit; a program without threads
// has an unshared memory, whose ceiling reserves nothing.
// Usage: node test/memory-browser.mjs [chromium|firefox|webkit ...] (webkit: as an iPhone, test/browser.mjs)
import assert from "node:assert/strict";
import { browserTest } from "./browser.mjs";

const defaults = {
  scarce: ["$1 == \"kernel\" && $3 == 4294967296", "$1 == \"limit\" && $2 == 536870912",
    "$1 == \"shared\" && $2 >= 15.5 * 2^30 && $2 <= 16 * 2^30 && $3 == 4294967296"],
  roomy: ["$1 == \"kernel\" && $3 == 17179869184", "$1 == \"limit\" && $2 == \"18446744073709551615\"",
    "$1 == \"shared\" && $2 == 0 && $3 == 17179869184"],
};
await browserTest("memory", { image: "default" }, async ({ name, open }) => {
  const plain = await open();
  for (const line of defaults[name === "webkit" ? "scarce" : "roomy"]) {
    assert.equal(await plain.submit(`awk '${line} { found = 1 } END { exit !found }' /proc/memory`), 0, line);
  }
  await plain.page.close();

  const { submit } = await open({ path: "/default/?kernel-memory=2G&thread-memory=256M" });
  for (const [command, why] of [
    ["grep -qx 'kernel [0-9]* 2147483648' /proc/memory", "the kernel's ceiling"],
    ["grep -qx 'limit 268435456' /proc/memory", "the limit processes start with"],
    ["prlimit | grep -qx 'AS address space limit 268435456 bytes'", "a process's limit"],
    ["prlimit --as=1G prlimit | grep -qx 'AS address space limit 1073741824 bytes'", "a command's own limit"],
    ["prlimit --as=1G cat /proc/memory | grep -Eq '^[0-9]+ [0-9]+ 1073741824 unshared$'", "an unshared memory up to its limit"],
    ["prlimit --as=unlimited prlimit | grep -qx 'AS address space limit unlimited'", "no limit"],
  ]) assert.equal(await submit(command), 0, why);
});
