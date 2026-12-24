# Sourced by scripts/prepare-image-sources.sh.
if has_image seven-kingdoms; then
  seven_kingdoms_dir="$(bash scripts/fetch-pinned-source.sh seven_kingdoms)"
  node scripts/build-source-tar.mjs "${static_dir}/rts/seven-kingdoms.tar.gz" \
    "${seven_kingdoms_dir}/src" /usr/src/7kaa/src \
    "${seven_kingdoms_dir}/include" /usr/src/7kaa/include \
    "${seven_kingdoms_dir}/data" /usr/share/7kaa \
    "${seven_kingdoms_dir}/COPYING" /usr/share/licenses/7kaa/COPYING \
    demos/rts/Makefile /usr/src/dolly/rts/Makefile \
    demos/rts/config.h /usr/src/dolly/rts/config.h \
    demos/rts/OAUDIO.h /usr/src/dolly/rts/OAUDIO.h
fi
