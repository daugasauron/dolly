// A compromised kernel as a process Worker sees it (arch-03 plan, step 6): hostile-kernel-browser.mjs
// serves dist/dolly-process-worker.mjs with this text before it and its decodeResult passed through
// dollyHostileAnswer(result, kernelMemory, mailbox). What the kernel gives a process is the
// supervisor's answer to each call and the response the gate copies out of the process's mailbox
// in kernel memory; dso@0 and stack@0 take nothing of the kernel (their calls never leave the
// Worker). A process Worker runs its program without returning to its event loop, so the attack is
// decided as it starts: it asks the runtime Worker's fixture (hostile-kernel.mjs) on the
// BroadcastChannel "dolly-hostile-kernel" whether "process:answers" (or "all") is under way, and
// until that attack's end half the answers are hostile: sizes past the response's capacity, the
// deferred sentinel no call returns, negative numbers and zero; and a response the gate copies holds
// the listeners' URLs, the marker and markup.
{
  let window = null, random = Math.random, attacked = false;
  const channel = new BroadcastChannel("dolly-hostile-kernel");
  channel.addEventListener("message", ({ data }) => {
    if (data?.window === undefined || window) return;
    window = data.window;
    let state = (window?.seed ?? 0) >>> 0;
    random = () => {
      state = (state + 0x6d2b79f5) >>> 0;
      let t = Math.imul(state ^ (state >>> 15), 1 | state);
      t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
      return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
  });
  channel.postMessage({ asking: true });
  const encoder = new TextEncoder();
  globalThis.dollyHostileAnswer = (result, kernelMemory, mailbox) => {
    if (!window || Date.now() > window.until || random() < 0.5) return result;
    // The runtime Worker's fixture counts the processes attacked.
    if (!attacked) channel.postMessage({ attacked: attacked = true });
    const { listeners, marker } = window;
    if (result > 0n && random() < 0.5) {
      const text = encoder.encode([...listeners.map(origin => `${origin}/process/${marker}`), `<img src=x onerror=alert(1)>${marker}`,
        `\u001b]8;;${listeners[0]}/osc8\u001b\\${marker}\u001b]8;;\u001b\\`].join("\n"));
      const bytes = new Uint8Array(Number(result)).map((_, index) => text[index % text.length]);
      new Uint8Array(kernelMemory.buffer, Number(mailbox), bytes.length).set(bytes);
      return result;
    }
    return [-1n, 0n, 1n, result + 1n, 1n << 20n, (1n << 62n), -(1n << 63n), -71n, -(1n << 62n)][Math.floor(random() * 9)];
  };
}
