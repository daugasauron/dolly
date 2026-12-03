#!/usr/bin/env bash
# The seed's target, its linker and its standard library. The target is Dolly's with panics
# aborting, as the first seed's: rust-build builds the unwinding library for its own. The linker
# is rust-linker.c with its futex object, built as rust-sdk builds them but for the host. The
# library is std, panic_abort, proc_macro and test (rustdoc links it) from source against the
# toolchain's libc patch, with the profile rust-build compiles them with
# (prepare-rustc-sources.py).
source "$(dirname -- "${BASH_SOURCE[0]}")/cross.sh"
cd "${project_dir}"
mkdir -p "${port_dir}/spec" "${port_dir}/linker/bin" "${port_dir}/linker/lib"
sed 's/"panic-strategy": "unwind"/"panic-strategy": "abort"/' demos/rust/toolchain/wasm64-emscripten-probe.json \
  > "${port_dir}/spec/wasm64-emscripten-probe.json"
grep -q '"panic-strategy": "abort"' "${port_dir}/spec/wasm64-emscripten-probe.json"
"${native}/bin/cc" -O2 -fPIC -c demos/rust/toolchain/futex.c -o "${port_dir}/linker/lib/dolly-rust-futex.o"
gcc -O1 -Iinclude -DDOLLY_HOST_CC="\"${native}/compiler\"" demos/rust/rust-linker.c demos/rust/toolchain/host-spawn.c \
  -o "${port_dir}/linker/bin/dolly-rust-link"

# rust-build's Cargo configuration, at this tree's paths.
sed -e "s|/tmp/rustc/vendor|${project_dir}/build/rust-sources/rustc/vendor|" -e "s|/tmp/rustc/|${port_dir}/|" \
  -e "s|/opt/rust-llvm/|${port_dir}/rust-llvm/|" build/rust-sources/rustc/.cargo/config.toml > "${port_dir}/rustc.toml"
library="${sdk}/lib/rustlib/wasm64-emscripten-probe"
rm -rf "${port_dir}/seed" "${port_dir}/sdk" "${port_dir}/sdk-target"
mkdir -p "${library}/lib" "${port_dir}/sdk/src"
recipe_file demos/rust/Dollyfile-rust-build /tmp/rustc/sdk/Cargo.toml > "${port_dir}/sdk/Cargo.toml"
recipe_file demos/rust/Dollyfile-rust-build /tmp/rustc/sdk/src/lib.rs > "${port_dir}/sdk/src/lib.rs"
cd "${port_dir}/sdk"
RUSTFLAGS='-C relocation-model=pic -C embed-bitcode=yes' "${cargo}" build -j 8 --offline --lib "${target[@]}" \
  -Z build-std=std,panic_abort,proc_macro,test --target-dir "${port_dir}/sdk-target" --config "${port_dir}/rustc.toml"
cp "${port_dir}"/sdk-target/wasm64-emscripten-probe/debug/deps/*.rlib "${library}/lib/"
rm "${library}"/lib/libdolly_rust_sdk-*
cp "${port_dir}/spec/wasm64-emscripten-probe.json" "${library}/target.json"
cp "${port_dir}/spec/wasm64-emscripten-probe.json" "${sdk}/wasm64-emscripten-probe.json"
rm -rf "${port_dir}/sdk" "${port_dir}/sdk-target"
ls "${library}/lib"
