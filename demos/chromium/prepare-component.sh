#!/usr/bin/env bash
# Usage: prepare-component.sh NAME PATCHES PATH...
# Prints a directory holding PATH... of Chromium's pinned release archive, with
# each demos/chromium/PATCH-dolly.patch of the comma-separated PATCHES applied
# at its root (a patch names files by their path in Chromium's tree).
set -euo pipefail

project_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
source "${project_dir}/config/source-pins.sh"
source "${project_dir}/scripts/prepared-source.sh"
name="$1"
IFS=, read -r -a patches <<< "$2"
shift 2
patch_files=("${patches[@]/#/${project_dir}/demos/chromium/}")
patch_files=("${patch_files[@]/%/-dolly.patch}")
prepared_source "chromium-${name}" "${DOLLY_CHROMIUM_VERSION}" "${DOLLY_CHROMIUM_SHA256} $*" "${BASH_SOURCE[0]}" "${patch_files[@]}"
archive="$(bash "${project_dir}/scripts/fetch-pinned-archive.sh" chromium)"
tar -xJf "${archive}" -C "${temporary}" --strip-components=1 "${@/#/chromium-${DOLLY_CHROMIUM_VERSION}/}"
for patch_file in "${patch_files[@]}"; do
  patch --batch --forward --fuzz=0 -d "${temporary}" -p1 < "${patch_file}" > /dev/null
done
publish_prepared_source
