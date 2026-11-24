const unit = {
  name: "unit",
  resolveId: source => source === "virtual:unit" ? source : null,
  load: id => id === "virtual:unit" ? "export default 'm';" : null,
};
export default { plugins: [unit] };
