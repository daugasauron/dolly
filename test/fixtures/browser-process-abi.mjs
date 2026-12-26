import { appendCustomSection, exportIndex, parseWasmInterface } from "../../page/wasm-interface.mjs";
import { libcStamp, validateProcessInterface } from "../../page/process-abi.mjs";
import { DOLLY_PROCESS_ABI_DIGEST } from "../../dist/dolly-process-abi.mjs";
import { DOLLY_ERRNO } from "../../page/process-constants.mjs";
import { controlBytes } from "../../page/process-control.mjs";

function check(condition, message) {
  if (!condition) throw new Error(message);
}

const dist = async name => (await fetch(new URL(`../../dist/${name}`, import.meta.url))).arrayBuffer();
// What the supervisor gives every process Worker: the gate and a kernel memory
// with a mailbox in it (unused here: these programs enter no kernel).
let gateModule, kernelMemory;

// Runs the program in a process Worker configured as the supervisor would,
// with this memory handed over as a thread's is, so the program's writes to it
// can be read afterwards. Its exports go as the supervisor sends them.
async function runWorker({ memory, processInterface, ...configuration }) {
  gateModule ??= await WebAssembly.compile(await dist("dolly-process-gate-0.wasm"));
  kernelMemory ??= new WebAssembly.Memory({ initial: 1024n, maximum: 262144n, shared: true, address: "i64" });
  const worker = new Worker(new URL("../../page/process-worker.mjs", import.meta.url), { type: "module" });
  const channel = new MessageChannel();
  let timer;
  try {
    await new Promise((resolve, reject) => {
      timer = setTimeout(() => reject(new Error("fixture process did not finish")), 5000);
      worker.onerror = event => reject(new Error(event.message));
      worker.onmessage = ({ data }) => {
        if (data.type === "finished") resolve();
        else if (data.type !== "started") reject(new Error(data.message ?? `unexpected process message: ${data.type}`));
      };
      worker.postMessage({ type: "configure", pid: 1, processors: 1, control: new SharedArrayBuffer(controlBytes), clockOrigin: performance.timeOrigin,
        local: [], memory: { initial: BigInt(memory.buffer.byteLength / 65536), maximum: 262144n }, port: channel.port1,
        mailbox: 65536, gateModule, kernelMemory, ...configuration,
        processInterface: { ...processInterface, exports: exportIndex(processInterface.exports) } }, [channel.port1]);
      channel.port2.postMessage({ memory, received: new Int32Array(new SharedArrayBuffer(4)) });
    });
  } finally { clearTimeout(timer); worker.terminate(); channel.port2.close(); }
}

// What the supervisor hands the Worker of an executable that records dso@0.
const dsoModule = async () => [{ bundle: new Blob([await dist("dolly-process-dso.mjs")], { type: "text/javascript" }),
  configuration: { hostAbi: new Map(), contract: parseWasmInterface(await dist("dolly-dso-0.wasm")) } }];

async function runDsoChecks() {
  const fetchBytes = async path => new Uint8Array(await (await fetch(path)).arrayBuffer());
  const local = await dsoModule();
  const hostBytes = await fetchBytes("/fixture/process-dso-host.wasm");
  const host = parseWasmInterface(hostBytes);
  const processInterface = { ...host, libc: libcStamp(host) };
  const module = await WebAssembly.compile(hostBytes);
  const errors = {
    "wrong-self": /DSO answer: expected func\(i64\)->\(i64\), got func\(i32\)->\(i32\)/,
    "wrong-provider": /DSO provided: expected func\(i32\)->\(i32\), got func\(i64\)->\(i64\)/,
    "wrong-stack": /DSO env.__stack_pointer/,
    "wrong-table": /DSO env.__indirect_function_table/,
    "wrong-memory": /DSO env.memory/,
    "small-memory": /DSO memory: expected memory64/,
    "small-table": /DSO __indirect_function_table: expected table64/,
    "wrong-base": /DSO env.__memory_base/,
    "wrong-tag": /DSO exception: expected tag/,
    "wrong-got": /DSO GOT.func.answer/,
    "wrong-symbol-kind": /DSO GOT.func.data: expected a function symbol/,
    "wrong-data": /DSO GOT.mem.data/,
    "wrong-hook": /DSO __wasm_call_ctors/,
    // A library of a libc that stamps its ABI, in a program of one that does not.
    "wrong-libc": /another libc than its program/,
  };
  const file = { "bad-host": "types", "wrong-libc": "libc" };
  for (const name of ["types", "local", "start", "libc", ...Object.keys(errors), "bad-host"]) {
    const bytes = await fetchBytes(`/fixture/dso-${file[name] ?? name}.wasm`);
    await WebAssembly.compile(bytes); // Each negative fixture is valid Wasm.
    const memory = new WebAssembly.Memory({ initial: 1n, maximum: 262144n, shared: true, address: "i64" });
    const data = new DataView(memory.buffer);
    data.setBigUint64(80, BigInt(16 + bytes.length), true);
    data.setBigUint64(1032, BigInt(bytes.length), true);
    new Uint8Array(memory.buffer, 1040, bytes.length).set(bytes);
    let configuration = { module, processInterface, memory, local };
    // A program of the library's libc.
    if (name === "libc") configuration.processInterface = { ...processInterface, libc: libcStamp(parseWasmInterface(bytes)) };
    if (name === "bad-host") {
      const badBytes = await fetchBytes("/fixture/process-dso-bad-host.wasm");
      const badHost = parseWasmInterface(badBytes);
      configuration = { ...configuration, module: await WebAssembly.compile(badBytes),
        processInterface: { ...badHost, libc: libcStamp(badHost) } };
    }
    await runWorker(configuration);
    const error = errors[name] ?? (name === "bad-host" ? /DSO __dolly_dso_allocate/ : undefined);
    if (error) {
      check(data.getInt32(136, true) === DOLLY_ERRNO.ENOEXEC, `${name}: expected target ENOEXEC`);
      const message = new TextDecoder().decode(new Uint8Array(memory.buffer, 144, data.getUint32(140, true)).slice());
      check(error.test(message), `${name}: unexpected error ${message}`);
      check(data.getUint32(64, true) === 0 && data.getBigUint64(68, true) === 0n,
        `${name}: rejected library allocated storage or ran constructors`);
    } else {
      check(data.getInt32(136, true) === 0, `${name}: valid DSO load failed`);
      check(data.getUint32(64, true) === 1 && data.getBigUint64(68, true) === 42n,
        `${name}: direct/GOT function resolution or constructors failed`);
      check(data.getBigUint64(88, true) === 32768n, `${name}: GOT.mem data export was not rebased`);
      if (name === "start") check(data.getUint32(76, true) === 1, "Wasm initialization did not run");
    }
  }
  return { rejected: Object.keys(errors).length + 1, loaded: 4 };
}

export async function runProcessAbiChecks() {
  const contract = parseWasmInterface(await (await fetch(
    new URL("../../dist/dolly-process-0.wasm", import.meta.url),
  )).arrayBuffer());
  const validate = bytes => validateProcessInterface(contract, parseWasmInterface(bytes), DOLLY_PROCESS_ABI_DIGEST);
  const fetchFixture = async name => new Uint8Array(await (await fetch(
    new URL(`/fixture/process-${name}.wasm`, location.origin),
  )).arrayBuffer());
  let rejected = 0;
  const deny = (bytes, pattern) => {
    try { validate(bytes); } catch (error) {
      check(pattern.test(String(error)), `unexpected ABI error: ${error}`);
      rejected++; return;
    }
    throw new Error("incompatible process passed admission");
  };
  for (const [name, pattern] of [
    ["wrong-call", /import dolly_process_0.call must be/],
    ["wrong-start", /incompatible process export _start/],
    ["wrong-memory", /process memory is outside/],
    ["wrong-import", /import env\.fetch is outside/],
  ]) {
    const bytes = await fetchFixture(name);
    await WebAssembly.compile(bytes); // Valid Wasm; it is the ABI that is wrong.
    deny(bytes, pattern);
  }
  const bytes = await fetchFixture("no-dso");
  const mismatch = bytes.slice();
  const record = parseWasmInterface(mismatch).customSectionData.find(x => x.name === "dolly.process.memory").data;
  new DataView(record.buffer, record.byteOffset, record.byteLength).setBigUint64(0, 2n, true);
  deny(mismatch, /memory does not match its memory import/);
  const stamp = parseWasmInterface(bytes).customSectionData.find(x => x.name === "dolly.process").data;
  deny(appendCustomSection(bytes, "dolly.process", stamp), /exactly one dolly.process section/);

  const memory = new WebAssembly.Memory({ ...validate(bytes), shared: true, address: "i64" });
  const module = await WebAssembly.compile(bytes);
  // An executable without a table or stack pointer has no namespace to load into.
  await runWorker({ module, memory, processInterface: parseWasmInterface(bytes), local: await dsoModule() });
  const data = new DataView(memory.buffer);
  check(data.getInt32(136, true) === DOLLY_ERRNO.ENOSYS, "missing DSO support did not return target ENOSYS");
  check(data.getBigInt64(400, true) === -BigInt(DOLLY_ERRNO.ENOSYS), "missing FFI support did not return target ENOSYS");
  return { rejected, optionalFacilities: "ENOSYS", errno: DOLLY_ERRNO, dso: await runDsoChecks() };
}
