# Sourced by scripts/prepare-image-sources.sh. The game's source; Box3D's is the box3d package's (demos/slopyard).
if has_image dominoes-build; then
  files=(); for name in Makefile main.cpp card.h chain.h course.h evening.h film.h plan.h program.h sound.h paint.h struck.h struck.c speaker.h speaker.c voice.c emmintrin.h patience.h room.wgsl; do files+=("demos/dominoes/${name}" "/tmp/dominoes/${name}"); done
  node scripts/build-source-tar.mjs "${static_dir}/dominoes/source.tar" "${files[@]}"
fi
