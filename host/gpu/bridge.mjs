import { DOLLY_ERRNO as E } from "./abi.mjs";
import { DOLLY_GPU_SLOTS, DOLLY_GPU_REPLY_BYTES } from "./abi.mjs";

// The GPU Worker (worker.mjs) is the page's (gpu.mjs); this side reaches it on PORT.
export async function createGpuBridge(memory, mailbox, port, shown, complete, status) {
  // A request rings the control's first word (1, then 0 once answered, its status in the second)
  // with its packet's address and size in the second and third 64-bit words: a round trip took
  // 3.7 µs so in Firefox 159 and 4.0 µs in Chrome, 20 and 5.9 µs as a message on the port.
  const control = new Int32Array(new SharedArrayBuffer(32)), request = new BigInt64Array(control.buffer);
  let failed = false;
  let ready, rejectReady;
  const initialized = new Promise((resolve, reject) => { ready = resolve; rejectReady = reject; });
  const timer = setTimeout(() => stop("GPU provider did not initialize"), 10000);
  function stop(message) {
    if (failed) return;
    failed = true;
    clearTimeout(timer);
    rejectReady(new Error(message));
    port.close();
    // A failed provider must wake every admitted process, including a wait.
    for (let i=0; i<DOLLY_GPU_SLOTS; ++i) {
      const words = new Int32Array(memory.buffer, mailbox+i*(64+DOLLY_GPU_REPLY_BYTES), 16);
      Atomics.store(words,3,E.EIO); Atomics.store(words,4,0); Atomics.store(words,0,1);
    }
    status({active:false,error:message});
    queueMicrotask(complete);
  }
  // An answer the Worker published rings the seventh word: as a message each took a turn of both
  // Workers' message queues.
  async function listen() {
    for (let seen = 0; !failed;) {
      await Atomics.waitAsync(control, 6, seen).value;
      seen = Atomics.load(control, 6);
      if (!failed) complete();
    }
  }
  port.onmessage = ({data}) => {
    if (data.type === "ready") { clearTimeout(timer); ready(); }
    else if (data.type === "status") status(data);
    else if (data.type === "failed") stop(data.message);
  };
  port.postMessage({type:"configure", memory, mailbox, shown, control:control.buffer});
  await initialized;
  void listen();
  function dispatch({address, bytes}) {
    if (failed) return -E.EIO;
    request[1] = BigInt(address); request[2] = BigInt(bytes);
    Atomics.store(control,0,1);
    Atomics.notify(control,0);
    // Waits for the packet's copy, its checks and what of it runs without waiting, never for the GPU.
    if (Atomics.wait(control,0,1,5000) === "timed-out") {
      stop("GPU provider stopped acknowledging requests");
      return -E.EIO;
    }
    return Atomics.load(control,1);
  }
  return { dispatch, stop, dispose: () => stop("GPU provider closed") };
}
