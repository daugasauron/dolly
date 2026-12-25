# Sourced by scripts/prepare-image-sources.sh.
if has_image machine-tape; then
  copy_static demos/machine/taped.cpp machine/taped.cpp
  copy_static demos/machine/tape-all.sh machine/tape-all.sh
  copy_static demos/machine/start.sh machine/start.sh
  copy_static demos/machine/tape.wasm machine/tape.wasm
fi
if has_image machine-build; then
  files=("demos/whitney/glyphs.c" "/tmp/machine/glyphs.c" "demos/machine/host.c" "/tmp/machine/host.c" "demos/mojo-terminal/terminal.c" "/tmp/machine/terminal.c")
  for name in machine room shelves slate stage story; do files+=("demos/machine/${name}.mojo" "/tmp/machine/${name}.mojo"); done
  for name in ghostty keys paint; do files+=("demos/mojo-terminal/${name}.mojo" "/tmp/machine/${name}.mojo"); done
  for name in __init__ draw text window; do files+=("demos/whitney/whitney/${name}.mojo" "/tmp/machine/whitney/whitney/${name}.mojo"); done
  for name in __init__ compose compositor draws; do files+=("demos/aretha/aretha/${name}.mojo" "/tmp/machine/aretha/aretha/${name}.mojo"); done
  for name in __init__ clip device errors files leases pixels processes shown triangles windows; do files+=("demos/tina/tina/${name}.mojo" "/tmp/machine/tina/tina/${name}.mojo"); done
  node scripts/build-source-tar.mjs "${static_dir}/machine/source.tar" "${files[@]}"
fi
