# Sourced by scripts/prepare-image-sources.sh. The jumping jack's program.
if has_image jumping-jack-build; then
  for file in main.cpp cut.hpp puppet.hpp stage.hpp king.hpp sheet.hpp; do copy_static "demos/jumping-jack/${file}" "jumping-jack/${file}"; done
  for file in bench compute picture; do copy_static "demos/bench/${file}.hpp" "bench/${file}.hpp"; done
fi
