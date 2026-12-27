// node:test, read when a program first asks for it: tests, suites, subtests, hooks, mocks and
// mocked timers, reported as Node's spec reporter does, and `node --test`, which runs each file
// in a process of its own. Tests run one after another, whatever concurrency asks.
(() => {
  const options = globalThis.__janisTestOptions ?? {};
  // In a file that `node --test` runs, results go to it as marked lines among what the file prints.
  const child = process.env.NODE_TEST_CONTEXT === "janis";
  const mark = "\u0001janis-test ";
  const milliseconds = (value) => `(${Number(value.toFixed(6))}ms)`;

  // What was reported, and how it reads.
  const totals = { tests: 0, suites: 0, pass: 0, fail: 0, cancelled: 0, skipped: 0, todo: 0 };
  const failures = [], started = performance.now();
  const colour = (name, text) => janisColors(process.stdout) ? janisStyleText(name, text, { validateStream: false }) : text;
  const indent = (depth) => "  ".repeat(depth);
  const openSuites = [];
  function printLine(event, depth) {
    const { name, duration, result, reason } = event;
    const sign = result === "skip" ? ["gray", "﹣"] : result === "fail" ? ["red", "✖"] : event.failed ? ["yellow", "✖"] : ["green", "✔"];
    const note = reason === undefined ? "" : ` # ${typeof reason === "string" && reason ? reason : result === "skip" ? "SKIP" : "TODO"}`;
    return `${indent(depth)}${colour(sign[0], `${sign[1]} ${name}`)} ${colour("gray", milliseconds(duration))}${note}`;
  }
  function report(event) {
    if (child) { janisFs.writeSync(1, `${mark}${JSON.stringify(event)}\n`); return; }
    if (event.type === "open") { openSuites.push(event); return; }
    // A test's own line comes after those inside it, below a first line with its name.
    const at = openSuites.findIndex((open) => open.id === event.id);
    if (at >= 0) openSuites.splice(at);
    for (const open of openSuites) if (!open.printed) { open.printed = true; console.log(`${indent(open.depth)}▶ ${open.name}`); }
    console.log(printLine(event, event.depth));
    for (const message of event.told ?? []) console.log(`${indent(event.depth)}${colour("blue", `ℹ ${message}`)}`);
    if (event.suite) totals.suites++;
    else {
      totals.tests++;
      totals[event.cancelled ? "cancelled" : { pass: "pass", fail: "fail", skip: "skipped", todo: "todo" }[event.result]]++;
    }
    if (event.result === "fail" && event.error) failures.push(event);
  }
  function summary() {
    for (const [name, count] of Object.entries({ ...totals, duration_ms: Number((performance.now() - started).toFixed(6)) })) console.log(colour("blue", `ℹ ${name} ${count}`));
    if (!failures.length) return;
    console.log(`\n${colour("red", "✖ failing tests:")}`);
    for (const event of failures) {
      console.log(`\n${event.file ? `test at ${event.file}\n` : ""}${printLine(event, 0)}`);
      console.log(event.error.split("\n").map((line) => `  ${line}`).join("\n"));
    }
  }

  const mockable = [];
  class MockFunctionContext {
    #calls = []; #implementation; #original; #once = new Map(); #times; #restore;
    constructor(implementation, original, times, restore) { this.#implementation = implementation; this.#original = original; this.#times = times; this.#restore = restore; }
    get calls() { return [...this.#calls]; }
    callCount() { return this.#calls.length; }
    mockImplementation(implementation) { this.#implementation = implementation; }
    mockImplementationOnce(implementation, call = this.#calls.length) { this.#once.set(call, implementation); }
    resetCalls() { this.#calls = []; }
    restore() { this.#restore?.(); this.#implementation = this.#original; }
    run(target, receiver, values) {
      const index = this.#calls.length, implementation = this.#once.get(index) ?? (index < this.#times ? this.#implementation : this.#original);
      this.#once.delete(index);
      const call = { arguments: values, error: undefined, result: undefined, stack: new Error(), target, this: receiver };
      this.#calls.push(call);
      try {
        call.result = target ? Reflect.construct(implementation, values, target) : Reflect.apply(implementation, receiver, values);
        if (target) call.this = call.result;
        return call.result;
      } catch (error) { call.error = error; throw error; }
    }
  }
  const unsupportedMock = (what) => () => { throw Object.assign(new Error(`Janis does not support ${what}`), { code: "ERR_FEATURE_UNAVAILABLE_ON_PLATFORM" }); };
  class MockTracker {
    #contexts = [];
    constructor() { this.timers = new MockTimers(); mockable.push(this); }
    #wrap(original, implementation, { times = Infinity } = {}, restore = undefined) {
      const context = new MockFunctionContext(implementation, original, times, restore);
      this.#contexts.push(context);
      return new Proxy(original, {
        apply: (_target, receiver, values) => context.run(undefined, receiver, values),
        construct: (_target, values, target) => context.run(target, undefined, values),
        get: (target, key, receiver) => key === "mock" ? context : Reflect.get(target, key, receiver),
      });
    }
    fn(original = function() {}, implementation = original, settings = undefined) {
      if (typeof original !== "function") [original, implementation, settings] = [function() {}, function() {}, original];
      else if (typeof implementation !== "function") [implementation, settings] = [original, implementation];
      return this.#wrap(original, implementation, settings);
    }
    method(object, name, implementation, settings) {
      if (implementation !== undefined && typeof implementation !== "function") [implementation, settings] = [undefined, implementation];
      const { getter = false, setter = false } = settings ?? {}, kind = getter ? "get" : setter ? "set" : "value";
      let holder = object;
      while (holder && !Object.getOwnPropertyDescriptor(holder, name)) holder = Object.getPrototypeOf(holder);
      const descriptor = holder && Object.getOwnPropertyDescriptor(holder, name), original = descriptor?.[kind];
      if (typeof original !== "function") throw Object.assign(new TypeError(`The argument 'methodName' must be a method. Received ${janisInspect(original)}`), { code: "ERR_INVALID_ARG_VALUE" });
      const own = Object.getOwnPropertyDescriptor(object, name);
      const mocked = this.#wrap(original, implementation ?? original, settings, () => { if (own) Object.defineProperty(object, name, own); else delete object[name]; });
      Object.defineProperty(object, name, { ...descriptor, [kind]: mocked, configurable: true });
      return mocked;
    }
    getter(object, name, implementation, settings) { return this.method(object, name, implementation, { ...settings, getter: true }); }
    setter(object, name, implementation, settings) { return this.method(object, name, implementation, { ...settings, setter: true }); }
    module = unsupportedMock("mock.module");
    restoreAll() { for (const context of this.#contexts) context.restore(); }
    reset() { this.restoreAll(); this.#contexts = []; this.timers.reset(); }
  }
  class MockTimers {
    #saved; #now = 0; #timers = []; #next = 1;
    enable({ apis = ["setTimeout", "setInterval", "setImmediate", "Date"], now = 0 } = {}) {
      if (this.#saved) throw Object.assign(new Error("MockTimers is already enabled!"), { code: "ERR_INVALID_STATE" });
      this.#now = Number(now);
      this.#saved = [];
      const replace = (object, name, value) => { this.#saved.push([object, name, Object.getOwnPropertyDescriptor(object, name)]); Object.defineProperty(object, name, { value, writable: true, configurable: true, enumerable: true }); };
      const add = (callback, delay, values, every) => {
        const timer = { id: this.#next++, callback, due: this.#now + Math.max(delay === -1 ? 0 : 1, Number(delay) || 0), values, every,
          ref() { return this; }, unref() { return this; }, hasRef: () => true, [Symbol.toPrimitive]() { return this.id; } };
        this.#timers.push(timer);
        return timer;
      };
      const clear = (timer) => { this.#timers = this.#timers.filter((other) => other !== timer && other.id !== timer); };
      const functions = {
        setTimeout: [(callback, delay, ...values) => add(callback, delay, values), "clearTimeout"],
        setInterval: [(callback, delay, ...values) => add(callback, delay, values, Math.max(1, Number(delay) || 0)), "clearInterval"],
        setImmediate: [(callback, ...values) => add(callback, -1, values), "clearImmediate"],
      };
      for (const api of apis) {
        if (api === "Date") {
          const RealDate = Date, timers = this;
          replace(globalThis, "Date", new Proxy(RealDate, {
            construct: (target, values, newTarget) => Reflect.construct(target, values.length ? values : [timers.#now], newTarget === globalThis.Date ? target : newTarget),
            apply: () => String(new RealDate(timers.#now)),
            get: (target, key, receiver) => key === "now" ? () => timers.#now : Reflect.get(target, key, receiver),
          }));
        } else if (functions[api]) {
          for (const object of [globalThis, janisBuiltinModules.timers]) { replace(object, api, functions[api][0]); replace(object, functions[api][1], clear); }
          if (api !== "setInterval") replace(janisBuiltinModules["timers/promises"], api, (...values) => new Promise((resolve) => functions[api][0](resolve, ...values)));
        } else throw Object.assign(new TypeError(`Janis does not mock ${api}`), { code: "ERR_INVALID_ARG_VALUE" });
      }
    }
    tick(time = 1) {
      if (!this.#saved) throw Object.assign(new Error("You should enable MockTimers first by calling the .enable function"), { code: "ERR_INVALID_STATE" });
      const end = this.#now + time;
      for (;;) {
        const next = this.#timers.filter((timer) => timer.due <= end).sort((left, right) => left.due - right.due || left.id - right.id)[0];
        if (!next) break;
        this.#now = Math.max(this.#now, next.due);
        if (next.every) next.due += next.every; else this.#timers = this.#timers.filter((timer) => timer !== next);
        next.callback(...next.values);
      }
      this.#now = end;
    }
    runAll() { const last = Math.max(this.#now, ...this.#timers.map((timer) => timer.due)); this.tick(last - this.#now); }
    setTime(time) { this.#now = Number(time); }
    reset() {
      for (const [object, name, descriptor] of (this.#saved ?? []).reverse()) if (descriptor) Object.defineProperty(object, name, descriptor); else delete object[name];
      this.#saved = undefined; this.#timers = []; this.#now = 0;
    }
    [Symbol.dispose ?? Symbol.for("Symbol.dispose")]() { this.reset(); }
  }

  const failureOf = (error, code) => Object.assign(new Error(error), { code: "ERR_TEST_FAILURE", failureType: code });
  // A function that takes a callback is done when it calls it; the others when what they return is.
  const invoke = (callback, receiver, values) => callback.length > values.length
    ? new Promise((resolve, reject) => callback.call(receiver, ...values, (error) => { if (error) reject(error); else resolve(); }))
    : callback.call(receiver, ...values);
  const withTimeout = (work, timeout, signal) => {
    if (!signal && !(timeout < Infinity)) return work;
    return new Promise((resolve, reject) => {
      const timer = timeout < Infinity && setTimeout(() => reject(failureOf(`test timed out after ${timeout}ms`, "testTimeoutFailure")), timeout);
      const aborted = () => reject(failureOf("The test was aborted", "cancelledByParent"));
      if (signal?.aborted) aborted(); else signal?.addEventListener("abort", aborted, { once: true });
      Promise.resolve(work).then(resolve, reject).finally(() => { clearTimeout(timer); signal?.removeEventListener("abort", aborted); });
    });
  };
  // The test that runs, the innermost one: they run one at a time.
  let current;
  const patterns = (options.patterns ?? []).map((text) => {
    const match = /^\/(.*)\/([a-z]*)$/.exec(text);
    return match ? new RegExp(match[1], match[2]) : new RegExp(text);
  });
  let serial = 0;

  class Test {
    constructor(parent, kind, name, settings, callback) {
      this.id = ++serial;
      this.parent = parent;
      this.suite = kind === "suite";
      this.name = name;
      this.settings = settings;
      this.callback = callback;
      this.depth = parent ? parent.depth + 1 : -1;
      this.fullName = parent?.parent ? `${parent.fullName} > ${name}` : name;
      this.hooks = { before: [], after: [], beforeEach: [], afterEach: [] };
      this.children = [];
      this.failed = 0;
      this.finished = new Promise((resolve) => { this.finish = resolve; });
      this.context = this.suite ? { name, fullName: this.fullName, signal: undefined } : new TestContext(this);
    }
    // Whether this test, one inside it or one around it matches --test-name-pattern.
    wanted(up = true) {
      return !patterns.length || patterns.some((pattern) => pattern.test(this.fullName) || pattern.test(this.name)) ||
        this.children.some((inner) => inner.wanted(false)) || (up && Boolean(this.parent?.parent) && this.parent.matches());
    }
    matches() { return patterns.some((pattern) => pattern.test(this.name)) || Boolean(this.parent?.parent) && this.parent.matches(); }
    only() { return this.settings.only || this.children.some((inner) => inner.only()); }
    async each(which) {
      const chain = [];
      for (let test = this.parent; test; test = test.parent) chain.unshift(test);
      for (const test of which === "beforeEach" ? chain : chain.reverse()) for (const hook of test.hooks[which]) await withTimeout(invoke(hook.callback, this.context, [this.context]), hook.timeout ?? Infinity);
    }
    async around(which) {
      for (const hook of this.hooks[which].splice(0)) await withTimeout(invoke(hook.callback, this.context, [this.context]), hook.timeout ?? Infinity);
    }
    cancel() {
      const error = failureOf("test did not finish before its parent and was cancelled", "cancelledByParent");
      if (this.suite) this.broken = { error }; else this.callback = () => { throw error; };
    }
    async start() {
      const { settings } = this, began = performance.now();
      const finish = (result, error, extra = {}) => {
        const duration = performance.now() - began;
        const failed = result === "fail";
      if (failed && settings.todo) [result, extra] = ["todo", { ...extra, reason: settings.todo }];
        if (result === "fail") { process.exitCode = 1; this.parent.failed++; }
        this.result = result;
        this.error = error;
        const shown = error && (error.code === "ERR_TEST_FAILURE" ? error.message : janisInspect(error).replace(/\n +at (?:node:internal[^\n ]*|[^\n]*\((?:node:internal[^\n)]*|native)\))/g, ""));
        report({ type: "result", id: this.id, name: this.name, suite: this.suite, depth: this.depth, duration, result, failed, error: shown,
          file: process.argv[1] && janisPath.relative(Dolly.cwd(), process.argv[1]), told: this.told, ...extra });
        this.finish();
      };
      const reason = this.skipped ?? settings.skip;
      if (reason || (options.only && !this.only() && !this.parent.onlyInside)) return finish("skip", undefined, { reason: reason || "'only' option not set" });
      if (options.only && settings.only && !this.children.some((inner) => inner.only())) this.onlyInside = true;
      else if (this.parent.onlyInside) this.onlyInside = true;
      report({ type: "open", id: this.id, name: this.name, depth: this.depth });
      let failure;
      const attempt = async (work) => { try { await work(); } catch (error) { failure ??= error ?? failureOf(String(error)); } };
      const outer = current;
      current = this;
      if (this.suite) {
        await attempt(() => { if (this.broken) throw this.broken.error; });
        await attempt(() => this.around("before"));
        for (const inner of this.children) if (inner.wanted()) {
          if (failure) inner.cancel();
          await inner.start();
        }
        await attempt(() => this.around("after"));
      } else {
        await attempt(() => this.each("beforeEach"));
        if (!failure) await attempt(() => withTimeout(invoke(this.callback, this.context, [this.context]), settings.timeout ?? options.timeout ?? Infinity, settings.signal));
        for (const inner of this.children) if (!inner.begun) inner.cancel();
        for (const inner of this.children) if (inner.result === undefined) await inner.finished;
        await attempt(() => { if (this.planned !== undefined && this.planned !== this.counted) throw failureOf(`plan expected ${this.planned} assertions but received ${this.counted}`, "testCodeFailure"); });
        await attempt(() => this.around("after"));
        await attempt(() => this.each("afterEach"));
        this.context.mock.reset();
      }
      current = outer;
      if (!failure && this.failed) failure = failureOf(`${this.failed} subtest${this.failed === 1 ? "" : "s"} failed`, "subtestsFailed");
      if (failure) return finish("fail", failure, { cancelled: failure.failureType === "cancelledByParent" || failure.failureType === "testTimeoutFailure",
        ...(failure.failureType === "subtestsFailed" ? { error: undefined } : {}) });
      if (this.skippedInside) return finish("skip", undefined, { reason: this.skippedInside });
      const todo = this.todoInside ?? settings.todo;
      finish(todo ? "todo" : "pass", undefined, todo ? { reason: todo } : {});
    }
  }
  class TestContext {
    #test;
    constructor(test) {
      this.#test = test;
      this.name = test.name;
      this.fullName = test.fullName;
      this.mock = new MockTracker();
      test.counted = 0;
      this.assert = Object.fromEntries(Object.keys(janisAssert).filter((name) => typeof janisAssert[name] === "function" && !/^(strict|AssertionError)$/.test(name))
        .map((name) => [name, (...values) => { test.counted++; return janisAssert[name](...values); }]));
      this.assert.snapshot = this.assert.fileSnapshot = unsupportedMock("snapshots in node:test");
      const abort = new AbortController();
      this.signal = abort.signal;
      test.finished.then(() => abort.abort());
      this.test = this.test.bind(this);
    }
    test(name, settings, callback) {
      const test = create(this.#test, "test", name, settings, callback), previous = this.#test.last ?? Promise.resolve();
      this.#test.counted++;
      // One at a time: the next begins when the last has ended.
      return this.#test.last = previous.then(() => { test.begun = true; return test.start(); }).then(() => undefined);
    }
    before(callback, settings) { return Promise.resolve(callback(this)); }
    after(callback, settings) { addHook(this.#test, "after", callback, settings); }
    beforeEach(callback, settings) { addHook(this.#test, "beforeEach", callback, settings); }
    afterEach(callback, settings) { addHook(this.#test, "afterEach", callback, settings); }
    diagnostic(message) { (this.#test.told ??= []).push(message); }
    plan(count) { this.#test.planned = count; }
    skip(reason = true) { this.#test.skippedInside = reason; }
    todo(reason = true) { this.#test.todoInside = reason; }
    runOnly() {}
    async waitFor(condition, { interval = 50, timeout = 1000 } = {}) {
      const end = performance.now() + timeout;
      for (;;) {
        try { return await condition(); } catch (error) { if (performance.now() >= end) throw Object.assign(new Error("waitFor() timed out", { cause: error })); }
        await new Promise((resolve) => setTimeout(resolve, interval));
      }
    }
  }
  const root = new Test(null, "suite", "<root>", {}, undefined);
  const addHook = (test, which, callback, { timeout } = {}) => { test.hooks[which].push({ callback, timeout }); };
  function create(parent, kind, name, settings, callback) {
    if (typeof name === "function") [name, settings, callback] = [name.name || "<anonymous>", {}, name];
    else if (name && typeof name === "object") [name, settings, callback] = [settings?.name || "<anonymous>", name, settings];
    else if (typeof settings === "function") [settings, callback] = [{}, settings];
    const test = new Test(parent, kind, String(name ?? callback?.name ?? "<anonymous>"), settings ?? {}, callback ?? (() => {}));
    parent.children.push(test);
    return test;
  }
  // Suites are read where they are declared; their tests run in turn once the file has been read.
  let collecting = root, running;
  function begin() {
    running ??= new Promise((resolve) => setImmediate(resolve)).then(async () => {
      await root.around("before");
      for (let index = 0; index < root.children.length || await new Promise((resolve) => setImmediate(() => resolve(index < root.children.length))); index++) {
        const test = root.children[index];
        if (test.wanted()) await test.start(); else test.finish();
      }
      await root.around("after");
      if (!child) summary();
      running = undefined;
    }).catch((error) => { process.exitCode = 1; console.error(error); });
  }
  function declare(kind, name, settings, callback) {
    if (kind === "test" && current && !current.suite && collecting === root) return current.context.test(name, settings, callback);
    const test = create(collecting, kind, name, settings, callback);
    if (kind === "suite" && !test.settings.skip) {
      const outer = collecting;
      collecting = test;
      const failed = (error) => { test.broken = { error }; };
      try { test.callback.call(test.context, test.context)?.catch?.(failed); } catch (error) { failed(error); } finally { collecting = outer; }
    }
    begin();
    return test.finished;
  }
  const define = (kind) => {
    const declared = (name, settings, callback) => declare(kind, name, settings, callback);
    for (const flag of ["skip", "todo", "only"]) declared[flag] = (name, settings, callback) => typeof settings === "function" || settings === undefined
      ? declare(kind, name, { [flag]: true }, settings) : declare(kind, name, { ...settings, [flag]: true }, callback);
    return declared;
  };
  const test = define("test"), suite = define("suite");
  for (const which of ["before", "after", "beforeEach", "afterEach"]) test[which] = (callback, settings) => {
    addHook(collecting === root && current ? current : collecting, which, callback, settings);
    begin();
  };
  Object.assign(test, { test, it: test, suite, describe: suite, mock: new MockTracker(), assert: { register: unsupportedMock("assert.register") },
    snapshot: { setDefaultSnapshotSerializers: unsupportedMock("snapshots in node:test"), setResolveSnapshotPath: unsupportedMock("snapshots in node:test") } });

  // node --test [FILE or pattern]...
  test.run = unsupportedMock("run() of node:test: use node --test");
  globalThis.__janisTestFiles = async (operands) => {
    const patterns = operands.length ? operands : ["**/*.test", "**/*-test", "**/*_test", "**/test-*", "**/test", "**/test/**/*"].flatMap((name) => ["js", "cjs", "mjs"].map((kind) => `${name}.${kind}`));
    const files = [...new Set(patterns.flatMap((pattern) => janisFs.existsSync(pattern) && janisFs.statSync(pattern).isFile() ? [pattern]
      : janisFs.globSync(pattern, { exclude: (path) => /(^|\/)node_modules(\/|$)/.test(String(path)) })))].filter((path) => !/(^|\/)node_modules\//.test(path)).sort();
    if (operands.length && !files.length) { console.error(`Could not find '${operands.join(", ")}'`); process.exitCode = 1; return; }
    for (const file of files) {
      let told = 0, failed = 0, pending = "", errors = "";
      const line = (text, end) => {
        const at = text.indexOf(mark);
        if (at < 0) { if (text || end) process.stdout.write(`${text}${end}`); return; }
        if (at) process.stdout.write(`${text.slice(0, at)}\n`);
        const event = JSON.parse(text.slice(at + mark.length));
        event.id = `${file} ${event.id}`;
        if (event.type === "result") { told++; if (event.result === "fail") failed++; }
        report(event);
      };
      const began = performance.now();
      const [code, signal] = await new Promise((resolve) => {
        const runs = janisChildProcess.spawn(process.execPath, [...process.execArgv.filter((option) => option !== "--test"), file],
          { env: { ...process.env, NODE_TEST_CONTEXT: "janis" }, stdio: ["ignore", "pipe", "pipe"] });
        runs.stdout.setEncoding("utf8");
        runs.stdout.on("data", (chunk) => { const lines = (pending + chunk).split("\n"); pending = lines.pop(); for (const text of lines) line(text, "\n"); });
        runs.stderr.on("data", (chunk) => { errors += chunk; process.stderr.write(chunk); });
        runs.on("error", (error) => { errors += error; resolve([1, null]); });
        runs.on("close", (...ended) => resolve(ended));
      });
      if (pending) line(pending, "");
      // A file without tests is one itself, and one that failed beside its tests is a failure too.
      const broke = (code !== 0 || signal) && !failed;
      if (broke) process.exitCode = 1;
      if (failed) process.exitCode = 1;
      if (broke || !told) report({ type: "result", id: file, name: file, depth: 0, duration: performance.now() - began, result: broke ? "fail" : "pass",
        error: broke ? `${errors.trim().split("\n").slice(-20).join("\n")}\nthe file ended with ${signal ? `signal ${signal}` : `status ${code}`}`.trim() : undefined });
    }
    summary();
  };
  return test;
})();
