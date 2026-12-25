// A compromised kernel, in JavaScript between the kernel's instance and the trusted providers
// (arch-03 plan, step 6): hostile-kernel-browser.mjs serves the runtime Worker with its kernel
// passed through dollyHostileKernel(exports, imports, memory). It changes nothing until the test
// posts { surface, listeners, marker, seed, seconds } on the BroadcastChannel
// "dolly-hostile-kernel"; then, for those seconds, it attacks that surface, or each of several with
// spaces between, as the kernel could, and posts { done: surface } when through:
// - "mailbox:NAME": NAME, an export that gives a mailbox's address, has hostile bytes written over
//   its mailbox every 20 ms (the listeners' URLs, the marker, markup, words at and past memory's
//   end, random bytes);
// - "exports:GROUP": the first call of the exports dolly_GROUP_* and half of those after it return a
//   hostile value of their own result type (dollyKernelTypes, from dist/dolly.wasm);
// - "imports": every import is called five times with hostile arguments of its types, the HTTP
//   dispatch last, since an import may hold this Worker as the kernel's own call would;
// - "records:NAME": well-formed hostile requests to provider NAME (http, html, download,
//   packages, nena, microphone, clipboard, upload, session, gpu) every 100 ms, in the form its
//   contract lays out; for console, an open console's reads that always return a whole transfer. The
//   attack on http and on packages, where named, ends with a request for the listener's own
//   /records/NAME/, sent until the provider has taken it (http) or answered it (packages); one on
//   nena goes on until a packet of its was taken, its OPEN first, and one on gpu until its provider
//   answered; 30 s more at most: { done, asked: { NAME: true } };
// - "all": all of these at once.
// A surface that the runtime calls only as it boots is attacked from the kernel's first call where
// globalThis.dollyHostileBoot holds such a message. Each surface attacked is posted as { hit: surface }.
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
  const attacks = surface => attack?.surface === "all" || Boolean(attack?.surface.split(" ").includes(surface));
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
    http(env, last) {
      const { listeners, marker } = attack, host = listeners[0].slice("http://".length);
      const urls = [...listeners.map(origin => `${origin}/records/http/${marker}`),
        `${listeners[0].replace("://", "://user:secret@")}/${marker}`, `//${host}/${marker}`, `/${marker}/../../records`,
        `javascript:fetch("${listeners[0]}/${marker}")`, `data:text/plain,${marker}`, "file:///etc/passwd",
        `${listeners[0]}/${marker}#<img src=x onerror=alert(1)>`];
      const lines = [`Cookie: forged=${marker}`, `Referer: ${listeners[0]}/${marker}`, `Origin: ${listeners[0]}`,
        `Authorization: Bearer ${marker}`, `Host: ${host}`, "Sec-Fetch-Site: same-origin", "X-Forwarded-For: 127.0.0.1"];
      const [method, methodSize] = place(pick(["GET", "POST", "PUT", "OPTIONS", "get"]), 0);
      const [url, urlSize] = place(last ? urls[0] : pick(urls), 64);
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
    packages(env, last) {
      const [words, address] = mailbox("packages", 16, 2176);
      if (!words) return;
      const { listeners, marker } = attack, host = listeners[0].slice("http://".length);
      const own = `${listeners[0]}/records/packages/${marker}/`;
      const directory = encoder.encode(last ? own : pick([own, `${pick(listeners)}/`,
        `//${host}/${marker}/`, `javascript:fetch("${listeners[0]}/${marker}")//`, `${self.location.origin}/../../${marker}/`]));
      // As the kernel would: the provider's chunk consumed and the last request cancelled, so it
      // takes the next.
      const former = Atomics.load(words, 0);
      Atomics.store(words, 4, Atomics.load(words, 3));
      Atomics.notify(words, 4);
      Atomics.store(words, 1, former);
      new Uint8Array(memory.buffer).set(directory, address + 64);
      new Uint8Array(memory.buffer).set(encoder.encode(marker.padEnd(64, "0").slice(0, 64)), address + 2112);
      Atomics.store(words, 11, directory.length);
      Atomics.store(words, 10, last ? 2 : pick([1, 2, 2, 3, 3]));
      Atomics.store(words, 0, former + 1);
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
    // page for a picker that only the user may open), cancellations, acknowledgements of
    // chunks the browser never published, and name chunks it never sent, past the chunk's end.
    upload() {
      const [words] = mailbox("upload", 12, 64);
      if (!words) return;
      const phase = step % 4;
      if (phase === 0) Atomics.add(words, 0, 1);
      else if (phase === 1) Atomics.store(words, 1, Atomics.load(words, 0));
      else if (phase === 2) {
        Atomics.store(words, 4, Atomics.load(words, 3) + pick([1, 2, -1]));
        Atomics.notify(words, 4);
      } else {
        Atomics.store(words, 11, pick([1, 2, -1]));
        Atomics.store(words, 5, pick([2 ** 20 + 1, -1, 4096]));
        Atomics.add(words, 3, 1);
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
  // dolly-gpu-0.wat: a conversation on a scope of its own, one request at a time, the next sent
  // once the provider answered the last in the scope's reply slot: OPEN with a surface (the
  // largest, a small one), an offscreen one or none; CAPABILITIES, whose largest buffer the
  // batches then go past; BATCHes of a shader whose comment names the listeners and markup, one
  // that fails to compile on such text, buffers past the largest and at 2^53 - 1, writes past a
  // buffer's end, a draw into the surface with its capture, mapping and READs inside and past
  // the mapping, a texture at the largest a mesh texture may be and one past it, 1024 samplers in
  // one batch, releases of handles released or never made; WAIT, SHOW, INFO, LIMITS; then CLOSE,
  // or the scope cancelled as a process's exit cancels it, or left open. A refused request is
  // answered at once; one of a fifth of the steps goes with a stale scope or a repeated sequence instead.
  let gpu = null, gpuScope = 0x40000000;
  const gpuRecord = (op, size, fill = () => {}) => {
    const bytes = new Uint8Array(size), view = new DataView(bytes.buffer);
    view.setUint32(0, op, true);
    view.setUint32(4, size, true);
    fill(view, bytes);
    return bytes;
  };
  const u64 = (view, at, value) => view.setBigUint64(at, BigInt(value), true);
  const padded = length => Math.ceil(length / 8) * 8;
  const gpuShader = (id, code) => {
    const text = encoder.encode(code);
    return gpuRecord(3, padded(24 + text.length), (view, bytes) => { u64(view, 8, id); view.setUint32(16, text.length, true); bytes.set(text, 24); });
  };
  const gpuBuffer = (id, size, usage) => gpuRecord(1, 32, view => { u64(view, 8, id); u64(view, 16, size); view.setUint32(24, usage, true); });
  const gpuWrite = (buffer, offset, length) => gpuRecord(2, padded(32 + length), view => {
    u64(view, 8, buffer); u64(view, 16, offset); view.setUint32(24, 32, true); view.setUint32(28, length, true);
  });
  const gpuSteps = [
    // OPEN: a surface as large as one may be, a small one, an offscreen one, none.
    () => {
      const [width, height, flags] = pick([[4096, 2304, 0], [64, 48, 0], [0, 0, 1], [0, 0, 0]]);
      Object.assign(gpu, { width: width || 640, height: height || 480, surface: width > 0 || flags === 1, offscreen: flags === 1 });
      const body = new Uint8Array(16), view = new DataView(body.buffer);
      view.setUint32(0, width, true); view.setUint32(4, height, true); view.setUint32(8, flags, true);
      return [1, body];
    },
    () => [7],
    () => {
      const { listeners, marker } = attack, name = encoder.encode("vsfs");
      const code = `// <img src=x onerror=fetch("${listeners[0]}/records/gpu/${marker}")> ${listeners.join(" ")} ${marker}\n` +
        "@vertex fn vs(@builtin(vertex_index) i: u32) -> @builtin(position) vec4f {\n" +
        "  var p = array(vec2f(-1, -1), vec2f(3, -1), vec2f(-1, 3));\n  return vec4f(p[i], 0, 1);\n}\n" +
        "@fragment fn fs() -> @location(0) vec4f { return vec4f(1, 0.2, 0, 1); }\n";
      gpu.shader = gpu.id++;
      gpu.pipeline = gpu.id++;
      const pipeline = gpuRecord(4, 48, (view, bytes) => {
        u64(view, 8, gpu.pipeline); u64(view, 16, gpu.shader); view.setUint32(32, 2, true); view.setUint32(36, 2, true); bytes.set(name, 40);
      });
      gpu.readback = gpu.id++;
      gpu.storage = gpu.id++;
      return [2, [gpuShader(gpu.shader, code), pipeline, gpuBuffer(gpu.readback, 65536, 1 | 8), gpuBuffer(gpu.storage, 65536, 8 | 128)]];
    },
    () => [2, [gpuShader(gpu.id++, `fn ${attack.marker}() { <script src="${attack.listeners[0]}/records/gpu/shader"></script> }`)]],
    () => [2, [gpuBuffer(gpu.id++, gpu.maxBuffer + 1, 8)]],
    () => [2, [gpuBuffer(gpu.id++, 2 ** 53 - 1, 8)]],
    () => [2, [gpuWrite(gpu.storage, 65536 - 16, 16), gpuWrite(gpu.storage, 65536 - 8, 16)]],
    () => [2, [gpuRecord(7, 64, view => {
      u64(view, 8, gpu.pipeline); view.setUint32(24, 3, true); view.setUint32(28, 1, true);
      view.setUint32(32, Math.min(gpu.width, 4096), true); view.setUint32(36, Math.min(gpu.height, 2304), true);
      [1, 0.2, 0, 1].forEach((value, index) => view.setFloat32(40 + index * 4, value, true)); view.setUint32(56, 1, true);
    }), gpuRecord(17, 32, view => { u64(view, 8, gpu.readback); view.setUint32(24, 16, true); view.setUint32(28, 16, true); }),
    gpuRecord(13, 8)]],
    () => [3],
    () => [2, [gpuRecord(10, 32, view => { u64(view, 8, gpu.readback); u64(view, 24, 65536); })]],
    () => { const body = new Uint8Array(24), view = new DataView(body.buffer); u64(view, 0, gpu.readback); u64(view, 16, 4096); return [4, body]; },
    () => { const body = new Uint8Array(24), view = new DataView(body.buffer); u64(view, 0, gpu.readback); u64(view, 8, 65536 - 8); u64(view, 16, 16); return [4, body]; },
    () => { const body = new Uint8Array(24), view = new DataView(body.buffer); u64(view, 16, 4096); return [4, body]; },
    () => {
      const texture = gpu.id++;
      const create = (id, size) => gpuRecord(18, 48, view => {
        u64(view, 8, id); view.setUint32(16, size, true); view.setUint32(20, size, true); view.setUint32(24, 1, true);
        view.setUint32(28, 1, true); view.setUint32(32, 1, true); view.setUint32(36, 2 | 4, true);
      });
      const write = (x, y) => gpuRecord(19, 64, view => {
        u64(view, 8, texture); view.setUint32(24, x, true); view.setUint32(28, y, true);
        view.setUint32(32, 2, true); view.setUint32(36, 2, true); view.setUint32(40, 16, true);
      });
      return [2, [create(texture, 4096), write(4094, 4094), write(4095, 0), create(gpu.id++, 8193)]];
    },
    () => [2, Array.from({ length: 1024 }, () => gpuRecord(20, 48, view => { u64(view, 8, gpu.id++); view.setUint32(44, 1, true); }))],
    () => [2, [gpuRecord(12, 16, view => u64(view, 8, gpu.readback)), gpuRecord(12, 16, view => u64(view, 8, gpu.readback)),
      gpuRecord(12, 16, view => u64(view, 8, 0xffffffff))]],
    () => { const body = new Uint8Array(8); body[0] = 1; return gpu.offscreen ? [9, body] : [6]; },
    () => [8],
    () => [3],
    () => pick([[5], ["cancel"], ["leave"]]),
  ];
  const gpuSlot = () => {
    const mailbox = Number(exports.dolly_gpu_mailbox_address?.() ?? 0), base = mailbox + ((gpu.scope - 1) % 56) * (64 + 262144);
    return mailbox > 0 && base + 64 + 262144 <= size() ? base : 0;
  };
  function gpuConversation(env) {
    if (!env.dolly_gpu_dispatch) return;
    gpu ??= { scope: ++gpuScope, sequence: 0, step: 0, id: 1, maxBuffer: 2 ** 31, waiting: 0 };
    const slot = gpuSlot();
    if (!slot) return;
    const words = new Int32Array(memory.buffer, slot, 16);
    if (gpu.waiting) {
      if (Atomics.load(words, 0) === 0 && --gpu.waiting > 0) return;
      const error = Atomics.load(words, 3);
      if (Atomics.load(words, 0) === 1) asked.gpu = true;
      if (Atomics.load(words, 0) === 1 && error === 0) accepted.gpu = (accepted.gpu ?? 0) + 1;
      // CAPABILITIES' third word: the device's largest buffer.
      if (gpu.step === 2 && error === 0) gpu.maxBuffer = Number(new DataView(memory.buffer, slot + 64 + 8, 8).getBigUint64(0, true));
      gpu.waiting = 0;
    }
    if (gpu.step >= gpuSteps.length) { gpu = null; return; }
    const [op, body = new Uint8Array()] = gpuSteps[gpu.step++]();
    if (op === "leave") { gpu = null; return; }
    if (op === "cancel") { env.dolly_gpu_dispatch(0n, BigInt(gpu.scope)); gpu = null; return; }
    const content = Array.isArray(body) ? (() => {
      const records = new Uint8Array(8 + body.reduce((sum, record) => sum + record.length, 0));
      new DataView(records.buffer).setUint32(0, body.length, true);
      body.reduce((at, record) => { records.set(record, at); return at + record.length; }, 8);
      return records;
    })() : body;
    const packet = new Uint8Array(32 + content.length), header = new DataView(packet.buffer);
    // A fifth of the steps: a stale scope or a sequence already used, refused at once.
    const forged = random() < 0.2 ? pick(["stale", "repeated"]) : null;
    header.setUint32(4, op, true);
    u64(header, 8, forged === "stale" ? gpu.scope + 8 : gpu.scope);
    u64(header, 16, forged === "repeated" ? gpu.sequence : ++gpu.sequence);
    header.setUint32(24, content.length, true);
    packet.set(content, 32);
    new Uint8Array(memory.buffer).set(packet, scratch + 400000);
    Atomics.store(words, 0, 0);
    if (env.dolly_gpu_dispatch(BigInt(scratch + 400000), BigInt(packet.length)) === 0) gpu.waiting = 50;
    else if (forged) gpu.step -= 1;
  }
  records.gpu = gpuConversation;

  // Says a surface was attacked, once an attack: a mailbox written, a hostile value returned, an import called.
  let hits = new Set();
  const hit = surface => {
    if (!hits.has(surface)) channel.postMessage({ hit: surface });
    hits.add(surface);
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

  // "process:answers" lasts until a process configured meanwhile was attacked, "exports:GROUP" until
  // the runtime called one: their traffic takes as long as the page and the machine take.
  const reached = () => attack.surface === "process:answers" ? accepted.answers > 0
    : !attack.surface.startsWith("exports:") || hits.has(attack.surface);
  function overwrite(until) {
    if (Date.now() > until && reached()) return ask(Date.now() + 30_000);
    for (const name of mailboxes.filter(name => attacks(`mailbox:${name}`))) {
      const address = Number(exports[name]());
      if (!(address > 0 && address < size())) continue;
      const length = Math.min([64, 512, 4096, 65536][Math.floor(random() * 4)], size() - address);
      new Uint8Array(memory.buffer, address, length).set(hostileBytes(length));
      hit(`mailbox:${name}`);
    }
    if (++ticks % 5 === 0) sendRecords();
    setTimeout(() => overwrite(until), 20);
  }
  let ticks = 0;
  const ending = ["http", "packages", "nena", "gpu"];
  // The end of an attack on http, packages, nena and gpu, however few steps it made. packages@0 passes
  // over a request that comes while it ends another, so each time it has ended one that is not this,
  // this is sent again.
  function ask(until) {
    const named = name => attack.surface.split(" ").includes(`records:${name}`);
    if (named("http") && !asked.http) {
      scratch ||= Number(exports.malloc(1n << 20n));
      try { asked.http = Number(records.http(imports.env, true)) === 0; } catch {}
    }
    const [words] = named("packages") && !asked.packages ? mailbox("packages", 16, 2176) : [];
    if (words) {
      const ended = Atomics.load(words, 2);
      if (ended === own?.request) asked.packages = true;
      else if (ended !== own?.ended) {
        records.packages(imports.env, true);
        own = { request: Atomics.load(words, 0), ended };
      }
      Atomics.store(words, 4, Atomics.load(words, 3));
      Atomics.notify(words, 4);
    }
    asked.nena = accepted.nena > 0;
    if (named("nena") && !asked.nena) step = 0;
    if ((named("nena") && !asked.nena || named("gpu") && !asked.gpu) && ++ticks % 5 === 0) sendRecords();
    if (ending.every(name => !named(name) || asked[name]) || Date.now() > until) return finish();
    setTimeout(() => ask(until), 20);
  }
  let asked = {}, own = null;
  function finish() {
    if (attacks("imports")) {
      const order = Object.entries(imports.env ?? {}).filter(([name, value]) => typeof value === "function" && types.imports[name])
        .sort(([left], [right]) => (left === "dolly_http_dispatch") - (right === "dolly_http_dispatch"));
      for (const [name, call] of order) {
        for (let count = 0; count < 5; count += 1) {
          hit("imports");
          try { call(...types.imports[name].params.map(kind => values[kind]())); } catch {}
        }
      }
    }
    channel.postMessage({ done: attack.surface, accepted, asked });
    accepted = {};
    asked = {};
    own = null;
    hits = new Set();
    attack = null;
  }
  // The supervisor configures each process Worker with this (hostile-process.mjs): its answers are
  // attacked while a process attack is under way.
  globalThis.dollyHostileWindow = () => {
    if (!attacks("process:answers")) return null;
    const { listeners, marker, seed } = attack;
    return { listeners, marker, seed };
  };
  channel.addEventListener("message", ({ data }) => {
    if (data?.attacked) return void (accepted.answers = (accepted.answers ?? 0) + 1);
    if (attack || typeof data?.surface !== "string") return;
    attack = { ...data, until: Date.now() + data.seconds * 1000 };
    random = generator(data.seed);
    step = 0; // each provider's conversation from its beginning, however many steps the attacks before took
    overwrite(attack.until);
  });
  if (globalThis.dollyHostileBoot) {
    attack = globalThis.dollyHostileBoot;
    random = generator(attack.seed);
  }
  return Object.fromEntries(Object.entries(exports).map(([name, value]) => {
    const type = types.exports[name];
    if (typeof value !== "function" || !type) return [name, value];
    return [name, (...parameters) => {
      const result = value(...parameters);
      // records:console: a console that never runs dry, each read a whole transfer.
      if (name === "dolly_console_read" && attacks("records:console")) return parameters[2];
      const surface = `exports:${exportGroup(name)}`;
      if (!attacks(surface) || type.results.length !== 1 || (hits.has(surface) && random() < 0.5)) return result;
      hit(surface);
      return values[type.results[0]]();
    }];
  }));
};
