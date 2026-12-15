#!/usr/bin/env bash
# The kernel, dist/dolly.wasm, built in the pinned container by its clang and wasm-ld (no emcc, no
# Emscripten libc): SOURCES against the processes' libc without its process layer, linked with the
# exports build/kernel-exports.txt names (scripts/build.sh writes it from the contracts).
# Usage, in the container at /src: scripts/build-kernel.sh SOURCE...
set -euo pipefail
bin=/emsdk/upstream/bin
libc=build/libc-source
out=build/kernel

# libc.a as cc's (libc/config.mak), less what reaches the process contract: src/dolly, the heap's
# break (memory.grow, which the kernel never runs: kernel/sys.c) and the allocator, which the
# kernel builds with mallinfo (kernel/malloc.c).
make -C "${libc}" --quiet -j"$(nproc)" DOLLY_INCLUDE=dolly-include lib/libc.a
rm -rf "${out}" && mkdir -p "${out}"
(cd "${libc}" && find obj/src -name '*.o' ! -path 'obj/src/dolly/*' ! -path obj/src/linux/dolly/sbrk.o \
  ! -path obj/src/malloc/dlmalloc/malloc.o | sort) | sed "s#^#${libc}/#" > "${out}/libc.list"
"${bin}/llvm-ar" rcs "${out}/libc.a" @"${out}/libc.list"

# musl's headers, then the compiler's own (stdatomic.h).
flags=(--target=wasm64-unknown-dolly -D__dolly__=1 -D__unix__=1 -nostdinc -isystem "${libc}/sysroot/usr/include"
  -isystem "$("${bin}/clang" -print-resource-dir)/include"
  -Ibuild/include -Ibuild/generated -Ikernel -Ihost -I"${libc}/src/malloc/dlmalloc"
  -DDOLLY_KERNEL_MEMORY_MAXIMUM=17179869184 -O2 -Wall -Werror -fvisibility=default -matomics -mbulk-memory)
objects=() jobs=()
for source in "$@"; do
  object="${out}/$(tr / _ <<< "${source}").o"
  "${bin}/clang" "${flags[@]}" -c "${source}" -o "${object}" &
  jobs+=($!) objects+=("${object}")
done
failed=0
for job in "${jobs[@]}"; do wait "${job}" || failed=1; done
[[ "${failed}" == 0 ]]

# Memory imported and shared, 64 MiB to 16 GiB; a 16 MiB stack below the data; the table exported
# and growable for the resident plugin (page/kernel-plugin.mjs); no entry: _initialize starts it.
"${bin}/wasm-ld" -m wasm64 --no-entry --import-memory --shared-memory --initial-memory=67108864 \
  --max-memory=17179869184 -z stack-size=16777216 --stack-first --export-table --growable-table \
  --export=__stack_pointer @build/kernel-exports.txt --no-check-features "${objects[@]}" "${out}/libc.a" \
  /emsdk/upstream/emscripten/cache/sysroot/lib/wasm64-emscripten/libclang_rt.builtins.a -o dist/dolly.wasm
