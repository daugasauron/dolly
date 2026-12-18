// tina's two sides, C (<dolly/aretha.h>, which tina.h is over) and Mojo (tina/windows.mojo), are one
// ABI: the same numbers for each record type, action and flag tina names, and the same record, field
// for field, in order and width; and the window tina.c opens for the Mojo side is tina.h's.
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

const header = await readFile(new URL("../../host/aretha/aretha.h", import.meta.url), "utf8");
const tina = await readFile(new URL("./tina.h", import.meta.url), "utf8");
const mojo = await readFile(new URL("./tina/windows.mojo", import.meta.url), "utf8");
const bits = { int: 32, uint64_t: 64, uint32_t: 32, int32_t: 32, uint16_t: 16, UInt64: 64, UInt32: 32, Int32: 32, UInt16: 16 };

// A C struct's fields, NAME's in SOURCE: [name, width], an array's as `WIDTHxCOUNT`.
function cFields(source, name) {
  const struct = source.match(new RegExp(`typedef struct \\{([^}]*)\\} ${name};`))[1].replace(/\/\*.*?\*\//gs, "");
  return struct.split(";").map(line => line.trim()).filter(Boolean).flatMap(line => {
    const [, type, names] = line.match(/^(?:unsigned )?(\w+) (.*)$/);
    return names.split(",").map(name => name.trim()).map(name => {
      const array = name.match(/^(\w+)\[(\d+)\]$/);
      return array ? [array[1], `${type === "char" ? 8 : bits[type]}x${array[2]}`] : [name, `${bits[type]}`];
    });
  });
}

// A Mojo struct's fields, NAME's in tina/windows.mojo, as cFields gives a C struct's.
function mojoFields(name) {
  const start = mojo.indexOf(`struct ${name}(`), body = mojo.slice(start, mojo.indexOf("\n\n\n", start));
  return [...body.matchAll(/^ {4}var (\w+): ([\w[\], ]+)/gm)].map(([, field, type]) => {
    const array = type.match(/^Array\[UInt8, (\d+)\]/);
    return [field, array ? `8x${array[1]}` : `${bits[type.trim()]}`];
  });
}

test("tina's Mojo constants are aretha.h's", () => {
  const defined = new Map([...header.matchAll(/\bDOLLY_ARETHA_([A-Z_]+) = (\d+)/g)].map(([, name, value]) => [name, Number(value)]));
  const named = [...mojo.matchAll(/^comptime ([A-Z_]+): UInt32 = (\d+)/gm)];
  assert.ok(named.length >= 10, "tina/windows.mojo's record constants");
  for (const [, name, value] of named) assert.equal(defined.get(name), Number(value), `${name}: aretha.h ${defined.get(name)}, tina ${value}`);
});

test("tina's Mojo Record is aretha.h's dolly_aretha_record", () => {
  assert.deepEqual(mojoFields("Record"), cFields(header, "dolly_aretha_record"));
});

test("the window tina.c opens for Mojo is tina.h's tina_window", () => {
  assert.deepEqual(mojoFields("_OpenedWindow"), cFields(tina, "tina_window"));
});
