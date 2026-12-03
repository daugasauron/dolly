# C++: a longjmp back into a frame that called setjmp destroys that frame's objects, which are destroyed again when it returns

- STATUS: CLOSED
- PRIORITY: 170
- TAGS: bug,toolchain,libc,arch-06

Found by the vfork design (`work/libc-evidence/VFORK.md`, its findings), measured again on
2 December 2026 at 23:20 JST. Not vfork's: plain `setjmp` and `longjmp` do it.

## What happens

A C++ function holds an object with a destructor and calls `setjmp`; a function it calls
`longjmp`s back. The object is still in scope, so nothing may destroy it. Dolly's toolchain runs
its destructor while the jump passes through the frame, and again when the frame returns:

```c++
#include <csetjmp>
#include <cstdio>
static int jumped;
struct Counted {
  static int destroyed;
  ~Counted() { std::printf("destructor %d, after %d jump(s)\n", ++destroyed, jumped); }
};
int Counted::destroyed;
static jmp_buf buffer;
__attribute__((noinline)) static void jump(int really) { if (really) longjmp(buffer, 1); }
__attribute__((noinline)) static int frame(int jumps)
{
  Counted guard;
  if (setjmp(buffer) == 0) jump(jumps);
  else ++jumped;
  std::printf("frame returns\n");
  return 1;
}
int main()
{
  setvbuf(stdout, nullptr, _IONBF, 0);
  frame(0);
  std::printf("no jump: %d destructor run(s), 1 expected\n", Counted::destroyed);
  Counted::destroyed = 0;
  frame(1);
  std::printf("one jump: %d destructor run(s), 1 expected\n", Counted::destroyed);
}
```

Built with the seed's compiler built natively (`work/libc-seed-scratch/arch05/compiler
--dolly-toolchain-mode=c++`, `-O0` and `-O2`), run in headless Chrome with the program's one
import answered by a page (`work/libc-evidence/vfork/run-chrome.mjs`), both levels print:

```
frame returns
destructor 1, after 0 jump(s)
no jump: 1 destructor run(s), 1 expected
destructor 1, after 0 jump(s)
frame returns
destructor 2, after 1 jump(s)
one jump: 2 destructor run(s), 1 expected
```

The first destructor of the jump runs before `frame returns`: the jump is the `__c_longjmp`
exception (`libc/musl/src/setjmp/dolly/rt.c`), and the frame's cleanup pad for `guard`
(`-fwasm-exceptions`) takes it on its way to the same frame's setjmp dispatch
(`-mllvm -wasm-enable-sjlj`), which then resumes after `setjmp`. Logs:
`work/libc-evidence/impl/vfork-setjmp-cxx.log`, sources `work/libc-seed-scratch/vfork/impl/`.

## Whom it touches

Any C++ function that calls `setjmp` (or `sigsetjmp`, a macro over it, or `vfork`, one too)
while an object with a destructor is alive in it; a jump from a deeper frame destroys the object
early, and a second destruction follows (a double free for an owning object). No C++ caller of
vfork was found (VFORK.md section 4); C++ callers of setjmp in the catalog were not counted.

## Done when

The program above prints one destructor run for one jump at `-O0` and `-O2`, built by the seed's
`c++`, and a case of `libc/test/cases/` (C++) checks it.

## Cause, 3 December 2026, 00:38 JST

LLVM does this on purpose. `WebAssemblyLowerEmscriptenEHSjLj.cpp` (at the compiler's commit,
the comment above `__cxa_end_catch`): with Wasm EH and Wasm SjLj, "make all catchswitch and
cleanuppad that unwind to caller unwind to catch.dispatch.longjmp instead", and every longjmpable
call becomes an invoke that unwinds to that dispatch. A call already inside a cleanup's scope
keeps the cleanup as its unwind destination (`handleLongjmpableCallsForWasmSjLj`, the walk from
`FromPad`), so the `__c_longjmp` exception enters the frame's own cleanup (a Wasm `catch_all`,
which cannot tell it from a C++ exception), runs `guard`'s destructor and only then reaches the
setjmp dispatch, which resumes after `setjmp`.

Where a fix goes: in a function that calls `setjmp`, an invoke whose unwind destination is a
cleanup of that function unwinds first to a catchswitch that catches only `__c_longjmp`, whose
handler tests the jump's environment against this function's setjmp table (as
catch.dispatch.longjmp does) and dispatches when it matches; a jump for another frame rethrows
into the original cleanup, which then runs as now (destroying objects between the longjmp and a
setjmp in an outer frame is what the C++ standard leaves undefined anyway). A change to
`llvm-dolly-os.patch` with a test that compiles the program above; it takes effect with a
compiler stage.

## Fixed in the compiler, 3 December 2026, 13:00 JST (`round/seed-2`)

`llvm-dolly-os.patch` changes the pass as above: in a function that calls `setjmp`, each invoke
that unwinds to a pad of the function's top level (a cleanup or a catchswitch) unwinds first to a
catchswitch that takes only `__c_longjmp` and tests it with `__wasm_setjmp_test`; the function's
own jump resumes after its setjmp, another frame's is thrown again into the pad, and a C++
exception goes to the pad as before (the pad's values come through the new block's phis).

Checked with the host Clang built with it (`work/libc-impl-scratch/llvm-host`, the pass's file the
same as the pinned source's), objects linked by round 1's `c++` on Donna, `-O0` and `-O2`
(sources and runner in the session's scratchpad, `sjlj/`): the program above prints one
destructor run for one jump (two before); a jump through a frame without a setjmp destroys its
object once, as before; a C++ exception through a frame that calls setjmp destroys its object
once and is caught by the caller; `catch (...)` in such a frame catches a C++ exception and no
longer takes a jump to the frame's own setjmp; another frame's jump through a frame with a setjmp
of its own destroys its two objects once each.

The seed's compiler is round 1's until round 2's compiler stage pins llvm-cc built with this, so
the `libc/test/cases/` C++ case goes in with round 3, when the session's `c++` has the change.

## Closed (2026-12-04, 08:04)

The case (`test/cases/cpp.json`, `setjmp-objects.cpp` at -O0 and -O2, 8102378f1) ran in round 3's
browser suite on the compiler round 2 built with the fix: `test/cpp-browser.mjs` passed in
Chromium and Firefox (`work/night-1201/build/round-seed3-browser.log`).
