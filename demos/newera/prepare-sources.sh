# Sourced by scripts/prepare-image-sources.sh.
if has_image newera; then
  python3 demos/newera/prepare-newera-sources.py
  for part in build/newera-source-parts/*.part build/newera-source-parts/chair-damask-purplegold.glb; do
    copy_static "${part}" "newera/$(basename "${part}")"
  done
fi
if has_image newera-pi; then
  copy_static demos/newera/pi/newera.js newera/newera.js
fi
