# Sourced by scripts/prepare-image-sources.sh.
if has_image newera; then
  python3 demos/newera/prepare-newera-sources.py
  for part in build/newera-source-parts/*.part; do
    copy_static "${part}" "newera/$(basename "${part}")"
  done
fi
