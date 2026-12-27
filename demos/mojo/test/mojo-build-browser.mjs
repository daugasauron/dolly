// The Mojo compiler built inside Dolly (the mojo and max packages, installed into default): programs of
// the standard library and of coroutines run; an object is what cc links, and a C archive what mojo
// build links, its threads too; a package precompiled here is imported by name; a type error and the
// commands that need a JIT or LLDB fail and write nothing. Where the page has no adapter, a GPU program
// finds no device and its context raises. In Chrome alone: none of it is the browser's. Kernels:
// mojo-browser.mjs.
// Usage: node demos/mojo/test/mojo-build-browser.mjs
import { readFile } from "node:fs/promises";
import { gpuAdapterMocks } from "../../../test/browser-server.mjs";
import { demoTest, writeCommand } from "../../browser.mjs";

const program = async name => writeCommand(`${name}.mojo`, await readFile(new URL(`../target/test/fixtures/${name}.mojo`, import.meta.url), "utf8"));

// Four threads that all wait until the fourth has come: on fewer it never ends.
const threads = `#include <pthread.h>
static pthread_barrier_t all;
static void *run(void *unused) { pthread_barrier_wait(&all); return unused; }
int threads(void) {
  pthread_t started[4]; int count = 0;
  pthread_barrier_init(&all, 0, 4);
  for (int i = 0; i < 4; i++) if (pthread_create(&started[i], 0, run, 0)) return -1;
  for (int i = 0; i < 4; i++) count += !pthread_join(started[i], 0);
  return count;
}
`;

await demoTest("mojo", { image: "default", timeout: 600_000, launch: ["--enable-unsafe-webgpu"],
  server: { sourceOverrides: new Map([await gpuAdapterMocks("gpu-no-adapter.mjs")]) } }, async ({ open }) => {
  const { run } = await open();
  await run("nena enable gpu && amy install max > /tmp/amy.log 2>&1 && mkdir /tmp/mojo-test && cd /tmp/mojo-test");
  await run(`${await program("library")} && mojo build library.mojo && ./library one | grep -qx 'MOJO-LIBRARY 6 5 29 True 2 7.25 True'`);
  await run(`${await program("tasks")} && mojo build tasks.mojo && ./tasks | grep -qx 'MOJO-TASKS 33 6'`);
  await run(`${await program("fallback")} && mojo build fallback.mojo && ./fallback | grep -q '^MOJO-DEVICES 0 none: '`);
  await run(`${await program("hello")} && mojo build --emit object -o hello.o hello.mojo && cc hello.o -lmojo-rt -o hello-linked && ` +
    "./hello-linked | grep -qx 'hello from mojo'");
  await run(`${writeCommand("twice.c", "int twice(int x) { return 2 * x; }")} && cc -c twice.c && ar rcs libtwice.a twice.o && ` +
    writeCommand("callc.mojo", "from std.ffi import external_call\n\ndef main():\n    print(\"twice\", external_call[\"twice\", Int32](Int32(21)))\n"));
  await run("mojo build -Xlinker -L. -Xlinker -ltwice callc.mojo && ./callc | grep -qx 'twice 42'");
  await run(`${writeCommand("threads.c", threads)} && cc -O2 -pthread -c threads.c && ${writeCommand("threads.mojo",
    "from std.ffi import external_call\n\ndef main():\n    print(\"threads\", external_call[\"threads\", Int32]())\n")}`);
  await run("nena enable threads && MODULAR_MOJO_MAX_SHARED_LIBS=-lm,-pthread mojo build -Xlinker threads.o threads.mojo && ./threads | grep -qx 'threads 4'");
  await run("mkdir shapes && " + writeCommand("shapes/__init__.mojo", "def area(width: Int, height: Int) -> Int:\n    return width * height\n"));
  await run("mojo precompile -o shapes.mojoc shapes && rm -r shapes && " +
    writeCommand("room.mojo", "from shapes import area\n\ndef main():\n    print(\"area\", area(6, 7))\n"));
  await run("mojo build -I . room.mojo && ./room | grep -qx 'area 42'");
  await run(writeCommand("wrong.mojo", "def main():\n    var count: Int = \"three\"\n"));
  await run("mojo build wrong.mojo", 1);
  await run("test ! -e wrong");
  await run("mojo run /dev/null", 1);
  await run("mojo repl", 1);
});
