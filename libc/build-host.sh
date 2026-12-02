#!/usr/bin/env bash
# The seed's C runtime built on the host from clean by the pinned container's
# clang, for the loop of libc/test: libc/prepare.sh's build.list, each line as
# the bootstrap runs it in Dolly, what it installs in /usr/lib/dolly/process
# put in build/libc-source/lib instead; with them there the clients that
# packages hold, as libdolly-NAME.a. Nothing it builds is shipped.
set -euo pipefail
project_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
source "${project_dir}/config/source-pins.sh"
tree="$(bash "${project_dir}/libc/prepare.sh")"
# The clients a package installs in /usr/lib/dolly/process, but not those a
# program requests (-ldolly-sockets).
modules="$(cd "${project_dir}" && node scripts/host-modules.mjs packaged)"
links="$(cd "${project_dir}" && node scripts/host-modules.mjs links)"
packaged=()
while read -r module source; do
  if grep -qx "${module}" <<< "${modules}" && grep -qx -- "-ldolly-${module}" <<< "${links}"; then
    packaged+=("${module}:${source}")
  fi
done < <(cd "${project_dir}" && node scripts/host-modules.mjs client)
if command -v podman >/dev/null 2>&1; then
  container=(podman run --rm --userns=keep-id)
else
  container=(docker run --rm -u "$(id -u):$(id -g)")
fi
"${container[@]}" -v "${project_dir}:${project_dir}" -w "${tree}" "${DOLLY_EMSDK_IMAGE}" bash -euc '
  cc="$(make -s --no-print-directory --eval "print-cc: ; @echo \$(CC)" print-cc)"
  # One line of the list: the compiler'"'"'s arguments, its mode first.
  run() {
    local -a words
    read -r -a words <<< "$1"
    local index
    for ((index = 1; index < ${#words[@]} - 1; index++)); do
      [[ "${words[index]}" == -o ]] && mkdir -p "$(dirname "${words[index + 1]}")"
    done
    case "${words[0]}" in
      --dolly-toolchain-mode=c) ${cc} "${words[@]:1}" ;;
      --dolly-toolchain-mode=ar) /emsdk/upstream/bin/llvm-ar "${words[@]:1}" ;;
    esac
  }
  export -f run && export cc
  sed "s|/usr/lib/dolly/process/|lib/|g" build.list | grep -v "^#" > host.list
  { grep -e "^--dolly-toolchain-mode=c " host.list | xargs -d "\n" -P "$(nproc)" -n 1 bash -c "run \"\$1\"" run &&
    grep -e "^--dolly-toolchain-mode=ar " host.list | while read -r line; do run "${line}"; done; } > build.log 2>&1 ||
    { grep -B2 -A8 "error:" build.log | head -60; exit 1; }
  # The ABI the headers state: each error and signal number the contract'"'"'s.
  ${cc} -nostdinc -isystem sysroot/usr/include -I"$1/include" -Wall -Werror -fsyntax-only "$1/libc/test/abi.c"
  for client in ${2}; do
    module="${client%%:*}"
    ${cc} -O2 -isystem sysroot/usr/include -Idolly-include -c "$1/${client#*:}" -o "obj/${module}-client.o"
    rm -f "lib/libdolly-${module}.a" && /emsdk/upstream/bin/llvm-ar rcs "lib/libdolly-${module}.a" "obj/${module}-client.o"
  done
  # The interface: what libc.a defines for programs, its hidden internals aside.
  /emsdk/upstream/bin/llvm-objdump -t lib/libc.a | awk '"'"'($2 == "g" || $2 == "w") && !/\*UND\*/ && !/\.hidden/ {print $NF}'"'"' \
    | LC_ALL=C sort -u > interface.txt
' build-host "${project_dir}" "${packaged[*]}"
# A change of the interface is a change of libc/interface.txt in the same commit.
if ! cmp -s "${project_dir}/libc/interface.txt" "${tree}/interface.txt"; then
  diff "${project_dir}/libc/interface.txt" "${tree}/interface.txt" | head -40 >&2
  echo "libc: the interface differs from libc/interface.txt (build/libc-source/interface.txt is the new one)" >&2
  exit 1
fi
