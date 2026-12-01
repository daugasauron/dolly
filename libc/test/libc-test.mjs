// node libc/test/libc-test.mjs SOURCES OUTPUT: musl's libc-test against Dolly's libc
// (libc/build-host.sh first). SOURCES holds libc-test-nomath.tar.gz and
// libc-test-math.tar.gz; their Makefile builds the dynamic variant of every
// functional, regression, api, musl and math program on the host with
// libc/test/cc.sh and upstream's flags (less -frounding-math and -g, as the
// image measures today's libc), and each program runs under timeout 20 in a
// session of the served release. OUTPUT gets `result STATUS PATH` lines, as
// demos/libc-test measures today's libc, then each failure's first lines.
import { execFileSync } from "node:child_process";
import { existsSync, readFileSync, rmSync, mkdirSync, writeFileSync } from "node:fs";
import { resolve } from "node:path";
import { fetchContract, inContainer, openSession, project } from "./dolly-session.mjs";

const [sources, output] = process.argv.slice(2).map(path => resolve(path));
const tree = resolve(project, "build/libc-test");
rmSync(tree, { recursive: true, force: true });
mkdirSync(tree, { recursive: true });
for (const part of ["nomath", "math"]) execFileSync("tar", ["-xzf", `${sources}/libc-test-${part}.tar.gz`, "-C", tree]);
const upstream = readFileSync(resolve(tree, "config.mak.def"), "utf8").replace(/\n# glibc[^]*$/, "\n")
  .replace(" -frounding-math", "").replace(/^(CFLAGS|LDFLAGS) \+= -g\n/gm, "");
// LIBC_TEST_FLAGS (-pthread, as the baseline's second run) go to compile and link.
const extra = process.env.LIBC_TEST_FLAGS ?? "";
writeFileSync(resolve(tree, "config.mak"), `${upstream}CC = ${project}/libc/test/cc.sh\n` +
  "AR = /emsdk/upstream/bin/llvm-ar\nRANLIB = /emsdk/upstream/bin/llvm-ranlib\n" +
  (extra ? `CFLAGS += ${extra}\nLDFLAGS += ${extra}\n` : ""));

await fetchContract();
const programs = inContainer("make debug", { cwd: tree }).split(/\s+/)
  .filter(name => /^src\/(functional|regression|api|musl|math)\/.*\.exe$/.test(name) && !name.endsWith("-static.exe"));
writeFileSync(resolve(tree, "programs.txt"), programs.join("\n") + "\n");
inContainer(`make -k -j"$(nproc)" $(cat programs.txt) > build.log 2>&1 || true`, { cwd: tree });
const built = programs.filter(name => existsSync(resolve(tree, name)));
execFileSync("tar", ["-czf", "programs.tar.gz", "programs.txt", ...built], { cwd: tree });

const log = [];
const note = line => { console.log(line); log.push(line); };
note(`built ${built.length} of ${programs.length}`);
const { browser, submit, lines, transfer } = await openSession();
try {
  const started = Date.now();
  await transfer(resolve(tree, "programs.tar.gz"), "/tmp/libc-test.tar.gz");
  note(`transferred in ${Math.round((Date.now() - started) / 1000)} s`);
  await submit("rm -rf /root/libc-test && mkdir -p /root/libc-test && cd /root/libc-test && gzip -dc /tmp/libc-test.tar.gz | tar -xf -");
  const ran = Date.now();
  await submit("cd /root/libc-test && : > results.txt; for b in $(cat programs.txt); do if test -f $b; then " +
    "timeout 20 ./$b > $b.out 2>&1; echo \"$? $b\" >> results.txt; else echo \"nobuild $b\" >> results.txt; fi; done");
  note(`run in ${Math.round((Date.now() - ran) / 1000)} s`);
  const results = await lines("/root/libc-test/results.txt");
  for (const line of results) note(`result ${line}`);
  for (const line of results) {
    const [status, program] = line.trim().split(/\s+/);
    if (status === "0" || !program) continue;
    if (status === "nobuild") {
      const stem = resolve(tree, program.replace(/\.exe$/, ""));
      const errors = [`${stem}.o.err`, `${stem}.exe.ld.err`].filter(existsSync)
        .flatMap(path => readFileSync(path, "utf8").split("\n")).filter(text => /error|undefined/.test(text));
      for (const text of errors.slice(0, 4)) note(`  ${program}: ${text}`);
    } else {
      await submit(`head -4 /root/libc-test/${program}.out > /tmp/detail.txt`);
      for (const text of await lines("/tmp/detail.txt")) note(`  ${program}: ${text}`);
    }
  }
} finally {
  await browser.close();
  writeFileSync(output, log.join("\n") + "\n");
}
