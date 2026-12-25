# Sourced by scripts/prepare-image-sources.sh. The terminal's sources, with whitney's, aretha's and
# tina's, for mojo-terminal.
if has_image mojo-terminal; then
  files=()
  for name in ghostty.mojo keys.mojo mouse.mojo paint.mojo terminal.mojo terminal.c; do files+=("demos/mojo-terminal/${name}" "/tmp/terminal/${name}"); done
  files+=("demos/whitney/glyphs.c" "/tmp/terminal/glyphs.c")
  for name in __init__ draw scroll text window; do files+=("demos/whitney/whitney/${name}.mojo" "/tmp/terminal/whitney/whitney/${name}.mojo"); done
  for name in __init__ compose compositor draws; do files+=("demos/aretha/aretha/${name}.mojo" "/tmp/terminal/aretha/aretha/${name}.mojo"); done
  for name in __init__ clip device errors files leases pixels processes shown triangles windows; do files+=("demos/tina/tina/${name}.mojo" "/tmp/terminal/tina/tina/${name}.mojo"); done
  node scripts/build-source-tar.mjs "${static_dir}/mojo-terminal/source.tar" "${files[@]}"
fi
