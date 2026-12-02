#!/usr/bin/env bash
# rustc and rustdoc as one program, as rust-build's last generation builds them, here against
# the seed's library (build-sdk.sh) and LLVM (build-llvm.sh): rustc's crates first, then the
# driver from Dollyfile-rust-build that names them, linked as a host of procedural macros. In
# Dolly those crates and their procedural macros share a directory; here the macros are the
# host's, in target/debug.
source "$(dirname -- "${BASH_SOURCE[0]}")/cross.sh"
cd "${project_dir}"
install_seed_library
host=(-C link-arg=-rdynamic -C link-arg=-Wl,--initial-memory=33554432)
rm -rf "${port_dir}/target" "${port_dir}/driver" "${port_dir}/driver-target"
(cd "${port_dir}/rust" && "${cargo}" rustc -j 8 --offline -p rustc-main --bin rustc-main --features llvm "${target[@]}" \
  --target-dir "${port_dir}/target" --config "${port_dir}/rustc.toml" -- "${linker[@]}" "${host[@]}")
mkdir -p "${port_dir}/driver/src" "${sdk}/bin"
recipe_file demos/rust/Dollyfile-rust-build /tmp/rustc/driver/Cargo.toml | sed 's|\.\./source/|../rust/|' \
  > "${port_dir}/driver/Cargo.toml"
recipe_file demos/rust/Dollyfile-rust-build /tmp/rustc/driver/src/main.rs > "${port_dir}/driver/src/main.rs"
(cd "${port_dir}/driver" &&
  RUSTFLAGS="-C relocation-model=pic -L ${port_dir}/target/wasm64-emscripten-probe/debug/deps -L ${port_dir}/target/debug/deps" \
  DOC_RUST_LANG_ORG_CHANNEL=https://doc.rust-lang.org/nightly "${cargo}" rustc -j 8 --offline "${target[@]}" \
  --target-dir "${port_dir}/driver-target" --config "${port_dir}/rustc.toml" -- "${linker[@]}" "${host[@]}")
cp "${port_dir}/driver-target/wasm64-emscripten-probe/debug/dolly-rustc" "${sdk}/bin/rustc-real"
rm -rf "${port_dir}/target" "${port_dir}/driver" "${port_dir}/driver-target"
