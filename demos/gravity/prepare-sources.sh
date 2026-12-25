# Sourced by scripts/prepare-image-sources.sh. gravity's sources, with cher's, sweep's and tina's it is built on, and Box3D's.
if has_image gravity-build; then
  box3d_dir="$(scripts/fetch-pinned-checkout.sh box3d)"
  files=("${box3d_dir}/src" /usr/src/gravity/src "${box3d_dir}/include" /usr/src/gravity/include "${box3d_dir}/test" /usr/src/gravity/test "${box3d_dir}/shared" /usr/src/gravity/shared "${box3d_dir}/LICENSE" /usr/share/licenses/gravity/BOX3D)
  for name in city.c city.h; do files+=("demos/gravity/${name}" "/usr/src/gravity/${name}"); done
  for name in engine.mk engine.sh functions.c ran.c ran.h; do files+=("demos/gravity/${name}" "/usr/src/gravity/build/${name}"); done
  files+=(demos/gravity/box3d-simd.c /usr/src/gravity/build/box3d-simd.c)
  for name in gravity.mojo picture.mojo stone.mojo gravity.c gravity.h ui.c sound.c ui.h city.h; do files+=("demos/gravity/${name}" "/tmp/gravity/${name}"); done
  for name in space.mojo; do files+=("demos/sweep/${name}" "/tmp/gravity/${name}"); done
  for name in held.mojo pace.mojo text.c text.h; do files+=("demos/cher/${name}" "/tmp/gravity/${name}"); done
  files+=(demos/tina/tina /tmp/gravity/tina/tina)
  mkdir -p "${static_dir}/gravity"
  node scripts/build-source-tar.mjs "${static_dir}/gravity/source.tar" "${files[@]}"
fi
