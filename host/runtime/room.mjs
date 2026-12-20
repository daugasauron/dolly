// How much room the browser has left for shared WebAssembly memories, which reserve their ceilings
// at once, where it has little (WebKit on iOS: 16 GiB in all), for the runtime Worker (runtime.mjs):
// this reserves 256 MiB memories until the browser refuses one and tells the page the bytes it held.
// The page ends it, which gives them back at once, and only then passes them on: until then nothing
// else of the page's (its buffers come from the same room on iOS) could have any.
const chunkPages = 4096n, most = 256;
onmessage = () => {
  const held = [];
  try {
    while (held.length < most) held.push(new WebAssembly.Memory({ initial: 1n, maximum: chunkPages, shared: true, address: "i64" }));
  } catch {}
  postMessage(BigInt(held.length) * chunkPages * 65536n);
};
postMessage(null);
