# Sourced by scripts/prepare-image-sources.sh.
if has_image every-byte-tape; then
  for name in taped.cpp tape.wasm tape-all.sh; do copy_static "demos/every-byte/${name}" "every-byte/${name}"; done
fi
if has_image every-byte-build; then
  copy_static demos/every-byte/glass.wasm every-byte/glass.wasm
  files=("demos/whitney/glyphs.c" "/tmp/every-byte/glyphs.c" "demos/tina/plain.c" "/tmp/every-byte/plain.c" "demos/mojo-terminal/terminal.c" "/tmp/every-byte/terminal.c")
  for name in banner.c hands.c host.c {banner,every-byte,lots,plate,scene,slate,story}.mojo; do files+=("demos/every-byte/${name}" "/tmp/every-byte/${name}"); done
  for name in ghostty keys paint; do files+=("demos/mojo-terminal/${name}.mojo" "/tmp/every-byte/${name}.mojo"); done
  for name in __init__ draw scroll text window; do files+=("demos/whitney/whitney/${name}.mojo" "/tmp/every-byte/whitney/whitney/${name}.mojo"); done
  for name in __init__ compose compositor draws; do files+=("demos/aretha/aretha/${name}.mojo" "/tmp/every-byte/aretha/aretha/${name}.mojo"); done
  for name in __init__ clip device errors files leases pixels processes shown triangles windows; do files+=("demos/tina/tina/${name}.mojo" "/tmp/every-byte/tina/tina/${name}.mojo"); done
  node scripts/build-source-tar.mjs "${static_dir}/every-byte/source.tar" "${files[@]}"
fi
