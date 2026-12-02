#!/usr/bin/env bash
# The seed's last files, then its archive pinned as DOLLY_RUST_SEED (pin-seed.mjs): the
# licences and the libc source a crate's [patch.crates-io] takes (vendor-crates), as rust-build
# installs them.
set -euo pipefail
project_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../../.." && pwd)"
port_dir="${project_dir}/build/rustc-port"
sdk="${port_dir}/seed/opt/rust-sdk"
rm -rf "${sdk}/licenses" "${sdk}/src"
mkdir -p "${sdk}/licenses" "${sdk}/src"
cp "${port_dir}"/rust/{LICENSE-APACHE,LICENSE-MIT,COPYRIGHT} "${sdk}/licenses/"
cp "${port_dir}/rust-llvm/LICENSE.TXT" "${sdk}/licenses/LLVM-LICENSE.TXT"
cp -R "${port_dir}/libc-186" "${sdk}/src/libc"
node "${project_dir}/demos/rust/pin-seed.mjs" "${port_dir}/seed"
