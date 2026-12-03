#!/usr/bin/env bash
# The LLVM libraries rustc links, as Dollyfile-rust-llvm builds them in Dolly (its source, patch,
# Dolly.cmake and components) but by Dolly's cc on the host (native-cc.sh), installed in
# build/rustc-port/rust-llvm as that recipe installs /opt/rust-llvm; with tablegen, and an
# llvm-config of that build for rustc_llvm's build script, built for the host.
set -euo pipefail
project_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../../.." && pwd)"
cd "${project_dir}"
port_dir="${project_dir}/build/rustc-port"
native="${port_dir}/native"
work="${port_dir}/llvm"
prefix="${port_dir}/rust-llvm"
recipe_file() { awk -v path="$2" '$1 == "FILE" && $2 == path {on = 1; next} on && /^    / {print substr($0, 5); next} on {exit}' "$1"; }
rm -rf "${work}" "${prefix}" && mkdir -p "${work}/cmake/Platform" "${prefix}/bin" "${prefix}/lib" "${prefix}/include"
tar -xzf build/rust-sources/rust-llvm.tar.gz -C "${work}"
source_dir="${work}/tmp/rust-llvm"
patch -d "${source_dir}" -p1 --quiet < demos/llvm/llvm-host-triple.patch

cmake -G Ninja -Wno-dev -S "${source_dir}/llvm" -B "${work}/host" -DCMAKE_BUILD_TYPE=Release -DLLVM_TARGETS_TO_BUILD=WebAssembly \
  -DLLVM_INCLUDE_TESTS=OFF -DLLVM_INCLUDE_EXAMPLES=OFF -DLLVM_INCLUDE_BENCHMARKS=OFF -DLLVM_INCLUDE_DOCS=OFF \
  -DLLVM_ENABLE_ZLIB=OFF -DLLVM_ENABLE_ZSTD=OFF -DLLVM_ENABLE_LIBXML2=OFF -DLLVM_ENABLE_TERMINFO=OFF
ninja -C "${work}/host" -j 8 llvm-tblgen llvm-min-tblgen LLVMSupport LLVMTargetParser LLVMDemangle

# Dolly's CMake knows its system by its platform file (demos/cmake); here it is named.
cp demos/cmake/Dolly.cmake "${work}/cmake/Platform/Dolly.cmake"
recipe_file demos/rust/Dollyfile-rust-llvm /tmp/rust-llvm/Dolly.cmake > "${work}/Dolly.cmake"
cat >> "${work}/Dolly.cmake" <<EOF
set(CMAKE_SYSTEM_NAME Dolly CACHE STRING "")
set(CMAKE_SYSTEM_PROCESSOR wasm64 CACHE STRING "")
set(CMAKE_MODULE_PATH "${work}/cmake" CACHE STRING "")
set(CMAKE_C_COMPILER "${native}/bin/cc" CACHE FILEPATH "")
set(CMAKE_CXX_COMPILER "${native}/bin/c++" CACHE FILEPATH "")
set(CMAKE_AR "${native}/bin/ar" CACHE FILEPATH "")
set(LLVM_TABLEGEN "${work}/host/bin/llvm-tblgen" CACHE FILEPATH "")
set(LLVM_NATIVE_TOOL_DIR "${work}/host/bin" CACHE PATH "")
# The source's revision, which this checkout's Git would give and Dolly's build has not.
set(LLVM_APPEND_VC_REV OFF CACHE BOOL "")
EOF
# Make, as in Dolly: with Ninja, LLVM adds colour options that Dolly's cc does not take.
cmake -G 'Unix Makefiles' -Wno-dev -S "${source_dir}/llvm" -B "${work}/build" -C "${work}/Dolly.cmake"
# The components rustc_llvm asks llvm-config for, as the recipe builds them.
make -C "${work}/build" -j 8 LLVMipo LLVMBitReader LLVMBitWriter LLVMLinker LLVMAsmParser LLVMLTO \
  LLVMCoverage LLVMInstrumentation LLVMWebAssemblyCodeGen LLVMWebAssemblyAsmParser LLVMWebAssemblyDisassembler

cp "${work}"/build/lib/*.a "${prefix}/lib/"
cp -R "${source_dir}/llvm/include/llvm" "${source_dir}/llvm/include/llvm-c" "${prefix}/include/"
cp -R "${work}/build/include/llvm" "${prefix}/include/"
cp "${source_dir}/llvm/LICENSE.TXT" "${prefix}/LICENSE.TXT"
# llvm-config reads its prefix from its own path, the build's variables from its source.
c++ -std=c++17 -O2 -I"${work}/build/tools/llvm-config" -I"${work}/host/include" -I"${source_dir}/llvm/include" \
  "${source_dir}/llvm/tools/llvm-config/llvm-config.cpp" "${work}/host/lib/libLLVMTargetParser.a" \
  "${work}/host/lib/libLLVMSupport.a" "${work}/host/lib/libLLVMDemangle.a" -lpthread -o "${prefix}/bin/llvm-config"
rm -rf "${work}"
# rustc_llvm's components: each library is there.
"${prefix}/bin/llvm-config" --version --link-static --libs ipo bitreader bitwriter linker asmparser lto coverage \
  instrumentation webassembly
