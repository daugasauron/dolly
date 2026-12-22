// Node API cases whose observations must be identical in Node and Janis.
// The browser test runs observe() in Node and serves the result; Janis runs
// `janis -m node-oracle.mjs ROOT ORIGIN` and compares its own observations.
import { execSync, spawn, spawnSync } from "node:child_process";
import crypto from "node:crypto";
import EventEmitter from "node:events";
import fs from "node:fs";
import fsp from "node:fs/promises";
import { constants as moduleConstants, createRequire, enableCompileCache } from "node:module";
import { BlockList } from "node:net";
import stream from "node:stream";
import { text } from "node:stream/consumers";
import { pathToFileURL } from "node:url";
import streamPromises from "node:stream/promises";
import util from "node:util";
import vm from "node:vm";

const outcome = async operation => {
  try { return { value: await operation() ?? null }; } catch (error) { return { name: error.name, code: error.code }; }
};
const sink = chunks => new stream.Writable({ write(chunk, _encoding, callback) { chunks.push(String(chunk)); callback(); } });

export async function observe(root) {
  fs.mkdirSync(`${root}/directory/child`, { recursive: true });
  const file = `${root}/file`, missing = `${root}/missing`;
  fs.writeFileSync(file, "0123456789");
  const readRange = options => new Promise((resolve, reject) => {
    let text = "";
    fs.createReadStream(file, options).on("data", chunk => { text += chunk; }).on("end", () => resolve(text)).on("error", reject);
  });
  const cases = {};
  cases.rmdir = [
    await outcome(() => fs.rmdirSync(file)), await outcome(() => fsp.rmdir(file)),
    await outcome(() => new Promise((resolve, reject) => fs.rmdir(file, error => error ? reject(error) : resolve()))),
    await outcome(() => fs.rmdirSync(`${root}/directory`)), fs.readFileSync(file, "utf8"),
  ];

  const piped = [];
  cases.pipeline = [
    await outcome(() => new Promise(resolve => stream.pipeline(stream.Readable.from(["a", "b"]),
      new stream.Transform({ transform(chunk, _encoding, callback) { callback(null, String(chunk).toUpperCase()); },
        flush(callback) { callback(null, "!"); } }),
      sink(piped), error => resolve([error?.code ?? null, piped.join("")])))),
    await outcome(() => streamPromises.pipeline(stream.Readable.from(["a"]), new stream.Writable({
      write(_chunk, _encoding, callback) { callback(Object.assign(new Error("sink failed"), { code: "E_SINK" })); } }))),
    await outcome(() => {
      const source = new stream.PassThrough();
      const pending = streamPromises.pipeline(source, sink([]));
      source.destroy(Object.assign(new Error("source failed"), { code: "E_SOURCE" }));
      return pending;
    }),
  ];
  const ended = sink([]);
  await new Promise(resolve => ended.end("x", resolve));
  const destroyed = new stream.Readable({ read() {} });
  const early = streamPromises.finished(destroyed);
  destroyed.destroy();
  cases.finished = [await outcome(() => streamPromises.finished(ended)), await outcome(() => early)];

  fs.mkdirSync(`${root}/require/helper`, { recursive: true });
  fs.writeFileSync(`${root}/require/helper.js`, "module.exports = 'file';");
  const conditions = `${root}/node_modules/condition-order`;
  fs.mkdirSync(conditions, { recursive: true });
  for (const name of ["node", "default"]) fs.writeFileSync(`${conditions}/${name}.cjs`, `module.exports = ${JSON.stringify(name)};`);
  fs.writeFileSync(`${conditions}/package.json`, JSON.stringify({ exports: {
    ".": { node: "./node.cjs", default: "./default.cjs" }, "./default-first": { default: "./default.cjs", node: "./node.cjs" } } }));
  fs.mkdirSync(`${root}/require/main/lib`, { recursive: true });
  fs.writeFileSync(`${root}/require/main/package.json`, JSON.stringify({ main: "lib/entry" }));
  fs.writeFileSync(`${root}/require/main/lib/entry.js`, "module.exports = 'main';");
  fs.writeFileSync(`${root}/require/main/index.js`, "module.exports = 'index';");
  fs.writeFileSync(`${root}/require/main/lib/up.js`, "module.exports = require('..');");
  const require = createRequire(`${root}/require/entry.cjs`);
  cases.require = [require("./helper"), require("condition-order"), require("condition-order/default-first"),
    require("./main"), require(`${root}/require/main`), require("./main/lib/up")];
  // util.parseArgs as build scripts call it (Chromium's minify_js.js): values, positionals and the errors' codes.
  const { parseArgs } = await import("node:util");
  const flags = { out: { type: "string", short: "o" }, quiet: { type: "boolean", short: "q" },
    file: { type: "string", multiple: true }, level: { type: "string", default: "3" } };
  cases.parseArgs = await Promise.all([["--out", "a", "-q", "x", "--file=1", "--file", "2"], ["-qo", "b", "--", "--out"], ["-ob"],
    ["--nope"], ["--out"], ["--quiet=1"]].map((args) => outcome(() => {
    const { values, positionals } = parseArgs({ args, options: flags, allowPositionals: true });
    return [Object.entries(values).sort(), positionals];
  })));
  cases.parseArgs.push(await outcome(() => parseArgs({ args: ["x"], options: flags }).positionals));
  const assert = (await import("node:assert")).default;
  cases.assert = await Promise.all([() => assert.ok(1), () => assert.ok(0, "no"), () => assert.equal(1, "1"), () => assert.equal(1, 2, "no")]
    .map((check) => outcome(check).then(({ value, name }) => value === undefined ? "throws" : value)));
  // Unicode-set expressions as Pi's TUI builds them: properties, set subtraction, emoji strings.
  cases.unicodeSets = await Promise.all([["^\\p{Mark}$", "\u0301"], ["^[\\p{Spacing_Mark}--[\\u1734]]$", "\u0903"],
    ["^[\\p{Spacing_Mark}--[\\u1734]]$", "\u1734"], ["^\\p{Default_Ignorable_Code_Point}+$", "\u200b\u2060"],
    ["^\\p{RGI_Emoji}$", "👍🏽"], ["^\\p{RGI_Emoji}$", "x"]].map(([pattern, text]) => outcome(() => new RegExp(pattern, "v").test(text))));
  // Bundles call it first thing (Pi's dist/bundle/cli.js); Janis has no cache to enable.
  cases.compileCache = [typeof enableCompileCache, Object.entries(moduleConstants.compileCacheStatus)];
  const url = pathToFileURL(file);
  cases.fileUrl = [await outcome(() => fs.readFileSync(url, "utf8")), fs.existsSync(url), await outcome(() => fs.statSync(url).size),
    await outcome(() => fsp.readFile(url, "utf8")),
    await new Promise(resolve => fs.readFile(url, "utf8", (error, value) => resolve(error?.code ?? value)))];

  const elapsed = process.hrtime(process.hrtime());
  cases.clocks = [performance.now() >= 0 && performance.now() < 3600e3, elapsed[0] === 0 && elapsed[1] >= 0];

  const graph = { date: new Date(5), map: new Map([[1, new Set([2])]]), bytes: Uint8Array.of(1, 2), missing: undefined };
  graph.self = graph;
  const copy = structuredClone(graph);
  cases.structuredClone = [
    copy !== graph && copy.self === copy && copy.date.getTime() === 5 && copy.map.get(1).has(2) && copy.bytes[1] === 2 && "missing" in copy,
    await outcome(() => structuredClone({ run() {} })), await outcome(() => structuredClone(Symbol("value"))),
  ];

  fs.writeFileSync(`${root}/binary`, Uint8Array.of(0, 255, 0xe3, 0x81, 10));
  cases.execSync = [[...execSync(`cat ${root}/binary`)], execSync(`cat ${root}/binary`, { encoding: "hex" })];

  fs.writeFileSync(`${root}/kept`, "kept");
  cases.copyFile = [
    await outcome(() => fs.copyFileSync(missing, `${root}/copy`)),
    await outcome(() => fs.copyFileSync(`${root}/directory`, `${root}/copy`)),
    await outcome(() => fs.copyFileSync(file, `${root}/kept`, fs.constants.COPYFILE_EXCL)),
    await outcome(() => fs.copyFileSync(file, `${root}/copy`, 8)),
    await outcome(() => fsp.copyFile(file, `${root}/copy`, fs.constants.COPYFILE_EXCL)),
    fs.readFileSync(`${root}/kept`, "utf8"), fs.readFileSync(`${root}/copy`, "utf8"),
  ];
  cases.access = [
    await outcome(() => fs.accessSync(file, fs.constants.R_OK | fs.constants.W_OK)),
    await outcome(() => fs.accessSync(file, 8)), await outcome(() => fs.accessSync(missing)),
  ];
  cases.chmod = [
    await outcome(() => fs.chmodSync(file, "644")), await outcome(() => fs.chmodSync(file, "xyz")),
    await outcome(() => fs.chmodSync(missing, 0o644)),
  ];
  const temporary = [fs.mkdtempSync(`${root}/temp-`), await fsp.mkdtemp(`${root}/temp-`)];
  cases.mkdtemp = [
    temporary[0] !== temporary[1] && temporary.every(path => /^temp-[A-Za-z0-9]{6}$/.test(path.slice(root.length + 1)) && fs.statSync(path).isDirectory()),
    await outcome(() => fs.mkdtempSync(`${missing}/temp-`)),
  ];
  cases.readStream = [
    await readRange({ start: 2, end: 4, encoding: "utf8" }), await readRange({ start: 8 }), await readRange("utf8"),
    await outcome(() => fs.createReadStream(file, { start: 5, end: 2 })), await outcome(() => fs.createReadStream(file, { start: -1 })),
  ];
  cases.writeStream = [
    await new Promise(resolve => fs.createWriteStream(`${root}/kept`, { flags: "wx" }).on("error", error => resolve(error.code)).end("lost")),
    await new Promise(resolve => fs.createWriteStream(`${root}/kept`, { flags: "a" }).on("finish", resolve).end("+")),
    fs.readFileSync(`${root}/kept`, "utf8"),
  ];
  cases.inspect = [function named() {}, () => {}, async function load() {}, function* walk() {}, class Point {}, class {}]
    .map(value => util.inspect(value));

  // The entry's format: CommonJS by default, ESM by extension, package type or syntax.
  const scripts = `${root}/scripts`;
  fs.mkdirSync(`${scripts}/typed`, { recursive: true });
  fs.writeFileSync(`${scripts}/common.js`, "console.log(typeof require, __filename === require('node:path').resolve('common.js'), " +
    "process.argv.slice(2).join(), require.main === module, this === module.exports, process.exitCode)");
  fs.writeFileSync(`${scripts}/syntax.js`, "import path from 'node:path'; console.log(path.sep, typeof require)");
  fs.writeFileSync(`${scripts}/typed/package.json`, JSON.stringify({ type: "module" }));
  fs.writeFileSync(`${scripts}/typed/main.js`, "import { here } from './where.js'; console.log(typeof require, " +
    "import.meta.url.endsWith('/typed/main.js'), import.meta.filename.endsWith('/typed/main.js'), here.endsWith('/typed'))");
  fs.writeFileSync(`${scripts}/typed/where.js`, "export const here = import.meta.dirname;");
  fs.writeFileSync(`${scripts}/thrower.cjs`, "'use strict';\nfunction fail() {\n  throw new Error('boom');\n}\nmodule.exports = fail;\n");
  const node = (args, input = "") => {
    const { status, stdout } = spawnSync(process.execPath, args, { cwd: scripts, input, encoding: "utf8" });
    return [status, stdout];
  };
  cases.entry = [
    node(["-e", "console.log(typeof require, typeof module, __filename, require('node:path').sep)"]),
    node(["-e", "import path from 'node:path'; console.log(path.sep, typeof require)"]),
    node(["-e", "console.log((await import('node:path')).sep)"]),
    node(["common.js", "a", "b"]), node(["syntax.js"]), node(["typed/main.js"]),
    node(["-"], "console.log(typeof require)"), node(["-"], "import path from 'node:path'; console.log(path.sep)"),
  ];
  cases.stdin = [
    node(["-e", "process.stdin.setEncoding('utf8'); process.stdin.on('readable', () => { let chunk; " +
      "while ((chunk = process.stdin.read()) !== null) console.log('read', JSON.stringify(chunk)); }); process.stdin.on('end', () => console.log('end'))"], "typed\n"),
    node(["-e", "process.stdin.unref(); process.stdin.on('data', () => console.log('data')); console.log('unreferenced')"], ""),
  ];
  // Node ignores SIGPIPE: a write to a pipe nobody reads fails with EPIPE where it
  // was made (console's quietly), and a child ended while its input is being
  // written fails only its stdin, as rts-arena's Pi players are ended.
  const unread = await new Promise(resolve => {
    const child = spawn(process.execPath, ["-e", "setTimeout(() => { console.log('quiet'); let thrown = null; " +
      "try { require('node:fs').writeSync(1, 'x'); } catch (error) { thrown = error.code; } " +
      "process.stdout.on('error', error => console.error(thrown, error.code)); process.stdout.write('y'); }, 200)"],
    { stdio: ["ignore", "pipe", "pipe"] });
    child.stdout.destroy();
    let stderr = "";
    child.stderr.on("data", chunk => { stderr += chunk; });
    child.on("close", (status, signal) => resolve([status, signal, stderr]));
  });
  const killed = [];
  for (let run = 0; run < 20; run++) killed.push(await new Promise(resolve => {
    const child = spawn(process.execPath, ["-e", "process.stdin.on('data', () => {})"], { stdio: ["pipe", "ignore", "inherit"] });
    const chunk = Buffer.alloc(16384, 65), more = () => { while (child.stdin.write(chunk)); child.stdin.once("drain", more); };
    child.stdin.on("error", () => {});
    more();
    setTimeout(() => child.kill("SIGTERM"), 100 + 5 * run);
    child.on("close", (status, signal) => resolve([status, signal]));
  }));
  cases.brokenPipe = [unread, killed];
  const watched = `${root}/watched`;
  fs.mkdirSync(watched);
  const watchEvents = [], fileChanges = [];
  const watcher = fs.watch(watched, (type, name) => watchEvents.push(`${type}:${name}`));
  fs.writeFileSync(`${watched}/file`, "x");
  fs.watchFile(`${watched}/file`, { interval: 100 }, (current, previous) => fileChanges.push([current.size, previous.size]));
  const settle = () => new Promise(resolve => setTimeout(resolve, 1300));
  await settle();
  fs.writeFileSync(`${watched}/file`, "longer");
  await settle();
  fs.unlinkSync(`${watched}/file`);
  await settle();
  watcher.close();
  fs.unwatchFile(`${watched}/file`);
  // A write truncates the file before it writes: a poll between the two sees it empty for a moment,
  // which Node and Janis catch or miss as their timers fall. That moment is left out.
  const changes = [];
  for (const change of fileChanges) {
    const last = changes.at(-1);
    if (last && last[0] === 0 && change[1] === 0 && change[0] !== 0) last[0] = change[0];
    else changes.push([...change]);
  }
  cases.watch = [[...new Set(watchEvents)].sort(), changes, await outcome(() => fs.watch(missing))];
  cases.exit = [
    node(["-e", "try { process.exit(3); } catch { console.log('caught'); }"]),
    node(["-e", "process.on('exit', code => { console.log('exit', code); process.exitCode = 9; }); setTimeout(() => process.exit(5), 5)"]),
    node(["-e", "process.on('exit', code => console.log('exit', code, process.exitCode)); process.exitCode = 4"]),
  ];
  cases.uncaught = [
    node(["-e", "Promise.reject(new Error('lost')); setTimeout(() => console.log('not reached'), 10)"]),
    node(["-e", "process.on('unhandledRejection', reason => console.log('rejected', reason.message)); Promise.reject(new Error('lost'))"]),
    node(["-e", "process.on('uncaughtException', (error, origin) => console.log(error.message, origin)); " +
      "setTimeout(() => { throw new Error('timer'); }, 1); setTimeout(() => console.log('after'), 20)"]),
  ];

  // Messages name the operation and path; stacks start with the message and
  // CommonJS frames name their own file and line.
  const thrown = operation => { try { operation(); } catch (error) { return error; } };
  const relative = value => String(value).replaceAll(root, "ROOT");
  const failure = thrown(() => require(`${scripts}/thrower.cjs`)());
  cases.errors = [
    ...[() => fs.readFileSync(missing), () => fs.renameSync(missing, `${root}/other`), () => fs.mkdirSync(root)]
      .map(thrown).map(error => [relative(error.message), relative(error.stack.split("\n")[0]), error.code, error.syscall]),
    failure.stack.split("\n")[0], /\/scripts\/thrower\.cjs:3:\d+\)$/.test(failure.stack.split("\n")[1]),
  ];

  fs.symlinkSync("file", `${root}/symbolic`);
  fs.writeFileSync(`${root}/long`, "0123456789");
  fs.truncateSync(`${root}/long`, 4);
  const handle = await fsp.open(`${root}/long`, "r+");
  await handle.truncate(2);
  await handle.sync();
  await handle.close();
  cases.links = [fs.readlinkSync(`${root}/symbolic`), await fsp.readlink(`${root}/symbolic`), fs.readFileSync(`${root}/long`, "utf8"),
    await outcome(() => fs.symlinkSync("file", `${root}/symbolic`)), await outcome(() => fs.readlinkSync(file))];

  const blocked = new BlockList();
  blocked.addSubnet("127.0.0.0", 8, "ipv4");
  blocked.addAddress("::1", "ipv6");
  blocked.addRange("10.0.0.1", "10.0.0.9");
  blocked.addSubnet("fe80::", 10, "ipv6");
  cases.blockList = [[["127.1.2.3", "ipv4"], ["128.0.0.1", "ipv4"], ["::1", "ipv6"], ["::ffff:127.0.0.1", "ipv6"],
    ["10.0.0.9", "ipv4"], ["10.0.0.10", "ipv4"], ["febf::1", "ipv6"], ["fec0::1", "ipv6"]].map(([address, type]) => blocked.check(address, type)),
  blocked.rules, await outcome(() => blocked.addAddress("10.0.0.256"))];

  const deep = { list: [1, { a: new Date(5) }], map: new Map([[{ k: 1 }, new Set([1, 2])]]), bytes: Uint8Array.of(1) };
  const same = { list: [1, { a: new Date(5) }], map: new Map([[{ k: 1 }, new Set([2, 1])]]), bytes: Uint8Array.of(1) };
  cases.deepEqual = [util.isDeepStrictEqual(deep, same), util.isDeepStrictEqual([1], ["1"]), util.isDeepStrictEqual({ a: 1 }, { a: 1, b: undefined }),
    util.isDeepStrictEqual(NaN, NaN), util.isDeepStrictEqual(0, -0), util.isDeepStrictEqual(new Set([{}]), new Set([{ x: 1 }])),
    await text(stream.Readable.from(["con", "sumed"]))];
  // Legacy constructors: Base.call(this) and util.inherits, as old packages do.
  function LegacyStream() { stream.call(this); }
  util.inherits(LegacyStream, stream);
  function LegacyEmitter() { EventEmitter.call(this); }
  util.inherits(LegacyEmitter, EventEmitter);
  const heard = [], legacyEmitter = new LegacyEmitter(), legacyStream = new LegacyStream();
  legacyEmitter.on("event", value => heard.push(value));
  legacyEmitter.emit("event", 1);
  legacyStream.on("data", value => heard.push(value));
  legacyStream.emit("data", 2);
  cases.legacy = [typeof stream, stream.Stream === stream, legacyStream instanceof EventEmitter, new stream.PassThrough() instanceof stream,
    typeof legacyStream.pipe, heard, typeof stream.promises.pipeline];
  cases.sha1 = [crypto.createHash("sha1").update("abc").digest("hex"), crypto.createHmac("sha1", "key").update("text").digest("base64")];

  // WHATWG streams: a transformer's start, transform and flush, and failures
  // of a transformer, a sink and a source reaching the other end.
  const collect = async readable => { const chunks = []; for await (const chunk of readable) chunks.push(chunk); return chunks; };
  const letters = () => new ReadableStream({ start(controller) { controller.enqueue("a"); controller.enqueue("b"); controller.close(); } });
  const written = [];
  await letters().pipeTo(new WritableStream({ write(chunk) { written.push(chunk); }, close() { written.push("closed"); } }));
  cases.webStreams = [
    await collect(letters().pipeThrough(new TransformStream({ start(controller) { controller.enqueue("["); },
      transform(chunk, controller) { controller.enqueue(chunk.toUpperCase()); }, flush(controller) { controller.enqueue("]"); } }))),
    await collect(letters().pipeThrough(new TransformStream())), written,
    await outcome(() => collect(new ReadableStream({ start(controller) { controller.enqueue("x"); } }).pipeThrough(new TransformStream({
      transform(_chunk, controller) { controller.error(Object.assign(new Error("idle"), { code: "E_IDLE" })); } })))),
    await outcome(() => letters().pipeTo(new WritableStream({ write() { throw Object.assign(new Error("sink"), { code: "E_SINK" }); } }))),
    await outcome(() => collect(new ReadableStream({ start(controller) { controller.error(Object.assign(new Error("source"), { code: "E_SOURCE" })); } })
      .pipeThrough(new TransformStream()))),
  ];

  // en-US in UTC, which Janis formats without ICU.
  const instants = [Date.UTC(2026, 9, 5, 14, 5, 9), Date.UTC(2001, 0, 1), Date.UTC(1999, 11, 31, 23, 59, 59)];
  const dateOptions = [{}, { hour: "numeric", minute: "2-digit" }, { weekday: "long", hour: "numeric", minute: "2-digit" },
    { weekday: "long", month: "short", day: "numeric", hour: "numeric", minute: "2-digit" }, { month: "short", day: "numeric", hour: "numeric", hour12: true },
    { weekday: "short", year: "numeric", month: "short", day: "numeric", hour: "numeric", minute: "2-digit", timeZoneName: "short" },
    { year: "numeric", month: "2-digit", day: "2-digit" }, { month: "long", year: "numeric" }, { hour: "2-digit", minute: "2-digit", second: "2-digit", hour12: false },
    { dateStyle: "full" }, { dateStyle: "medium", timeStyle: "short" }, { dateStyle: "short" }, { timeStyle: "medium" }];
  cases.intl = [
    ...instants.flatMap(instant => dateOptions.map(options => new Intl.DateTimeFormat("en-US", { ...options, timeZone: "UTC" }).format(instant))),
    ...instants.map(instant => new Date(instant).toLocaleString("en-US", { timeZone: "UTC" })),
    ...[undefined, { notation: "compact" }, { notation: "compact", maximumFractionDigits: 1, minimumFractionDigits: 1 }, { style: "percent" }]
      .flatMap(options => [0, 999, 1234, 99999, 999999, 1250000, -1234.5678, 0.000123, 1.005].map(number => Intl.NumberFormat("en-US", options).format(number))),
    ...["long", "short", "narrow"].flatMap(style => ["always", "auto"].flatMap(numeric => [[-1, "day"], [0, "second"], [5, "hour"], [-1, "month"], [2, "week"]]
      .map(([value, unit]) => new Intl.RelativeTimeFormat("en", { style, numeric }).format(value, unit)))),
    (12345.678).toLocaleString("en-US"), String(new Intl.Locale("en-US")),
  ];

  await observePrograms(root, cases);
  cases.webAssembly = await webAssembly();
  return JSON.parse(JSON.stringify(cases));
}

// What Node's programs, its test runners among them, count on beyond single calls.
async function observePrograms(root, cases) {
  // What console.log shows of a value, and of a format string.
  class Order { constructor() { this.id = 1; } get total() { return 2; } }
  const loop = { name: "loop", list: [1] };
  loop.self = loop;
  const failure = Object.assign(new TypeError("bad"), { stack: "TypeError: bad\n    at order (/app/order.js:1:1)", code: "E_ORDER", cause: "why" });
  const values = [{ a: 1, "b-c": [undefined, null, -0, 5n, Symbol("s")], d() {}, get e() { return 1; } }, "it's", ["it's", "a\nb"], new Map([[{ k: 1 }, new Set(["v"])]]),
    new Order(), [new Order()], class Point extends Order {}, () => {}, loop, { a: { b: { c: { d: 1 } } } }, [1, , 3], Object.assign([1], { extra: true }),
    Array.from({ length: 120 }, (_, index) => index * 7), Array.from({ length: 12 }, (_, index) => `name ${index}`), Object.create(null), new Date(0), /x+/gi,
    failure, { failure }, Buffer.from("hello"), new Uint8Array(3), new ArrayBuffer(2), Promise.resolve(4), Promise.reject(new Date(0)).catch(() => {}) && Promise.resolve([1]),
    new URL("https://example.com/a?b=c"), { [util.inspect.custom]: () => "custom" }, Object("boxed"), "x".repeat(20),
    { id: 1, customer: { name: "Aya", address: { city: "Kyoto", lines: ["1", "2"] } }, items: [{ sku: "a", price: 12.5 }, { sku: "b", price: 3 }], note: "y".repeat(40) }];
  cases.inspectValues = [...values.map(value => util.inspect(value)), ...values.slice(0, 5).map(value => util.inspect(value, { colors: true, depth: 0 })),
    util.format("%s %d %i %f %j %o %O %%", "a", "4", 4.7, "2.5", { a: 1 }, [1], { b: {} }), util.format("%s", new Order(), { a: 1 }), util.format("100%", 1), util.format(1, "a"),
    util.styleText(["red", "bold"], "x", { validateStream: false }), util.types.isNativeError(failure), util.types.isPromise(Promise.resolve())];
  const written = [], recorder = new console.Console(new stream.Writable({ write(chunk, _encoding, callback) { written.push(String(chunk)); callback(); } }));
  recorder.table([{ a: 1, b: "x" }, { a: 2 }]);
  recorder.group("group");
  recorder.log("two\nlines", { a: 1 });
  recorder.groupEnd();
  recorder.count();
  recorder.assert(false, "%s", "told");
  cases.console = written.join("");

  // Bytes and text: every encoding, numbers, searches.
  const sample = "h\u00e9\u20ac\u{1f600} YWJj_-8=", bytes = Buffer.from("hello world hello"), numbers = Buffer.alloc(32);
  const at = [["UInt8", 200], ["Int16LE", -2], ["UInt32BE", 4e9], ["DoubleLE", Math.PI], ["BigInt64BE", -5n]].reduce((offset, [name, value]) => numbers[`write${name}`](value, offset), 0);
  cases.bufferText = [...["utf8", "latin1", "ascii", "hex", "base64", "base64url", "utf16le"].flatMap(encoding =>
    [Buffer.from(encoding.startsWith("base64") ? "YW Jj_-8=" : sample, encoding).toString("hex"), Buffer.from(sample).toString(encoding)]), at, numbers.toString("hex"), numbers.readUIntBE(3, 4), numbers.readBigInt64BE(15) === -5n,
    bytes.indexOf("hello", 1), bytes.lastIndexOf("hello", -6), bytes.includes("zz"), bytes.slice(-5).toString(), JSON.stringify(bytes.subarray(0, 2)),
    Buffer.alloc(5, "ab").toString(), Buffer.compare(Buffer.from("a"), Buffer.from("b")), Buffer.from(new Uint8Array([1, 2, 3, 4]).buffer, 1, 2).toString("hex"),
    [await outcome(() => Buffer.alloc(1).readUInt16LE(5)), await outcome(() => Buffer.from(5)), await outcome(() => Buffer.from("a", "none"))],
    new TextDecoder("latin1").decode(new Uint8Array([0xe9, 0x80])), new TextDecoder("utf-16le").decode(new Uint8Array([0x61, 0]))];

  // One listener is removed at a time; what once() registered is listed as it was given.
  const emitter = new EventEmitter(), heard = [], hear = value => heard.push(value);
  emitter.on("a", hear).on("a", hear).off("a", hear).once("a", hear).on("removeListener", name => heard.push(`removed ${name}`));
  heard.push(emitter.listeners("a")[1] === hear, emitter.emit("a", 1), emitter.emit("a", 2));
  emitter.removeAllListeners("removeListener");
  setTimeout(() => { emitter.emit("tick", 1); emitter.emit("tick", 2); emitter.emit("end"); });
  for await (const [tick] of EventEmitter.on(emitter, "tick", { close: ["end"] })) heard.push(tick);
  cases.emitter = [heard, emitter.eventNames(), await outcome(() => new EventEmitter().emit("error", { a: 1 }))];

  cases.collation = [["b", "a", "C", "A", "_", "1", "file10", "file2", "File1", "r\u00e9sum\u00e9", "resume", "a-b", "ab", "a b", "$"].sort((a, b) => a.localeCompare(b)),
    ["a10", "a2"].sort(new Intl.Collator("en", { numeric: true }).compare), new Intl.ListFormat("en").format(["a", "b", "c"]), new Intl.PluralRules("en", { type: "ordinal" }).select(22)];

  // A context has the language and its object's properties, and nothing of the program's.
  const box = { count: 1, seen: [] };
  vm.createContext(box);
  vm.runInContext("count += 1; var made = [count].map(value => value * 2); seen.push(typeof process)", box);
  cases.vm = [box, vm.runInNewContext("name + [1].length", { name: "n" }), new vm.Script("this.constructor.name").runInNewContext(), vm.isContext({}),
    await outcome(() => vm.runInNewContext("absent")), vm.compileFunction("return a + b", ["a", "b"])(1, 2)];

  // How require() finds a package and what it gives for an ES module.
  const packages = { "main/package.json": '{"main":"lib","module":"esm.js"}', "main/lib/index.js": "exports.parent = Boolean(module.parent); exports.data = require('./data')",
    "main/lib/data.json": '{"a":1}', "main/esm.js": "throw new Error('for bundlers')", "esm/package.json": '{"type":"module"}', "esm/index.js": "export default 5; export const named = 6",
    "esm/later.js": "await 0; export default 1" };
  for (const [name, content] of Object.entries(packages)) {
    fs.mkdirSync(`${root}/node_modules/${name.replace(/\/[^/]*$/, "")}`, { recursive: true });
    fs.writeFileSync(`${root}/node_modules/${name}`, content);
  }
  const load = createRequire(`${root}/program.js`);
  cases.requireRules = [load("main"), load("main/lib/data") === load("main/lib/data.json"), load("esm").default, load("esm").__esModule, load("esm").named,
    await outcome(() => load("esm/later.js")), await outcome(() => load("none")), await outcome(() => load("./none")), load.resolve("main", { paths: [root] }).slice(root.length)];
}

// wat2wasm of:
// (module
//   (import "host" "add" (func $add (param i32 i32) (result i32)))
//   (import "host" "fail" (func $fail))
//   (memory (export "memory") 1 3)
//   (table (export "table") 2 funcref)
//   (elem (i32.const 0) $double)
//   (global (export "counter") (mut i32) (i32.const 7))
//   (global (export "fixed") i64 (i64.const 9007199254740993))
//   (func $double (export "double") (param f64) (result f64) local.get 0 f64.const 2 f64.mul)
//   (func (export "sum") (param i32 i32) (result i32) local.get 0 local.get 1 call $add)
//   (func (export "wide") (param i64) (result i64) local.get 0 i64.const 1 i64.add)
//   (func (export "single") (param f32) (result f32) local.get 0)
//   (func (export "pair") (result i32 i64) i32.const 1 i64.const 2)
//   (func (export "trap") unreachable)
//   (func (export "raise") call $fail)
//   (func (export "grow") (param i32) (result i32) local.get 0 memory.grow)
//   (func (export "fill") (param i32 i32 i32) local.get 0 local.get 1 local.get 2 memory.fill)
//   (func (export "extend") (param i32) (result i32) local.get 0 i32.extend8_s)
//   (func (export "count") (result i32) global.get 0)
//   (data (i32.const 16) "dolly"))
const wasmModule = Buffer.from("AGFzbQEAAAABLQlgAn9/AX9gAABgAXwBfGABfgF+YAF9AX1gAAJ/fmABfwF/YAN/f38AYAABfwIYAgRob3N0A2FkZAAABGhvc3QEZmFpbAABAwwLAgADBAUBAQYHBggEBAFwAAIFBAEBAQMGEgJ/AUEHC34AQoGAgICAgIAQCwd4DwZtZW1vcnkCAAV0YWJsZQEAB2NvdW50ZXIDAAVmaXhlZAMBBmRvdWJsZQACA3N1bQADBHdpZGUABAZzaW5nbGUABQRwYWlyAAYEdHJhcAAHBXJhaXNlAAgEZ3JvdwAJBGZpbGwACgZleHRlbmQACwVjb3VudAAMCQcBAEEACwECClQLDgAgAEQAAAAAAAAAQKILCAAgACABEAALBwAgAEIBfAsEACAACwYAQQFCAgsDAAALBAAQAQsGACAAQAALCwAgACABIAL8CwALBQAgAMALBAAjAAsLCwEAQRALBWRvbGx5", "base64");

async function webAssembly() {
  const thrown = new Error("from the host"), calls = [];
  const imports = { host: { add(a, b) { calls.push([a, b]); return a + b; }, fail() { throw thrown; } } };
  const module = new WebAssembly.Module(wasmModule);
  const { exports } = new WebAssembly.Instance(module, imports);
  const { memory, table, counter, fixed } = exports;
  const first = memory.buffer, text = String.fromCharCode(...new Uint8Array(first, 16, 5));
  exports.fill(32, 65, 3);
  const filled = [...new Uint8Array(memory.buffer, 31, 5)], sameBuffer = memory.buffer === first;
  const grownInWasm = exports.grow(1), afterWasm = memory.buffer;
  const grownInJs = memory.grow(1), afterJs = memory.buffer;
  counter.value = 9;
  const asynchronous = await WebAssembly.instantiate(wasmModule, imports);
  return {
    validate: [WebAssembly.validate(wasmModule), WebAssembly.validate(new Uint8Array([0, 97, 115, 109, 9]))],
    shape: [WebAssembly.Module.imports(module), WebAssembly.Module.exports(module), Object.isFrozen(exports),
      memory instanceof WebAssembly.Memory, table instanceof WebAssembly.Table, counter instanceof WebAssembly.Global,
      module instanceof WebAssembly.Module, typeof exports.sum, exports.sum.length, String(WebAssembly)],
    calls: [exports.sum(2, 3), exports.sum(), exports.sum(2 ** 32 + 5, "7"), calls, String(exports.wide(2n ** 40n)), exports.single(0.1),
      exports.double(1.5), exports.pair().map(String), exports.extend(255), await outcome(() => exports.wide(1))],
    failures: [await outcome(() => new WebAssembly.Module(new Uint8Array([0, 1, 2]))), await outcome(() => new WebAssembly.Instance(module, {})),
      await outcome(() => new WebAssembly.Instance(module, { host: { add() {} } })), await outcome(() => exports.trap()),
      await outcome(() => exports.raise()), (() => { try { exports.raise(); } catch (error) { return error === thrown; } })(),
      exports.sum(1, 1), await outcome(() => WebAssembly.compile(new Uint8Array(3)))],
    memory: [text, filled, sameBuffer, grownInWasm, first.byteLength, afterWasm.byteLength, grownInJs, afterWasm.byteLength, afterJs.byteLength,
      new Uint8Array(afterJs, 32, 3).join(), exports.grow(1), await outcome(() => memory.grow(1)), memory.buffer === afterJs],
    table: [table.length, table.get(0)(4), table.get(1), await outcome(() => table.get(2))],
    globals: [exports.count(), counter.value, String(fixed.value), await outcome(() => { fixed.value = 1n; })],
    asynchronous: [asynchronous.module instanceof WebAssembly.Module, asynchronous.instance.exports.sum(4, 5),
      (await WebAssembly.instantiate(await WebAssembly.compile(wasmModule), imports)).exports.double(2)],
  };
}

if (process.argv[1]?.endsWith("node-oracle.mjs")) {
  const [root, origin] = process.argv.slice(2);
  const expected = await (await fetch(`${origin}/fixture/node-oracle`)).json();
  const actual = await observe(root);
  const mismatches = Object.keys(expected).filter(name => JSON.stringify(actual[name]) !== JSON.stringify(expected[name]));
  for (const name of mismatches)
    console.error(`NODE-ORACLE MISMATCH ${name}: Node ${JSON.stringify(expected[name])}, Janis ${JSON.stringify(actual[name])}`);
  if (mismatches.length) process.exit(1);
  console.log(`NODE-ORACLE-OK ${Object.keys(expected).length} cases`);
}
