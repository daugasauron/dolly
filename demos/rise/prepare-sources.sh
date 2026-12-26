# Sourced by scripts/prepare-image-sources.sh. rise's source, and the projects it shows, each in a folder with its makefile.
if has_image rise-build; then
  files=()
  for name in rise.c town.h card.h code.h panel.h terminal.h sights.h city.wgsl; do files+=("demos/rise/${name}" "/tmp/rise-build/${name}"); done
  node scripts/build-source-tar.mjs "${static_dir}/rise/source.tar" "${files[@]}"
fi
if has_image rise-projects; then
  copy_static "$(bash scripts/fetch-pinned-archive.sh lua55)" rise/lua.tar.gz
  from="$(scripts/fetch-pinned-checkout.sh quickjs)" files=()
  for name in dtoa.c libregexp.c libunicode.c quickjs.c quickjs-libc.c qjs.c qjsc.c run-test262.c gen/repl.c gen/standalone.c LICENSE; do files+=("${from}/${name}" "/quickjs/${name}"); done
  for name in "${from}"/*.h; do files+=("${name}" "/quickjs/${name##*/}"); done
  node scripts/build-source-tar.mjs "${static_dir}/rise/quickjs.tar" "${files[@]}" demos/rise/projects/quickjs.mk /quickjs/Makefile
  from="$(scripts/fetch-pinned-checkout.sh ninja)" files=()
  for name in "${from}"/src/*.{cc,h} "${from}"/src/third_party/*/*.{h,hpp}; do
    case "${name}" in *_test.cc | */test.* | *perftest.cc | *bench.cc | *win32* | *msvc* | *.in.cc | *getopt*) ;; *) files+=("${name}" "/ninja${name#"${from}"}");; esac
  done
  node scripts/build-source-tar.mjs "${static_dir}/rise/ninja.tar" "${files[@]}" "${from}/COPYING" /ninja/COPYING demos/rise/projects/ninja.mk /ninja/Makefile
  from="$(bash scripts/fetch-pinned-source.sh zstd)"
  node scripts/build-source-tar.mjs "${static_dir}/rise/zstd.tar" "${from}/lib" /zstd/lib "${from}/programs" /zstd/programs "${from}/LICENSE" /zstd/LICENSE demos/rise/projects/zstd.mk /zstd/Makefile
  from="$(bash scripts/fetch-pinned-source.sh jq)"
  node scripts/build-source-tar.mjs "${static_dir}/rise/jq.tar" "${from}/src" /jq/src "${from}/vendor/decNumber" /jq/vendor/decNumber "${from}/vendor/oniguruma/src" /jq/vendor/oniguruma/src \
    "${from}/vendor/oniguruma/COPYING" /jq/vendor/oniguruma/COPYING "${from}/COPYING" /jq/COPYING demos/rise/projects/jq.mk /jq/Makefile
fi
if has_image rise-git; then
  node scripts/build-source-tar.mjs "${static_dir}/rise/git.tar" "$(bash scripts/prepare-git.sh)" /git demos/rise/projects/git.mk /git/Makefile include/dolly/runtime.h /git/dolly/runtime.h
fi
if has_image rise-seen; then copy_static demos/rise/seen.c rise/seen.c; fi
