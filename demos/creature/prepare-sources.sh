# Sourced by scripts/prepare-image-sources.sh.
if has_image creature; then
  copy_static demos/creature/keep.c creature/keep.c
  copy_static "$(bash scripts/fetch-pinned-archive.sh creature_start)" creature/start.pck
fi
if has_image creature-church; then copy_static "$(bash scripts/fetch-pinned-archive.sh creature_church)" creature/church.pck; fi
