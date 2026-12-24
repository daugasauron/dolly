export async function audioBoundaryProof() {
  const [{createAudioProvider}, {audioRing, PLAYING, READ, RUNNING, STATE, STREAM, WRITTEN}, {createLeaseBridge}, {browser, lease, worker}, {DOLLY_ERRNO: E}] = await Promise.all([
    import("../../host/audio/provider.mjs"), import("../../host/audio/ring.mjs"), import("../../host/runtime/lease-bridge.mjs"), import("../../host/audio/audio.mjs"),
    import("../../page/process-constants.mjs")]);
  const check = (ok, message) => { if (!ok) throw Error(message); };
  let sequence = 0;
  // A request as the lease bridge hands it on, and the packet a process writes.
  function request(operation, scope = 1, frames = 0) {
    const body = new Uint8Array(frames ? 8 + frames * 8 : 0);
    if (frames) new DataView(body.buffer).setUint32(0, frames, true);
    return { operation, scope, sequence: ++sequence, body };
  }
  function packet(op, scope = 1) {
    const bytes = new Uint8Array(32), v = new DataView(bytes.buffer);
    v.setUint32(4, op, true); v.setUint32(8, scope, true); v.setUint32(16, ++sequence, true);
    return bytes;
  }
  const rings = Array.from({length: 4}, () => audioRing().buffer);
  const provider = createAudioProvider({rings});
  const status = scope => {
    const {error, bytes} = provider.dispatch(request(3, scope)), view = new DataView(bytes.buffer);
    check(!error, "Audio status failed");
    return {queued: view.getUint32(0, true), state: view.getUint32(4, true), played: Number(view.getBigUint64(8, true))};
  };
  check(createAudioProvider({rings: []}).dispatch(request(1)).error === E.ENODEV, "Audio opened without Web Audio");
  for (let scope = 1; scope <= 4; ++scope) {
    check(provider.dispatch(request(1, scope)).error === 0, "Four audio leases unavailable");
  }
  check(provider.dispatch(request(1, 5)).error === E.EBUSY, "Audio slot quota bypassed");
  check(provider.dispatch(request(1)).error === E.ESTALE, "Audio lease reused");
  const invalid = request(2, 1, 128);
  new DataView(invalid.body.buffer).setFloat32(8, NaN, true);
  check(provider.dispatch(invalid).error === E.EINVAL, "Nonfinite PCM accepted");
  check(provider.dispatch(request(2, 1, 4097)).error === E.EINVAL, "Oversized PCM accepted");
  const stale = request(3);
  check(provider.dispatch(stale).error === 0 && provider.dispatch(stale).error === E.ESTALE, "Sequence replay accepted");
  check(status(1).queued === 0 && status(1).state === 2, "Rejected PCM was queued");
  for (let i = 0; i < 11; ++i) check(provider.dispatch(request(2, 1, 4096)).error === 0, "PCM quota prematurely exhausted");
  check(provider.dispatch(request(2, 1, 2944)).error === 0, "Final PCM quota chunk rejected");
  check(provider.dispatch(request(2, 1, 128)).error === E.EAGAIN, "PCM frame quota bypassed");
  // The audio thread reads: room again, over the ring's end, and the frames played add up.
  const {head, samples} = audioRing(rings[0]);
  Atomics.store(head, STATE, RUNNING);
  Atomics.store(head, READ, 40000); Atomics.store(head, PLAYING, 1);
  for (let i = 0; i < 9; ++i) check(provider.dispatch(request(2, 1, 4096)).error === 0, "Played PCM kept its room");
  const loud = request(2, 1, 128); new DataView(loud.body.buffer).setFloat32(8, 2, true);
  check(provider.dispatch(loud).error === 0 && samples[(48000 + 9 * 4096) % 65536 * 2] === 1, "PCM misplaced or not clamped");
  check(status(1).queued === 8000 + 9 * 4096 + 128 && status(1).played === 40000 && status(1).state === 1, "PCM accounting differs");
  provider.release(1); provider.release(1);
  check(Atomics.load(head, STREAM) === 0, "The audio thread was not told of the release");
  check(provider.dispatch(request(2, 1, 128)).error === E.EBADF, "Revoked stream accepted PCM");
  check(provider.dispatch(request(1, 5)).error === 0, "New audio generation rejected");
  check(status(5).queued === 0 && status(5).played === 0, "A stream began with the one before it in its slot");
  provider.release(1);
  check(provider.dispatch(request(3, 5)).error === 0, "Stale revocation killed a new lease");
  check(provider.dispatch(request(4, 5)).error === 0, "Audio close failed");
  provider.close();

  // The page resumes a context a phone call interrupted, one request at a time.
  const NativeAudioContext = globalThis.AudioContext;
  let resumeCalls = 0, settleResume, page;
  globalThis.AudioContext = class extends NativeAudioContext {
    get state() { return "interrupted"; }
    resume() { ++resumeCalls; return new Promise(resolve => { settleResume = resolve; }); }
  };
  try {
    page = browser({send() {}});
    for (const scope of [1, 2, 3]) await page.messages["audio-open"]({scope});
    check(resumeCalls === 1, "An interrupted context was not resumed, or more than once at a time");
    settleResume(); await Promise.resolve();
    await page.messages["audio-open"]({scope: 4});
    check(resumeCalls === 2, "A settled resume request blocked the next");
  } finally { globalThis.AudioContext = NativeAudioContext; page.dispose(); }

  // A worklet that does not load leaves the program no device and the page no stream; the next OPEN asks for it again.
  const addModule = AudioWorklet.prototype.addModule, opened = [];
  let refused;
  try {
    AudioWorklet.prototype.addModule = async () => { throw new Error("no module"); };
    refused = browser({send: message => opened.push(message)});
    await refused.messages["audio-open"]({scope: 1, sequence: 1});
  } finally { AudioWorklet.prototype.addModule = addModule; }
  check(opened[0].error === E.ENODEV && refused.page.audio.activeScopes === 0, "A worklet that failed to load went unsaid");
  await refused.messages["audio-open"]({scope: 5, sequence: 2});
  check(opened[1].error === 0 && refused.page.audio.activeScopes === 1, "The worklet was not asked for again");
  refused.dispose();

  // Wild positions: every index stays within the ring, and the audio thread goes on over the wrap at 2^31.
  const answers = [], live = browser({send: message => answers.push(message)}), wild = audioRing(live.configuration.rings[0]);
  Atomics.store(wild.head, STREAM, 1); Atomics.store(wild.head, PLAYING, 1);
  Atomics.store(wild.head, READ, 0x7fffff00); Atomics.store(wild.head, WRITTEN, -5);
  await live.messages["audio-open"]({scope: 1});
  for (const end = performance.now() + 20000; Atomics.load(wild.head, READ) > 0;) {
    check(performance.now() < end, "The audio thread stopped at a wild position");
    await new Promise(resolve => setTimeout(resolve, 20));
  }
  live.messages["audio-close"]({scope: 1, sequence: 7});
  check(answers.map(({type}) => type).join() === "audio-opened,audio-closed" && answers[1].sequence === 7 && live.page.audio.activeScopes === 0,
    "The page did not confirm the end of a stream");
  live.dispose();

  const memory = new WebAssembly.Memory({initial: 1, maximum: 2, shared: true});
  const mailbox = 64, address = 1024, messages = [];
  let completions = 0;
  const bridge = createLeaseBridge(lease, memory, mailbox, message => messages.push(message), () => ++completions);
  function send(bytes) {
    new Uint8Array(memory.buffer, address, bytes.length).set(bytes);
    return bridge.dispatch({address, bytes: bytes.length});
  }
  check(send(packet(1)) === 0, "Bridge open failed");
  new Uint8Array(memory.buffer, address, 32).fill(255);
  check(new DataView(messages[0].body.buffer).getUint32(4, true) === 1, "Bridge retained mutable guest packet");
  Atomics.store(new Int32Array(memory.buffer, mailbox), 0, 1);
  check(send(packet(1, 5)) === -E.EBUSY, "Forged guest completion bypassed admission");
  bridge.acknowledge({scope: 1, sequence: messages[0].sequence + 1, error: 0, bytes: new Uint8Array()});
  check(send(packet(1, 5)) === -E.EBUSY, "Wrong sequence acknowledged a pending request");
  for (let scope = 2; scope <= 4; ++scope) check(send(packet(1, scope)) === 0, "Bridge slot unavailable");
  check(messages.length === 4, "Bridge sent unbounded pending messages");
  bridge.acknowledge({scope: 2, sequence: messages[1].sequence, error: 0, bytes: new Uint8Array(16)});
  check(send(packet(1, 2)) === -E.EBUSY, "Duplicate open discarded an existing bridge lease");
  bridge.dispatch({address: 0, bytes: 1}); bridge.dispatch({address: 0, bytes: 1});
  check(messages.length === 5, "Repeated revocation flooded the host");
  bridge.acknowledge({scope: 1, sequence: messages[0].sequence, error: 0, bytes: new Uint8Array(16)});
  check(send(packet(1, 5)) === -E.EBUSY, "Lease reused before revocation completed");
  bridge.acknowledge({scope: 1, revoked: true});
  check(send(packet(1, 5)) === 0, "Revocation did not free bridge admission");
  const current = messages.at(-1);
  bridge.acknowledge({scope: 1, revoked: true});
  check(send(packet(1, 9)) === -E.EBUSY, "Stale completion removed a new generation");
  memory.grow(1);
  bridge.acknowledge({scope: 5, sequence: current.sequence, error: 0, bytes: new Uint8Array(17)});
  check(Atomics.load(new Int32Array(memory.buffer, mailbox), 3) === E.EIO, "Oversized reply escaped validation");
  check(completions >= 3, "Audio completions did not wake the supervisor");

  // A kernel that opens and closes without waiting: a slot is free only once the page let go of its stream.
  const shared = new WebAssembly.Memory({initial: 1, maximum: 1, shared: true}), told = [];
  const device = worker({send: message => told.push(message), configuration: {rings},
    get: () => ({leaseBridge: (lease, mailbox, answer) => createLeaseBridge(lease, shared, mailbox, answer, () => {})})});
  device.start({kernel: {dolly_audio_mailbox_address: () => BigInt(mailbox)}});
  function ask(bytes) {
    new Uint8Array(shared.buffer, address, bytes.length).set(bytes);
    return device.bindings["env.dolly_audio_dispatch"](address, bytes.length);
  }
  const connected = () => device.messages["audio-opened"]({...told.at(-1), type: "audio-opened", error: 0});
  check(ask(packet(1)) === 0 && ask(packet(4)) === -E.EBUSY, "A stream ended before it began");
  connected();
  check(ask(packet(4)) === 0, "The kernel's Worker refused a stream or its end");
  for (let scope = 5; scope < 105; scope += 4) check(ask(packet(1, scope)) === -E.EBUSY, "A slot was free before the page let go of its stream");
  check(told.map(({type}) => type).join() === "audio-open,audio-close", "The page was flooded");
  device.messages["audio-closed"]({type: "audio-closed", scope: 1, sequence: told[1].sequence});
  check(ask(packet(1, 5)) === 0 && told.at(-1).type === "audio-open", "The page's answer did not free the slot");
  device.dispose();
  return {frameQuota: 48000, scopes: 4, copiedPackets: true, revoked: true, forgedCompletionDenied: true};
}
