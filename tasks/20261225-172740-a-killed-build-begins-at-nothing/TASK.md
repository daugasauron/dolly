# A killed image build begins at nothing

- STATUS: OPEN
- PRIORITY: 30
- TAGS: build,llvm,0.1.12

25 December: llvm22's build was killed at 62 % when the slice reached its memory limit, for the second
time that day; a whole one takes 7292 s. Nothing carries over: the objects live in the build page's Wasm
memory, and the page's Chrome profile is emptied before and after each build. Only finished images stand
(llvm22-tablegen was not built again).

1. Recipes only: cut `demos/llvm/Dollyfile-llvm22` into images as tablegen already is (LLVM's libraries,
   clang's, lld's). The parts between carry the build tree and are never shipped.
2. Only if other images show the need: the build page writes its filesystem out after a finished SLOP
   line, named by the recipe's lines so far, their inputs, kernel and libc; a build of the same name
   begins there. The image must be byte for byte that of an uninterrupted build. It does not help inside
   one line, and llvm22's two hours are one `make`, so it needs 1 as well.

Done when a build killed in clang's part goes on without building LLVM's libraries again, and llvm22's
digest equals that of a build that was never killed.
