# Sourced by scripts/prepare-image-sources.sh. The snow globe's program.
if has_image snow-globe-build; then
  copy_static "$(bash scripts/fetch-stb.sh stb_image.h)" default/stb_image.h
  for file in card.hpp globe.hpp own.hpp sound.hpp main.cpp still/wide.jpg still/upright.jpg; do copy_static "demos/snow-globe/${file}" "snow-globe/${file}"; done
fi
