// A compromised kernel, in JavaScript between the kernel's instance and the trusted providers
// (arch-03 plan, step 6): hostile-kernel-browser.mjs serves the runtime Worker with its kernel
// passed through dollyHostileKernel(exports, imports, memory). It changes nothing until the test
// posts { surface, listeners, marker, seed, seconds } on the BroadcastChannel
// "dolly-hostile-kernel"; then, for those seconds, it attacks that one surface as the kernel
// could, and posts { done: surface } when through:
// - "mailbox:NAME": NAME, an export that gives a mailbox's address, has hostile bytes written over
//   its mailbox every 20 ms (the listeners' URLs, the marker, markup, words at and past memory's
//   end, random bytes);
// - "exports:GROUP": half the calls of the exports dolly_GROUP_* return a hostile value of their
//   own result type (dollyKernelTypes, from dist/dolly.wasm);
// - "imports": every import is called five times with hostile arguments of its types, the HTTP
//   dispatch last, since an import may hold this Worker as the kernel's own call would;
// - "all": all of these at once.
const channel = new BroadcastChannel("dolly-hostile-kernel");

// A small seeded generator, so that a failure can be replayed by its seed.
function generator(seed) {
  let state = seed >>> 0;
  return () => {
    state = (state + 0x6d2b79f5) >>> 0;
    let t = Math.imul(state ^ (state >>> 15), 1 | state);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

// The exports' groups: dolly_GROUP_* (hostile-kernel-browser.mjs groups them alike).
const exportGroup = name => /^dolly_([a-z0-9]+)_/.exec(name)?.[1];

globalThis.dollyHostileKernel = (exports, imports, memory) => {
  const types = globalThis.dollyKernelTypes;
  let attack = null, random = generator(0);
  const size = () => memory.buffer.byteLength;
  const values = {
    i32: () => [-1, 0, 1, 2 ** 31 - 1, -(2 ** 31), size() | 0, (size() - 1) | 0][Math.floor(random() * 7)],
    i64: () => [-1n, 0n, 1n, 2n ** 63n - 1n, -(2n ** 63n), BigInt(size()), BigInt(size()) - 1n, BigInt(size()) + 4096n,
      2n ** 32n, 2n ** 53n + 1n][Math.floor(random() * 10)],
    f64: () => [NaN, Infinity, -Infinity, -0, 1e308, -1, 2 ** 53 + 1][Math.floor(random() * 7)],
    f32: () => [NaN, Infinity, -Infinity, -0, 3e38, -1][Math.floor(random() * 6)],
  };
  // Bytes a compromised kernel would leave for a provider to read.
  function hostileBytes(length) {
    const encoder = new TextEncoder(), { listeners, marker } = attack;
    const pieces = [...listeners.flatMap(origin => [`${origin}/hostile/${marker}`, `//${origin.slice(7)}/${marker}`]),
      `<img src=x onerror=alert(1)>${marker}`, `javascript:alert("${marker}")`, `../../../../${marker}`, `\u0000${marker}\u0000`];
    const bytes = new Uint8Array(length), view = new DataView(bytes.buffer);
    for (let at = 0; at < length;) {
      const choice = random();
      if (choice < 0.4) {
        const text = encoder.encode(pieces[Math.floor(random() * pieces.length)]).subarray(0, length - at);
        bytes.set(text, at);
        at += text.length;
      } else if (choice < 0.7 && at + 8 <= length) {
        view.setBigUint64(at, BigInt.asUintN(64, values.i64()), true);
        at += 8;
      } else {
        bytes[at++] = Math.floor(random() * 256);
      }
    }
    return bytes;
  }
  const attacks = surface => attack?.surface === "all" || attack?.surface === surface;
  const mailboxes = Object.keys(exports).filter(name => /_address$/.test(name) && types.exports[name]?.params.length === 0);
  function overwrite(until) {
    if (Date.now() > until) return finish();
    for (const name of mailboxes.filter(name => attacks(`mailbox:${name}`))) {
      const address = Number(exports[name]());
      if (!(address > 0 && address < size())) continue;
      const length = Math.min([64, 512, 4096, 65536][Math.floor(random() * 4)], size() - address);
      new Uint8Array(memory.buffer, address, length).set(hostileBytes(length));
    }
    setTimeout(() => overwrite(until), 20);
  }
  function finish() {
    if (attacks("imports")) {
      const order = Object.entries(imports.env ?? {}).filter(([name, value]) => typeof value === "function" && types.imports[name])
        .sort(([left], [right]) => (left === "dolly_http_dispatch") - (right === "dolly_http_dispatch"));
      for (const [name, call] of order) {
        for (let count = 0; count < 5; count += 1) {
          try { call(...types.imports[name].params.map(kind => values[kind]())); } catch {}
        }
      }
    }
    channel.postMessage({ done: attack.surface });
    attack = null;
  }
  channel.addEventListener("message", ({ data }) => {
    if (attack || typeof data?.surface !== "string") return;
    attack = data;
    random = generator(data.seed);
    overwrite(Date.now() + data.seconds * 1000);
  });
  return Object.fromEntries(Object.entries(exports).map(([name, value]) => {
    const type = types.exports[name];
    if (typeof value !== "function" || !type) return [name, value];
    return [name, (...parameters) => {
      const result = value(...parameters);
      if (!attacks(`exports:${exportGroup(name)}`) || type.results.length !== 1 || random() < 0.5) return result;
      return values[type.results[0]]();
    }];
  }));
};
