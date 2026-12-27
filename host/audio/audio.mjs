import { createAudioProvider } from "./provider.mjs";
import { audioRing, GAP_FRAMES, GAPS, heard, READ, RUNNING, STATE, WRITTEN } from "./ring.mjs";
import * as A from "./abi.mjs";
import { DOLLY_ERRNO as E } from "./abi.mjs";
export { DOLLY_AUDIO_ABI_DIGEST as digest } from "./abi.mjs";

// The device as the lease bridge sees it.
export const lease = { type: "audio", version: A.DOLLY_AUDIO_VERSION, slots: A.DOLLY_AUDIO_SLOTS, packetBytes: A.DOLLY_AUDIO_PACKET_BYTES,
  replyBytes: A.DOLLY_AUDIO_REPLY_BYTES, open: A.DOLLY_AUDIO_OPEN, close: A.DOLLY_AUDIO_CLOSE };

// The page's side: it alone may start sound, after the user's first touch or key, and connects each
// slot's ring to the speakers while a stream has it. The rings and their nodes are made once: Chrome keeps
// a node that was disconnected, with its ring, so new ones for each stream would pile up.
export function browser({ send }) {
  const playable = typeof AudioContext === "function" && typeof AudioWorkletNode === "function";
  const slots = playable ? Array.from({ length: A.DOLLY_AUDIO_SLOTS }, () => audioRing()) : [];
  const streams = new Map();
  let context, loaded, resumePending = false;
  // The worklet loads into a context that is suspended: into one whose output is starting, it takes Firefox
  // as long as the output, up to two seconds of the program's OPEN. Not before the first OPEN: a new
  // context holds the page's thread, in Chrome for 40 to 60 ms.
  function load() {
    if (!context) {
      context = new AudioContext({ sampleRate: A.DOLLY_AUDIO_RATE, latencyHint: "interactive" });
      context.addEventListener("statechange", tell);
      void context.suspend();
    }
    return loaded ??= context.audioWorklet.addModule(new URL("./worklet.mjs", import.meta.url));
  }
  const tell = () => slots.forEach(({ head }) => Atomics.store(head, STATE, context.state === "running" ? RUNNING : 0));
  function resume() {
    // Suspended until the user acts, or interrupted: a phone's call took the sound.
    if (!resumePending && streams.size && !["running", "closed"].includes(context.state) && navigator.userActivation?.hasBeenActive) {
      resumePending = true;
      const settled = () => { resumePending = false; };
      void context.resume().then(settled, settled);
    }
  }
  // Answers a stream's OPEN once the audio thread can read its slot's ring; where the browser refuses, the
  // program has no device, and the next OPEN tries again.
  async function open({ scope, sequence, bytes }) {
    const slot = slots[(scope - 1) % A.DOLLY_AUDIO_SLOTS];
    streams.set(scope, slot);
    let error = 0;
    try {
      await load();
      if (!streams.has(scope)) return;
      slot.node ??= new AudioWorkletNode(context, "dolly-audio", { numberOfInputs: 0, outputChannelCount: [A.DOLLY_AUDIO_CHANNELS],
        processorOptions: { ring: slot.buffer } });
      slot.node.connect(context.destination);
      resume();
    } catch (refused) {
      if (!streams.has(scope)) return;
      console.warn("Dolly audio:", refused);
      loaded = undefined;
      streams.delete(scope);
      error = E.ENODEV;
    }
    send({ type: "audio-opened", scope, sequence, bytes, error });
  }
  const touched = event => { if (event.isTrusted) resume(); };
  window.addEventListener("keydown", touched, { capture: true });
  window.addEventListener("pointerdown", touched, { capture: true });
  return {
    configuration: { rings: slots.map(({ buffer }) => buffer) },
    page: { get audio() {
      const sum = of => [...streams].reduce((total, [scope, { head }]) => total + of(head, scope), 0);
      return { activeScopes: streams.size, queuedFrames: sum((head, scope) => (Atomics.load(head, WRITTEN) - heard(head, scope, READ)) >>> 0),
        gaps: sum((head, scope) => heard(head, scope, GAPS)), gapFrames: sum((head, scope) => heard(head, scope, GAP_FRAMES)), state: context?.state ?? "closed" };
    } },
    messages: {
      "audio-open": open,
      "audio-close"({ scope, sequence, revoked }) {
        streams.get(scope)?.node?.disconnect();
        streams.delete(scope);
        send({ type: "audio-closed", scope, sequence, revoked });
      },
    },
    dispose() {
      window.removeEventListener("keydown", touched, { capture: true });
      window.removeEventListener("pointerdown", touched, { capture: true });
      streams.clear();
      if (context && context.state !== "closed") void context.close();
    },
  };
}

export function worker({ send, get, configuration }) {
  let bridge, provider;
  // The provider answers in the call itself, so the program's call returns at once. Only a stream's
  // start and end wait for the page: until the audio thread reads its ring, and until the page let go
  // of it, which frees its slot, so the page never holds more than four.
  function answer(message) {
    const { type, operation, scope, sequence } = message;
    if (type === "audio-revoke") {
      provider.release(scope);
      return send({ type: "audio-close", scope, revoked: true });
    }
    const result = provider.dispatch(message);
    if (operation === A.DOLLY_AUDIO_OPEN && !result.error) send({ type: "audio-open", scope, sequence, ...result });
    else if (operation === A.DOLLY_AUDIO_CLOSE && !result.error) send({ type: "audio-close", scope, sequence });
    else bridge.acknowledge({ ...message, ...result });
  }
  return {
    bindings: { "env.dolly_audio_dispatch": (address, bytes) =>
      bridge ? bridge.dispatch({ address, bytes }) : -E.ENOSYS },
    start({ kernel }) {
      provider = createAudioProvider(configuration);
      bridge = get("runtime").leaseBridge(lease, Number(kernel.dolly_audio_mailbox_address()), answer);
    },
    messages: {
      "audio-opened"(message) {
        if (message.error) provider?.release(message.scope);
        bridge?.acknowledge(message);
      },
      "audio-closed": message => bridge?.acknowledge({ ...message, error: 0, bytes: new Uint8Array() }),
    },
    dispose() { provider?.close(); bridge?.dispose(); bridge = undefined; },
  };
}
