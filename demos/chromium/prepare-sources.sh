# Sourced by scripts/prepare-image-sources.sh.
if has_image gn; then
  gn_dir="$(bash demos/chromium/prepare-component.sh gn gn tools/gn)/tools/gn"
  node scripts/build-source-tar.mjs "${static_dir}/chromium/gn.tar" \
    "${gn_dir}/build" /tmp/gn/build \
    "${gn_dir}/src" /tmp/gn/src \
    "${gn_dir}/bootstrap/last_commit_position.h" /tmp/gn/bootstrap/last_commit_position.h \
    "${gn_dir}/docs/reference.md" /usr/share/doc/gn/reference.md \
    "${gn_dir}/LICENSE" /usr/share/licenses/gn/LICENSE
fi
if has_image d8; then
  # V8 as upstream builds it alone: its own tree as the root, with Chromium's
  # build files and the libraries its DEPS names, each from the same archive.
  v8_dir="$(bash demos/chromium/prepare-component.sh v8 build,v8 v8 build buildtools \
    third_party/abseil-cpp third_party/zlib third_party/simdutf third_party/highway/src \
    third_party/dragonbox/src third_party/fast_float/src third_party/fp16/src \
    third_party/googletest/src/googletest/include third_party/llvm-libc/src \
    third_party/icu/BUILD.gn third_party/icu/config.gni third_party/icu/sources.gni \
    third_party/icu/version.gni third_party/jinja2 third_party/markupsafe)"
  v8_inputs=()
  for entry in .gn BUILD.gn LICENSE LICENSE.fdlibm LICENSE.strongtalk LICENSE.v8 build_overrides gni include src \
    testing test/torque third_party tools/run.py tools/testrunner/utils/dump_build_config.py; do
    v8_inputs+=("${v8_dir}/v8/${entry}" "/tmp/v8/${entry}")
  done
  for entry in build buildtools third_party/abseil-cpp third_party/zlib third_party/simdutf \
    third_party/highway/src third_party/dragonbox/src third_party/fast_float/src third_party/fp16/src \
    third_party/googletest/src/googletest/include third_party/llvm-libc/src third_party/icu \
    third_party/jinja2 third_party/markupsafe; do
    v8_inputs+=("${v8_dir}/${entry}" "/tmp/v8/${entry}")
  done
  # The licences of what d8 links, beside V8's own.
  for licence in abseil-cpp/LICENSE zlib/LICENSE simdutf/LICENSE highway/src/LICENSE fast_float/src/LICENSE-MIT \
    dragonbox/src/LICENSE-Boost fp16/src/LICENSE llvm-libc/src/LICENSE.TXT; do
    v8_inputs+=("${v8_dir}/third_party/${licence}" "/usr/share/licenses/v8/${licence%%/*}-${licence##*/}")
  done
  for licence in LICENSE LICENSE.v8 LICENSE.fdlibm LICENSE.strongtalk; do
    v8_inputs+=("${v8_dir}/v8/${licence}" "/usr/share/licenses/v8/${licence}")
  done
  node scripts/build-source-tar.mjs "${static_dir}/chromium/v8.tar.gz" "${v8_inputs[@]}"
fi
