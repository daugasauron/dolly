#!/usr/bin/env bash
# The C runtime the seed compiles inside Dolly, as source, in build/libc-source:
# the pinned musl release with the port (libc/musl/) laid over it and its
# header hunks (libc/setjmp.patch: the calls that return twice; libc/syscall.patch:
# syscall's arguments passed as longs), Doug Lea's
# malloc beside the allocator that includes it, mimalloc's release for a
# threaded link (libc/mimalloc/), compiler-rt's
# builtins at the compiler's LLVM commit, and the clients of the host modules
# the seed holds (host/*/module.json) with every module's header.
#
# build.list holds every compiler run that builds them, one a line, run in this
# directory: programs/bootstrap.c runs it in Dolly with the seed's compiler
# (--dolly-toolchain-mode=MODE ARGUMENTS). musl's lines are its Makefile's own
# commands (make -n); what they install goes to /usr/lib/dolly/process, cc's.
# sysroot/usr/include holds the headers as installed, lib/libc.abi the libc's
# ABI and lib/libc.symbols its public names. Host preparation of pinned trees;
# nothing is compiled here (docs/sources.md).
set -euo pipefail
project_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
source "${project_dir}/config/source-pins.sh"
fetch() { bash "${project_dir}/scripts/fetch-verified-file.sh" "$@"; }
musl="$(fetch "${DOLLY_MUSL_URL}" "${DOLLY_MUSL_SHA256}" "${project_dir}/.cache/musl-${DOLLY_MUSL_SHA256}.tar.gz")"
dlmalloc="$(fetch "${DOLLY_DLMALLOC_URL}" "${DOLLY_DLMALLOC_SHA256}" \
  "${project_dir}/.cache/dlmalloc-${DOLLY_DLMALLOC_SHA256}.c")"
mimalloc="$(fetch "${DOLLY_LIBC_MIMALLOC_URL}" "${DOLLY_LIBC_MIMALLOC_SHA256}" \
  "${project_dir}/.cache/mimalloc-${DOLLY_LIBC_MIMALLOC_SHA256}.tar.gz")"
runtimes="$(bash "${project_dir}/scripts/fetch-pinned-checkout.sh" llvm-runtimes)"
tree="${project_dir}/build/libc-source"
rm -rf -- "${tree}" && mkdir -p -- "${tree}/mimalloc" "${tree}/lib" "${tree}/dolly-include/dolly"
tar -xzf "${musl}" -C "${tree}" --strip-components=1
cp -R -- "${project_dir}/libc/musl/." "${tree}/"
patch -d "${tree}" -p1 --quiet --no-backup-if-mismatch < "${project_dir}/libc/setjmp.patch"
patch -d "${tree}" -p1 --quiet --no-backup-if-mismatch < "${project_dir}/libc/syscall.patch"
mkdir -p -- "${tree}/src/malloc/dlmalloc/upstream"
cp -- "${dlmalloc}" "${tree}/src/malloc/dlmalloc/upstream/malloc.c"
cp -- "${project_dir}/libc/config.mak" "${tree}/config.mak"
cp -- "${project_dir}/libc/omit.txt" "${tree}/omit.txt"
# mimalloc's sources and licence, not its Windows binaries.
tar -xzf "${mimalloc}" -C "${tree}/mimalloc" --strip-components=1 --wildcards '*/include/*' '*/src/*' '*/LICENSE'
cp -R -- "${project_dir}/libc/mimalloc" "${tree}/dolly-mimalloc"
mkdir -p -- "${tree}/compiler-rt"
cp -R -- "${runtimes}/compiler-rt/lib/builtins" "${tree}/compiler-rt/builtins"
cp -- "${runtimes}/compiler-rt/LICENSE.TXT" "${tree}/compiler-rt/"
# What the seed compiles against: the headers it holds (build/seed-include: the
# core's and those of the modules without a package) and threads@0's; the
# clients of the modules whose clients the seed holds rather than a package, as
# libdolly-NAME.a, and threads@0's, which cc -pthread links as threads.o. A
# packaged module's header stays out, so its change rebuilds only its users.
cp -- "${project_dir}"/build/seed-include/dolly/*.h "${project_dir}"/build/include/dolly/threads{,-abi}.h \
  "${tree}/dolly-include/dolly/"
packaged="$(cd "${project_dir}" && node scripts/host-modules.mjs packaged)"
clients=()
while read -r module source; do
  if ! grep -qx "${module}" <<< "${packaged}"; then clients+=("${module}:${source}"); fi
done < <(cd "${project_dir}" && node scripts/host-modules.mjs client)
for client in "${clients[@]}" threads:host/threads/client.c; do
  mkdir -p -- "${tree}/clients/${client%%:*}"
  cp -- "${project_dir}/${client#*:}" "${tree}/clients/${client%%:*}/"
done

cd -- "${tree}"
make --quiet DOLLY_INCLUDE=dolly-include obj/include/bits/alltypes.h obj/include/bits/syscall.h obj/src/internal/version.h
make --quiet DOLLY_INCLUDE=dolly-include install-headers DESTDIR="${tree}/sysroot" > /dev/null
# The libc ABI (DOLLY_LIBC_ABI): the layouts it installs, its system calls and
# the target, whose own layouts (long double's alignment) the compiler decides.
# cc stamps it into what it links as dolly.libc; dso@0 compares.
{ (cd sysroot/usr/include && printf "%s\n" bits/*.h | LC_ALL=C sort | xargs sha256sum); sha256sum arch/dolly/syscalls.def
  grep -o -- "--target=[^ ]*" config.mak; } | sha256sum | cut -d" " -f1 > lib/libc.abi
cp -- "${project_dir}/libc/interface.txt" lib/libc.symbols

process=/usr/lib/dolly/process
compile() { printf -- '--dolly-toolchain-mode=c %s\n' "$*"; }
# ARCHIVE MEMBERS...: an archive of what the lines above compiled, its members
# in ARCHIVE.members.
archive() {
  local name="${1##*/}"
  printf '%s\n' "${@:2}" > "${name}.members"
  printf -- '--dolly-toolchain-mode=ar rcs %s @%s.members\n' "$1" "${name}"
}
# Programs' headers, as installed, and the modules'.
headers="-isystem sysroot/usr/include -Idolly-include"
{
  echo "# The C runtime of programs, built by the seed's compiler (libc/prepare.sh)."
  make --no-print-directory -n -B DOLLY_INCLUDE=dolly-include CC=DOLLY_CC AR=DOLLY_AR RANLIB=: lib/libc.a lib/crt1.o > make.txt
  awk '$1 == "DOLLY_CC" { $1 = "--dolly-toolchain-mode=c"; print }' make.txt |
    sed "s| -o obj/crt/dolly/crt1.o | -o ${process}/crt1.o |"
  mapfile -t members < <(awk '$1 == "DOLLY_AR" { for (i = 4; i <= NF; i++) print $i }' make.txt)
  archive "${process}/libc.a" "${members[@]}"
  rm make.txt
  # The builtins of compiler-rt's CMake list for WebAssembly, and its
  # out-of-line atomics, which a 16-byte std::atomic calls.
  mapfile -t builtins < <(awk '/^set\((GENERIC|GENERIC_TF)_SOURCES$/ { on = 1; next } on && /^\)/ { on = 0 } on { print $1 }' \
    compiler-rt/builtins/CMakeLists.txt; echo atomic.c)
  objects=()
  for source in "${builtins[@]}"; do
    objects+=("obj/compiler-rt/${source%.c}.o")
    compile -std=c11 -O2 -ffreestanding -fno-builtin -fvisibility=hidden -DVISIBILITY_HIDDEN -DNDEBUG \
      -c -o "${objects[-1]}" "compiler-rt/builtins/${source}"
  done
  archive "${process}/libclang_rt.builtins.a" "${objects[@]}"
  # mimalloc prints its build date and time (__DATE__, __TIME__): the epoch makes them fixed.
  compile -O2 -DNDEBUG -Xclang -source-date-epoch -Xclang 0 ${headers} -Imimalloc/include -Imimalloc/src -c -o obj/dolly/mimalloc.o dolly-mimalloc/static.c
  archive "${process}/libmimalloc.a" obj/dolly/mimalloc.o
  for module in $(printf '%s\n' "${clients[@]%%:*}" | uniq); do
    objects=()
    for client in "${clients[@]}"; do
      [[ "${client%%:*}" == "${module}" ]] || continue
      source="clients/${module}/$(basename -- "${client#*:}")"
      objects+=("obj/${source%.c}.o")
      compile -O2 -Wall -Werror ${headers} -c -o "${objects[-1]}" "${source}"
    done
    archive "${process}/libdolly-${module}.a" "${objects[@]}"
  done
  compile -O2 -Wall -Werror ${headers} -c -o "${process}/threads.o" clients/threads/client.c
} > build.list
printf '%s\n' "${tree}"
