# Sourced by scripts/prepare-image-sources.sh.
if has_image tina; then
  copy_static demos/tina/tina.h tina/tina.h
  copy_static demos/tina/tina.c tina/tina.c
fi
if has_image tina-mojo; then
  node scripts/build-source-tar.mjs "${static_dir}/tina/mojo.tar" demos/tina/tina /usr/share/tina/tina \
    demos/tina/examples/triangle.mojo /usr/share/tina/triangle.mojo \
    demos/tina/examples/knot.mojo /usr/share/tina/knot.mojo \
    demos/tina/examples/lantern.mojo /usr/share/tina/lantern.mojo
fi
