// An iPhone's room for shared WebAssembly memories in a desktop WebKit (test/browser.mjs, webkit): on
// iOS, where every browser is WebKit, shared memories reserve their ceilings in a cage of 16 GiB
// (bmalloc's Gigacage.h: hasCapacityToUseLargeGigacage is false there), less a slide of up to 0.25 GiB;
// on desktop it is 64 GiB. `free`, the 256 MiB memories this page's process could reserve (measured
// by freeChunks, from a Worker whose end gave them back), less the iPhone's 15.75 GiB, are reserved
// before the page's scripts and kept: nothing is dropped, which WebKit would give back only later.
(free => {
  if (globalThis.__iosCageBallast || typeof WebAssembly?.Memory !== "function") return;
  const ballast = [];
  try {
    while (ballast.length < free - 63) ballast.push(new WebAssembly.Memory({ initial: 1n, maximum: 4096n, shared: true, address: "i64" }));
  } catch {}
  globalThis.__iosCageBallast = ballast;
})
