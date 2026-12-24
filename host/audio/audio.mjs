import { createAudioProvider } from "./provider.mjs";
import { audioRing, GAP_FRAMES, GAPS, READ, RUNNING, STATE, WRITTEN } from "./ring.mjs";
import * as A from "./abi.mjs";
import { DOLLY_ERRNO as E } from "./abi.mjs";
export { DOLLY_AUDIO_ABI_DIGEST as digest } from "./abi.mjs";

// The device as the lease bridge sees it.
export const lease = { type: "audio", version: A.DOLLY_AUDIO_VERSION, slots: A.DOLLY_AUDIO_SLOTS, packetBytes: A.DOLLY_AUDIO_PACKET_BYTES,
  replyBytes: A.DOLLY_AUDIO_REPLY_BYTES, open: A.DOLLY_AUDIO_OPEN, close: A.DOLLY_AUDIO_CLOSE };

// The page's side: it alone may start sound, after the user's first touch or key, and connects each
// stream's ring to the speakers.
export function browser({ send }) {
  const streams = new Map();
  let context, loaded, resumePending = false;
  const tell = () => streams.forEach(({ head }) => Atomics.store(head, STATE, context.state === "running" ? RUNNING : 0));
  function resume() {
    // Suspended until the user acts, or interrupted: a phone's call took the sound.
    if (!resumePending && streams.size && !["running", "closed"].includes(context.state) && navigator.userActivation?.hasBeenActive) {
      resumePending = true;
      const settled = () => { resumePending = false; };
      void context.resume().then(settled, settled);
    }
  }
  async function connect(scope, stream) {
    await (loaded ??= context.audioWorklet.addModule(new URL("./worklet.mjs", import.meta.url)));
    if (streams.get(scope) !== stream) return;
    stream.node = new AudioWorkletNode(context, "dolly-audio", { numberOfInputs: 0, outputChannelCount: [A.DOLLY_AUDIO_CHANNELS],
      processorOptions: { ring: stream.buffer } });
    stream.node.connect(context.destination);
  }
  const touched = event => { if (event.isTrusted) resume(); };
  window.addEventListener("keydown", touched, { capture: true });
  window.addEventListener("pointerdown", touched, { capture: true });
  return {
    configuration: { playable: typeof AudioContext === "function" && typeof AudioWorkletNode === "function" },
    page: { get audio() {
      const sum = of => [...streams.values()].reduce((total, { head }) => total + of(head), 0);
      return { activeScopes: streams.size, queuedFrames: sum(head => (Atomics.load(head, WRITTEN) - Atomics.load(head, READ)) >>> 0),
        gaps: sum(head => Atomics.load(head, GAPS)), gapFrames: sum(head => Atomics.load(head, GAP_FRAMES)), state: context?.state ?? "closed" };
    } },
    messages: {
      "audio-open"({ scope, ring }) {
        if (!context) {
          context = new AudioContext({ sampleRate: A.DOLLY_AUDIO_RATE, latencyHint: "interactive" });
          context.addEventListener("statechange", tell);
        }
        const stream = audioRing(ring);
        streams.set(scope, stream);
        tell(); resume();
        connect(scope, stream).catch(error => console.warn("Dolly audio:", error));
      },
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
  // The provider answers in the call itself, so the program's call returns at once. Only a stream's end
  // waits for the page: its slot is free once the page let go of it, so it never holds more than four.
  function answer(message) {
    const { type, operation, scope, sequence } = message;
    if (type === "audio-revoke") {
      provider.release(scope);
      return send({ type: "audio-close", scope, revoked: true });
    }
    const result = provider.dispatch(message);
    if (operation === A.DOLLY_AUDIO_CLOSE && !result.error) send({ type: "audio-close", scope, sequence });
    else bridge.acknowledge({ ...message, ...result });
  }
  return {
    bindings: { "env.dolly_audio_dispatch": (address, bytes) =>
      bridge ? bridge.dispatch({ address, bytes }) : -E.ENOSYS },
    start({ kernel }) {
      provider = createAudioProvider({ playable: configuration.playable, opened: (scope, ring) => send({ type: "audio-open", scope, ring }) });
      bridge = get("runtime").leaseBridge(lease, Number(kernel.dolly_audio_mailbox_address()), answer);
    },
    messages: { "audio-closed": message => bridge?.acknowledge({ ...message, error: 0, bytes: new Uint8Array() }) },
    dispose() { provider?.close(); bridge?.dispose(); bridge = undefined; },
  };
}
