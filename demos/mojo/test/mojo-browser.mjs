// The Mojo compiler built inside Dolly and MAX's packages (the mojo and max packages), installed
// into default with gpu@0 enabled: the programs of demos/mojo/target run: the standard library,
// coroutines, kernels that upstream's DeviceContext launches on WebGPU (over pointers and
// layout's TileTensors) and that print, and upstream's own two GPU hellos as written. Where the
// page has no adapter, a program finds no device and its context raises. Frames a program shows
// with enqueue_present are checked with a GPU window: headless Chrome's software adapter loses
// its device drawing on the page's canvas.
// Usage: node demos/mojo/test/mojo-browser.mjs
// Headless Chrome has a software adapter. With a GPU window on DISPLAY, Chrome
// and the installed Firefox run it on the GPU as well.
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { chromium } from "playwright-core";
import { launchInstalledFirefox } from "../../../test/browser.mjs";
import { gpuAdapterMocks, startBrowserServer } from "../../../test/browser-server.mjs";
import { shellPrompt, writeCommand } from "../../browser.mjs";
import { sourcePins } from "../../../scripts/upstreams.mjs";

const root = new URL("../../../", import.meta.url);
const programs = ["hello", "library", "tasks", "saxpy", "kernels", "mandelbrot", "output", "shared", "tiles", "present", "fallback"];
const upstream = ["hello_writing", "gpu_hello"];
const notebooks = `.cache/modular-${(await sourcePins(root.pathname)).get("MODULAR").commit}/Mojo/docs/site/code/tools/notebooks`;
// The image has no network edge: the programs are written into the session.
const sources = Object.fromEntries(await Promise.all([...upstream.map(name => [name, `${notebooks}/${name}.mojo`]),
  ...programs.map(name => [name, `demos/mojo/target/test/fixtures/${name}.mojo`])].map(async ([name, path]) => [name, await readFile(new URL(path, root), "utf8")])));
const launches = { "headless chromium": () => chromium.launch({ channel: "chrome", headless: true,
  args: ["--no-sandbox", "--disable-gpu", "--enable-unsafe-webgpu"] }) };
if (!process.env.DISPLAY) console.log("mojo: firefox skipped: Firefox has WebGPU only in a window on DISPLAY");
if (process.env.DISPLAY) {
  launches.chromium = () => chromium.launch({ channel: "chrome", headless: false,
    args: ["--no-sandbox", "--ozone-platform=x11", "--enable-unsafe-webgpu", "--use-angle=vulkan", "--enable-features=Vulkan"] });
  launches.firefox = () => launchInstalledFirefox();
}

// default booted in a new page of browser, gpu@0 enabled and max installed in /tmp/mojo-test:
// the page and a run(command, status) that asserts the command's status.
async function session(server, browser, name) {
  const page = await (await browser.newContext()).newPage();
  await page.goto(`${server.origin}/default/`);
  await page.waitForFunction(() => ["ready", "failed"].includes(document.documentElement.dataset.dollyStatus), null, { timeout: 180_000 });
  assert.equal(await page.evaluate(() => document.documentElement.dataset.dollyStatus), "ready", await page.locator("#bootstrap-log").textContent());
  await page.evaluate(([source, flags]) => __dolly.waitForInteractiveTerminal(new RegExp(source, flags), "terminal prompt", 0),
    [shellPrompt.source, shellPrompt.flags]);
  const run = async (command, status = 0) => assert.equal(await page.evaluate(command => __dolly.submit(command), command), status,
    `${name}: ${command}\n${await page.evaluate(() => __dolly.visibleTerminalText())}\n${await page.evaluate(() => __dolly.gpu.error ?? "")}`);
  await run("nena enable gpu && amy install max > /tmp/amy.log 2>&1 && mkdir /tmp/mojo-test && cd /tmp/mojo-test");
  return { page, run };
}

// No adapter, as where the browser has no WebGPU: no device, and the context raises.
const noAdapter = await startBrowserServer(root.pathname, "default",
  { sourceOverrides: new Map([await gpuAdapterMocks("gpu-no-adapter.mjs")]) });
try {
  const browser = await launches["headless chromium"]();
  try {
    const { run } = await session(noAdapter, browser, "no adapter");
    await run(`${writeCommand("fallback.mojo", sources.fallback)} && mojo build fallback.mojo`);
    await run("./fallback | grep -q '^MOJO-DEVICES 0 none: '");
  } finally {
    await browser.close();
  }
} finally {
  await noAdapter.close();
}

const server = await startBrowserServer(root.pathname, "default");
try {
  for (const [name, launch] of Object.entries(launches)) {
    const browser = await launch();
    try {
      const { page, run } = await session(server, browser, name);
      await run("mojo --version | grep -q '^Mojo 1\\.2\\.0 '");
      for (const program of programs) {
        await run(`${writeCommand(`${program}.mojo`, sources[program])} && mojo build ${program}.mojo`);
      }
      await run("./hello | grep -qx 'hello from mojo'");
      await run("./library one | grep -qx 'MOJO-LIBRARY 6 5 29 True 2 7.25 True'");
      await run("./tasks | grep -qx 'MOJO-TASKS 33 6'");
      await run("./saxpy | grep -qx 'MOJO-GPU webgpu 1000 1998.5'");
      await run("./kernels | grep -qx 'MOJO-KERNELS wrong: 0 0 0 0 4898230'");
      for (const program of upstream) {
        await run(`${writeCommand(`${program}.mojo`, sources[program])} && mojo build ${program}.mojo`);
      }
      await run("./hello_writing | grep -qx 'GPU responded: 👋, 🔥'");
      await run("./gpu_hello | grep -qx 'Hello from the GPU'");
      // Each thread's line, the message of the assertion that ends thread 2, and what the others then stored.
      await run("./output > output.txt && grep -qx 'thread 1 of 3 holds 1.25' output.txt" +
        " && grep -q 'Assert Error: thread 2 stops here$' output.txt && grep -qx 'MOJO-OUTPUT \\[-1.0, -1.0, 2.25\\]' output.txt");
      await run("./shared | grep -qx 'MOJO-SHARED wrong: 0 of 8 fewest marks 256'");
      await run("./mandelbrot > set.txt && grep -q '^ *[.:=+*#%@-]*@\\{40\\}' set.txt && grep -qx 'MOJO-MATMUL wrong: 0 of 576 6.0' set.txt");
      await run("./fallback | grep -q '^MOJO-DEVICES 1 '");
      await run("./tiles | grep -qx 'MOJO-TILES 3072.0 wrong: 0 29056'");
      if (name !== "headless chromium") {
        const shown = await page.evaluate(() => __dolly.gpu.stats?.frames ?? 0);
        await run("./present | grep -qx 'MOJO-PRESENT 60 0xff0014f6'");
        assert.ok(await page.evaluate(() => __dolly.gpu.stats?.frames ?? 0) >= shown + 60, `${name}: 60 frames shown`);
      }
      // An object is what cc links; a package precompiled here is imported by name.
      await run("mojo build --emit object -o hello.o hello.mojo && cc hello.o -lmojo-rt -o hello-linked && ./hello-linked | grep -qx 'hello from mojo'");
      // A C archive, linked by mojo build through -Xlinker.
      await run(`${writeCommand("twice.c", "int twice(int x) { return 2 * x; }")} && cc -c twice.c && ar rcs libtwice.a twice.o && ` +
        writeCommand("callc.mojo", "from std.ffi import external_call\n\ndef main():\n    print(\"twice\", external_call[\"twice\", Int32](Int32(21)))\n"));
      await run("mojo build -Xlinker -L. -Xlinker -ltwice callc.mojo && ./callc | grep -qx 'twice 42'");
      await run("mkdir shapes && " + writeCommand("shapes/__init__.mojo", "def area(width: Int, height: Int) -> Int:\n    return width * height\n"));
      await run("mojo precompile -o shapes.mojoc shapes && rm -r shapes && " +
        writeCommand("room.mojo", "from shapes import area\n\ndef main():\n    print(\"area\", area(6, 7))\n"));
      await run("mojo build -I . room.mojo && ./room | grep -qx 'area 42'");
      // A type error and the commands that need a JIT or LLDB fail, and write nothing.
      await run(writeCommand("wrong.mojo", "def main():\n    var count: Int = \"three\"\n"));
      await run("mojo build wrong.mojo", 1);
      await run("test ! -e wrong && cd / && rm -r /tmp/mojo-test");
      await run("mojo run /dev/null", 1);
      // The refusal prints the line that does what was asked.
      await run("mojo run /dev/null 2>&1 | grep -q 'mojo build NAME.mojo && ./NAME'");
      await run("mojo repl", 1);
      console.log(`mojo: ${name} ${browser.version()} passed on ${await page.evaluate(() => __dolly.gpu.adapter)}`);
    } finally {
      await browser.close();
    }
  }
} finally {
  await server.close();
}
