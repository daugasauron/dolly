# Sourced by scripts/prepare-image-sources.sh. The room's sources, for shakira-build, with cher's and tina's it is built on.
if has_image shakira-build; then
  files=()
  for name in board cable doll finder front keepsake past shards tilt shakira told same hall hang stage room sheet space supply; do files+=("demos/shakira/${name}.mojo" "/tmp/shakira/${name}.mojo"); done
  for name in bend picture still; do files+=("demos/shakira/${name}.c" "/tmp/shakira/${name}.c"); done
  for name in held.mojo pace.mojo text.c text.h; do files+=("demos/cher/${name}" "/tmp/shakira/${name}"); done
  for name in __init__ clip device errors files leases pixels processes shown triangles windows; do files+=("demos/tina/tina/${name}.mojo" "/tmp/shakira/tina/tina/${name}.mojo"); done
  node scripts/build-source-tar.mjs "${static_dir}/shakira/source.tar" "${files[@]}"
fi
if has_image shakira-apps; then
  files=()
  for name in box.mojo kit.mojo store.mojo view.mojo cable.c cable.h icon.c; do files+=("demos/shakira/apps/${name}" "/tmp/apps/${name}"); done
  files+=("demos/shakira/test/cable-check.c" "/tmp/test/cable-check.c" "demos/whitney/glyphs.c" "/tmp/apps/glyphs.c")
  for name in stb_image stb_truetype; do files+=("${static_dir}/default/${name}.h" "/tmp/apps/${name}.h"); done
  for name in nanosvg nanosvgrast; do files+=("${static_dir}/desktop/amy-gui/${name}.h" "/tmp/apps/${name}.h"); done
  for name in __init__ draw scroll text window; do files+=("demos/whitney/whitney/${name}.mojo" "/tmp/apps/whitney/whitney/${name}.mojo"); done
  for name in __init__ compose compositor draws; do files+=("demos/aretha/aretha/${name}.mojo" "/tmp/apps/aretha/aretha/${name}.mojo"); done
  for name in __init__ clip device directory errors files leases pixels processes shown triangles windows; do files+=("demos/tina/tina/${name}.mojo" "/tmp/apps/tina/tina/${name}.mojo"); done
  node scripts/build-source-tar.mjs "${static_dir}/shakira/apps.tar" "${files[@]}"
fi
if has_image shakira; then
  mkdir -p "${static_dir}/shakira"
  cp demos/shakira/great-wave.jpg "${static_dir}/shakira/great-wave.jpg"
  files=()
  for still in demos/shakira/stills/*.png; do files+=("$still" "/usr/share/shakira/stills/${still##*/}"); done
  node scripts/build-source-tar.mjs "${static_dir}/shakira/stills.tar" "${files[@]}"
fi
if has_image shakira-film; then
  mkdir -p "${static_dir}/shakira"
  cp demos/shakira/film.mp4 "${static_dir}/shakira/film.mp4"
fi
if has_image agents-repo; then
  mkdir -p "${static_dir}/shakira"
  git archive --format=tar --prefix=usr/src/dolly/ edf8418461f71e88d8ab90ee2785e11343e07170 -- . ':!tasks' ':!demos/home-planner' \
    ':!*.jpg' ':!*.png' ':!*.gz' ':!*.pdf' | gzip -n9 > "${static_dir}/shakira/repo.tar.gz"
fi
