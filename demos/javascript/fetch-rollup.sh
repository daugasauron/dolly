#!/usr/bin/env bash
set -euo pipefail
project_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
source "${project_dir}/config/source-pins.sh"
exec "${project_dir}/scripts/fetch-verified-file.sh" \
  "${DOLLY_ROLLUP_URL}" "${DOLLY_ROLLUP_SHA256}" "${project_dir}/.cache/rollup-wasm-node-${DOLLY_ROLLUP_VERSION}.tgz"
