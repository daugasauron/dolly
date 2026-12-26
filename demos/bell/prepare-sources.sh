# Sourced by scripts/prepare-image-sources.sh.
if has_image bell; then
  for file in bell.py body.hpp cut.hpp tones.cpp voice.c speaker.c speaker.h keep.c fingers.c; do copy_static "demos/bell/${file}" "bell/${file}"; done
  copy_static "$(bash scripts/fetch-pinned-archive.sh bell_church)" bell/church.body
fi
if has_image bell-abbey; then copy_static "$(bash scripts/fetch-pinned-archive.sh bell_abbey)" bell/abbey.pck; fi
