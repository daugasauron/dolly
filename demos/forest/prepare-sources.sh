# Sourced by scripts/prepare-image-sources.sh. The forest's program, and the history it shows.
if has_image forest-build; then
  for file in card.hpp grove.hpp look.hpp main.cpp; do copy_static "demos/forest/${file}" "forest/${file}"; done
fi
if has_image forest-lines; then
  # Made once: python3 demos/forest/weave.py . REVISION FOLDER WITHOUT, the files as usr/share/sheet/dolly.
  copy_static build/forest/dolly-lines.tar.gz forest/dolly-lines.tar.gz
fi
