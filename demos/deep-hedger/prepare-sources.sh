# Sourced by scripts/prepare-image-sources.sh. hedger's source, with whitney's, aretha's and tina's.
if has_image hedger; then
  files=("demos/whitney/glyphs.c" "/tmp/hedger/glyphs.c" "demos/deep-hedger/SCHOOL.nets" "/usr/share/hedger/SCHOOL.nets")
  for name in chain fit hedger hedger-fit law pictures report; do files+=("demos/deep-hedger/${name}.mojo" "/tmp/hedger/${name}.mojo"); done
  for name in __init__ draw text window; do files+=("demos/whitney/whitney/${name}.mojo" "/tmp/hedger/whitney/whitney/${name}.mojo"); done
  for name in __init__ compose compositor draws; do files+=("demos/aretha/aretha/${name}.mojo" "/tmp/hedger/aretha/aretha/${name}.mojo"); done
  for name in __init__ clip device directory errors files leases pixels processes shown triangles windows; do files+=("demos/tina/tina/${name}.mojo" "/tmp/hedger/tina/tina/${name}.mojo"); done
  node scripts/build-source-tar.mjs "${static_dir}/hedger/source.tar" "${files[@]}"
fi
if has_image deep-hedger; then
  node scripts/build-source-tar.mjs "${static_dir}/hedger/chains.tar" demos/deep-hedger/MADE-UP.chain /usr/share/hedger/MADE-UP.chain
fi
