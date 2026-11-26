// The workers probe's Worker: each message an operation, each answer a string.
onmessage = async ({ data }) => {
  try {
    if (data.op === "echo") postMessage(`classic Worker ran (crossOriginIsolated ${self.crossOriginIsolated})`);
    if (data.op === "wasm") {
      const { instance } = await WebAssembly.instantiate(data.bytes);
      postMessage(`run(50) = ${instance.exports.run(50)}`);
    }
    if (data.op === "kernel") {
      const t = performance.now();
      const module = await WebAssembly.compileStreaming(fetch("kernel.wasm"));
      postMessage(`compiled in ${Math.round(performance.now() - t)} ms, ${WebAssembly.Module.imports(module).length} imports`);
    }
    if (data.op === "module") postMessage(`run(50) = ${new WebAssembly.Instance(data.module).exports.run(50)}`);
    if (data.op === "sab") {
      const view = new Int32Array(data.sab);
      Atomics.store(view, 0, 42);
      postMessage(`worker got ${data.sab.constructor.name} and wrote 42`);
    }
    if (data.op === "wait") {
      const t = performance.now();
      const result = Atomics.wait(new Int32Array(data.sab), 0, 0, 10000);
      postMessage(`Atomics.wait returned ${result} after ${Math.round(performance.now() - t)} ms`);
    }
    if (data.op === "memory") {
      new Int32Array(data.memory.buffer)[0] = 7;
      postMessage(`worker got ${data.memory.buffer.constructor.name} and wrote 7`);
    }
  } catch (error) {
    postMessage(`error: ${error?.name ?? ""} ${error?.message ?? error}`);
  }
};
