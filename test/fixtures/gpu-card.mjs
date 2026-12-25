// The software adapter of a machine without a graphics card, named as a card's: what the page says of a card needs none.
for (const [name, value] of Object.entries({ vendor: "made-up", architecture: "card", description: "", isFallbackAdapter: false })) {
  Object.defineProperty(GPUAdapterInfo.prototype, name, { get: () => value });
}
