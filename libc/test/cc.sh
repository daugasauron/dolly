#!/usr/bin/env bash
# The C compiler of programs on Dolly's libc built by libc/build-host.sh, run
# inside the pinned container: compiles against its headers, links as v0.1.9's
# cc links a program, and stamps it with the process contract LIBC_CONTRACT
# names, so it runs in a session of that release (libc/test/session.mjs).
# -l libraries are libc.a's, <dolly/runtime.h> libdolly-runtime.a's; there are no
# shared objects.
set -euo pipefail
project="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
tree="${project}/build/libc-source"
bin=/emsdk/upstream/bin
compile_flags=(--target=wasm64-unknown-emscripten -U__EMSCRIPTEN__ -D__dolly__=1 -D__unix__=1 -nostdinc
  -isystem "${project}/build/libc-sysroot/usr/include" -isystem "${project}/build/include"
  -isystem "$("${bin}/clang" -print-resource-dir)/include"
  -fvisibility=default -matomics -mbulk-memory -mmutable-globals -mmultivalue -mreference-types
  -fwasm-exceptions -mllvm -wasm-use-legacy-eh=0 -mllvm -wasm-enable-sjlj)
compile=0 preprocess=0 pthread=0 output=a.out sources=() objects=() flags=() exports=() libraries=()
while (($#)); do
  case "$1" in
    -c) compile=1 ;;
    -E) preprocess=1 ;;
    -o) output="$2"; shift ;;
    -pthread) pthread=1 ;;
    -l*|-static|-rdynamic|-g|-pipe) ;;
    -shared) echo "cc.sh: no shared objects" >&2; exit 1 ;;
    *.c) sources+=("$1") ;;
    *.o|*.a) objects+=("$1") ;;
    *) flags+=("$1") ;;
  esac
  shift
done
if ((preprocess)); then
  exec "${bin}/clang" "${compile_flags[@]}" -E "${flags[@]}" "${sources[@]}"
fi
if ((compile)); then
  exec "${bin}/clang" "${compile_flags[@]}" "${flags[@]}" -c "${sources[@]}" -o "${output}"
fi
scratch="$(mktemp -d)"
trap 'rm -rf -- "${scratch}"' EXIT
# Threads: threads@0's client, the entry its Workers start at (libc.a's), and
# mimalloc, a heap per thread where dlmalloc locks one.
if ((pthread)); then
  sources+=("${project}/host/threads/client.c")
  exports+=(--export=dolly_thread_start)
  libraries+=("${tree}/lib/libmimalloc.a")
fi
for source in "${sources[@]}"; do
  objects+=("${scratch}/${#objects[@]}.o")
  "${bin}/clang" "${compile_flags[@]}" "${flags[@]}" -c "${source}" -o "${objects[-1]}"
done
"${bin}/wasm-ld" -o "${output}" -Bstatic --import-memory --shared-memory --export=__stack_pointer \
  --export-table --growable-table -z stack-size=8388608 --max-memory=8589934592 --initial-heap=8388608 \
  --no-stack-first --table-base=1 --global-base=1024 --extra-features=extended-const --no-export-dynamic --strip-debug -mwasm64 \
  "${exports[@]}" \
  "${tree}/lib/crt1.o" "${objects[@]}" "${libraries[@]}" "${tree}/lib/libdolly-runtime.a" "${tree}/lib/libc.a" \
  "${project}/.cache/emscripten/sysroot/lib/wasm64-emscripten/libclang_rt.builtins-wasmsjlj-ww.a"
node "${project}/scripts/dolly-abi.mjs" stamp-process "${LIBC_CONTRACT}" "${output}" > /dev/null
