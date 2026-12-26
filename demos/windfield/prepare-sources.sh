# Sourced by scripts/prepare-image-sources.sh. windfield's sources, with cher's and tina's it is built on.
if has_image windfield-build; then
  files=(demos/tina/tina /tmp/windfield/tina/tina)
  for name in windfield.mojo field.mojo; do files+=("demos/windfield/${name}" "/tmp/windfield/${name}"); done
  for name in held.mojo pace.mojo text.c text.h; do files+=("demos/cher/${name}" "/tmp/windfield/${name}"); done
  node scripts/build-source-tar.mjs "${static_dir}/windfield/source.tar" "${files[@]}"
fi
