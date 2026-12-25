# Sourced by scripts/prepare-image-sources.sh. rise's source, and the projects it builds.
if has_image rise-build; then
  files=()
  for name in rise.c town.h card.h self.h code.h; do files+=("demos/rise/${name}" "/tmp/rise-build/${name}"); done
  node scripts/build-source-tar.mjs "${static_dir}/rise/source.tar" "${files[@]}" demos/rise/city /tmp/rise-build/city
fi
if has_image rise-projects; then
  node scripts/build-source-tar.mjs "${static_dir}/rise/projects.tar" demos/rise/yours /yours
  copy_static "$(bash scripts/fetch-pinned-archive.sh lua55)" rise/lua.tar.gz
fi
if has_image rise-git; then
  node scripts/build-source-tar.mjs "${static_dir}/rise/git.tar" "$(bash scripts/prepare-git.sh)" /git demos/rise/git.mk /git/Makefile include/dolly/runtime.h /git/dolly/runtime.h
fi
if has_image rise-seen; then copy_static demos/rise/seen.c rise/seen.c; fi
