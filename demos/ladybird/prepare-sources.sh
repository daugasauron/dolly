# Sourced by scripts/prepare-image-sources.sh.
if has_image ladybird-js || has_image ladybird-deps; then
  python3 demos/ladybird/prepare-ladybird-sources.py
  for part in source vendor deps skia browser-deps; do
    copy_static "build/ladybird-source-parts/${part}.tar.gz" "ladybird/${part}.tar.gz"
  done
fi
# The whitney browser's two stages: the frontend's CMake and the stages' script, which the libraries'
# stage (ladybird-libs) configures with; the frontend's sources, its own stage's (ladybird-whitney).
if has_image ladybird-libs; then
  node scripts/build-source-tar.mjs "${static_dir}/ladybird/ui-build.tar" \
    demos/ladybird/ui/CMakeLists.txt /tmp/ladybird/source/UI/Dolly/CMakeLists.txt \
    demos/ladybird/ladybird-stage.py /tmp/ladybird/source/ladybird-stage.py
fi
# The bookmarks both Ladybirds open with (ladybird-browser's under X, ladybird-whitney's).
if has_image ladybird-whitney || has_image ladybird-browser; then
  copy_static demos/ladybird/Bookmarks.json ladybird/Bookmarks.json
fi
if has_image ladybird-whitney; then
  files=()
  for file in demos/ladybird/ui/*.cpp demos/ladybird/ui/*.h demos/whitney/imgui/imgui_impl_whitney.cpp demos/whitney/imgui/imgui_impl_whitney.h; do
    [[ -e "${file}" ]] && files+=("${file}" "/opt/ladybird-build/source/UI/Dolly/${file##*/}")
  done
  if (( ${#files[@]} )); then node scripts/build-source-tar.mjs "${static_dir}/ladybird/ui.tar" "${files[@]}"; fi
fi
