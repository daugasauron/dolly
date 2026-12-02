#!/usr/bin/env bash
# Sourced by the seed's Cargo steps: the pinned Rust for the host (prepare.sh), building for the
# seed's target with Dolly's cc for C (native-cc.sh) and rust-linker.c as the linker
# (build-sdk.sh), with rust-sdk's environment; the seed's files in build/rustc-port/seed at their
# image paths. The compiler's identity is in rustc.toml's [env], as in rust-build.
set -euo pipefail
project_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../../.." && pwd)"
port_dir="${project_dir}/build/rustc-port"
export CARGO_HOME="${port_dir}/cargo-home" RUSTC="${port_dir}/toolchain/bin/rustc" RUSTC_BOOTSTRAP=1 CARGO_INCREMENTAL=0
native="${port_dir}/native"
sdk="${port_dir}/seed/opt/rust-sdk"
cargo="${port_dir}/toolchain/bin/cargo"
target=(--target "${port_dir}/spec/wasm64-emscripten-probe.json" -Z json-target-spec)
linker=(-Z unstable-options -C link-self-contained=no -C "linker=${port_dir}/linker/bin/dolly-rust-link")
export CC_wasm64_emscripten_probe="${native}/bin/cc" CXX_wasm64_emscripten_probe="${native}/bin/c++"
export AR_wasm64_emscripten_probe="${native}/bin/ar" CRATE_CC_NO_DEFAULTS=1
# A Dollyfile's FILE block: the lines below `FILE PATH`, indented by four spaces.
recipe_file() { awk -v path="$2" '$1 == "FILE" && $2 == path {on = 1; next} on && /^    / {print substr($0, 5); next} on {exit}' "$1"; }
# The seed's standard library as an installed target of the host's Rust, which Cargo does not
# rebuild, for the step's run.
install_seed_library() {
  installed="${port_dir}/toolchain/lib/rustlib/wasm64-emscripten-probe"
  ln -sfn "${sdk}/lib/rustlib/wasm64-emscripten-probe" "${installed}"
  trap 'rm -f "${installed}"' EXIT
}
