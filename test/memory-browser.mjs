// The memory a page gives (host/runtime/runtime.mjs memorySettings): where it sets none, the kernel
// takes its 16 GiB and nothing limits a process, as always. A route's ?kernel-memory= and
// ?thread-memory= reach the kernel (/proc/memory) and the address limit (RLIMIT_AS) processes start
// with; prlimit runs a command with another, which its children inherit; a program without threads
// has an unshared memory, whose ceiling reserves nothing.
// Usage: node test/memory-browser.mjs [chromium|firefox ...]
import assert from "node:assert/strict";
import { browserTest } from "./browser.mjs";

const unlimited = "18446744073709551615";
await browserTest("memory", { image: "default" }, async ({ open }) => {
  const plain = await open();
  for (const line of ["kernel [0-9]* 17179869184", `limit ${unlimited}`, "shared 0 17179869184"]) {
    assert.equal(await plain.submit(`grep -qx '${line}' /proc/memory`), 0, line);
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
