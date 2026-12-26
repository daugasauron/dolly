# Sourced by scripts/prepare-image-sources.sh. world's sources, with what of gong's, gravity's, cher's, sweep's and tina's it is built on.
if has_image world-build; then
  files=()
  for name in main.mojo world_picture.mojo world.mojo land.c fields.c land.h live.h live.c ready.h build.sh ready.sh fly.c fly.h words.c; do files+=("demos/world/${name}" "/tmp/world/${name}"); done
  for name in start.h; do files+=("demos/gong/${name}" "/tmp/world/${name}"); done
  for name in place.mojo stone.mojo; do files+=("demos/gravity/${name}" "/tmp/world/${name}"); done
  for name in space.mojo; do files+=("demos/sweep/${name}" "/tmp/world/${name}"); done
  for name in held.mojo pace.mojo text.c text.h; do files+=("demos/cher/${name}" "/tmp/world/${name}"); done
  files+=(demos/tina/tina /tmp/world/tina/tina)
  mkdir -p "${static_dir}/world"
  node scripts/build-source-tar.mjs "${static_dir}/world/source.tar" "${files[@]}"
fi
