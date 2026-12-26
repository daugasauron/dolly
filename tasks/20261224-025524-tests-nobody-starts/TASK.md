# Fourteen Mojo test files are started by nothing, and twelve tests would run in the round with one command

- STATUS: CLOSED
- PRIORITY: 170
- TAGS: audit,test,mojo,cher,aretha,parked

## State
Found by running, 24 December 2026, at main c43b4bd9c. Nothing is changed. The runner below was tried in a copy of the files, natively, on the processor.

## The finding
What the round starts (`scripts/round.sh`, `stage_suites` and `stage_gpu`): `test/*.test.mjs`, `test/*.artifacts.mjs`, `demos/**/*.test.mjs`, `demos/**/*.artifacts.mjs`, `test/*-browser.mjs` and every `demos/*/…/test/*-browser.mjs`. Every file under a `test/` or `tests/` folder was compared with that, and with the names in all tracked code (`scratch-A5/orphans.py`). Started by nothing and named by no code:

| Files | What they are |
| --- | --- |
| `demos/aretha/test/` compositor, devices, glyphs, operations, triangles; `demos/cher/test/` cher-desk, phone-desk; `demos/tina/test/` device, bindings; `demos/whitney/test/text`; `demos/mojo-terminal/test/` terminal-paint, -keys, -mouse, -state (all `.mojo`) | **tests, with checks, never run** |
| `craft-latency.mjs`, `desktop-latency.mjs`, `apps-measure.mjs`, `measure-models.mjs`, `feel-measure.mjs` | measurements that print and judge nothing, as their first lines say. Right as they are |
| `demos/personas/…/tests/*.py` | content of the personas' exercises, not tests of Dolly |

So no `.mjs` test is forgotten. Two that are started never run, the persona tests (A5-persona-tests-never-run), and `webkit` runs only when named.

## Ways to reconcile
Recommended: `demos/run-mojo-tests.mjs` below, and one line in `stage_suites` of `scripts/round.sh`:

```sh
  node demos/run-mojo-tests.mjs || failed=1
```

- **How long:** 148 s for twelve files on two cores (the nine, `frame-times.mojo` from A5-mends-without-a-test, `text`, `terminal-paint`), nearly all of it compiling. The compiler keeps what it built: cher's desk took 25 s, then 4 s.
- **What must be there:** Mojo 1.2.0 for Linux, the version `demos/mojo/source-pins.sh` pins, named by `DOLLY_MOJO`. This PC has it: `/home/daug/dev/dolly/work/mojo-native/.venv/bin/mojo` (1.2 GB; the pip package `mojo` 1.2.0 with `max` 26.7.0). Also `cc`, and `stb_truetype.h` and the Iosevka font in `dist/static/default`, which the round's seed stage puts there. No graphics card, display or network.
- **Without a compiler it fails**, tried so: a round that skips them would again say nothing. `npm run test:source` stays free of it, so another machine needs no Mojo.
- **It does catch:** with 096630158 undone it exits 1 and names `frame-times.mojo`.
- **Not covered:** the graphics card, where the same files would run without the `cpu` line; and `terminal-keys`, `-mouse` and `-state`, which need libghostty-vt built for this PC. The runner leaves those three out by name.

Another way: build them inside Dolly in a browser test. That needs no native compiler and tests Dolly's own, but takes minutes of a browser's time; how many was not measured.

### `demos/run-mojo-tests.mjs`
```js
// The Mojo libraries' and managers' own tests (demos/*/test/*.mojo), each compiled and run on this machine's
// CPU: node demos/run-mojo-tests.mjs [DEMO...]. DOLLY_MOJO names the compiler, Mojo 1.2.0 (else `mojo`).
import { spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";

const root = join(import.meta.dirname, ".."), work = mkdtempSync(join(tmpdir(), "dolly-mojo-"));
const named = process.argv.slice(2), font = join(root, "dist/static/default/IosevkaTerm-SemiBold.ttf");
// terminal-keys, -mouse and -state need libghostty-vt, which only the image ghostty-build makes.
const tests = ["aretha", "cher", "mojo-terminal", "tina", "whitney"].filter(demo => !named.length || named.includes(demo))
  .flatMap(demo => readdirSync(join(root, "demos", demo, "test")).filter(name => name.endsWith(".mojo"))
    .map(name => `demos/${demo}/test/${name}`)).filter(path => !/terminal-(keys|mouse|state)\.mojo$/.test(path));
// tina computes on the CPU, whatever card this machine has.
mkdirSync(join(work, ".config/tina"), { recursive: true });
writeFileSync(join(work, ".config/tina/device"), "cpu\n");
const run = (command, words) => spawnSync(command, words, { cwd: root, stdio: "inherit", env: { ...process.env, HOME: work } }).status === 0;
const glyphs = join(work, "glyphs.o"), failed = [];
if (!run("cc", ["-O2", "-fPIC", "-c", "-I", "dist/static/default", "demos/whitney/glyphs.c", "-o", glyphs])) failed.push("glyphs.c");
for (const path of tests) {
  const started = performance.now(), program = join(work, "test");
  const libraries = ["aretha", "tina", "cher", "whitney", "mojo-terminal"].flatMap(demo => ["-I", `demos/${demo}`]);
  const passed = run(process.env.DOLLY_MOJO ?? "mojo", ["build", ...libraries, path, "-Xlinker", glyphs, "-Xlinker", "-lm", "-o", program]) &&
    run(program, [font]);
  console.log(`== ${path}: ${((performance.now() - started) / 1000).toFixed(0)} s, ${passed ? "passed" : "FAILED"}`);
  if (!passed) failed.push(path);
}
rmSync(work, { recursive: true });
console.log(`mojo tests: ${failed.length ? `FAILED ${failed.join(", ")}` : `all ${tests.length} passed`}`);
process.exitCode = failed.length || !tests.length ? 1 : 0;
```

## Done when
The round's `suites.log` has "mojo tests: all 12 passed", and undoing 5a79f6fb3 in a copy makes that stage fail.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
