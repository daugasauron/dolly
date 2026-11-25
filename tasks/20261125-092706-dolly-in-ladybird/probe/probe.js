// Shared by the probe pages: a small WebAssembly assembler, the modules the probes run, and the report.
const leb = value => { // unsigned LEB128 of a Number or BigInt
  let v = BigInt(value); const out = [];
  do { let byte = Number(v & 0x7fn); v >>= 7n; if (v) byte |= 0x80; out.push(byte); } while (v);
  return out;
};
const sleb = value => {
  let v = BigInt(value); const out = [];
  for (;;) { const byte = Number(v & 0x7fn); v >>= 7n;
    if ((v === 0n && !(byte & 0x40)) || (v === -1n && (byte & 0x40))) { out.push(byte); return out; }
    out.push(byte | 0x80); }
};
const section = (id, bytes) => [id, ...leb(bytes.length), ...bytes];
const vec = items => [...leb(items.length), ...items.flat()];
const name = text => [...leb(text.length), ...[...text].map(c => c.charCodeAt(0))];
// module({ types, memory: [flags, min, max?], funcs: [{ type, locals, body }], exports: [[name, kind, index]], imports })
function module({ types = [], imports = [], funcs = [], memory, exports = [] }) {
  const sections = [[0x00, 0x61, 0x73, 0x6d, 0x01, 0x00, 0x00, 0x00]];
  sections.push(section(1, vec(types.map(([params, results]) => [0x60, ...vec(params.map(p => [p])), ...vec(results.map(r => [r]))]))));
  if (imports.length) sections.push(section(2, vec(imports)));
  sections.push(section(3, vec(funcs.map(f => leb(f.type)))));
  if (memory) sections.push(section(5, vec([[memory[0], ...leb(memory[1]), ...(memory.length > 2 ? leb(memory[2]) : [])]])));
  sections.push(section(7, vec(exports.map(([n, kind, index]) => [...name(n), kind, ...leb(index)]))));
  sections.push(section(10, vec(funcs.map(f => {
    const body = [...vec((f.locals ?? []).map(([count, type]) => [...leb(count), type])), ...f.body, 0x0b];
    return [...leb(body.length), ...body];
  }))));
  return new Uint8Array(sections.flat());
}
const I32 = 0x7f, I64 = 0x7e;
const modules = {
  // memory64: an i64 store and load at an i64 address of a 64-bit memory.
  memory64: module({ types: [[[], [I64]]], memory: [0x04, 1], funcs: [{ type: 0,
    body: [0x42, ...sleb(8), 0x42, ...sleb(42), 0x37, 0x03, 0x00, 0x42, ...sleb(8), 0x29, 0x03, 0x00] }],
    exports: [["run", 0, 0], ["memory", 2, 0]] }),
  // A loop of n steps: acc = acc * 31 + i, in i32.
  loop: module({ types: [[[I32], [I32]]], funcs: [{ type: 0, locals: [[2, I32]], body: [
    0x02, 0x40, 0x03, 0x40,
    0x20, 0x01, 0x20, 0x00, 0x4f, 0x0d, 0x01,
    0x20, 0x02, 0x41, ...sleb(31), 0x6c, 0x20, 0x01, 0x6a, 0x21, 0x02,
    0x20, 0x01, 0x41, 0x01, 0x6a, 0x21, 0x01,
    0x0c, 0x00, 0x0b, 0x0b, 0x20, 0x02] }], exports: [["run", 0, 0]] }),
  // A loop of n steps over a 64-bit memory: load, add, store at i64 addresses (i & 1023) * 8.
  loop64: module({ types: [[[I64], [I64]]], memory: [0x04, 1], funcs: [{ type: 0, locals: [[2, I64]], body: [
    0x02, 0x40, 0x03, 0x40,
    0x20, 0x01, 0x20, 0x00, 0x5a, 0x0d, 0x01, // i >= n (i64.ge_u)
    0x20, 0x01, 0x42, ...sleb(1023), 0x83, 0x42, ...sleb(8), 0x7e, 0x22, 0x02, // addr = (i & 1023) * 8 (local.tee 2)
    0x20, 0x02, 0x29, 0x03, 0x00, 0x20, 0x01, 0x7c, 0x37, 0x03, 0x00, // mem[addr] = mem[addr] + i
    0x20, 0x01, 0x42, 0x01, 0x7c, 0x21, 0x01,
    0x0c, 0x00, 0x0b, 0x0b, 0x42, 0x00, 0x29, 0x03, 0x00] }], exports: [["run", 0, 0]] }),
  // Threads: a shared 32-bit memory and i32.atomic.rmw.add.
  shared32: module({ types: [[[], [I32]]], memory: [0x03, 1, 1], funcs: [{ type: 0,
    body: [0x41, 0x00, 0x41, 0x05, 0xfe, 0x1e, 0x02, 0x00] }], exports: [["run", 0, 0]] }),
  // Threads as Dolly uses them: a shared 64-bit memory and an atomic add at an i64 address.
  shared64: module({ types: [[[], [I32]]], memory: [0x07, 1, 1], funcs: [{ type: 0,
    body: [0x42, 0x00, 0x41, 0x05, 0xfe, 0x1e, 0x02, 0x00] }], exports: [["run", 0, 0]] }),
};
async function report(label, results) {
  const body = JSON.stringify({ label, agent: navigator.userAgent, results });
  try { await fetch("/probe-report", { method: "POST", body }); } catch (error) { document.body.textContent += ` report failed: ${error}`; }
  document.body.textContent += ` ${body}`;
}
// Runs a check, its value or its error, as a string.
// ?skip=K1|K2 leaves out the checks whose names hold one of the words (a check that kills the browser).
const skipped = (new URLSearchParams(location.search).get("skip") ?? "").split("|").filter(Boolean);
async function check(results, key, f) {
  if (skipped.some(word => key.includes(word))) { results[key] = "skipped"; return; }
  try { const value = await f(); results[key] = typeof value === "string" ? value : JSON.stringify(value ?? null, (k, v) => typeof v === "bigint" ? `${v}n` : v); }
  catch (error) { results[key] = `error: ${error?.name ?? ""} ${error?.message ?? error}`; }
}
