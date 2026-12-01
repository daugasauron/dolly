#!/usr/bin/env bash
# Dolly's libc built on the host from clean by the pinned container's clang, for
# the loop of libc/test: lib/libc.a, lib/crt1.o and the runtime client
# lib/libdolly-runtime.a (libc/runtime.c) in build/libc-source, the headers in
# build/libc-sysroot/usr/include. Nothing it builds is shipped.
set -euo pipefail
project_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
source "${project_dir}/config/source-pins.sh"
tree="$(bash "${project_dir}/libc/prepare.sh")"
sysroot="${project_dir}/build/libc-sysroot"
# Each host module's client sources (module.json), less the runtime's, which
# are today's libc adapter, and those a program requests (-ldolly-sockets).
clients="$(cd "${project_dir}" && node -e 'const fs = require("fs"); for (const name of fs.readdirSync("host").sort()) {
  const path = `host/${name}/module.json`; if (!fs.existsSync(path)) continue; const module = JSON.parse(fs.readFileSync(path));
  if (!module.requested) for (const client of module.client ?? []) if (!client.startsWith("../")) console.log(`host/${name}/${client}`); }')"
if command -v podman >/dev/null 2>&1; then
  container=(podman run --rm --userns=keep-id)
else
  container=(docker run --rm -u "$(id -u):$(id -g)")
fi
"${container[@]}" -v "${project_dir}:${project_dir}" -w "${tree}" "${DOLLY_EMSDK_IMAGE}" bash -euc '
  make -j"$(nproc)" DOLLY_INCLUDE="$1/build/include" lib/libc.a lib/crt1.o > build.log 2>&1 || { grep -B2 -A8 "error:\|Stop" build.log | head -60; exit 1; }
  rm -rf "$2" && make DOLLY_INCLUDE="$1/build/include" install-headers DESTDIR="$2" >> build.log
  # The libc ABI (DOLLY_LIBC_ABI): the layouts it installs, its system calls
  # and the target, whose own layouts (long double'"'"'s alignment) the compiler
  # decides. cc stamps it into what it links as dolly.libc; dso@0 compares.
  mkdir -p "$2/usr/lib/dolly/libc"
  { (cd "$2/usr/include" && printf "%s\n" bits/*.h | LC_ALL=C sort | xargs sha256sum); sha256sum arch/dolly/syscalls.def
    grep -o -- "--target=[^ ]*" config.mak; } | sha256sum | cut -d" " -f1 > "$2/usr/lib/dolly/libc/ABI"
  # The ABI the headers state: each error and signal number the contract'"'"'s.
  /emsdk/upstream/bin/clang --target=wasm64-unknown-emscripten -U__EMSCRIPTEN__ -D__dolly__=1 -nostdinc \
    -isystem "$2/usr/include" -I"$1/include" -Wall -Werror -fsyntax-only "$1/libc/test/abi.c"
  "$1/libc/test/cc.sh" -O2 -Wall -Werror -c "$1/libc/runtime.c" -o lib/runtime.o
  rm -f lib/libdolly-runtime.a && /emsdk/upstream/bin/llvm-ar rcs lib/libdolly-runtime.a lib/runtime.o
  # A threaded link'"'"'s allocator: mimalloc, malloc and its kin replaced
  # (libc/mimalloc/static.c).
  "$1/libc/test/cc.sh" -O2 -DNDEBUG -I mimalloc/include -I mimalloc/src \
    -c "$1/libc/mimalloc/static.c" -o lib/mimalloc.o
  rm -f lib/libmimalloc.a && /emsdk/upstream/bin/llvm-ar rcs lib/libmimalloc.a lib/mimalloc.o
  # The host modules'"'"' clients, which cc links as it links them today: a
  # program takes the ones it calls.
  rm -rf lib/hosts lib/libdolly-hosts.a && mkdir lib/hosts
  for client in $3; do "$1/libc/test/cc.sh" -O2 -c "$1/${client}" -o "lib/hosts/${client//\//-}.o"; done
  /emsdk/upstream/bin/llvm-ar rcs lib/libdolly-hosts.a lib/hosts/*.o
  # The interface: what libc.a defines for programs, its hidden internals aside.
  /emsdk/upstream/bin/llvm-objdump -t lib/libc.a | awk '"'"'($2 == "g" || $2 == "w") && !/\*UND\*/ && !/\.hidden/ {print $NF}'"'"' \
    | LC_ALL=C sort -u > interface.txt
' build-host "${project_dir}" "${sysroot}" "${clients}"
# A change of the interface is a change of libc/interface.txt in the same commit.
if ! cmp -s "${project_dir}/libc/interface.txt" "${tree}/interface.txt"; then
  diff "${project_dir}/libc/interface.txt" "${tree}/interface.txt" | head -40 >&2
  echo "libc: the interface differs from libc/interface.txt (build/libc-source/interface.txt is the new one)" >&2
  exit 1
fi
