// node libc/test/session.mjs [CASE...]: each case of libc/test/cases/, built on
// the host against Dolly's libc (libc/build-host.sh first) and in the session
// by the served release's cc against today's, runs both ways side by side and
// must exit 0 both ways: the cases state today's behaviour. Then the process
// checks: target-identity on a five-byte file, a pipe from today's libc to the
// new one and back, and Ctrl+C ending a program of the new one with 130.
import { execFileSync } from "node:child_process";
import { cpSync, mkdirSync, readdirSync, rmSync } from "node:fs";
import { basename, resolve } from "node:path";
import { fetchContract, inContainer, openSession, project } from "./dolly-session.mjs";

const cases = resolve(project, "libc/test/cases");
const chosen = process.argv.slice(2);
const names = chosen.length ? chosen
  : readdirSync(cases).filter(name => name.endsWith(".c")).map(name => basename(name, ".c")).sort();
const staging = resolve(project, "build/libc-test-cases");
rmSync(staging, { recursive: true, force: true });
mkdirSync(resolve(staging, "new"), { recursive: true });
cpSync(cases, resolve(staging, "cases"), { recursive: true });
cpSync(resolve(project, "libc/test/abort.c"), resolve(staging, "abort.c"));
// The image declares sockets@0 but installs no libdolly-sockets: today's cc
// takes its client from source.
cpSync(resolve(project, "host/sockets/client.c"), resolve(staging, "sockets/client.c"));
for (const header of ["sockets.h", "sockets-abi.h"])
  cpSync(resolve(project, "build/include/dolly", header), resolve(staging, "sockets/dolly", header));

await fetchContract();
const built = [...names.map(name => [name, `libc/test/cases/${name}.c`]),
  ["copy", "libc/test/copy.c"], ["abort", "libc/test/abort.c"], ["target-identity", "test/fixtures/target-identity.c"]];
// A case named for threads is built with -pthread, both ways; sockets with
// sockets@0's client; a modules* case with -rdynamic, and with -shared -DMODULE
// as the module it loads, NAME.so.
const flags = name => ["-O2", name.includes("threads") && "-pthread", name === "sockets" && "-ldolly-sockets",
  name.startsWith("modules") && "-rdynamic"].filter(Boolean).join(" ");
const module = (name, directory) => name.startsWith("modules") ? `-O2 -shared -DMODULE -o ${directory}/${name}.so` : "";
inContainer([...built.map(([name, source]) => `libc/test/cc.sh ${flags(name)} -o build/libc-test-cases/new/${name} ${source}`),
  ...names.filter(name => module(name)).map(name =>
    `libc/test/cc.sh ${module(name, "build/libc-test-cases/new")} libc/test/cases/${name}.c`)].join("\n"));
execFileSync("tar", ["-czf", "libc.tar.gz", "new", "cases", "abort.c", "sockets"], { cwd: staging });

const failures = [];
const check = (label, status, expected = 0) => {
  console.log(`${status === expected ? "pass" : "FAIL"} ${label}: ${status}`);
  if (status !== expected) failures.push(label);
};
const { browser, submit, lines, transfer, interrupted } = await openSession();
try {
  await transfer(resolve(staging, "libc.tar.gz"), "/tmp/libc.tar.gz");
  check("unpack", await submit("rm -rf /root/libc && mkdir -p /root/libc/old /root/libc/out && cd /root/libc && " +
    "gzip -dc /tmp/libc.tar.gz | tar -xf -"));
  for (const name of names) {
    const oldFlags = flags(name).replace("-ldolly-sockets", "-I sockets sockets/client.c");
    const compiled = await submit(`cd /root/libc && cc ${oldFlags} -o old/${name} cases/${name}.c > out/${name}.cc 2>&1` +
      (module(name) && ` && cc ${module(name, "old")} cases/${name}.c >> out/${name}.cc 2>&1`));
    check(`${name}, today's libc: cc`, compiled);
    if (compiled !== 0) for (const line of await lines(`/root/libc/out/${name}.cc`)) console.log(`  ${line}`);
    for (const libc of ["new", "old"]) {
      const status = await submit(`cd /root/libc && timeout 20 ./${libc}/${name} > out/${libc}-${name} 2>&1`);
      check(`${name}, ${libc === "new" ? "new libc" : "today's libc"}`, status);
      if (status !== 0) for (const line of await lines(`/root/libc/out/${libc}-${name}`)) console.log(`  ${line}`);
    }
  }
  check("target-identity", await submit("cd /root/libc && printf 12345 > five && ./new/target-identity five"));
  check("pipes between the libcs", await submit("cd /root/libc && echo old-libc | cat | ./new/copy | cat > piped && " +
    "test \"$(cat piped)\" = old-libc"));
  check("Ctrl+C ends a program", await interrupted("/root/libc/new/copy"), 130);
  for (const libc of ["new", "old"]) {
    check(`abort ends a program by SIGABRT, its handler run, ${libc}`, await submit(`cd /root/libc && ` +
      `{ test ${libc} = new || cc -o old/abort abort.c; } && ./${libc}/abort 2> aborted; status=$?; ` +
      `test "$(cat aborted)" = handled && test $status = 134`));
  }
} finally {
  await browser.close();
}
console.log(failures.length ? `${failures.length} failed: ${failures.join(", ")}` : "all passed");
process.exitCode = failures.length ? 1 : 0;
