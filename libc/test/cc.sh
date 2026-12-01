#!/usr/bin/env bash
# The C compiler of programs on Dolly's libc built by libc/build-host.sh, run
# inside the pinned container: compiles against its headers, links as v0.1.9's
# cc links a program, and stamps it with the process contract LIBC_CONTRACT
# names, so it runs in a session of that release (libc/test/session.mjs).
# -l libraries are libc.a's, <dolly/runtime.h> libdolly-runtime.a's, the host
# modules' clients libdolly-hosts.a's; -ldolly-sockets is sockets@0's client,
# ahead of libc's refusals. -shared links a module for dso@0 as v0.1.9's cc
# does, stamped with the contract too; -rdynamic takes dso@0's client into a
# program and exports libc's interface (libc/interface.txt) for the modules it
# loads. Both carry the libc's ABI.
set -euo pipefail
project="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
tree="${project}/build/libc-source"
bin=/emsdk/upstream/bin
compile_flags=(--target=wasm64-unknown-emscripten -U__EMSCRIPTEN__ -D__dolly__=1 -D__unix__=1 -nostdinc
  -isystem "${project}/build/libc-sysroot/usr/include" -isystem "${project}/build/include"
  -isystem "$("${bin}/clang" -print-resource-dir)/include"
  -fvisibility=default -matomics -mbulk-memory -mmutable-globals -mmultivalue -mreference-types
  -fwasm-exceptions -mllvm -wasm-use-legacy-eh=0 -mllvm -wasm-enable-sjlj)
compile=0 preprocess=0 pthread=0 shared=0 dynamic=--no-export-dynamic output=a.out
sources=() objects=() flags=() exports=() libraries=()
while (($#)); do
  case "$1" in
    -c) compile=1 ;;
    -E) preprocess=1 ;;
    -o) output="$2"; shift ;;
    -pthread) pthread=1 ;;
    -shared) shared=1; flags+=(-fPIC) ;;
    -rdynamic) dynamic=--export-dynamic ;;
    -ldolly-sockets) sources+=("${project}/host/sockets/client.c") ;;
    -l*|-static|-g|-pipe) ;;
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
# The custom section NAME of the bytes the hex HEX gives, added to the output.
# A program and a module carry the libc ABI as dolly.libc, which dso@0 compares.
abi="${project}/build/libc-sysroot/usr/lib/dolly/libc/ABI"
section() {
  printf "$(printf "%s" "$2" | sed 's/../\\x&/g')" > "${scratch}/$1"
  "${bin}/llvm-objcopy" --add-section="$1=${scratch}/$1" "${output}"
}
# Threads: threads@0's client, the entry its Workers start at (libc.a's), and
# mimalloc, a heap per thread where dlmalloc locks one.
if ((pthread)); then
  sources+=("${project}/host/threads/client.c")
  exports+=(--export=dolly_thread_start)
  libraries+=("${tree}/lib/libmimalloc.a")
fi
# A host of modules: dso@0's client, selected by the allocator it exports, and
# every name of libc's interface, which the modules' imports resolve to.
if [[ "${dynamic}" = --export-dynamic ]]; then
  exports+=(--export=__dolly_dso_allocate)
  mapfile -t provided < "${project}/libc/interface.txt"
  exports+=("${provided[@]/#/--export-if-defined=}")
fi
for source in "${sources[@]}"; do
  objects+=("${scratch}/${#objects[@]}.o")
  "${bin}/clang" "${compile_flags[@]}" "${flags[@]}" -c "${source}" -o "${objects[-1]}"
done
# A module binds its own definitions, takes the builtins it uses, imports the
# rest from its host, and carries the contract's stamp as dolly.process.dso.
if ((shared)); then
  "${bin}/wasm-ld" -o "${output}" -Bdynamic --threads=1 --shared-memory --no-check-features \
    --export=__wasm_call_ctors --export-dynamic --unresolved-symbols=import-dynamic -shared -Bsymbolic \
    --export-if-defined=__wasm_init_tls --export-if-defined=__tls_size --export-if-defined=__tls_align \
    --stack-first --max-memory=8589934592 --extra-features=extended-const --strip-debug -mwasm64 "${objects[@]}" \
    "${project}/.cache/emscripten/sysroot/lib/wasm64-emscripten/libclang_rt.builtins-wasmsjlj-ww.a"
  node "${project}/scripts/dolly-abi.mjs" emit-digest-header "${LIBC_CONTRACT}" "${scratch}/digest.h" > /dev/null
  section dolly.process.dso "$(grep -o '0x[0-9a-f]*' "${scratch}/digest.h" | sed 's/^0x//' | tr -d '\n')"
  section dolly.libc "$(cat "${abi}")"
  exit
fi
"${bin}/wasm-ld" -o "${output}" -Bstatic --import-memory --shared-memory --export=__stack_pointer \
  --export-table --growable-table -z stack-size=8388608 --max-memory=8589934592 --initial-heap=8388608 \
  --no-stack-first --table-base=1 --global-base=1024 --extra-features=extended-const "${dynamic}" --strip-debug -mwasm64 \
  "${exports[@]}" \
  "${tree}/lib/crt1.o" "${objects[@]}" "${libraries[@]}" "${tree}/lib/libdolly-hosts.a" \
  "${tree}/lib/libdolly-runtime.a" "${tree}/lib/libc.a" \
  "${project}/.cache/emscripten/sysroot/lib/wasm64-emscripten/libclang_rt.builtins-wasmsjlj-ww.a"
node "${project}/scripts/dolly-abi.mjs" stamp-process "${LIBC_CONTRACT}" "${output}" > /dev/null
section dolly.libc "$(cat "${abi}")"
