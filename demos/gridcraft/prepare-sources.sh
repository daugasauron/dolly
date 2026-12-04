# Sourced by scripts/prepare-image-sources.sh. zenity (demos/craft) builds in GridCraft's workspace.
if has_image gridcraft || has_image zenity; then
  python3 demos/gridcraft/prepare-gridcraft-sources.py
  for part in build/gridcraft-source-parts/*.part; do
    copy_static "${part}" "gridcraft/$(basename "${part}")"
  done
fi
