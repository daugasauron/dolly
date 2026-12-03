#!/usr/bin/env bash
# dist/dolly.data, the seed a root build starts from: each SOURCE@PATH given
# (toolchain/CMakeLists.txt), packed by pack-seed.mjs.
set -euo pipefail

project_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
mkdir -p "${project_dir}/dist"
staging="$(mktemp -d "${project_dir}/dist/.kernel-seed.XXXXXX")"
trap 'rm -rf -- "${staging}"' EXIT
node "${project_dir}/scripts/pack-seed.mjs" "${staging}/dolly.data" "$@"
mv -- "${staging}/dolly.data" "${project_dir}/dist/"
