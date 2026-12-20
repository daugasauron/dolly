// How much room the browser has left for shared WebAssembly memories, which reserve their ceilings
// at once, where it has little (WebKit on iOS: 16 GiB in all): asked by the runtime Worker
// (runtime.mjs) on the port the page sends once this has loaded. It reserves 256 MiB memories until
// the browser refuses one, posts the bytes it held, and tells the page, which ends it: an ended
// Worker's memories are the browser's again at once.
const chunkPages = 4096n, most = 256;
onmessage = ({ data: port }) => {
  const held = [];
  try {
    while (held.length < most) held.push(new WebAssembly.Memory({ initial: 1n, maximum: chunkPages, shared: true, address: "i64" }));
  } catch {}
  port.postMessage(BigInt(held.length) * chunkPages * 65536n);
  postMessage("measured");
};
postMessage(null);
