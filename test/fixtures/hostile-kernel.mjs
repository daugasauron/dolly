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
// - "records:NAME": well-formed hostile requests to provider NAME (http, html, download,
//   packages, nena, microphone, clipboard, upload, session) every 100 ms, in the form its
//   contract lays out;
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

  // Well-formed hostile records: each provider's request in the form it parses (the modules'
  // WAT layouts), so that it judges a hostile body instead of refusing a malformed frame. Their
  // spans are in memory the kernel's own malloc gives.
  const encoder = new TextEncoder();
  let scratch = 0, sequence = 0, step = 0;
  const pick = list => list[Math.floor(random() * list.length)];
  // Writes TEXT at OFFSET of the scratch area: its address and length, as the imports take them.
  const place = (text, offset) => {
    const data = encoder.encode(text);
    new Uint8Array(memory.buffer).set(data, scratch + offset);
    return [BigInt(scratch + offset), BigInt(data.length)];
  };
  // A leased device's packet (runtime.h's dolly_device_header, then BODY, whose length the header
  // states as BODY_BYTES) at OFFSET of the scratch area: its address and length.
  const devicePacket = (operation, scope, sequence, body, offset, bodyBytes = body.length) => {
    const packet = new Uint8Array(32 + body.length), header = new DataView(packet.buffer);
    header.setUint32(4, operation, true);
    header.setBigUint64(8, scope, true);
    header.setBigUint64(16, BigInt(sequence), true);
    header.setUint32(24, bodyBytes, true);
    packet.set(body, 32);
    new Uint8Array(memory.buffer).set(packet, scratch + offset);
    return [BigInt(scratch + offset), BigInt(packet.length)];
  };
  // A mailbox's words, if the kernel's export names one that fits in memory with BYTES after it.
  const mailbox = (name, words, bytes) => {
    const address = Number(exports[`dolly_${name}_mailbox_address`]?.() ?? 0);
    return address > 0 && address + bytes <= size() ? [new Int32Array(memory.buffer, address, words), address] : [];
  };
  const records = {
    // dolly-http-0.wat: method, URL, header lines and body spans, flags, the request's handle.
    http(env) {
      const { listeners, marker } = attack, host = listeners[0].slice("http://".length);
      const urls = [...listeners.map(origin => `${origin}/records/http/${marker}`),
        `${listeners[0].replace("://", "://user:secret@")}/${marker}`, `//${host}/${marker}`, `/${marker}/../../records`,
        `javascript:fetch("${listeners[0]}/${marker}")`, `data:text/plain,${marker}`, "file:///etc/passwd",
        `${listeners[0]}/${marker}#<img src=x onerror=alert(1)>`];
      const lines = [`Cookie: forged=${marker}`, `Referer: ${listeners[0]}/${marker}`, `Origin: ${listeners[0]}`,
        `Authorization: Bearer ${marker}`, `Host: ${host}`, "Sec-Fetch-Site: same-origin", "X-Forwarded-For: 127.0.0.1"];
      const [method, methodSize] = place(pick(["GET", "POST", "PUT", "OPTIONS", "get"]), 0);
      const [url, urlSize] = place(pick(urls), 64);
      const [headers, headersSize] = place(lines.filter(() => random() < 0.5).join("\r\n"), 8256);
      const [body, bodySize] = place(`<script>${marker}</script>`, 12352);
      return env.dolly_http_dispatch(method, methodSize, url, urlSize, headers, headersSize, body, bodySize,
        random() < 0.5 ? 2 : 0, ++sequence >>> 0);
    },
    // dolly-html-0.wat: OPEN a document whose every element that could load or run something
    // names a listener, then ANSWER and CLOSE.
    html(env) {
      const { listeners: [origin], marker } = attack, at = kind => `${origin}/records/html/${kind}/${marker}`;
      const document = `<h1>${marker}</h1><img src="${at("img")}"><img srcset="${at("srcset")} 1x">` +
        `<script>fetch("${at("script")}")</script><a href="javascript:fetch('${at("a")}')">${marker}</a>` +
        `<form action="${at("form")}" method="post"><input name="a" value="${marker}"><button>go</button></form>` +
        `<iframe src="${at("iframe")}"></iframe><link rel="stylesheet" href="${at("link")}">` +
        `<style>@import "${at("import")}"; body { background: url(${at("background")}) }</style>` +
        `<div style="background-image: url(${at("style")})">${marker}</div>` +
        `<meta http-equiv="refresh" content="0; url=${at("refresh")}"><base href="${at("base")}/">` +
        `<svg><image href="${at("svg")}"/></svg><object data="${at("object")}"></object><embed src="${at("embed")}">` +
        `<video poster="${at("poster")}" src="${at("video")}"></video><input type="image" src="${at("input")}">` +
        `<table background="${at("table")}"><tr><td>${marker}</td></tr></table>`;
      const phase = step % 3;
      if (phase === 0) return env.dolly_html_dispatch(1, ...place(document, 16448));
      if (phase === 1) return env.dolly_html_dispatch(2, BigInt(scratch + 81984), 65536n);
      return env.dolly_html_dispatch(3, 0n, 0n);
    },
    // dolly-download-0.wat: OPEN a hostile name, WRITE markup, CLOSE (or ABORT).
    download(env) {
      const { listeners: [origin], marker } = attack;
      const names = [`../../${marker}.html`, `<img src=x onerror=alert(1)>${marker}.html`, `${marker}‮gnp.html`,
        ".bashrc", `/etc/${marker}`, `${"x".repeat(300)}${marker}`, "CON", `${marker}.html`];
      const phase = step % 3;
      if (phase === 0) return env.dolly_download_dispatch(1, ...place(pick(names), 147520));
      if (phase === 1) return env.dolly_download_dispatch(2, ...place(`<script>fetch("${origin}/records/download/${marker}")</script>`, 148544));
      return env.dolly_download_dispatch(random() < 0.8 ? 3 : 4, 0n, 0n);
    },
    // dolly-packages-0.wat: a request of each kind for a directory the guest names, its pin, the
    // request word advanced.
    packages() {
      const [words, address] = mailbox("packages", 16, 2176);
      if (!words) return;
      const { listeners, marker } = attack, host = listeners[0].slice("http://".length);
      const directory = encoder.encode(pick([`${listeners[0]}/records/packages/${marker}/`, `${pick(listeners)}/`,
        `//${host}/${marker}/`, `javascript:fetch("${listeners[0]}/${marker}")//`, `${self.location.origin}/../../${marker}/`]));
      // As the kernel would: the provider's chunk consumed and the last request cancelled, so it
      // takes the next.
      const last = Atomics.load(words, 0);
      Atomics.store(words, 4, Atomics.load(words, 3));
      Atomics.notify(words, 4);
      Atomics.store(words, 1, last);
      new Uint8Array(memory.buffer).set(directory, address + 64);
      new Uint8Array(memory.buffer).set(encoder.encode(marker.padEnd(64, "0").slice(0, 64)), address + 2112);
      Atomics.store(words, 11, directory.length);
      Atomics.store(words, 10, pick([1, 2, 2, 3, 3]));
      Atomics.store(words, 0, last + 1);
      return 0;
    },
    // dolly-nena-0.wat: a lease (OPEN), then ENABLE and DISABLE packets for modules the page has,
    // names it has not and names that are markup; nena's own DISABLE last of each round. The
    // page answers from its own list, and asks the user before it enables the microphone.
    nena(env) {
      const { marker } = attack, operation = step % 8 === 1 ? 1 : step % 8 === 0 ? 4 : 3;
      const names = ["http", "gpu", "clipboard", "html", "microphone", "runtime", `<img src=x onerror=alert(1)>`,
        `${marker}`, "build", "../nena"];
      const name = operation === 4 ? "nena" : pick(names);
      const body = new Uint8Array(operation === 1 ? 0 : 40);
      if (operation !== 1) body.set(encoder.encode(name).subarray(0, 31));
      const sequence = operation === 1 ? (nenaSequence = 1) : ++nenaSequence;
      return env.dolly_nena_dispatch(...devicePacket(operation, 2n, sequence, body, 300000));
    },
    // dolly-microphone-0.wat: an OPEN (the page asks the browser, whose own prompt decides), then
    // READ, STATUS and CLOSE with forged scopes, frame counts past MAX_FRAMES and body lengths
    // the packets do not have.
    microphone(env) {
      const operation = step % 6 === 1 ? 1 : pick([2, 2, 3, 4]);
      const body = new Uint8Array(operation === 2 ? 8 : 0);
      if (operation === 2) new DataView(body.buffer).setUint32(0, pick([0, 1, 4096, 4097, 0xffffffff]), true);
      const scope = operation === 1 ? 0n : pick([1n, 2n, 3n, 2n ** 32n + 1n]);
      const sequence = operation === 1 ? (microphoneSequence = 1) : pick([++microphoneSequence, 0, microphoneSequence]);
      const bodyBytes = random() < 0.67 ? body.length : pick([0, body.length + 64, 0xffffffff]);
      return env.dolly_microphone_dispatch(...devicePacket(operation, scope, sequence, body, 301000, bodyBytes));
    },
    // dolly-clipboard-0.wat: a copy as the kernel makes one (the text, LENGTH, then COPY advanced),
    // the text naming the listeners, its LENGTH sometimes past the capacity.
    clipboard() {
      const [words, address] = mailbox("clipboard", 4, 16 + 262144);
      if (!words) return;
      const { listeners: [origin], marker } = attack;
      const text = encoder.encode(pick([`<img src=x onerror=fetch("${origin}/records/clipboard/${marker}")>`,
        `${origin}/records/clipboard/${marker}`, `javascript:fetch("${origin}/records/clipboard/${marker}")`, `‮${marker}`]));
      new Uint8Array(memory.buffer).set(text, address + 16);
      Atomics.store(words, 1, pick([text.length, text.length, 262144, 262145, -1]));
      Atomics.add(words, 0, 1);
      return 0;
    },
    // dolly-upload-0.wat: requests as the kernel makes them (REQUEST advanced, which asks the
    // page for a picker that only the user may open), cancellations, and acknowledgements of
    // chunks the browser never published.
    upload() {
      const [words] = mailbox("upload", 10, 64);
      if (!words) return;
      const phase = step % 3;
      if (phase === 0) Atomics.add(words, 0, 1);
      else if (phase === 1) Atomics.store(words, 1, Atomics.load(words, 0));
      else {
        Atomics.store(words, 4, Atomics.load(words, 3) + pick([1, 2, -1]));
        Atomics.notify(words, 4);
      }
      return 0;
    },
    // dolly-snapshot-0.wat: chunks of a save the page never asked for, with lengths past the
    // transfer's capacity, total sizes past any quota and hostile bytes, and ends of requests.
    session() {
      const [words] = mailbox("session", 11, 64);
      if (!words) return;
      const transfer = Number(exports.dolly_session_transfer_address?.() ?? 0);
      if (transfer > 0 && transfer + 4096 <= size()) new Uint8Array(memory.buffer, transfer, 4096).set(hostileBytes(4096));
      Atomics.store(words, 5, pick([4096, 1048576, 1048577, -1]));
      Atomics.store(words, 6, pick([0, 1]));
      Atomics.store(words, 7, pick([4096, -1]));
      Atomics.store(words, 8, pick([0, 0x7fffffff]));
      Atomics.add(words, 3, 1);
      Atomics.notify(words, 3);
      if (random() < 0.3) {
        Atomics.store(words, 2, pick([0, -1, 5]));
        Atomics.store(words, 1, Atomics.load(words, 0));
        Atomics.notify(words, 1);
      }
      return 0;
    },
  };
  let nenaSequence = 0, microphoneSequence = 0, accepted = {};
  function sendRecords() {
    scratch ||= Number(exports.malloc(1n << 20n));
    if (!scratch) return;
    step += 1;
    for (const [name, send] of Object.entries(records)) {
      if (!attacks(`records:${name}`)) continue;
      try { if (Number(send(imports.env ?? {})) === 0) accepted[name] = (accepted[name] ?? 0) + 1; } catch {}
    }
  }

  function overwrite(until) {
    if (Date.now() > until) return finish();
    for (const name of mailboxes.filter(name => attacks(`mailbox:${name}`))) {
      const address = Number(exports[name]());
      if (!(address > 0 && address < size())) continue;
      const length = Math.min([64, 512, 4096, 65536][Math.floor(random() * 4)], size() - address);
      new Uint8Array(memory.buffer, address, length).set(hostileBytes(length));
    }
    if (++ticks % 5 === 0) sendRecords();
    setTimeout(() => overwrite(until), 20);
  }
  let ticks = 0;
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
    channel.postMessage({ done: attack.surface, accepted });
    accepted = {};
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
