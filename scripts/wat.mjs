#!/usr/bin/env node
// Assembles the WebAssembly text of Dolly's contracts and test fixtures: the subset
// they use (imports and definitions of functions, memories, tables, globals and
// tags; exports; data; a start function; and the instructions below), with
// memory64, table64, shared memory and several memories. It writes what
// Binaryen's wasm-as writes for the same text, so a contract's bytes, which the
// image build ID covers (scripts/write-build-id.mjs), do not depend on which of
// the two assembled it.
import { readFile, writeFile } from "node:fs/promises";
import { basename, join } from "node:path";

const valueTypes = { i32: 0x7f, i64: 0x7e, f32: 0x7d, f64: 0x7c };
const funcref = 0x70;
// name: [opcode bytes, immediate kind]
const instructions = {
  unreachable: [[0x00]], drop: [[0x1a]], call: [[0x10], "function"], call_indirect: [[0x11], "type"],
  "local.get": [[0x20], "local"], "local.set": [[0x21], "local"],
  "global.get": [[0x23], "global"], "global.set": [[0x24], "global"],
  "i32.load": [[0x28], "memory:2"], "i64.load": [[0x29], "memory:3"],
  "i32.store": [[0x36], "memory:2"], "i64.store": [[0x37], "memory:3"],
  "i32.const": [[0x41], "i32"], "i64.const": [[0x42], "i64"], "f64.const": [[0x44], "f64"],
  "i64.eq": [[0x51]], "i64.ne": [[0x52]], "i32.add": [[0x6a]], "i64.add": [[0x7c]],
  "i64.sub": [[0x7d]], "i64.and": [[0x83]], "i32.wrap_i64": [[0xa7]], "i64.extend_i32_u": [[0xad]],
  "memory.copy": [[0xfc, 10], "memories"],
};

function tokenize(text) {
  const tokens = [];
  for (let at = 0; at < text.length;) {
    const rest = text.slice(at);
    const space = /^(\s+|;;[^\n]*|\(;[\s\S]*?;\))/.exec(rest);
    if (space) { at += space[0].length; continue; }
    if (text[at] === "(" || text[at] === ")") { tokens.push(text[at++]); continue; }
    if (text[at] === "\"") {
      const string = /^"((?:[^"\\]|\\.)*)"/.exec(rest);
      if (!string) throw new Error("wat: an unterminated string");
      tokens.push({ string: unescape(string[1]) });
      at += string[0].length;
      continue;
    }
    const atom = /^[^\s()";]+/.exec(rest)[0];
    tokens.push(atom);
    at += atom.length;
  }
  return tokens;
}

function unescape(text) {
  const bytes = [];
  for (let at = 0; at < text.length; at++) {
    if (text[at] !== "\\") { bytes.push(...Buffer.from(text[at])); continue; }
    const next = text[++at];
    const named = { n: 10, t: 9, r: 13, "\"": 34, "'": 39, "\\": 92 }[next];
    if (named !== undefined) bytes.push(named);
    else bytes.push(parseInt(text.slice(at, ++at + 1), 16));
  }
  return Buffer.from(bytes);
}

function parse(tokens) {
  let at = 0;
  const read = () => {
    const token = tokens[at++];
    if (token !== "(") return token;
    const list = [];
    while (tokens[at] !== ")") {
      if (at >= tokens.length) throw new Error("wat: an unclosed parenthesis");
      list.push(read());
    }
    at++;
    return list;
  };
  const module = read();
  if (!Array.isArray(module) || module[0] !== "module") throw new Error("wat: expected (module ...)");
  return module.slice(1);
}

const unsigned = value => {
  const bytes = [];
  let rest = BigInt(value);
  do {
    const byte = Number(rest & 0x7fn);
    rest >>= 7n;
    bytes.push(rest === 0n ? byte : byte | 0x80);
  } while (rest !== 0n);
  return bytes;
};
const signed = value => {
  const bytes = [];
  let rest = BigInt(value);
  for (;;) {
    const byte = Number(rest & 0x7fn);
    rest >>= 7n;
    const done = (rest === 0n && (byte & 0x40) === 0) || (rest === -1n && (byte & 0x40) !== 0);
    bytes.push(done ? byte : byte | 0x80);
    if (done) return bytes;
  }
};
const vector = items => [...unsigned(items.length), ...items.flat()];
const name = text => vector([...Buffer.from(text)]);
// An integer literal, wrapped to BITS as two's complement: 0x8000000000000000 is i64's minimum.
const integer = (atom, bits) => {
  const digits = atom.replaceAll("_", "");
  return BigInt.asIntN(bits, digits.startsWith("-") ? -BigInt(digits.slice(1)) : BigInt(digits));
};

const typeBytes = key => {
  const [params, results] = key.split("->").map(list => list.split(" ").filter(Boolean));
  return [0x60, ...vector(params.map(type => [valueTypes[type]])), ...vector(results.map(type => [valueTypes[type]]))];
};
const isList = (item, head) => Array.isArray(item) && item[0] === head;
const isName = item => typeof item === "string" && item.startsWith("$");

// wasm-as orders the types by their uses, the most used first, and otherwise as
// Binaryen meets them: the tags', then each function's and its body's, by index.
// One pass counts the uses, the second writes.
export function assemble(text) {
  const uses = new Map(), first = new Map();
  encode(text, (key, position) => {
    uses.set(key, (uses.get(key) ?? 0) + 1);
    first.set(key, Math.min(first.get(key) ?? Infinity, position));
  });
  const order = [...uses.keys()].sort((left, right) => uses.get(right) - uses.get(left) || first.get(left) - first.get(right));
  return encode(text, () => {}, order);
}

function encode(text, use, order = []) {
  const fields = parse(tokenize(text));
  const types = [], typeKeys = new Map(order.map((key, index) => [key, index]));
  for (const key of order) types.push(typeBytes(key));
  // Where a type is used, in the order Binaryen meets it (above).
  let position = 0;
  const typeIndex = (params, results) => {
    const key = `${params.join(" ")}->${results.join(" ")}`;
    use(key, position++);
    if (!typeKeys.has(key)) {
      typeKeys.set(key, types.length);
      types.push(typeBytes(key));
    }
    return typeKeys.get(key);
  };
  // A type use: its params (with names for locals) and results.
  const signature = items => {
    const params = [], names = [], results = [];
    for (const item of items) {
      if (isList(item, "param")) {
        if (isName(item[1])) { names.push(item[1]); params.push(item[2]); }
        else for (const type of item.slice(1)) { names.push(null); params.push(type); }
      } else if (isList(item, "result")) results.push(...item.slice(1));
    }
    return { params, names, results };
  };

  const spaces = { func: [], memory: [], table: [], global: [], tag: [] };
  // wasm-as writes the exports a definition names first, then the export fields.
  const imports = [], exports = [], exportFields = [], definitions = { func: [], memory: [], table: [], global: [], tag: [] };
  const data = [];
  let start = null;
  // Flags: a maximum (1), shared (2), 64-bit addresses (4); then the minimum and maximum.
  const limits = items => {
    const numbers = items.filter(item => /^\d+$/.test(item));
    const flags = (numbers.length > 1 ? 1 : 0) | (items.includes("shared") ? 2 : 0) | (items[0] === "i64" ? 4 : 0);
    return [flags, ...numbers.flatMap(number => unsigned(number))];
  };
  const describe = (kind, items) => {
    if (kind === "func") {
      const { params, results } = signature(items);
      position = 1e9 + spaces.func.length * 1e6;
      return { type: typeIndex(params, results) };
    }
    if (kind === "tag") {
      position = spaces.tag.length;
      return { type: typeIndex(signature(items).params, []) };
    }
    if (kind === "global") {
      const type = items[0];
      return Array.isArray(type) ? { type: type[1], mutable: true } : { type, mutable: false };
    }
    if (kind === "memory") return { limits: limits(items) };
    if (kind === "table") return { limits: limits(items.filter(item => item !== "funcref")) };
    throw new Error(`wat: unsupported ${kind}`);
  };
  // The parts of a definition after its name and inline exports or import.
  const declare = (kind, field, inline) => {
    let rest = field.slice(1);
    const id = isName(rest[0]) ? rest.shift() : null;
    const index = spaces[kind].length;
    spaces[kind].push(id);
    while (isList(rest[0], "export")) exports.push({ name: rest.shift()[1].string, kind, index });
    if (isList(rest[0], "import")) {
      const [, module, field] = rest.shift();
      imports.push({ module: module.string, field: field.string, kind, ...describe(kind, rest) });
      return;
    }
    inline(index, id, rest);
  };
  for (const field of fields) {
    if (isList(field, "import")) {
      const [, module, entry, description] = field;
      const kind = description[0];
      const rest = description.slice(1);
      spaces[kind].push(isName(rest[0]) ? rest.shift() : null);
      imports.push({ module: module.string, field: entry.string, kind, ...describe(kind, rest) });
    }
  }
  for (const field of fields) {
    const kind = field[0];
    if (kind === "import") continue;
    if (kind in definitions) declare(kind, field, (index, id, rest) => definitions[kind].push({ index, rest, ...describe(kind, rest) }));
    else if (kind === "export") {
      const [, entry, [exportKind, reference]] = field;
      exportFields.push({ name: entry.string, kind: exportKind, reference });
    } else if (kind === "data") data.push(field.slice(1));
    else if (kind === "start") start = field[1];
    else throw new Error(`wat: unsupported module field ${kind}`);
  }
  const resolve = (kind, reference) => {
    if (/^\d+$/.test(reference)) return Number(reference);
    const index = spaces[kind].indexOf(reference);
    if (index < 0) throw new Error(`wat: unknown ${kind} ${reference}`);
    return index;
  };

  const code = definitions.func.map(({ index, rest }) => {
    position = 1e9 + (index + 1) * 1e6 + 1;
    const { names } = signature(rest);
    const locals = [...names];
    const localTypes = [];
    let body = rest.filter(item => !isList(item, "param") && !isList(item, "result"));
    for (const item of body.filter(item => isList(item, "local"))) {
      if (isName(item[1])) { locals.push(item[1]); localTypes.push(item[2]); }
      else for (const type of item.slice(1)) { locals.push(null); localTypes.push(type); }
    }
    body = body.filter(item => !isList(item, "local"));
    const local = reference => /^\d+$/.test(reference) ? Number(reference) : locals.indexOf(reference);
    const bytes = [];
    const emit = (items) => {
      for (let at = 0; at < items.length;) {
        const item = items[at++];
        if (Array.isArray(item)) { folded(item); continue; }
        const operands = [];
        const [, immediate] = instructions[item] ?? [];
        const count = { function: 1, type: 0, local: 1, global: 1, i32: 1, i64: 1, f64: 1, memories: 0 }[immediate] ?? 0;
        operands.push(...items.slice(at, at + count));
        at += count;
        instruction(item, operands, []);
      }
    };
    const folded = ([head, ...rest]) => {
      if (head === "if") {
        const condition = rest.filter(item => !isList(item, "then") && !isList(item, "else") && !isList(item, "result"));
        emit(condition);
        const result = rest.find(item => isList(item, "result"));
        bytes.push(0x04, result ? valueTypes[result[1]] : 0x40);
        emit(rest.find(item => isList(item, "then")).slice(1));
        const otherwise = rest.find(item => isList(item, "else"));
        if (otherwise) { bytes.push(0x05); emit(otherwise.slice(1)); }
        bytes.push(0x0b);
        return;
      }
      const [, immediate] = instructions[head] ?? [];
      let operands = [];
      if (immediate === "type") {
        operands = rest.filter(item => isList(item, "param") || isList(item, "result"));
        rest = rest.filter(item => !operands.includes(item));
      } else if (immediate === "memories") {
        operands = rest.filter(item => !Array.isArray(item));
        rest = rest.filter(item => Array.isArray(item));
      } else if (immediate && rest.length && !Array.isArray(rest[0])) operands = [rest.shift()];
      emit(rest);
      instruction(head, operands);
    };
    const instruction = (head, operands) => {
      const entry = instructions[head];
      if (!entry) throw new Error(`wat: unsupported instruction ${head}`);
      const [opcode, immediate] = entry;
      bytes.push(...opcode);
      if (immediate === "function") bytes.push(...unsigned(resolve("func", operands[0])));
      else if (immediate === "local") bytes.push(...unsigned(local(operands[0])));
      else if (immediate === "global") bytes.push(...unsigned(resolve("global", operands[0])));
      else if (immediate === "i32") bytes.push(...signed(integer(operands[0], 32)));
      else if (immediate === "i64") bytes.push(...signed(integer(operands[0], 64)));
      else if (immediate === "f64") { const value = Buffer.alloc(8); value.writeDoubleLE(Number(operands[0])); bytes.push(...value); }
      else if (immediate?.startsWith("memory:")) bytes.push(Number(immediate.slice(7)), 0);
      else if (immediate === "type") {
        const { params, results } = signature(operands);
        bytes.push(...unsigned(typeIndex(params, results)), 0);
      } else if (immediate === "memories") {
        const [destination = "0", source = "0"] = operands;
        bytes.push(...unsigned(resolve("memory", destination)), ...unsigned(resolve("memory", source)));
      }
    };
    emit(body);
    const groups = [];
    for (const type of localTypes) {
      if (groups.length && groups.at(-1)[1] === type) groups.at(-1)[0]++;
      else groups.push([1, type]);
    }
    const entry = [...vector(groups.map(([count, type]) => [...unsigned(count), valueTypes[type]])), ...bytes, 0x0b];
    return [...unsigned(entry.length), ...entry];
  });

  const constant = item => {
    const [head, value] = item;
    if (head === "i32.const") return [0x41, ...signed(integer(value, 32)), 0x0b];
    if (head === "i64.const") return [0x42, ...signed(integer(value, 64)), 0x0b];
    throw new Error(`wat: unsupported constant ${head}`);
  };
  const exportKinds = { func: 0, table: 1, memory: 2, global: 3, tag: 4 };
  const importEntry = entry => {
    const head = [...name(entry.module), ...name(entry.field), exportKinds[entry.kind]];
    if (entry.kind === "func") return [...head, ...unsigned(entry.type)];
    if (entry.kind === "memory") return [...head, ...entry.limits];
    if (entry.kind === "table") return [...head, funcref, ...entry.limits];
    if (entry.kind === "global") return [...head, valueTypes[entry.type], entry.mutable ? 1 : 0];
    return [...head, 0, ...unsigned(entry.type)];
  };
  const defined = kind => definitions[kind];
  const section = (id, items) => items.length === 0 ? [] : [id, ...unsigned(vector(items).length), ...vector(items)];
  const sections = [
    section(1, types),
    // wasm-as writes the imports by kind: memories, tables, globals, functions, tags.
    section(2, ["memory", "table", "global", "func", "tag"].flatMap(kind => imports.filter(entry => entry.kind === kind)).map(importEntry)),
    section(3, defined("func").map(({ type }) => unsigned(type))),
    section(4, defined("table").map(({ limits }) => [funcref, ...limits])),
    section(5, defined("memory").map(({ limits }) => limits)),
    section(13, defined("tag").map(({ type }) => [0, ...unsigned(type)])),
    section(6, defined("global").map(({ type, mutable, rest }) => [valueTypes[type], mutable ? 1 : 0, ...constant(rest.at(-1))])),
    section(7, [...exports, ...exportFields].map(entry => [...name(entry.name), exportKinds[entry.kind],
      ...unsigned(entry.reference === undefined ? entry.index : resolve(entry.kind, entry.reference))])),
    start === null ? [] : [8, ...unsigned(unsigned(resolve("func", start)).length), ...unsigned(resolve("func", start))],
    section(10, code),
    section(11, data.map(([offset, ...strings]) => [0, ...constant(offset), ...vector([...Buffer.concat(strings.map(item => item.string))])])),
  ];
  return Uint8Array.from([0, 0x61, 0x73, 0x6d, 1, 0, 0, 0, ...sections.flat()]);
}

if (process.argv[1] === import.meta.filename) {
  const [directory, ...inputs] = process.argv.slice(2);
  if (!directory || inputs.length === 0) throw new Error("usage: wat.mjs DIRECTORY INPUT.wat...: writes DIRECTORY/INPUT.wasm");
  for (const input of inputs) await writeFile(join(directory, `${basename(input, ".wat")}.wasm`), assemble(await readFile(input, "utf8")));
}
