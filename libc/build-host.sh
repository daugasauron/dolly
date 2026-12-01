#!/usr/bin/env bash
# Dolly's libc built on the host from clean by the pinned container's clang, for
# the loop of libc/test: lib/libc.a and lib/crt1.o in build/libc-source, the
# headers in build/libc-sysroot/usr/include. Nothing it builds is shipped.
set -euo pipefail
project_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
source "${project_dir}/config/source-pins.sh"
tree="$(bash "${project_dir}/libc/prepare.sh")"
sysroot="${project_dir}/build/libc-sysroot"
if command -v podman >/dev/null 2>&1; then
  container=(podman run --rm --userns=keep-id)
else
  container=(docker run --rm -u "$(id -u):$(id -g)")
fi
"${container[@]}" -v "${project_dir}:${project_dir}" -w "${tree}" "${DOLLY_EMSDK_IMAGE}" bash -euc '
  make -j"$(nproc)" DOLLY_INCLUDE="$1/include" lib/libc.a lib/crt1.o > build.log 2>&1 || { grep -B2 -A8 "error\|Stop" build.log | head -60; exit 1; }
  rm -rf "$2" && make DOLLY_INCLUDE="$1/include" install-headers DESTDIR="$2" >> build.log
  # The ABI the headers state: each error and signal number the contract'"'"'s.
  /emsdk/upstream/bin/clang --target=wasm64-unknown-emscripten -U__EMSCRIPTEN__ -D__dolly__=1 -nostdinc \
    -isystem "$2/usr/include" -I"$1/include" -Wall -Werror -fsyntax-only "$1/libc/test/abi.c"
' build-host "${project_dir}" "${sysroot}"
