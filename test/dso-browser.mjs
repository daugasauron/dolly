// Loadable modules and FFI in an image that declares dso@0: `system` with the
// module (and threads@0) added, since a test states what its programs need.
// What a program sees in an image without it is in host-modules-browser.mjs.
import assert from "node:assert/strict";
import { browserTest, runSteps, workbench } from "./browser.mjs";
import cppDso from "./cases/cpp-dso.json" with { type: "json" };

const fixtures = Object.fromEntries(["dso-check.c", "dso-library.c", "dso-cpp-check.cpp", "dso-cpp-library.cpp",
  "process-signals.c", "dso-threads.c", "dso-threads-library.cpp", "libc/modules.c", "libc/check.h"]
  .map(name => [name.replace("libc/", ""), `test/fixtures/${name}`]));
const served = { ...fixtures, ...cppDso.fixtures };
const sources = {
  // A library that records a module this image does not declare.
  "denied.c": `#include <dolly/host.h>
#include <dolly/gpu-abi.h>
#include <stdio.h>
DOLLY_HOST_REQUIRE(gpu, 1, DOLLY_GPU_ABI_DIGEST);
__attribute__((constructor)) static void enter(void) { FILE *file = fopen("/tmp/dso/entered", "w"); if (file) fclose(file); }
int probe(void) { return 37; }
`,
  "host.c": `#include <dlfcn.h>
#include <errno.h>
#include <string.h>
#include <dolly/dso.h>
#include <dolly/process.h>
int main(void) {
  void *library = dlopen("/tmp/dso/denied.so", RTLD_NOW);
  const char *error = dlerror();
  if (library != NULL || error == NULL || strstr(error, "gpu@1") == NULL) return 1;
  // An unknown handle is an error in the response; a response that cannot hold one an errno.
  dolly_dso_close_request request = {123456};
  dolly_dso_response response;
  if (dolly_process_call(DOLLY_DSO_CLOSE, &request, sizeof(request), &response, sizeof(response)) != sizeof(response) ||
      response.error != EBADF) return 2;
  return dolly_process_call(DOLLY_DSO_CLOSE, &request, sizeof(request), &response, 1) != -ENOBUFS;
}
`,
  // A weak function nothing defines: its address is null, and the library loads.
  "weak.c": `extern int absent(void) __attribute__((weak));
int present(void) { return absent ? absent() : 37; }
`,
  "weak-host.c": `#include <dlfcn.h>
int main(void) {
  void *library = dlopen("/tmp/dso/weak.so", RTLD_NOW);
  int (*present)(void) = library ? (int (*)(void))dlsym(library, "present") : 0;
  return present == 0 || present() != 37;
}
`,
  // dlopen of the name it is given, which a name without a slash is searched for.
  "search.c": `#include <dlfcn.h>
int main(int argc, char **argv) { return argc != 2 || !dlopen(argv[1], RTLD_NOW); }
`,
  // A throw no frame catches, in the main thread or another.
  "uncaught.cpp": `#include <stdexcept>
#include <thread>
int main(int argc, char **) {
  if (argc > 1) std::thread([] { throw std::runtime_error("no frame catches this"); }).join();
  throw std::runtime_error("no frame catches this");
}
`,
  "ffi.c": `#include <errno.h>
#include <stdint.h>
#include <dolly/dso.h>
#include <dolly/process.h>
static int sum(int left, int right) { return left + right; }
int main(void) {
  // FFI packets carry pointers of the process: a wrong size or a wild one is an errno.
  if (dolly_process_call(DOLLY_FFI_CALL, NULL, 0, NULL, 0) != -EINVAL) return 1;
  dolly_ffi_call_request wild = {0};
  if (dolly_ffi_call(&wild) != -EFAULT) return 2;
  wild.cif = UINT64_MAX;
  if (dolly_ffi_call(&wild) != -EFAULT) return 3;
  const dolly_ffi_closure_prep_request closure = {8, UINT64_MAX};
  if (dolly_ffi_closure_prep(&closure) != -EINVAL) return 4;
  // A well-formed call (libffi's wasm64 cif of two ints) reaches its target.
  struct { uint64_t size; uint16_t alignment, type; uint64_t elements; } ffi_int = {4, 4, 1, 0};
  uint64_t argument_types[2] = {(uint64_t)&ffi_int, (uint64_t)&ffi_int};
  struct { uint32_t abi, nargs; uint64_t argument_types, return_type; uint32_t bytes, flags, fixed; } cif =
      {2, 2, (uint64_t)argument_types, (uint64_t)&ffi_int, 0, 0, 2};
  int left = 30, right = 12;
  uint64_t values[2] = {(uint64_t)&left, (uint64_t)&right}, result = 0;
  const dolly_ffi_call_request call = {(uint64_t)&cif, (uint64_t)(uintptr_t)sum, (uint64_t)&result, (uint64_t)values};
  return dolly_ffi_call(&call) != 0 || (int)result != 42;
}
`,
  // No host and no FFI client: the library a host loads above stays closed to it.
  "caller.c": `#include <dlfcn.h>
#include <errno.h>
#include <dolly/dso-abi.h>
#include <dolly/process.h>
int main(void) {
  char packet[16] = {0}, reply[256];
  errno = 0;
  if (dlopen("/tmp/dso/dso-library.so", RTLD_NOW) != NULL || errno != ENOSYS || dlerror() == NULL) return 1;
  return dolly_process_call(DOLLY_DSO_OPEN, packet, sizeof(packet), reply, sizeof(reply)) != -ENOSYS;
}
`,
  // A program using threads@0 that hosts no libraries calls functions from any
  // thread, and makes no closure.
  "threaded.c": `#include <errno.h>
#include <pthread.h>
#include <stdint.h>
#include <dolly/dso.h>
static int sum(int left, int right) { return left + right; }
static void *call_sum(void *argument) {
  struct { uint64_t size; uint16_t alignment, type; uint64_t elements; } ffi_int = {4, 4, 1, 0};
  uint64_t argument_types[2] = {(uint64_t)&ffi_int, (uint64_t)&ffi_int};
  struct { uint32_t abi, nargs; uint64_t argument_types, return_type; uint32_t bytes, flags, fixed; } cif =
      {2, 2, (uint64_t)argument_types, (uint64_t)&ffi_int, 0, 0, 2};
  int left = 30, right = 12;
  uint64_t values[2] = {(uint64_t)&left, (uint64_t)&right}, result = 0;
  const dolly_ffi_call_request call = {(uint64_t)&cif, (uint64_t)(uintptr_t)sum, (uint64_t)&result, (uint64_t)values};
  (void)argument;
  return (void *)(intptr_t)(dolly_ffi_call(&call) == 0 && (int)result == 42);
}
int main(void) {
  pthread_t thread;
  void *called = 0;
  if (!call_sum(0) || pthread_create(&thread, 0, call_sum, 0) || pthread_join(thread, &called) || !called) return 1;
  uint64_t closure[4] = {0}, code = 0;
  return dolly_ffi_closure_alloc((uint64_t)closure, &code) != -ENOTSUP;
}
`,
};
function handle(request, response, path, headers) {
  const body = path.startsWith("/fixture/") ? sources[path.slice("/fixture/".length)] : undefined;
  if (body === undefined) return false;
  response.writeHead(200, { ...headers, "content-type": "text/plain" }).end(body);
  return true;
}

await browserTest("dso", { image: "system", timeout: 300_000, server: { fixtures: served, handle } }, async ({ name: browser, server, open }) => {
  const loaderFetches = () => server.requests.get("/dist/dolly-process-dso.mjs") ?? 0;
  const before = loaderFetches();
  const { submit, text } = await open({ policy: { rules: [{ origin: server.origin, pathPrefix: "/fixture/", methods: ["GET"] }] },
    ...await workbench(cppDso.hosts, cppDso.packages) });
  const run = async command => assert.equal(await submit(command), 0, `${command}\n${await text()}`);
  // The loader arrives with the page, as the process Worker does, never with a program.
  const fetched = loaderFetches();
  assert.ok(fetched > before, "the image declares dso@0 and its loader was not fetched");
  await run("mkdir /tmp/dso && cd /tmp/dso");
  for (const name of [...Object.keys(fixtures), ...Object.keys(sources)]) await run(`curl -fsS ${server.origin}/fixture/${name} -o ${name}`);

  // A C and a C++ host load a library and call into it; both share one libc.
  await run("cc -O0 -shared dso-library.c -o dso-library.so && cc -O0 -rdynamic dso-check.c -o dso-check && ./dso-check /tmp/dso/dso-library.so");
  await run("c++ -O0 -shared dso-cpp-library.cpp -o dso-cpp-library.so && c++ -O0 -rdynamic dso-cpp-check.cpp -o dso-cpp-check && ./dso-cpp-check /tmp/dso/dso-cpp-library.so");
  assert.equal(await submit("./dso-check /tmp/dso/dso-library.so 37"), 37,
    "a DSO exits only its owning process through the shared libc provider");
  // A module and the program that loads it share one libc (test/fixtures/libc/modules.c).
  await run("cc -O1 -shared -DMODULE modules.c -o modules.so && cc -O1 -rdynamic modules.c -o modules && ./modules");
  // The libc's and libc++'s part of loading is the same in each browser: one shows it.
  if (browser === "chromium") {
    await runSteps(submit, cppDso);
    await run(`rm -rf ${cppDso.directory} && cd /tmp/dso`);
    // A host keeps one owner of signal state although -rdynamic roots all of libc.
    await run("cc -O0 -rdynamic process-signals.c -o signals && timeout 30 /tmp/dso/signals /tmp/dso");
  }
  // A library's own records are checked before it is entered, and packets are bounded.
  await run("cc -O1 -shared denied.c -o denied.so && cc -O1 -rdynamic host.c -o host && ./host && test ! -e /tmp/dso/entered");
  await run("cc -O1 -shared weak.c -o weak.so && cc -O1 -rdynamic weak-host.c -o weak-host && ./weak-host");
  // A name without a slash is searched for as musl's dynamic linker searches, never in the
  // working directory.
  await run("mkdir lib && cp weak.so lib/libsearched.so && cc -O1 -rdynamic search.c -o search");
  await run("cd / && LD_LIBRARY_PATH=/none:/tmp/dso/lib /tmp/dso/search libsearched.so");
  assert.equal(await submit("cd /tmp/dso/lib && /tmp/dso/search libsearched.so"), 1, "dlopen searched the working directory");
  await run("cd /tmp/dso && cc -O1 -rdynamic -Wl,-rpath,'$ORIGIN/lib' search.c -o searched && cd / && /tmp/dso/searched libsearched.so");
  await run("cd /tmp/dso");
  // A process that an exception no frame catches ends says so, in a host with its type and what().
  await run("c++ -O1 -pthread -rdynamic uncaught.cpp -o uncaught && c++ -O1 uncaught.cpp -o uncaught-plain");
  const uncaught = "an exception the program threw and none of its frames caught";
  for (const [command, said] of [["./uncaught", `${uncaught}: C++ St13runtime_error: no frame catches this`],
    ["./uncaught thread", `${uncaught}: C++ St13runtime_error: no frame catches this`], ["./uncaught-plain", uncaught]]) {
    assert.equal(await submit(`${command} 2> uncaught.err`), 126, command);
    await run(`grep -qF '${said}' uncaught.err`);
  }
  // FFI needs no host: a program that links its client is served.
  await run("cc -O1 ffi.c -o ffi && ./ffi");
  // A program that records nothing is served nothing, in this image too.
  await run("cc -O1 caller.c -o caller && ./caller");
  await run("cc -O1 -pthread threaded.c -o threaded && ./threaded");
  // A host using threads@0 places a library and a closure in every thread.
  await run("c++ -O1 -shared dso-threads-library.cpp -o dso-threads-library.so && " +
    "cc -O1 -pthread -rdynamic dso-threads.c -o dso-threads && ./dso-threads /tmp/dso/dso-threads-library.so");
  assert.equal(loaderFetches(), fetched, "a program fetched the loader");
});
