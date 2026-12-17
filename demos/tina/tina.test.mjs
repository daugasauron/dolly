// tina's two sides, C (<dolly/aretha.h>, which tina.h is over) and Mojo (tina/windows.mojo), are one
// ABI: the same numbers for each record type, action and flag tina names, and the same record, field
// for field, in order and width.
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

const header = await readFile(new URL("../../host/aretha/aretha.h", import.meta.url), "utf8");
const mojo = await readFile(new URL("./tina/windows.mojo", import.meta.url), "utf8");
const bits = { uint32_t: 32, int32_t: 32, uint16_t: 16, UInt32: 32, Int32: 32, UInt16: 16 };

test("tina's Mojo constants are aretha.h's", () => {
  const defined = new Map([...header.matchAll(/\bDOLLY_ARETHA_([A-Z_]+) = (\d+)/g)].map(([, name, value]) => [name, Number(value)]));
  const named = [...mojo.matchAll(/^comptime ([A-Z_]+): UInt32 = (\d+)/gm)];
  assert.ok(named.length >= 10, "tina/windows.mojo's record constants");
  for (const [, name, value] of named) assert.equal(defined.get(name), Number(value), `${name}: aretha.h ${defined.get(name)}, tina ${value}`);
});

test("tina's Mojo Record is aretha.h's dolly_aretha_record", () => {
  const struct = header.match(/typedef struct \{([^}]*)\} dolly_aretha_record;/)[1].replace(/\/\*.*?\*\//gs, "");
  const fields = struct.split(";").map(line => line.trim()).filter(Boolean).flatMap(line => {
    const [, type, names] = line.match(/^(?:unsigned )?(\w+) (.*)$/);
    return names.split(",").map(name => name.trim()).map(name => {
      const array = name.match(/^(\w+)\[(\d+)\]$/);
      return array ? [array[1], `${type === "char" ? 8 : bits[type]}x${array[2]}`] : [name, `${bits[type]}`];
    });
  });
  const body = mojo.slice(mojo.indexOf("struct Record("), mojo.indexOf("@staticmethod", mojo.indexOf("struct Record(")));
  const mirrored = [...body.matchAll(/^ {4}var (\w+): ([\w[\], ]+)/gm)].map(([, name, type]) => {
    const array = type.match(/^Array\[UInt8, (\d+)\]/);
    return [name, array ? `8x${array[1]}` : `${bits[type.trim()]}`];
  });
  assert.deepEqual(mirrored, fields);
});
