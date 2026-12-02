#!/usr/bin/env bash
# Dolly's C toolchain on the host, for the seed build-rust-toolchain.sh cross-builds
# (docs/sources.md): the tree's driver (programs/compiler.cpp) built natively against LLVM at
# the seed compiler's commit with llvm-dolly-os.patch, each absolute path it names moved under
# ROOT, and in ROOT what Dolly's seed compiles there: the libc of libc/prepare.sh's build.list,
# then Dollyfile-system-build's libc++, libc++abi and libunwind. Its programs carry the libc's
# stamp and the process contract of build/generated. HOST_LLVM is a directory with that LLVM's
# source in src/ and its clang and lld built in build/, as below when unset.
set -euo pipefail
project_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../../.." && pwd)"
cd "${project_dir}"
source config/source-pins.sh
native="${project_dir}/build/rustc-port/native"
root="${native}/root"
tree="${project_dir}/build/libc-source"
if [[ ! -f "${tree}/build.list" || ! -f build/generated/dolly-process-abi-digest.h ]]; then
  echo 'dolly: run npm run build:runtime and libc/prepare.sh first' >&2
  exit 1
fi
llvm="${HOST_LLVM:-${native}/llvm}"
if [[ ! -x "${llvm}/build/bin/clang" ]]; then
  checkout="$(bash scripts/fetch-pinned-checkout.sh llvm)"
  rm -rf "${llvm}" && mkdir -p "${llvm}/src"
  # lld's Mach-O port includes a libunwind header.
  cp -r "${checkout}"/{llvm,clang,lld,cmake,third-party,libunwind} "${llvm}/src/"
  patch -d "${llvm}/src" -p1 --quiet < demos/llvm/llvm-dolly-os.patch
  cmake -G Ninja -S "${llvm}/src/llvm" -B "${llvm}/build" -DCMAKE_BUILD_TYPE=Release \
    -DLLVM_ENABLE_PROJECTS='clang;lld' -DLLVM_TARGETS_TO_BUILD=WebAssembly -DLLVM_ENABLE_ASSERTIONS=ON \
    -DLLVM_INCLUDE_TESTS=OFF -DLLVM_INCLUDE_EXAMPLES=OFF -DLLVM_INCLUDE_BENCHMARKS=OFF -DLLVM_INCLUDE_DOCS=OFF \
    -DCLANG_INCLUDE_TESTS=OFF -DCLANG_INCLUDE_DOCS=OFF -DLLVM_ENABLE_ZLIB=OFF -DLLVM_ENABLE_ZSTD=OFF \
    -DLLVM_ENABLE_LIBXML2=OFF
  ninja -C "${llvm}/build" -j 8 clang lld
fi

driver="${native}/driver"
rm -rf "${driver}" && mkdir -p "${driver}/commands" "${native}/bin"
sed -e "s|\"/usr/|\"${root}/usr/|g" -e "s|\"-L/usr/|\"-L${root}/usr/|g" -e "s|\"/tmp/dolly-cc-|\"${root}/tmp/dolly-cc-|" \
  programs/compiler.cpp > "${driver}/compiler.cpp"
cp programs/commands/toolchain.h "${driver}/commands/"
cp build/generated/dolly-process-abi-digest.h build/generated/dolly-kernel-plugin-abi-digest.h "${driver}/"
g++ -std=c++17 -O1 -fno-rtti -fno-exceptions -DCLANG_BUILD_STATIC -I"${driver}" \
  -I"${llvm}/src/llvm/include" -I"${llvm}/build/include" -I"${llvm}/src/clang/include" \
  -I"${llvm}/build/tools/clang/include" -I"${llvm}/src/lld/include" -c "${driver}/compiler.cpp" -o "${driver}/compiler.o"
# The custom section that sizes a Dolly process's stack is the WebAssembly build's alone.
grep -v '^__asm__' programs/compiler-main.c | gcc -O1 -I"${driver}" -x c - -c -o "${driver}/main.o"
g++ -o "${native}/compiler" "${driver}/compiler.o" "${driver}/main.o" \
  -Wl,--start-group "${llvm}"/build/lib/*.a -Wl,--end-group -lpthread -ldl
rm -rf "${driver}"
wrapper() {
  printf '#!/bin/sh\nexec "%s" --dolly-toolchain-mode=%s "$@"\n' "${native}/compiler" "$2" > "${native}/bin/$1"
  chmod +x "${native}/bin/$1"
}
wrapper cc c
wrapper c++ c++
wrapper ar ar

# The libc, as programs/bootstrap.c builds it in Dolly: its headers as installed, then each
# line of build.list, the compiles in parallel.
process="${root}/usr/lib/dolly/process"
rm -rf "${root}" && mkdir -p "${root}/tmp" "${root}/usr/src" "${root}/usr/lib/clang" "${process}"
cp -r "${tree}/sysroot/usr/include" "${root}/usr/include"
cp -r build/include/dolly "${root}/usr/include/"
cp -r "${llvm}/build/lib/clang/." "${root}/usr/lib/clang/"
cp "${tree}/lib/libc.abi" "${tree}/lib/libc.symbols" build/dolly-process-0.wasm "${process}/"
for option in pthread rdynamic; do
  node scripts/host-modules.mjs exports "${option}" < /dev/null > "${process}/${option}.exports"
done
cp -r "${tree}" "${root}/usr/src/libc"
run() {
  local -a words
  read -r -a words <<< "$1"
  local index
  for ((index = 1; index < ${#words[@]} - 1; index++)); do
    if [[ "${words[index]}" == -o ]]; then mkdir -p "$(dirname -- "${words[index + 1]}")"; fi
  done
  "${native}/compiler" "${words[@]}"
}
export -f run && export native
cd "${root}/usr/src/libc"
sed "s|/usr/lib/dolly/process/|${process}/|g" build.list | grep -v '^#' > native.list
grep -e '^--dolly-toolchain-mode=c ' native.list | xargs -d '\n' -P 8 -n 1 bash -c 'run "$1"' run
grep -e '^--dolly-toolchain-mode=ar ' native.list | while read -r line; do run "${line}"; done
cd "${project_dir}"
rm -rf "${root}/usr/src/libc"

# The C++ runtimes of the compiler's LLVM commit, from Dollyfile-system-build's FILE blocks.
recipe_file() { awk -v path="$1" '$1 == "FILE" && $2 == path {on = 1; next} on && /^    / {print substr($0, 5); next} on {exit}' Dollyfile-system-build; }
cpp="${native}/cpp"
runtimes="${project_dir}/.cache/llvm-runtimes-${DOLLY_LLVM_RUNTIMES_COMMIT}"
rm -rf "${cpp}" && mkdir -p "${cpp}/libc++" "${cpp}/libc++abi" "${cpp}/libunwind"
cp -r "${runtimes}"/{libcxx,libcxxabi,libunwind,libc} "${cpp}/"
patch -d "${cpp}" -p1 --quiet < libc/libcxx-dolly.patch
headers="${root}/usr/include/c++/v1"
mkdir -p "${headers}" && cp -r "${cpp}/libcxx/include/." "${headers}/"
rm "${headers}"/{CMakeLists.txt,__config_site.in,module.modulemap.in}
cp "${cpp}/libcxx/vendor/llvm/default_assertion_handler.in" "${headers}/__assertion_handler"
recipe_file /usr/include/c++/v1/__config_site > "${headers}/__config_site"
recipe_file /tmp/cpp/Makefile > "${cpp}/Makefile"
PATH="${native}/bin:${PATH}" make -C "${cpp}" -j 8 S="${cpp}" L="${process}"
rm -rf "${cpp}"
echo "dolly: ${native}/bin: cc, c++ and ar for Dolly's libc ($(cat "${process}/libc.abi"))"
