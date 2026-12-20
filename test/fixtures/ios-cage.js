// An iPhone's room for shared WebAssembly memories in a desktop WebKit (test/browser.mjs, webkit): on
// iOS, where every browser is WebKit, shared memories reserve their ceilings in a cage of 16 GiB
// (bmalloc's Gigacage.h: hasCapacityToUseLargeGigacage is false there), less a slide of up to 0.25 GiB;
// on desktop it is 64 GiB. Ballast reserved before the page's scripts leaves 15.75 GiB of this
// process's cage, which its Workers share. The ballast dropped returns to the cage only when this heap
// is collected, which a refusal in this heap does first: one request larger than what is left.
(() => {
  if (globalThis.__iosCageBallast || typeof WebAssembly?.Memory !== "function") return;
  const chunk = 4096n, chunkGiB = 0.25, kept = [];
  try { for (;;) kept.push(new WebAssembly.Memory({ initial: 1n, maximum: chunk, shared: true, address: "i64" })); } catch {}
  globalThis.__iosCageBallast = kept.slice(0, Math.max(0, kept.length - Math.round(15.75 / chunkGiB)));
  kept.length = 0;
  try { new WebAssembly.Memory({ initial: 1n, maximum: 262144n, shared: true, address: "i64" }); } catch {}
})();
