// taped TAPE.wasm PROGRAM...: each program is written anew, in its place, so that it tapes its calls: tape.c, built to TAPE.wasm,
// stands where its one import `dolly_process_0.call` was, with a memory of its own beside the program's. What is no program of
// Dolly, and what is taped already, stays as it is.
//
// taped -l SOURCE LINES TAPE.wasm PROGRAM: also each store of the program notes which line of SOURCE (built with -gline-tables-only) it is
// of, a number for each byte in the tape's memory, and does nothing while that line is switched off. What a library writes is
// the line's that called it. LINES gets each number and its line; 1 is of no line of SOURCE, 0 is what no instruction wrote.
#include <algorithm>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <map>
#include <stdexcept>
#include <string>
#include <vector>

using Bytes = std::vector<uint8_t>;

struct Reader {
  const uint8_t *at, *end;
  uint8_t byte() { if (at >= end) throw std::runtime_error("the module ends early"); return *at++; }
  uint64_t number() {
    uint64_t value = 0;
    for (int shift = 0;; shift += 7) { uint8_t b = byte(); value |= uint64_t(b & 127) << shift; if (b < 128) return value; }
  }
  void skip(uint64_t n) { if (n > uint64_t(end - at)) throw std::runtime_error("the module ends early"); at += n; }
};

static void put(Bytes &out, uint64_t value) { do { uint8_t b = value & 127; value >>= 7; out.push_back(value ? b | 128 : b); } while (value); }
static void put(Bytes &out, const Bytes &other) { out.insert(out.end(), other.begin(), other.end()); }
static void section(Bytes &out, int id, const Bytes &body) { out.push_back(id); put(out, body.size()); put(out, body); }

// Reads an instruction's operands past its opcode.
static void operands(Reader &in, int op) {
  auto memory = [&] { uint64_t flags = in.number(); if (flags & 64) in.number(); in.number(); };
  auto signed_ = [&] { while (in.byte() & 128) {} };
  switch (op) {
    case 0x02: case 0x03: case 0x04: case 0x06: signed_(); return;  // A block's type.
    case 0x07: case 0x08: case 0x09: case 0x0c: case 0x0d: case 0x10: case 0x12: case 0x14: case 0x15: case 0x18:
    case 0x20: case 0x21: case 0x22: case 0x23: case 0x24: case 0x25: case 0x26: case 0x3f: case 0x40: case 0xd2: case 0xd5: case 0xd6: in.number(); return;
    case 0x11: case 0x13: in.number(); in.number(); return;
    case 0x0e: for (uint64_t n = in.number() + 1; n; n--) in.number(); return;
    case 0x1c: for (uint64_t n = in.number(); n; n--) signed_(); return;
    case 0x1f: signed_(); for (uint64_t n = in.number(); n; n--) if (in.byte() < 2) in.number(), in.number(); else in.number(); return;
    case 0x41: case 0x42: case 0xd0: signed_(); return;
    case 0x43: in.skip(4); return;
    case 0x44: in.skip(8); return;
    case 0xfc: {
      uint64_t sub = in.number();
      if (sub == 8 || sub == 10 || sub == 12 || sub == 14) in.number(), in.number();
      else if (sub == 9 || sub == 11 || sub == 13 || (sub >= 15 && sub <= 17)) in.number();
      return;
    }
    case 0xfd: {
      uint64_t sub = in.number();
      if (sub <= 11 || sub == 92 || sub == 93) memory();
      else if (sub == 12 || sub == 13) in.skip(16);
      else if (sub >= 21 && sub <= 34) in.skip(1);
      else if (sub >= 84 && sub <= 91) memory(), in.skip(1);
      return;
    }
    case 0xfe: if (in.number() == 3) in.skip(1); else memory(); return;
  }
  if (op >= 0x28 && op <= 0x3e) memory();
}


struct Part { int id; Bytes body; };
static std::vector<Part> parts_of(const Bytes &module) {
  if (module.size() < 8 || memcmp(module.data(), "\0asm\1\0\0\0", 8)) throw std::runtime_error("no WebAssembly module");
  std::vector<Part> parts;
  Reader in{module.data() + 8, module.data() + module.size()};
  while (in.at < in.end) {
    int id = in.byte();
    uint64_t size = in.number();
    const uint8_t *from = in.at;
    in.skip(size);
    parts.push_back({id, Bytes(from, from + size)});
  }
  return parts;
}
static Bytes *find(std::vector<Part> &parts, int id) { for (auto &part : parts) if (part.id == id) return &part.body; return nullptr; }
static Reader reader(const Bytes &bytes) { return {bytes.data(), bytes.data() + bytes.size()}; }
static int64_t signed_number(Reader &in) {
  int64_t value = 0; int shift = 0; uint8_t b;
  do { b = in.byte(); value |= int64_t(b & 127) << shift; shift += 7; } while (b & 128);
  return shift < 64 && b & 64 ? value | -(int64_t(1) << shift) : value;
}
struct Limits { int flags; uint64_t least; };
static Limits limits(Reader &in) { int flags = in.byte(); uint64_t least = in.number(); if (flags & 1) in.number(); return {flags, least}; }

struct Imports { uint32_t functions = 0, globals = 0, memories = 0, first_type = 0; std::vector<std::string> names; std::vector<uint32_t> types; };
static Imports imports_of(const Bytes &section) {
  Imports out;
  Reader in = reader(section);
  for (uint64_t n = in.number(); n; n--) {
    in.skip(in.number());
    uint64_t length = in.number();
    std::string name((const char *)in.at, length);
    in.skip(length);
    int kind = in.byte();
    if (kind == 0) { out.names.push_back(name); out.types.push_back(in.number()); out.functions++; }
    else if (kind == 1) { in.byte(); limits(in); }
    else if (kind == 2) { limits(in); out.memories++; }
    else if (kind == 3) { in.skip(2); out.globals++; }
    else in.byte(), in.number();
  }
  if (out.functions) out.first_type = out.types[0];
  return out;
}

// A section of a program with COUNT more entries behind its own; how many it had.
static uint64_t more(std::vector<Part> &parts, int id, uint64_t count, const Bytes &entries) {
  Bytes *body = find(parts, id);
  if (!body) throw std::runtime_error("a section is missing: " + std::to_string(id));
  Reader old = reader(*body);
  uint64_t had = old.number();
  Bytes all;
  put(all, had + count);
  all.insert(all.end(), old.at, old.end);
  put(all, entries);
  *body = all;
  return had;
}
static Bytes entries(const Bytes *section, uint64_t &count) {
  count = 0;
  if (!section) return {};
  Reader in = reader(*section);
  count = in.number();
  return Bytes(in.at, in.end);
}

// The tape's own code, with its numbers moved behind the program's and its memory the second one.
struct Moved { uint32_t types, functions, globals; std::vector<uint32_t> imported; };
static Bytes moved(Reader body, const Moved &to) {
  Bytes out;
  uint64_t groups = body.number();
  put(out, groups);
  while (groups--) { put(out, body.number()); do out.push_back(*body.at); while (body.byte() & 128); }
  while (body.at < body.end) {
    const uint8_t *from = body.at;
    int op = body.byte();
    if (op == 0x10) { uint64_t f = body.number(); out.push_back(op); put(out, f < to.imported.size() ? to.imported[f] : to.functions + f - to.imported.size()); continue; }
    if (op == 0x23 || op == 0x24) { out.push_back(op); put(out, to.globals + body.number()); continue; }
    if (op >= 0x28 && op <= 0x3e) { uint64_t align = body.number(), offset = body.number(); out.push_back(op); put(out, align | 64); put(out, 1); put(out, offset); continue; }
    if (op == 0x11 || op == 0x3f || op == 0x40 || op == 0xfc || op == 0xfd || op == 0xfe) throw std::runtime_error("the tape's code has an instruction it may not: " + std::to_string(op));
    operands(body, op);
    out.insert(out.end(), from, body.at);
  }
  return out;
}
static void function(Bytes &bodies, const Bytes &body) { put(bodies, body.size()); put(bodies, body); }

// Which line of the source each place in the code is of, by the program's own table (DWARF 4, .debug_line).
static std::map<uint64_t, int> lines_of(const Bytes &section, const Bytes &names, const std::string &source) {
  std::map<uint64_t, int> out;
  auto fixed = [](Reader &in, int size) { uint64_t value = 0; for (int i = 0; i < size; i++) value |= uint64_t(in.byte()) << (8 * i); return value; };
  auto text = [](Reader &in) { std::string value; while (char c = char(in.byte())) value += c; return value; };
  Reader all = reader(section);
  while (all.at < all.end) {
    const uint64_t size = fixed(all, 4);
    Reader in{all.at, all.at + size};
    all.skip(size);
    if (fixed(in, 2) != 5) continue;  // Not from Dolly's cc, so not the source asked for.
    in.skip(2);
    const uint64_t head = fixed(in, 4);
    Reader program{in.at + head, in.end};
    const int step = in.byte();
    in.skip(2);
    const int base = int8_t(in.byte()), range = in.byte(), first = in.byte();
    std::vector<int> lengths(first);
    for (int i = 1; i < first; i++) lengths[i] = in.byte();
    // The folders, then the files: each a list of forms, then its entries.
    std::vector<bool> ours;
    for (int files = 0; files < 2; files++) {
      std::vector<std::pair<uint64_t, uint64_t>> forms(in.byte());
      for (auto &[kind, form] : forms) kind = in.number(), form = in.number();
      for (uint64_t left = in.number(); left; left--) {
        std::string name;
        for (const auto &[kind, form] : forms) {
          std::string value;
          if (form == 0x1f) { const uint64_t at = fixed(in, 4); Reader there = reader(names); there.skip(at); value = text(there); }
          else if (form == 0x08) value = text(in);
          else if (form == 0x0f) in.number();
          else if (form == 0x0b || form == 0x05 || form == 0x1e) in.skip(form == 0x0b ? 1 : form == 0x05 ? 2 : 16);
          else throw std::runtime_error("a form of its file names is not known");
          if (kind == 1) name = value;
        }
        if (files) ours.push_back(name.size() >= source.size() && !name.compare(name.size() - source.size(), source.size(), source));
      }
    }
    uint64_t address = 0, file = 1;
    int64_t line = 1;
    auto row = [&](bool ends) { out[address] = !ends && file < ours.size() && ours[file] ? int(line) : 0; };
    while (program.at < program.end) {
      const int op = program.byte();
      if (op >= first) { address += (op - first) / range * step, line += base + (op - first) % range, row(false); continue; }
      if (op) switch (op) {
        case 1: row(false); continue;
        case 2: address += program.number() * step; continue;
        case 3: line += signed_number(program); continue;
        case 4: file = program.number(); continue;
        case 8: address += (255 - first) / range * step; continue;
        case 9: address += fixed(program, 2); continue;
        default: for (int i = lengths[op]; i; i--) program.number(); continue;
      }
      const uint64_t long_ = program.number();
      Reader more{program.at, program.at + long_};
      program.skip(long_);
      const int kind = more.byte();
      if (kind == 1) row(true), address = 0, file = 1, line = 1;
      if (kind == 2) address = fixed(more, int(long_ - 1));
    }
  }
  if (std::none_of(out.begin(), out.end(), [](const auto &row) { return row.second; })) throw std::runtime_error("no line of " + source + " is told in it (cc -gline-tables-only)");
  return out;
}

// The stores of a program, each with its line's number noted beside, in the tape's memory.
struct Stores {
  std::map<uint64_t, int> lines;
  std::map<int, int> numbers;  // Of the lines, from 2.
  uint64_t who = 0, off = 0;   // In the tape's memory: a byte for each of the program's, and one for each number; the first is the line that called last.
  std::vector<uint64_t> parameters;

  int number(uint64_t place) {
    auto at = lines.upper_bound(place);
    const int line = at == lines.begin() ? 0 : std::prev(at)->second;
    if (!line) return 1;
    auto known = numbers.find(line);
    if (known != numbers.end()) return known->second;
    if (numbers.size() == 254) return 1;
    const int next = int(numbers.size()) + 2;
    return numbers[line] = next;
  }

  // A store written anew. LOCALS are seven more of the function: an address, a size, an i32, i64, f32, f64, v128.
  static constexpr uint8_t kinds[7] = {0x7e, 0x7e, 0x7f, 0x7e, 0x7d, 0x7c, 0x7b};
  void put_store(Bytes &out, const uint8_t *from, const uint8_t *end, uint64_t locals, int tag) const {
    Reader in{from, end};
    const int op = in.byte();
    int sub = 0, value = 2, wide = 1;
    if (op == 0xfd) {
      sub = int(in.number());
      value = 6, wide = sub == 11 ? 16 : 1 << (sub - 88);
    } else if (op != 0xfc) {
      static constexpr int values[] = {2, 3, 4, 5, 2, 2, 3, 3, 3}, wides[] = {4, 8, 4, 8, 1, 2, 1, 2, 4};
      value = values[op - 0x36], wide = wides[op - 0x36];
    } else sub = int(in.number());
    auto get = [&](int which) { out.push_back(0x20), ::put(out, locals + which); };
    auto set = [&](int which) { out.push_back(0x21), ::put(out, locals + which); };
    auto caller = [&] { out.push_back(0x42), ::put(out, 0), out.push_back(0x2d), ::put(out, 64), ::put(out, 1), ::put(out, off); };
    auto store = [&](int with, uint64_t offset) { out.push_back(with), ::put(out, 64), ::put(out, 1), ::put(out, who + offset); };
    auto unless = [&] {
      if (tag < 2) caller(), out.push_back(0xad); else out.push_back(0x42), ::put(out, 0);
      out.push_back(0x2d), ::put(out, 64), ::put(out, 1), ::put(out, off + (tag < 2 ? 0 : tag));
      out.push_back(0x45), out.push_back(0x04), out.push_back(0x40);
    };
    if (op == 0xfc) {  // memory.copy or memory.fill: to, from or a byte, size.
      set(1), set(sub == 10 ? 3 : 2), set(0);
      unless();
      get(0), get(sub == 10 ? 3 : 2), get(1);
      out.insert(out.end(), from, end);
      get(0), out.push_back(0x42), signed_put(out, int64_t(who)), out.push_back(0x7c);
      if (tag < 2) caller(); else out.push_back(0x41), signed_put(out, tag);
      get(1);
      out.push_back(0xfc), out.push_back(11), out.push_back(1);
    } else {
      const uint64_t flags = in.number();
      if (flags & 64) in.number();
      const uint64_t offset = in.number();
      set(value), set(0);
      unless();
      get(0), get(value);
      out.insert(out.end(), from, end);
      const uint64_t eight = tag * 0x0101010101010101ull;
      for (int done = 0; done < wide; done += 8) {
        get(0);
        const bool long_ = wide >= 8;
        if (tag < 2) {  // The caller's number, in each byte.
          caller();
          if (long_) out.push_back(0xad), out.push_back(0x42), signed_put(out, 0x0101010101010101), out.push_back(0x7e);
          else out.push_back(0x41), signed_put(out, 0x01010101), out.push_back(0x6c);
        } else out.push_back(long_ ? 0x42 : 0x41), signed_put(out, long_ ? int64_t(eight) : int32_t(eight));
        if (long_) store(0x37, offset + done);
        else store(wide == 4 ? 0x36 : wide == 2 ? 0x3b : 0x3a, offset);
      }
    }
    out.push_back(0x0b);
  }
  // Before a line of the source calls.
  void put_call(Bytes &out, int tag) const {
    out.push_back(0x42), ::put(out, 0), out.push_back(0x41), signed_put(out, tag), out.push_back(0x3a), ::put(out, 64), ::put(out, 1), ::put(out, off);
  }
  static void signed_put(Bytes &out, int64_t value) {
    for (;;) { const uint8_t b = value & 127; value >>= 7; const bool last = (value == 0 && !(b & 64)) || (value == -1 && b & 64); out.push_back(last ? b : b | 128); if (last) return; }
  }
  static bool is(int op, const uint8_t *after, const uint8_t *end) {
    if (op >= 0x36 && op <= 0x3e) return true;
    if (op != 0xfc && op != 0xfd) return false;
    Reader in{after, end};
    const uint64_t sub = in.number();
    return op == 0xfc ? sub == 10 || sub == 11 : sub == 11 || (sub >= 88 && sub <= 91);
  }
};

static Bytes taped(const Bytes &module, const Bytes &tape_module, Stores *stores = nullptr, const std::string &source = "") {
  std::vector<Part> parts, tape = parts_of(tape_module);
  Bytes where, names;  // The lines of its source and the files' names, where asked for.
  for (auto &part : parts_of(module)) {
    if (part.id == 0) {  // What tells of places in the code is wrong once it is written anew.
      Reader name = reader(part.body);
      uint64_t length = name.number();
      std::string text((const char *)name.at, length);
      if (text == ".debug_line") where = Bytes(name.at + length, name.end);
      if (text == ".debug_line_str") names = Bytes(name.at + length, name.end);
      if (text.rfind(".debug", 0) == 0 || text.rfind("metadata.code", 0) == 0 || text == "linking" || text.rfind("reloc.", 0) == 0) continue;
    }
    parts.push_back(part);
  }
  if (stores) stores->lines = lines_of(where, names, source);
  if (!find(parts, 2) || !find(parts, 3) || !find(parts, 6) || !find(parts, 10) || !find(parts, 11)) throw std::runtime_error("a program without functions, imports, globals or data");
  if (find(parts, 5)) throw std::runtime_error("it has a memory of its own");
  const Imports have = imports_of(*find(parts, 2)), wants = imports_of(*find(tape, 2));
  if (have.functions != 1 || have.names[0] != "call" || have.memories != 1) throw std::runtime_error("no program of Dolly");

  // Where its stack stands: global 0 is the stack pointer, whose first value is the stack's top (compiler.cpp).
  Reader globals = reader(*find(parts, 6));
  globals.number();
  globals.skip(2);
  if (globals.byte() != 0x42) throw std::runtime_error("no stack pointer");
  const uint64_t stack_end = signed_number(globals), stack = 8388608;
  if (stack_end < stack + 1024) throw std::runtime_error("a stack that is not 8 MiB");
  const uint64_t deep = (stack_end - stack + 4095) & ~4095ull;

  // The small functions the tape is given.
  uint64_t count;
  Bytes added = entries(find(tape, 1), count);
  Moved to;
  to.types = more(parts, 1, count, added);
  Reader module_functions = reader(*find(parts, 3));
  const uint32_t functions = have.functions + module_functions.number();
  Bytes kinds, bodies;
  to.imported.resize(wants.functions);
  uint32_t given = 0;
  const std::vector<std::pair<std::string, Bytes>> small = {
      {"take", {0, 0x20, 0, 0x20, 1, 0x20, 2, 0xfc, 10, 1, 0, 0x0b}},
      {"give", {0, 0x20, 0, 0x20, 1, 0x20, 2, 0xfc, 10, 0, 1, 0x0b}},
      {"peek", {0, 0x20, 0, 0x29, 3, 0, 0x0b}},
      {"pages", {0, 0x3f, 0, 0x0b}},
      {"lock", {0, 0x20, 0, 0x41, 1, 0xfe, 0x41, 2, 0, 0x0b}},    // i32.atomic.rmw.xchg
      {"unlock", {0, 0x20, 0, 0x41, 0, 0xfe, 0x17, 2, 0, 0x0b}},  // i32.atomic.store
  };
  for (uint32_t i = 0; i < wants.functions; i++) {
    if (wants.names[i] == "call") { to.imported[i] = 0; continue; }
    bool there = false;
    for (auto &one : small) if (one.first == wants.names[i]) { put(kinds, to.types + wants.types[i]); function(bodies, one.second); to.imported[i] = functions + given++; there = true; }
    if (!there) throw std::runtime_error("the tape asks for " + wants.names[i]);
  }
  to.functions = functions + given;
  Bytes tape_globals = entries(find(tape, 6), count);
  to.globals = have.globals + more(parts, 6, count, tape_globals);
  Reader tape_functions = reader(*find(tape, 3)), tape_code = reader(*find(tape, 10));
  const uint64_t own = tape_functions.number();
  for (uint64_t i = 0; i < own; i++) put(kinds, to.types + tape_functions.number());
  tape_code.number();
  for (uint64_t i = 0; i < own; i++) { uint64_t size = tape_code.number(); function(bodies, moved({tape_code.at, tape_code.at + size}, to)); tape_code.skip(size); }
  more(parts, 3, given + own, kinds);
  uint32_t entry = 0;
  Reader exports = reader(*find(tape, 7));
  for (uint64_t n = exports.number(); n; n--) {
    uint64_t length = exports.number();
    std::string name((const char *)exports.at, length);
    exports.skip(length);
    int kind = exports.byte();
    uint32_t index = exports.number();
    if (kind == 0 && name == "taped") entry = to.functions + index - wants.functions;
  }
  if (!entry) throw std::runtime_error("the tape has no `taped`");

  if (stores) {
    Reader data = reader(*find(tape, 11)), types = reader(*find(parts, 1)), kinds_ = reader(*find(parts, 3));
    bool found = false;
    for (const uint8_t *at = data.at; at + 40 <= data.end && !found; at++) if (!memcmp(at, "TAPEHERE", 8)) memcpy(&stores->who, at + 24, 8), memcpy(&stores->off, at + 32, 8), found = true;
    if (!found || !stores->who) throw std::runtime_error("the tape has no place for what each store notes");
    std::vector<uint64_t> counts;
    for (uint64_t n = types.number(); n; n--) {
      types.byte();
      counts.push_back(types.number());
      types.skip(counts.back()), types.skip(types.number());
    }
    kinds_.number();
    for (uint32_t i = have.functions; i < functions; i++) stores->parameters.push_back(counts.at(kinds_.number()));
  }

  // The program's code, whose calls of the import go to the tape.
  Reader code = reader(*find(parts, 10));
  const uint8_t *const code_start = code.at;
  Bytes all;
  const uint64_t had = code.number();
  put(all, had + given + own);
  for (uint64_t i = 0; i < had; i++) {
    uint64_t size = code.number();
    Reader body{code.at, code.at + size};
    const uint8_t *kept = body.at;
    code.skip(size);
    Bytes out;
    uint64_t groups = body.number(), locals = stores ? stores->parameters[i] : 0;
    if (stores) {
      put(out, groups + 7);
      const uint8_t *from = body.at;
      for (uint64_t n = groups; n; n--) { locals += body.number(); while (body.byte() & 128) {} }
      out.insert(out.end(), from, body.at);
      for (uint8_t kind : Stores::kinds) put(out, 1), out.push_back(kind);
      kept = body.at;
    } else for (uint64_t n = groups; n; n--) { body.number(); while (body.byte() & 128) {} }
    while (body.at < body.end) {
      const uint8_t *from = body.at;
      int op = body.byte();
      if (stores && Stores::is(op, body.at, body.end)) {
        operands(body, op);
        out.insert(out.end(), kept, from);
        stores->put_store(out, from, body.at, locals, stores->number(uint64_t(from - code_start)));
        kept = body.at;
        continue;
      }
      if (stores && (op == 0x10 || op == 0x11)) if (const int tag = stores->number(uint64_t(from - code_start)); tag > 1) out.insert(out.end(), kept, from), stores->put_call(out, tag), kept = from;
      if (op != 0x10 && op != 0x12 && op != 0xd2) { operands(body, op); continue; }
      if (body.number() != 0) continue;
      out.insert(out.end(), kept, from);
      out.push_back(op);
      put(out, entry);
      kept = body.at;
    }
    out.insert(out.end(), kept, body.end);
    function(all, out);
  }
  put(all, bodies);
  *find(parts, 10) = all;

  // Its data, in the second memory, with what this program is like.
  Bytes segments;
  Reader tape_data = reader(*find(tape, 11));
  const uint64_t pieces = tape_data.number();
  bool told = false;
  for (uint64_t i = 0; i < pieces; i++) {
    if (tape_data.number() != 0) throw std::runtime_error("the tape's data is of another kind");
    const uint8_t *from = tape_data.at;
    if (tape_data.byte() != 0x42) throw std::runtime_error("the tape's data is of another kind");
    signed_number(tape_data);
    tape_data.byte();
    segments.push_back(2);
    segments.push_back(1);
    segments.insert(segments.end(), from, tape_data.at);
    uint64_t size = tape_data.number();
    Bytes bytes(tape_data.at, tape_data.at + size);
    tape_data.skip(size);
    for (size_t at = 0; at + 24 <= bytes.size(); at++) if (!memcmp(&bytes[at], "TAPEHERE", 8)) { const uint64_t numbers[] = {deep, stack_end}; memcpy(&bytes[at + 8], numbers, 16); told = true; break; }
    put(segments, size);
    put(segments, bytes);
  }
  if (!told) throw std::runtime_error("the tape has no place for its numbers");
  uint64_t data_count = more(parts, 11, pieces, segments);
  if (Bytes *counts = find(parts, 12)) { counts->clear(); put(*counts, data_count + pieces); }
  Reader memories = reader(*find(tape, 5));
  memories.number();
  const Limits room = limits(memories);
  Bytes memory{1, 4};
  put(memory, room.least);

  Bytes out(module.begin(), module.begin() + 8);
  bool placed = false;
  for (const auto &part : parts) {
    if (!placed && part.id > 4) { section(out, 5, memory); placed = true; }
    section(out, part.id, part.body);
  }
  return out;
}

static Bytes read_all(const char *path) {
  Bytes out;
  FILE *in = fopen(path, "rb");
  if (!in) throw std::runtime_error("cannot be read");
  std::vector<uint8_t> piece(1 << 20);
  for (size_t n; (n = fread(piece.data(), 1, piece.size(), in)) > 0;) out.insert(out.end(), piece.begin(), piece.begin() + n);
  fclose(in);
  return out;
}

int main(int count, char **given) {
  if (count == 6 && !strcmp(given[1], "-l")) try {
    Stores stores;
    const Bytes out = taped(read_all(given[5]), read_all(given[4]), &stores, given[2]);
    FILE *to = fopen(given[5], "wb"), *lines = fopen(given[3], "w");
    if (!to || !lines || fwrite(out.data(), 1, out.size(), to) != out.size() || fclose(to)) return perror(given[5]), 1;
    for (const auto &[line, number] : stores.numbers) fprintf(lines, "%d %d\n", number, line);
    return fclose(lines) != 0;
  } catch (const std::exception &error) {
    return fprintf(stderr, "%s stays as it is: %s\n", given[5], error.what()), 1;
  }
  if (count < 3) return fprintf(stderr, "taped TAPE.wasm PROGRAM...\ntaped -l SOURCE LINES TAPE.wasm PROGRAM\n"), 2;
  const Bytes tape = read_all(given[1]);
  int done = 0;
  for (int i = 2; i < count; i++) {
    try {
      const Bytes out = taped(read_all(given[i]), tape);
      FILE *to = fopen(given[i], "wb");
      if (!to || fwrite(out.data(), 1, out.size(), to) != out.size() || fclose(to)) return perror(given[i]), 1;
      done++;
    } catch (const std::exception &error) {
      printf("%s stays as it is: %s\n", given[i], error.what());
    }
  }
  printf("%d of %d tape their calls\n", done, count - 2);
}
