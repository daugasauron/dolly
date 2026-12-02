# Sourced by scripts/prepare-image-sources.sh.
if has_image rust-sdk; then
  node scripts/seed-archive.mjs stage DOLLY_RUST_SEED "${static_dir}/rust/rust-seed.tar.gz"
  copy_static demos/rust/rustc.sh rust/rustc.sh
  copy_static demos/rust/rust-linker.c rust/rust-linker.c
  copy_static demos/rust/toolchain/dlopen.c rust/dlopen.c
  copy_static demos/rust/toolchain/futex.c rust/futex.c
fi
if has_image rust-llvm; then
  bash demos/rust/toolchain/prepare.sh
  python3 demos/rust/prepare-rustc-sources.py
  copy_static build/rust-sources/rust-llvm.tar.gz rust/rust-llvm.tar.gz
  copy_static build/rust-sources/rustc.tar.gz rust/rustc.tar.gz
  copy_static demos/llvm/llvm-host-triple.patch rust/llvm-host-triple.patch
fi
stage_rust_project() {
  python3 demos/rust/prepare-rust-sources.py "$1"
  copy_static "build/rust-sources/$1.tar.gz" "rust/$1.tar.gz"
}
if has_image rust-build; then
  stage_rust_project cargo
  copy_static demos/rust/toolchain/wasm64-emscripten-probe.json rust/wasm64-emscripten-probe.json
  copy_static demos/rust/config/patches/rustc-sysroot.patch rust/rustc-sysroot.patch
fi
if has_image vendor-crates; then
  copy_static demos/rust/vendor-crates.mjs rust/vendor-crates.mjs
  copy_static demos/rust/vendor-crates.c rust/vendor-crates.c
fi
for program in ripgrep protox fd cbindgen naga; do
  if has_image "${program}"; then stage_rust_project "${program}"; fi
done
