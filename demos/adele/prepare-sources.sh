# Sourced by scripts/prepare-image-sources.sh. adele's source, with whitney's, aretha's and tina's
# (its directory core among them), for the adele package.
if has_image adele; then
  files=("demos/adele/adele.mojo" "/tmp/adele/adele.mojo" "demos/whitney/glyphs.c" "/tmp/adele/glyphs.c")
  for name in __init__ draw scroll text window; do files+=("demos/whitney/whitney/${name}.mojo" "/tmp/adele/whitney/whitney/${name}.mojo"); done
  for name in __init__ compose compositor draws; do files+=("demos/aretha/aretha/${name}.mojo" "/tmp/adele/aretha/aretha/${name}.mojo"); done
  for name in __init__ clip device directory errors files leases pixels processes shown triangles windows; do files+=("demos/tina/tina/${name}.mojo" "/tmp/adele/tina/tina/${name}.mojo"); done
  node scripts/build-source-tar.mjs "${static_dir}/adele/source.tar" "${files[@]}"
fi
