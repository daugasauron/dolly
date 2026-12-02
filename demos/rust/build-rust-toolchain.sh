#!/usr/bin/env bash
# Rust's seed cross-built on the host, a bootstrap exception (docs/sources.md): rustc with
# rustdoc, its standard library and Cargo from the sources rust-build and cargo compile, by the
# pinned Rust 1.98.1 for the host, every program and C library in them compiled and linked by
# Dolly's cc against Dolly's libc; pinned as DOLLY_RUST_SEED (pin-seed.mjs). Run after
# npm run build:runtime, libc/prepare.sh and prepare-image-sources.sh for zlib and curl;
# HOST_LLVM as native-cc.sh says. Its intermediate trees are removed as each step ends.
set -euo pipefail
cd "$(dirname -- "${BASH_SOURCE[0]}")/../.."
# mimalloc, in the libc, names the time it was compiled at.
export SOURCE_DATE_EPOCH=0
step() { echo "== $1, $(date +%H:%M)"; }
step "Dolly's cc"; bash demos/rust/toolchain/native-cc.sh
step 'sources'
bash demos/rust/toolchain/prepare.sh
python3 demos/rust/prepare-rustc-sources.py
python3 demos/rust/prepare-rust-sources.py cargo
step 'the standard library'; bash demos/rust/toolchain/build-sdk.sh
step 'LLVM'; bash demos/rust/toolchain/build-llvm.sh
step 'rustc and rustdoc'; bash demos/rust/toolchain/build.sh
step 'Cargo'; bash demos/rust/toolchain/build-cargo.sh
step 'the archive'; bash demos/rust/toolchain/package.sh
