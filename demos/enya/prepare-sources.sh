# Sourced by scripts/prepare-image-sources.sh. enya's source, with whitney's, aretha's and tina's, for
# the enya package.
if has_image enya; then
  files=("demos/enya/enya.mojo" "/tmp/enya/enya.mojo" "demos/enya/finder.mojo" "/tmp/enya/finder.mojo" "demos/enya/icon.c" "/tmp/enya/icon.c"
    "demos/enya/start" "/tmp/enya/start" "demos/cher/icon.h" "/tmp/enya/icon.h" "demos/whitney/glyphs.c" "/tmp/enya/glyphs.c")
  for name in __init__ draw scroll text window; do files+=("demos/whitney/whitney/${name}.mojo" "/tmp/enya/whitney/whitney/${name}.mojo"); done
  for name in __init__ compose compositor draws; do files+=("demos/aretha/aretha/${name}.mojo" "/tmp/enya/aretha/aretha/${name}.mojo"); done
  for name in __init__ clip device directory errors files leases pixels processes shown triangles windows; do files+=("demos/tina/tina/${name}.mojo" "/tmp/enya/tina/tina/${name}.mojo"); done
  for name in adele padu terminal; do files+=("demos/landing/icons/${name}.svg" "/usr/share/enya/icons/${name}.svg"); done
  node scripts/build-source-tar.mjs "${static_dir}/enya/source.tar" "${files[@]}"
fi
