#!/usr/bin/env bash
# The kernel, dist/dolly.wasm, built in the pinned container by its clang and wasm-ld (no emcc, no
# Emscripten libc): SOURCES against the processes' libc.a, whose process layer (src/dolly) the
# kernel's own system calls (kernel/fs.c, kernel/sys.c) and allocator (kernel/malloc.c) keep out
# of the link, with the exports build/kernel-exports.txt names (scripts/build.sh writes it).
# Usage, in the container at /src: scripts/build-kernel.sh SOURCE...
set -euo pipefail
bin=/emsdk/upstream/bin
libc=build/libc-source
out=build/kernel

# libc.a as cc's (libc/config.mak).
make -C "${libc}" --quiet -j"$(nproc)" DOLLY_INCLUDE=dolly-include lib/libc.a
rm -rf "${out}" && mkdir -p "${out}"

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
  --export=__stack_pointer @build/kernel-exports.txt --no-check-features "${objects[@]}" "${libc}/lib/libc.a" \
  /emsdk/upstream/emscripten/cache/sysroot/lib/wasm64-emscripten/libclang_rt.builtins.a -o dist/dolly.wasm
