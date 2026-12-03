#!/usr/bin/env bash
# GNU Make's release with Dolly's patch (config/make-dolly.patch), for system-build, which
# configures it inside Dolly and builds it with upstream's build.sh. Host preparation fetches,
# verifies and patches the pinned tree (docs/sources.md).
set -euo pipefail

project_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
source "${project_dir}/config/source-pins.sh"
source "${project_dir}/scripts/prepared-source.sh"
archive="${project_dir}/.cache/make-${DOLLY_MAKE_VERSION}.tar.gz"
prepared_source make "${DOLLY_MAKE_VERSION}" "make=${DOLLY_MAKE_SHA256}" \
  "${BASH_SOURCE[0]}" "${project_dir}/config/make-dolly.patch"

"${project_dir}/scripts/fetch-verified-file.sh" "${DOLLY_MAKE_URL}" "${DOLLY_MAKE_SHA256}" "${archive}" >/dev/null
tar -xzf "${archive}" -C "${temporary}" --strip-components=1
patch --silent -d "${temporary}" -p1 < "${project_dir}/config/make-dolly.patch"
publish_prepared_source
