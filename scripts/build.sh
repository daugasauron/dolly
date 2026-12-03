#!/usr/bin/env bash
set -euo pipefail

project_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
source "${project_dir}/config/source-pins.sh"
image="${DOLLY_EMSDK_IMAGE}"

mkdir -p \
  "${project_dir}/build" \
  "${project_dir}/build/generated" \
  "${project_dir}/dist" \
  "${project_dir}/.cache/emscripten"

container_mounts=(-v "${project_dir}:/src" -v "${project_dir}:${project_dir}"
  -v "${project_dir}/.cache/emscripten:/emsdk/upstream/emscripten/cache")
for cached in "${project_dir}"/.cache/*; do
  if [[ -L "${cached}" && -d "${cached}" ]]; then
    resolved="$(readlink -f -- "${cached}")"
    case "${resolved}" in
      "${project_dir}"/*) ;;
      *) container_mounts+=(-v "${resolved}:${resolved}:ro") ;;
    esac
  fi
done

if command -v podman >/dev/null 2>&1; then
  container=(podman run --rm --userns=keep-id "${container_mounts[@]}" -w /src "${image}")
elif command -v docker >/dev/null 2>&1; then
  container=(docker run --rm -u "$(id -u):$(id -g)" "${container_mounts[@]}" -w /src "${image}")
else
  echo "dolly: podman or docker is required to run the pinned Emscripten toolchain" >&2
  exit 1
fi

# Runs one command per stdin line in a single container launch.
in_container() { "${container[@]}" bash -euc "$(cat)"; }

# Replaces a file only when its bytes change, so unchanged inputs rebuild nothing.
replace_if_changed() {
  if cmp -s -- "$1" "$2"; then rm -f -- "$1"; else mv -- "$1" "$2"; fi
}

# The seed's compiler, built inside Dolly (docs/sources.md): the pinned archive
# holds it and Clang's resource headers at their seed paths.
seed_compiler="$(bash "${project_dir}/scripts/fetch-verified-file.sh" "${DOLLY_SEED_COMPILER_URL}" \
  "${DOLLY_SEED_COMPILER_SHA256}" "${project_dir}/.cache/dolly-seed-compiler-${DOLLY_SEED_COMPILER_SHA256}.tar")"
rm -rf "${project_dir}/build/seed-compiler" && mkdir -p "${project_dir}/build/seed-compiler"
tar -xf "${seed_compiler}" -C "${project_dir}/build/seed-compiler"

mapfile -t font_paths < <(bash "${project_dir}/scripts/fetch-iosevka.sh")
web_font="${font_paths[0]}" page_font="${font_paths[2]}"


rm -f \
  "${project_dir}/dist/dolly.data" \
  "${project_dir}/dist/dolly.wasm" \
  "${project_dir}"/dist/dolly-*-0.wasm \
  "${project_dir}/dist/dolly-process-abi.mjs" \
  "${project_dir}/dist/dolly-abi.json" \
  "${project_dir}/dist/dolly-build-id.mjs" \
  "${project_dir}/dist/dolly-image-build-id.mjs" \
  "${project_dir}/dist/dolly-build-id.json" \
  "${project_dir}/dist/IosevkaTerm-SemiBold.woff2" \
  "${project_dir}/dist/IosevkaTerm-SemiBold-page.woff"

# Every WAT contract: the core ones in abi/ and those host module manifests name.
mapfile -t contracts < <(printf '%s\n' abi/dolly-kernel-plugin-0.wat abi/dolly-host-0.wat \
  abi/dolly-browser-0.wat; node scripts/host-modules.mjs contracts; node scripts/host-modules.mjs process)
"${container[@]}" bash -c 'for contract; do
  /emsdk/upstream/bin/wasm-as "${contract}" --enable-memory64 --enable-reference-types \
    --enable-threads --enable-multimemory --enable-bulk-memory --enable-bulk-memory-opt \
    --disable-compact-imports -o "build/$(basename "${contract}" .wat).wasm" || exit
done' contracts "${contracts[@]}"
node scripts/generate-abi-constants.mjs
mapfile -t headers < <(node scripts/host-modules.mjs headers)
# -p keeps source mtimes so unchanged headers rebuild nothing.
rm -rf build/include && mkdir -p build/include/dolly && cp -p -- "${headers[@]}" build/include/dolly/
# The modules no core source includes ship their headers and clients as the
# package their manifest names; the kernel compiles against every header, the
# seed holds the others.
mapfile -t packaged_modules < <(node scripts/host-modules.mjs packaged)
packaged() { [[ " ${packaged_modules[*]} " == *" $1 "* ]]; }
rm -rf build/seed-include && mkdir -p build/seed-include/dolly
for header in "${headers[@]}"; do
  [[ "${header}" =~ ^host/([a-z-]+)/ ]] && packaged "${BASH_REMATCH[1]}" || cp -p -- "${header}" build/seed-include/dolly/
done
node scripts/dolly-abi.mjs bind-process-layout \
  build/dolly-process-0.wasm \
  include/dolly/process.h

fixtures=(process-minimal process-no-dso process-wrong-call process-wrong-start process-wrong-memory process-wrong-import)
for fixture in "${fixtures[@]}"; do
  echo "/emsdk/upstream/bin/wasm-as test/fixtures/${fixture}.wat --enable-memory64 --enable-threads --disable-compact-imports -o build/${fixture}.wasm"
done | in_container
for fixture in "${fixtures[@]}"; do
  node scripts/dolly-abi.mjs stamp-process build/dolly-process-0.wasm "build/${fixture}.wasm"
  if [[ "${fixture}" != process-wrong-* ]]; then
    node scripts/dolly-abi.mjs validate-process build/dolly-process-0.wasm "build/${fixture}.wasm"
  fi
done

# The C runtime the seed's compiler builds first, as source (libc/prepare.sh):
# its error numbers must be the contract's.
libc_tree="$(bash libc/prepare.sh)"
"${container[@]}" /emsdk/upstream/bin/clang --target=wasm64-unknown-dolly -D__dolly__=1 -nostdinc \
  -isystem "${libc_tree}/sysroot/usr/include" -I/src/build/include -fsyntax-only build/process-abi-check.c
# What the seed puts in /usr/lib/dolly/process beside what the bootstrap
# builds there: the libc's ABI and public names, the process contract (cc reads its memory's
# maximum), and what cc exports from a
# program built with -rdynamic or -pthread (the host modules' ccExports).
rm -rf build/process-seed && mkdir -p build/process-seed
cp -- "${libc_tree}/lib/libc.abi" "${libc_tree}/lib/libc.symbols" build/dolly-process-0.wasm build/process-seed/
for option in rdynamic pthread; do node scripts/host-modules.mjs exports "${option}" > "build/process-seed/${option}.exports"; done

# The seed's compiler and bootstrap, built inside Dolly by the previous seed.
for program in compiler bootstrap; do
  if ! node scripts/dolly-abi.mjs validate-process \
    build/dolly-process-0.wasm \
    "build/seed-compiler/usr/libexec/dolly/process-bin/${program}"; then
    echo "dolly: the seed's ${program} is for another process contract; for one that only adds," \
      "node scripts/restamp-seed-compiler.mjs (docs/sources.md)" >&2
    exit 1
  fi
done
# The compiler stamps a kernel plugin with the digest of the contract it was built for.
if ! node scripts/dolly-abi.mjs validate-carried-digest build/dolly-kernel-plugin-0.wasm \
  build/seed-compiler/usr/libexec/dolly/process-bin/compiler; then
  echo "dolly: the seed's compiler is for another kernel-plugin contract; for one that only adds," \
    "node scripts/restamp-seed-compiler.mjs (docs/sources.md)" >&2
  exit 1
fi
node scripts/dolly-abi.mjs emit-digest-module \
  build/dolly-process-0.wasm \
  dist/dolly-process-abi.mjs \
  DOLLY_PROCESS_ABI_DIGEST

# Each module's contract fixtures (manifest `fixtures`), which its tests load.
while read -r fixtures; do node "${fixtures}" "${container[@]}"; done < <(node scripts/host-modules.mjs fixtures)

node scripts/host-modules.mjs kernel-modules > build/generated/dolly-kernel-modules.h.new
replace_if_changed build/generated/dolly-kernel-modules.h.new build/generated/dolly-kernel-modules.h
kernel_contracts=()
while read -r contract; do kernel_contracts+=("build/$(basename "${contract}" .wat).wasm"); done \
  < <(node scripts/host-modules.mjs contracts)
node scripts/dolly-abi.mjs emit-emscripten-exports build/dolly-kernel-plugin-0.wasm \
  "${kernel_contracts[@]}" build/runtime-exports.json
node scripts/dolly-abi.mjs emit-digest-header \
  build/dolly-kernel-plugin-0.wasm \
  build/generated/dolly-kernel-plugin-abi-digest.h \
  DOLLY_KERNEL_PLUGIN_ABI_DIGEST
node scripts/dolly-abi.mjs emit-digest-module \
  build/dolly-kernel-plugin-0.wasm \
  dist/dolly-kernel-plugin-abi.mjs \
  DOLLY_KERNEL_PLUGIN_ABI_DIGEST
node scripts/abi-data.mjs
node scripts/dolly-abi.mjs emit-digest-header \
  build/dolly-process-0.wasm \
  build/generated/dolly-process-abi-digest.h \
  DOLLY_PROCESS_ABI_DIGEST

"${container[@]}" /emsdk/upstream/emscripten/emcmake cmake \
  -S toolchain \
  -B build/runtime \
  -DCMAKE_BUILD_TYPE=Release \
  -DDOLLY_KERNEL_SOURCES="$(node scripts/host-modules.mjs kernel | sed 's#^#/src/#' | paste -sd ';')"
"${container[@]}" cmake --build build/runtime --target dolly --parallel

node scripts/dolly-abi.mjs stamp \
  build/dolly-kernel-plugin-0.wasm \
  dist/dolly.wasm
node scripts/dolly-abi.mjs validate-runtime \
  build/dolly-kernel-plugin-0.wasm \
  dist/dolly.wasm
node scripts/dolly-abi.mjs validate-browser build/dolly-browser-0.wasm dist/dolly.wasm

for contract in "${contracts[@]}"; do
  cp "build/$(basename "${contract}" .wat).wasm" dist/
done
cp "${web_font}" dist/IosevkaTerm-SemiBold.woff2
cp "${page_font}" dist/IosevkaTerm-SemiBold-page.woff
node scripts/write-build-id.mjs dist/dolly.wasm dist/dolly.data dist/dolly-build-id.mjs
node scripts/bundle-process-worker.mjs
