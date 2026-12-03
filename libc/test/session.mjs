// node libc/test/session.mjs [CASE...]: each case of libc/test/cases/, built on
// the host against Dolly's libc (libc/build-host.sh first) and in the session
// by the served release's cc against today's, runs both ways side by side and
// must exit 0 both ways: the cases state today's behaviour. Then the process
// checks: target-identity on a five-byte file, a pipe from today's libc to the
// new one and back, Ctrl+C ending a program of the new one with 130, abort,
// and test/'s thread programs on the new libc.
import { execFileSync } from "node:child_process";
import { cpSync, mkdirSync, readdirSync, rmSync, writeFileSync } from "node:fs";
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
// Today's libc has no socket calls of its own: the release's image declares
// sockets@0 but installs no libdolly-sockets, so today's cc takes that
// module's client and headers from the release's source.
mkdirSync(resolve(staging, "sockets/dolly"), { recursive: true });
for (const file of ["client.c", "dolly/sockets.h", "dolly/sockets-abi.h"])
  writeFileSync(resolve(staging, "sockets", file),
    execFileSync("git", ["show", `v0.1.9:host/sockets/${basename(file)}`], { cwd: project }));

await fetchContract();
const built = [...names.map(name => [name, `libc/test/cases/${name}.c`]),
  ["copy", "libc/test/copy.c"], ["abort", "libc/test/abort.c"], ["target-identity", "test/fixtures/target-identity.c"],
  ...["threads-pthread", "threads-quota", "threads-grown"].map(name => [name, `test/fixtures/${name}.c`]),
  ["threads-churn", "test/fixtures/thread-churn.c"], ["serial", "test/fixtures/process-serial-threads.c"]];
// A case named for threads is built with -pthread, both ways; a modules* case
// with -rdynamic, and with -shared -DMODULE as the module it loads, NAME.so;
// sockets, by today's cc, with sockets@0's client.
const flags = name => ["-O2", name.includes("threads") && "-pthread",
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
    // Today's libc (v0.1.9's) has no vfork: that case is the new libc's alone,
    // and its children that exit without exec need a kernel with SPAWN_EXITED.
    const sides = name === "vfork" ? ["new"] : ["new", "old"];
    const oldFlags = name === "sockets" ? `${flags(name)} -I sockets sockets/client.c` : flags(name);
    const compiled = sides.includes("old") ? await submit(`cd /root/libc && cc ${oldFlags} -o old/${name} ` +
      `cases/${name}.c > out/${name}.cc 2>&1` +
      (module(name) && ` && cc ${module(name, "old")} cases/${name}.c >> out/${name}.cc 2>&1`)) : 0;
    if (sides.includes("old")) check(`${name}, today's libc: cc`, compiled);
    if (compiled !== 0) for (const line of await lines(`/root/libc/out/${name}.cc`)) console.log(`  ${line}`);
    for (const libc of sides) {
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
  // The thread programs of test/ (threads-browser, thread-workers-browser,
  // process.json) on the new libc, with the checks those tests make.
  for (const [name, marker] of [["threads-pthread", "PTHREAD-OK"], ["threads-quota", "THREAD-QUOTA-OK"]]) {
    // threads-quota spawns its argv[0], which dolly_spawn takes absolute only.
    const status = await submit(`cd /root/libc && /root/libc/new/${name} > out/${name} 2>&1 && grep -q ${marker} out/${name}`);
    check(name, status);
    if (status !== 0) for (const line of await lines(`/root/libc/out/${name}`)) console.log(`  ${line}`);
  }
  check("threads-grown", await submit("cd /root/libc && ./new/threads-grown"));
  check("threads-pthread --main-exit", await submit("rm -f /tmp/last-thread && /root/libc/new/threads-pthread --main-exit && " +
    "test -f /tmp/last-thread"));
  check("threads-pthread --busy ends by Ctrl+C", await interrupted("/root/libc/new/threads-pthread --busy"), 130);
  check("thread-churn", await submit("cd /root/libc && ./new/threads-churn 100 > out/churn && " +
    "grep -qx '200 threads started and ended' out/churn"));
  check("process-serial-threads, without -pthread", await submit("timeout 30 /root/libc/new/serial"));
} finally {
  await browser.close();
}
console.log(failures.length ? `${failures.length} failed: ${failures.join(", ")}` : "all passed");
process.exitCode = failures.length ? 1 : 0;
