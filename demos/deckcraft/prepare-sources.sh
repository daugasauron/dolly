# Sourced by scripts/prepare-image-sources.sh.
if has_image deckcraft; then
  python3 demos/deckcraft/prepare-deckcraft-sources.py
  for part in build/deckcraft-source-parts/*.part; do
    copy_static "${part}" "deckcraft/$(basename "${part}")"
  done
fi
