# Sourced by scripts/prepare-image-sources.sh.
if has_image gn; then
  gn_dir="$(bash demos/chromium/prepare-component.sh gn gn tools/gn)/tools/gn"
  node scripts/build-source-tar.mjs "${static_dir}/chromium/gn.tar" \
    "${gn_dir}/build" /tmp/gn/build \
    "${gn_dir}/src" /tmp/gn/src \
    "${gn_dir}/bootstrap/last_commit_position.h" /tmp/gn/bootstrap/last_commit_position.h \
    "${gn_dir}/docs/reference.md" /usr/share/doc/gn/reference.md \
    "${gn_dir}/LICENSE" /usr/share/licenses/gn/LICENSE
fi
