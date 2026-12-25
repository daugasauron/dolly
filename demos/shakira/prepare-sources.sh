# Sourced by scripts/prepare-image-sources.sh. The room's sources, for shakira-build, with cher's and tina's it is built on.
if has_image shakira-build; then
  files=()
  for name in board cable doll finder front keepsake past shards tilt shakira told hall hang stage room sheet space supply; do files+=("demos/shakira/${name}.mojo" "/tmp/shakira/${name}.mojo"); done
  for name in bend picture plain still; do files+=("demos/shakira/${name}.c" "/tmp/shakira/${name}.c"); done
  for name in held.mojo pace.mojo text.c text.h; do files+=("demos/cher/${name}" "/tmp/shakira/${name}"); done
  for name in __init__ clip device errors files leases pixels processes shown triangles windows; do files+=("demos/tina/tina/${name}.mojo" "/tmp/shakira/tina/tina/${name}.mojo"); done
  node scripts/build-source-tar.mjs "${static_dir}/shakira/source.tar" "${files[@]}"
fi
if has_image shakira; then
  mkdir -p "${static_dir}/shakira"
  files=()
  for still in demos/shakira/stills/*.png; do files+=("$still" "/usr/share/shakira/stills/${still##*/}"); done
  node scripts/build-source-tar.mjs "${static_dir}/shakira/stills.tar" "${files[@]}"
fi
if has_image shakira-film; then
  mkdir -p "${static_dir}/shakira"
  cp demos/shakira/film.mp4 "${static_dir}/shakira/film.mp4"
fi
