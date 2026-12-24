# Sourced by scripts/prepare-image-sources.sh.
if has_image classicube-game; then
  classicube_dir="$(bash demos/classicube/prepare-classicube.sh)"
  node demos/classicube/textures.mjs "${staging}/classicube-default.zip"
  classicube_port_inputs=()
  for entry in Makefile config.h platform.c logger.c http.c; do
    classicube_port_inputs+=("demos/classicube/${entry}" "/usr/src/dolly/classicube/${entry}")
  done
  node scripts/build-source-tar.mjs "${static_dir}/classicube/source.tar.gz" \
    "${classicube_dir}/src" /usr/src/classicube/src \
    "${classicube_dir}/misc/sdl" /usr/src/classicube/misc/sdl \
    "${classicube_dir}/license.txt" /usr/src/classicube/license.txt \
    "${classicube_dir}/license.txt" /usr/share/licenses/classicube/license.txt \
    "${staging}/classicube-default.zip" /usr/share/classicube/texpacks/default.zip \
    "${classicube_port_inputs[@]}"
fi
