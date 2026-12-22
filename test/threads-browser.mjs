import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { browserTest, workbench } from "./browser.mjs";
import { DOLLY_THREADS_ABI_DIGEST } from "../host/threads/abi.mjs";
import { siteReference } from "../page/static-asset.mjs";
import catalog from "../dist/dolly-images.json" with { type: "json" };

// The shell, its tools and curl without Git, whose asyncs are threads: an
// image that declares no threads@0, built by the page.
const unthreaded = ["core", "posix", "display", "curl"].map(name => catalog.images.find(({ image }) => image === name));
const unthreadedImage = { path: "/custom/rebuild/", setup: async page => {
  await page.addInitScript(recipe => sessionStorage.setItem("dolly-custom-source", recipe), ["DOLLY 8", "APPLICATION unthreaded",
    ...new Set(["runtime@0", "display@0", "input@0", ...unthreaded.flatMap(({ hostRequirements }) => hostRequirements)]
      .map(module => `REQUIRES HOST ${module}`)),
    ...unthreaded.map(({ dollyfile, sha256 }) => `INSTALL ${siteReference(dollyfile)} ${sha256}`),
    "ENTRY /bin/foreground -i /bin/slop", ""].join("\n"));
} };
const fixtures = Object.fromEntries(["threads-pthread.c", "threads-cpp.cpp", "threads-quota.c", "process-exec.c", "threads-grown.c"]
  .map(name => [name, `test/fixtures/${name}`]));
const sourceOverrides = new Map();
const probe = "/fixture/process-wrong-call.wasm";
let valid;
await browserTest("threads", { image: "system", server: { fixtures, sourceOverrides } }, async ({ server, open }) => {
  const policy = { rules: [{ origin: server.origin, pathPrefix: "/fixture/", methods: ["GET"] }] };
  const { page, submit, text, waitForText } = await open({ ...await workbench(), policy });
  const run = async command => assert.equal(await submit(command), 0, `${command}\n${await text()}`);
  const errors = [];
  page.on("pageerror", error => errors.push(error.message));

  // Compilation and thread startup use retained bytes only.
  for (const [compiler, source, marker] of [["cc", "threads-pthread.c", "PTHREAD-OK"],
    ["c++", "threads-cpp.cpp", "STD-THREAD-OK"], ["cc", "threads-quota.c", "THREAD-QUOTA-OK"]]) {
    await run(`curl -fsS ${server.origin}/fixture/${source} -o /tmp/${source}`);
    const requests = [], record = request => { if (/^https?:/.test(request.url())) requests.push(request.url()); };
    page.context().on("request", record);
    await page.context().route("**/*", route => route.abort());
    try {
      await run(`${compiler} -O1 -pthread /tmp/${source} -o /tmp/${source}.wasm && /tmp/${source}.wasm`);
      assert.deepEqual(requests, [], "compilation and thread startup made HTTP requests");
    } finally {
      await page.context().unroute("**/*");
      page.context().off("request", record);
    }
    assert.ok((await text()).includes(marker), marker);
  }
  // A thread fills a page another thread grew the memory by, at once.
  await run(`curl -fsS ${server.origin}/fixture/threads-grown.c -o /tmp/grown.c && cc -O1 -pthread /tmp/grown.c -o /tmp/grown && /tmp/grown`);
  const threaded = "/tmp/threads-pthread.c.wasm";
  // Ending a process terminates the Workers of its remaining threads, and the
  // browser reports nothing for them (Firefox 155 does for a Worker inside a
  // WebAssembly.promising call, page/process-supervisor.mjs).
  const reports = [];
  page.on("console", message => { if (message.type() === "error") reports.push(message.text()); });
  await run(`${threaded} --main-exit && test -f /tmp/last-thread`);
  const busy = submit(`${threaded} --busy`);
  await waitForText(/THREADS-BUSY/);
  await page.locator("#keyboard").focus();
  await page.keyboard.press("Control+c");
  assert.equal(await busy, 130);
  await run(threaded);
  // A thread other than the first execs: the process, its other thread gone,
  // runs the new program.
  await run(`curl -fsS ${server.origin}/fixture/process-exec.c -o /tmp/process-exec.c && cc -O0 -pthread /tmp/process-exec.c -o /tmp/exec`);
  assert.equal(await submit("/tmp/exec thread"), 43);

  // What cc links, the loader runs: the raw thread interface needs a thread
  // entry, so linking it without one fails instead of producing a refused program.
  sourceOverrides.set(probe, "#include <dolly/threads.h>\nint main(void) { return dolly_thread_self() <= 0; }\n");
  await run(`curl -fsS ${server.origin}${probe} -o /tmp/self.c`);
  assert.notEqual(await submit("cc /tmp/self.c -o /tmp/self-without-entry"), 0, "linked a thread client without an entry");
  await run("test ! -e /tmp/self-without-entry && cc -pthread /tmp/self.c -o /tmp/self && /tmp/self");

  assert.deepEqual(reports, []);

  // A thread's process exit or trap ends the whole process, and a threaded
  // program's abort ends it by SIGABRT (the libc of -pthread is its own
  // archive); the shell survives.
  sourceOverrides.set(probe, "#include <pthread.h>\n#include <stdlib.h>\n" +
    "static void *body(void *exiting) { if (exiting) exit(37); __builtin_trap(); }\n" +
    "int main(int argc, char **argv) { if (argc > 1 && argv[1][0] == 'a') abort(); " +
    "pthread_t thread; pthread_create(&thread, 0, body, argc > 1 ? argv : 0); pthread_join(thread, 0); return 0; }\n");
  await run(`curl -fsS ${server.origin}${probe} -o /tmp/ending.c && cc -O1 -pthread /tmp/ending.c -o /tmp/ending`);
  assert.equal(await submit("/tmp/ending exit"), 37);
  assert.equal(await submit("/tmp/ending abort"), 128 + 6, "SIGABRT");
  assert.notEqual(await submit("/tmp/ending"), 0);
  await run("printf alive > /tmp/alive && test $(cat /tmp/alive) = alive");

  // An exit runs no destructor of the frames it leaves, which the landing pads of
  // C++ and of Rust's unwinding library would run for an exception: on a thread
  // whose main thread joins it, and on the main thread of an unthreaded program.
  sourceOverrides.set(probe, "#include <pthread.h>\n#include <stdlib.h>\n#include <unistd.h>\n" +
    "struct guard { ~guard() { for (;;) pause(); } };\n" +
    "static void *body(void *) { guard left; exit(37); }\n" +
    "int main(int argc, char **) { pthread_t thread; if (argc > 1) body(0);\n" +
    "  pthread_create(&thread, 0, body, 0); pthread_join(thread, 0); return 0; }\n");
  await run(`curl -fsS ${server.origin}${probe} -o /tmp/caught.cpp && c++ -O1 -pthread /tmp/caught.cpp -o /tmp/caught` +
    " && c++ -O1 -x c++ /tmp/caught.cpp -o /tmp/caught-unthreaded");
  // A program the exit left running is ended by timeout's deadline, with the status it exited with.
  for (const command of ["/tmp/caught", "/tmp/caught-unthreaded main"]) {
    const started = performance.now();
    assert.equal(await submit(`timeout 20 ${command}`), 37, command);
    assert.ok(performance.now() - started < 10_000, `${command} ran on after its exit`);
  }

  // Threads that finish while their process exits leave the exit status intact.
  sourceOverrides.set(probe, "#include <pthread.h>\n#include <stdlib.h>\n" +
    "static void *body(void *unused) { return unused; }\n" +
    "int main(void) { pthread_t thread; for (int i = 0; i < 8; ++i) pthread_create(&thread, 0, body, 0); exit(37); }\n");
  await run(`curl -fsS ${server.origin}${probe} -o /tmp/racing.c && cc -O1 -pthread /tmp/racing.c -o /tmp/racing`);
  for (let round = 0; round < 10; ++round) assert.equal(await submit("/tmp/racing"), 37, `round ${round}`);

  // An exit that waits for a signalled child still ends a thread that parks meanwhile.
  sourceOverrides.set(probe, "#include <pthread.h>\n#include <signal.h>\n#include <stdlib.h>\n#include <unistd.h>\n#include <dolly/runtime.h>\n" +
    "static void handled(int number) { (void)number; }\n" +
    "static void *park(void *unused) { for (;;) usleep(1000); return unused; }\n" +
    "int main(int argc, char **argv) {\n" +
    "  if (argc > 1) { signal(SIGTERM, handled); if (write(1, \"R\", 1) != 1) return 1; pause(); usleep(50000); return 0; }\n" +
    "  int ready[2]; char byte; pthread_t thread; char *child[] = {argv[0], \"child\", 0};\n" +
    "  if (pipe(ready)) return 1;\n" +
    "  const int pid = dolly_spawn(argv[0], 2, child, 0, ready[1], 2);\n" +
    "  if (pid < 0 || read(ready[0], &byte, 1) != 1 || pthread_create(&thread, 0, park, 0) || kill(pid, SIGTERM)) return 2;\n" +
    "  exit(37);\n}\n");
  await run(`curl -fsS ${server.origin}${probe} -o /tmp/leaving.c && cc -O1 -pthread /tmp/leaving.c -o /tmp/leaving`);
  for (let round = 0; round < 5; ++round) assert.equal(await submit("/tmp/leaving"), 37, `round ${round}`);

  // Thread executables must record the threads layout and export the child entry.
  const saved = page.waitForEvent("download");
  await run(`download ${threaded}`);
  await page.click("#downloads button");
  valid = await readFile(await (await saved).path());
  const digest = Buffer.from(DOLLY_THREADS_ABI_DIGEST, "hex");
  const incompatible = Buffer.from(valid), missingEntry = Buffer.from(valid);
  incompatible[incompatible.indexOf(digest)] ^= 1;
  missingEntry[missingEntry.indexOf("dolly_thread_start")] = "_".charCodeAt(0);
  for (const bytes of [incompatible, missingEntry]) {
    sourceOverrides.set(probe, bytes);
    await run(`curl -fsS ${server.origin}${probe} -o /tmp/threads-invalid`);
    assert.equal(await submit("/tmp/threads-invalid 2> /tmp/refused"), 126);
    await run("test $(wc -l < /tmp/refused) -eq 1 && grep -q 'thread' /tmp/refused");
  }
  assert.deepEqual(errors, []);
});

// An image that does not declare threads@0 refuses a thread executable.
await browserTest("threads refusal", { image: "system", browsers: ["chromium"], server: { fixtures, sourceOverrides } }, async ({ server, open }) => {
  const policy = { rules: [{ origin: server.origin, pathPrefix: "/fixture/", methods: ["GET"] }] };
  const denied = await open({ policy, ...unthreadedImage });
  sourceOverrides.set(probe, valid);
  assert.equal(await denied.submit(`curl -fsS ${server.origin}${probe} -o /tmp/threads-denied`), 0);
  assert.equal(await denied.submit("/tmp/threads-denied 2> /tmp/refused"), 126);
  assert.equal(await denied.submit("test $(wc -l < /tmp/refused) -eq 1 && grep -q 'threads@0' /tmp/refused"), 0,
    "the refusal names the module on the program's stderr");
  assert.equal(await denied.submit("printf alive > /tmp/alive && test -f /tmp/alive"), 0);
});
