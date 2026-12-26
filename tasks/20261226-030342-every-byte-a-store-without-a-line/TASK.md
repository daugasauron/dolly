# taped: a store the compiler gave no line is told as another line's

- STATUS: CLOSED
- PRIORITY: 80
- TAGS: demos,every-byte,machine,parked

## State

Found while the demos of the next version were made, on or after 24 December 2026.

## The finding

For: demos/machine/taped.cpp (07, Every byte). The next version takes it (the coordinator, 26 December).

`taped -l` notes for each store the line of the source it is of. A store the compiler gave no line, as when it makes one of two,
is noted as "the line that called last", which is right for what a library writes and wrong for the source's own code. In
cab73ca38 that was one store: 589,824 bytes, the empty water and its sand. The tank is written since so that there is none.
What a visitor rewrites can bring one back; not seen yet.

The change, also at work/swarm/scratch-07/nt/taped.cpp:

```diff
@@ -4,7 +4,8 @@
 //
 // taped -l SOURCE LINES TAPE.wasm PROGRAM: also each store of the program notes which line of SOURCE (built with -gline-tables-only) it is
 // of, a number for each byte in the tape's memory, and does nothing while that line is switched off. What a library writes is
-// the line's that called it. LINES gets each number and its line; 1 is of no line of SOURCE, 0 is what no instruction wrote.
+// the line's that called it. LINES gets each number and its line; 1 is of no line of SOURCE, 0 is what no instruction wrote, and
+// 255 a store in SOURCE's own functions that the compiler gave no line, as when it makes one store of two.
 #include <algorithm>
 #include <cstdint>
 #include <cstdio>
@@ -223,14 +224,15 @@
   std::map<int, int> numbers;  // Of the lines, from 2.
   uint64_t who = 0, off = 0;   // In the tape's memory: a byte for each of the program's, and one for each number; the first is the line that called last.
   std::vector<uint64_t> parameters;
+  bool ours = false;  // The function at hand is of the source.
 
   int number(uint64_t place) {
     auto at = lines.upper_bound(place);
     const int line = at == lines.begin() ? 0 : std::prev(at)->second;
-    if (!line) return 1;
+    if (!line) return ours ? 255 : 1;
     auto known = numbers.find(line);
     if (known != numbers.end()) return known->second;
-    if (numbers.size() == 254) return 1;
+    if (numbers.size() == 253) return 255;
     const int next = int(numbers.size()) + 2;
     return numbers[line] = next;
   }
@@ -405,6 +407,7 @@
     Reader body{code.at, code.at + size};
     const uint8_t *kept = body.at;
     code.skip(size);
+    if (stores) stores->ours = std::any_of(stores->lines.lower_bound(uint64_t(kept - code_start)), stores->lines.lower_bound(uint64_t(body.end - code_start)), [](const auto &row) { return row.second; });
     Bytes out;
     uint64_t groups = body.number(), locals = stores ? stores->parameters[i] : 0;
     if (stores) {
```

Then every-byte says "no line of its own" where the number is 255: `line_of[255]` is -1 already, so only the sentence is to add
(`unwritten` in every-byte.mojo).

- The machine is built with taped too (its package is machine-tape), so it is built and tested anew with it. Its own use, without
  `-l`, does not reach this code.
- It cannot name the function by the wasm's own: the compiler has put background() into another one, so the name would be wrong.
  The inlined functions stand in .debug_info, which taped does not read.
- Tried: built with g++, it finds the one store in cab73ca38 and none in f9e16d8be, and at 13 other values of the dial's
  numbers. A program written with it has not run.

Done when:

- `taped -l` notes 255 for such a store, and every-byte says "No line of its own" for its bytes, names no line and lights none.
- A test compiles a source whose two stores the compiler makes one and touches a byte of it.
- `demos/every-byte/test/writers-browser.mjs` and the machine's own test are green in Chrome and Firefox on images built with it.

**A second way to it, 26 December 2026.** Dolly's compiler joined two stores into one (the water's and the sand's) and gave
that one no line, so the page named the line that called last (98 for 102, 106 for 107). The demo's next version forbids the
joining with `volatile` on that array (7841fa103, not yet proven in Dolly). A line a visitor rewrites elsewhere can still make one.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
