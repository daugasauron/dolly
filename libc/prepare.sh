#!/usr/bin/env bash
# Dolly's libc as source, in build/libc-source: the pinned musl release, the
# port (libc/musl/) laid over it, its one hunk (libc/setjmp.patch) applied,
# Doug Lea's malloc beside the allocator that includes it, the build's
# configuration (libc/config.mak) and what it leaves out (libc/omit.txt), and
# mimalloc's release in mimalloc/ for a threaded link's allocator
# (libc/mimalloc/). Host preparation of pinned trees; nothing is compiled here
# (docs/sources.md).
set -euo pipefail
project_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
source "${project_dir}/config/source-pins.sh"
fetch() { bash "${project_dir}/scripts/fetch-verified-file.sh" "$@"; }
musl="$(fetch "${DOLLY_MUSL_URL}" "${DOLLY_MUSL_SHA256}" "${project_dir}/.cache/musl-${DOLLY_MUSL_SHA256}.tar.gz")"
dlmalloc="$(fetch "${DOLLY_DLMALLOC_URL}" "${DOLLY_DLMALLOC_SHA256}" \
  "${project_dir}/.cache/dlmalloc-${DOLLY_DLMALLOC_SHA256}.c")"
mimalloc="$(fetch "${DOLLY_LIBC_MIMALLOC_URL}" "${DOLLY_LIBC_MIMALLOC_SHA256}" \
  "${project_dir}/.cache/mimalloc-${DOLLY_LIBC_MIMALLOC_SHA256}.tar.gz")"
tree="${project_dir}/build/libc-source"
rm -rf -- "${tree}" && mkdir -p -- "${tree}/mimalloc"
tar -xzf "${musl}" -C "${tree}" --strip-components=1
cp -R -- "${project_dir}/libc/musl/." "${tree}/"
patch -d "${tree}" -p1 --quiet --no-backup-if-mismatch < "${project_dir}/libc/setjmp.patch"
mkdir -p -- "${tree}/src/malloc/dlmalloc/upstream"
cp -- "${dlmalloc}" "${tree}/src/malloc/dlmalloc/upstream/malloc.c"
cp -- "${project_dir}/libc/config.mak" "${tree}/config.mak"
cp -- "${project_dir}/libc/omit.txt" "${tree}/omit.txt"
tar -xzf "${mimalloc}" -C "${tree}/mimalloc" --strip-components=1
printf '%s\n' "${tree}"
