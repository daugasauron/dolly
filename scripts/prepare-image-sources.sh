#!/usr/bin/env bash
set -euo pipefail
# Staged sources must not depend on who runs this: generators sort, and the
# locale decides the order (Git's config-list.h).
export LC_ALL=C.UTF-8

project_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${project_dir}"
mkdir -p dist

# Stage only the sources of the selected images and their dependencies.
declare -A selected_image=()
while IFS=$'\t' read -r image_name _; do
  if [[ -n "${image_name}" ]]; then selected_image["${image_name}"]=1; fi
done < <(node "${project_dir}/scripts/list-images.mjs")
has_image() {
  [[ -n "${selected_image[$1]:-}" ]]
}

staging="$(mktemp -d "${project_dir}/dist/.image-sources.XXXXXX")"
cleanup() {
  if [[ -d "${staging}/previous" && ! -e "${project_dir}/dist/static" ]]; then
    mv -- "${staging}/previous" "${project_dir}/dist/static"
  fi
  rm -rf -- "${staging}"
}
trap cleanup EXIT
static_dir="${staging}/static"
mkdir -p "${static_dir}/default"
if [[ -d "${project_dir}/dist/static" ]]; then
  cp -al -- "${project_dir}/dist/static/." "${static_dir}/"
fi

copy_static() {
  local source="$1"
  local destination="$2"
  mkdir -p "$(dirname -- "${static_dir}/${destination}")"
  cp --remove-destination -- "${source}" "${static_dir}/${destination}"
}

# Each demo stages its own inputs in this shell, guarded by has_image.
for demo_sources in "${project_dir}"/demos/*/prepare-sources.sh; do
  source "${demo_sources}"
done

has_image system-build && sbase_dir="$("${project_dir}/scripts/fetch-pinned-checkout.sh" sbase)"
if has_image system-build; then
  awk_dir="$("${project_dir}/scripts/fetch-pinned-checkout.sh" awk)"
  awk_generated_dir="$("${project_dir}/scripts/generate-awk.sh")"
fi
has_image curl && curl_dir="$("${project_dir}/scripts/fetch-pinned-checkout.sh" curl)"
has_image zlib && zlib_dir="$("${project_dir}/scripts/prepare-zlib.sh")"
has_image git && git_dir="$("${project_dir}/scripts/prepare-git.sh")"
has_image system-build && make_dir="$("${project_dir}/scripts/prepare-make.sh")"
has_image system-tools && samurai_dir="$("${project_dir}/scripts/prepare-samurai.sh")"
has_image system-build && llvm_runtimes_dir="$("${project_dir}/scripts/fetch-pinned-checkout.sh" llvm-runtimes)"
if has_image zig-build; then
  zig_dir="$("${project_dir}/scripts/prepare-zig-native.sh")"
  wamr_dir="$("${project_dir}/scripts/prepare-wamr.sh")"
fi
if has_image ghostty-build; then
  ghostty_checkout="$("${project_dir}/scripts/fetch-pinned-checkout.sh" ghostty)"
  ghostty_dir="$("${project_dir}/scripts/prepare-ghostty-source.sh" "${ghostty_checkout}")"
  uucode_dir="$("${project_dir}/scripts/fetch-uucode.sh")"
  stb_header="$("${project_dir}/scripts/fetch-stb.sh")"
  # Kitty graphics take Wuffs, and translate-c's support files for its
  # bindings (programs/ghostty/generated/wuffs-c.zig), at Ghostty's pins.
  vendor_dir="${staging}/ghostty-vendor"
  mkdir -p "${vendor_dir}/wuffs" "${vendor_dir}/translate_c"
  tar -xzf "$(bash "${project_dir}/scripts/fetch-pinned-archive.sh" wuffs)" -C "${vendor_dir}/wuffs" \
    --strip-components=1 --wildcards '*/release/c/wuffs-v0.4.c' '*/LICENSE-APACHE' '*/LICENSE-MIT'
  tar -xzf "$(bash "${project_dir}/scripts/fetch-pinned-archive.sh" translate_c)" -C "${vendor_dir}/translate_c" \
    --strip-components=1 --wildcards '*/lib/c_builtins.zig' '*/lib/helpers.zig' '*/LICENSE'
  stb_image_header="$("${project_dir}/scripts/fetch-stb.sh" stb_image.h)"
  mapfile -t font_paths < <(bash "${project_dir}/scripts/fetch-iosevka.sh")
  runtime_font="${font_paths[1]}"
  droid_font="$(bash "${project_dir}/scripts/fetch-pinned-archive.sh" droid)"
  droid_notice="$(bash "${project_dir}/scripts/fetch-pinned-archive.sh" droid_notice)"
fi
# The kernel's sources, the headers, export list and contract check scripts/build.sh generates, and
# Doug Lea's malloc, which kernel/malloc.c includes (Dollyfile-kernel).
if has_image kernel; then
  kernel_tree="${staging}/kernel-source"
  rm -rf -- "${kernel_tree}" && mkdir -p -- "${kernel_tree}/build/generated" "${kernel_tree}/upstream"
  (cd "${project_dir}" && cp --parents kernel/*.c kernel/*.h host/*/*.h $(node scripts/host-modules.mjs kernel) "${kernel_tree}/")
  # build/generated's headers alone: build.sh's, not the trees the demos' staging leaves there.
  cp -R -- "${project_dir}/build/include" "${project_dir}/build/kernel-exports.txt" "${project_dir}/build/process-abi-check.c" \
    "${kernel_tree}/build/"
  cp -- "${project_dir}"/build/generated/*.h "${kernel_tree}/build/generated/"
  cp -- "${project_dir}/build/libc-source/src/malloc/dlmalloc/upstream/malloc.c" "${kernel_tree}/upstream/"
  (cd "${project_dir}" && node scripts/host-modules.mjs kernel) > "${kernel_tree}/sources.txt"
  node scripts/build-source-tar.mjs "${static_dir}/default/kernel.tar" "${kernel_tree}" /tmp/kernel
fi
has_image system-build && copy_static programs/slop.c default/slop.c
has_image mandoc && copy_static "$(bash scripts/fetch-pinned-archive.sh mandoc)" default/mandoc-1.14.6.tar.gz
# Dolly's own commands: each recipe takes the ones it builds by a SOURCE row.
for source in programs/commands/*.[ch]; do
  copy_static "${source}" "default/commands/${source##*/}"
done
if has_image session-recover; then
  copy_static programs/commands/session-recover.c session-recovery/session-recover.c
  for header in session-records.h fs-record.h; do
    copy_static "kernel/${header}" "session-recovery/${header}"
  done
fi
if has_image system-build; then
  # libc++, libc++abi and libunwind at the compiler's LLVM commit, with
  # libc/libcxx-dolly.patch: the headers where they are installed (libc++abi's
  # cxxabi.h beside libc++'s, as LLVM installs it), with LLVM's default
  # assertion handler, and the sources Dollyfile-system-build compiles, with the
  # parts of LLVM's libc that libc++ includes.
  mkdir "${staging}/cpp-runtimes"
  cp -r -- "${llvm_runtimes_dir}"/{libcxx,libcxxabi,libunwind,libc} "${staging}/cpp-runtimes/"
  patch -d "${staging}/cpp-runtimes" -p1 --quiet < libc/libcxx-dolly.patch
  libcxx_include="${staging}/cpp-runtimes/libcxx/include"
  rm -- "${libcxx_include}"/{CMakeLists.txt,__config_site.in,module.modulemap.in}
  cp -- "${staging}/cpp-runtimes/libcxx/vendor/llvm/default_assertion_handler.in" "${libcxx_include}/__assertion_handler"
  cp -- "${staging}/cpp-runtimes/libcxxabi/include"/{cxxabi.h,__cxxabi_config.h} "${libcxx_include}/"
  node scripts/build-source-tar.mjs "${static_dir}/default/libcxx-headers.tar" "${libcxx_include}" /usr/include/c++/v1
  rm -r -- "${libcxx_include}" "${staging}/cpp-runtimes/libcxx/vendor"
  node scripts/build-source-tar.mjs "${static_dir}/default/libcxx.tar" "${staging}/cpp-runtimes" /tmp/cpp
  copy_static "${llvm_runtimes_dir}/libcxx/LICENSE.TXT" default/licenses/libcxx
  copy_static "${llvm_runtimes_dir}/libcxxabi/LICENSE.TXT" default/licenses/libcxxabi
  copy_static "${llvm_runtimes_dir}/compiler-rt/LICENSE.TXT" default/licenses/compiler-rt
  source config/source-pins.sh
  # The notices of what the bootstrap built into every program before this
  # recipe: musl's and mimalloc's, from their pinned releases.
  tar -xzOf "$(bash scripts/fetch-verified-file.sh "${DOLLY_MUSL_URL}" "${DOLLY_MUSL_SHA256}" \
    "${project_dir}/.cache/musl-${DOLLY_MUSL_SHA256}.tar.gz")" "musl-${DOLLY_MUSL_VERSION}/COPYRIGHT" > "${staging}/musl-COPYRIGHT"
  copy_static "${staging}/musl-COPYRIGHT" default/licenses/musl
  tar -xzOf "$(bash scripts/fetch-verified-file.sh "${DOLLY_LIBC_MIMALLOC_URL}" "${DOLLY_LIBC_MIMALLOC_SHA256}" \
    "${project_dir}/.cache/mimalloc-${DOLLY_LIBC_MIMALLOC_SHA256}.tar.gz")" \
    "mimalloc-${DOLLY_LIBC_MIMALLOC_VERSION}/LICENSE" > "${staging}/mimalloc-LICENSE"
  copy_static "${staging}/mimalloc-LICENSE" default/licenses/mimalloc
fi
if has_image ghostty-build; then
  copy_static "${project_dir}/programs/ghostty/display.c" default/ghostty/display.c
  copy_static "${stb_header}" default/stb_truetype.h
  copy_static "${stb_image_header}" default/stb_image.h
  copy_static "${runtime_font}" default/IosevkaTerm-SemiBold.ttf
  # The terminal's fallback fonts; Noto Emoji as Ghostty's tree holds it.
  copy_static "${droid_font}" default/DroidSansFallback.ttf
  copy_static "${droid_notice}" default/droid-fonts-NOTICE
  copy_static "${ghostty_checkout}/src/font/res/NotoEmoji-Regular.ttf" default/NotoEmoji-Regular.ttf
  copy_static "${ghostty_checkout}/src/font/res/OFL.txt" default/noto-emoji-OFL.txt
fi

if has_image system-build; then
  node scripts/build-source-tar.mjs "${static_dir}/default/make-4.4.1.tar" \
    "${make_dir}" /usr/src/make \
    "${make_dir}/COPYING" /usr/share/licenses/make/COPYING
fi
if has_image system-tools; then
  node scripts/build-source-tar.mjs "${static_dir}/default/samurai.tar" \
    "${samurai_dir}" /tmp/ninja/source \
    "${samurai_dir}/LICENSE" /usr/share/licenses/samurai/LICENSE
fi
if has_image zlib; then
  node scripts/build-source-tar.mjs "${static_dir}/default/zlib.tar" \
    "${zlib_dir}" /usr/src/zlib \
    "${zlib_dir}/zlib.h" /usr/include/zlib.h \
    "${zlib_dir}/zconf.h" /usr/include/zconf.h \
    "${zlib_dir}/LICENSE" /usr/share/licenses/zlib/LICENSE
fi
if has_image git; then
  node scripts/build-source-tar.mjs "${static_dir}/default/git.tar" \
    "${git_dir}" /usr/src/git \
    "${git_dir}/templates" /usr/share/git-core/templates \
    "${git_dir}/COPYING" /usr/share/licenses/git/COPYING
fi
if has_image less; then
  copy_static "$(bash scripts/fetch-pinned-archive.sh less)" default/less-692.tar.gz
  copy_static "$(bash scripts/fetch-pinned-archive.sh termcap)" default/termcap-1.3.1.tar.gz
fi
if has_image tzdata; then
  copy_static "$(bash scripts/fetch-pinned-archive.sh tzdb_data)" default/tzdata2026f.tar.gz
  copy_static "$(bash scripts/fetch-pinned-archive.sh tzdb_code)" default/tzcode2026f.tar.gz
fi
if has_image vi; then
  copy_static "$(bash scripts/fetch-pinned-archive.sh neatvi)" default/neatvi-21.tar.gz
fi
# The gnu-config package's, and system-build's for make's configure.
if has_image gnu-config || has_image system-build; then
  mkdir "${staging}/gnu-config"
  cp -- "$(bash scripts/fetch-pinned-checkout.sh gnu-config)"/config.{guess,sub} "${staging}/gnu-config/"
  patch --silent --fuzz=0 -d "${staging}/gnu-config" -p1 < config/gnu-config-dolly.patch
  copy_static "${staging}/gnu-config/config.guess" default/gnu-config/config.guess
  copy_static "${staging}/gnu-config/config.sub" default/gnu-config/config.sub
fi
if has_image curl; then
  node scripts/build-source-tar.mjs "${static_dir}/default/curl-headers.tar" \
    "${curl_dir}/include/curl" /usr/include/curl \
    "${curl_dir}/COPYING" /usr/share/licenses/curl/COPYING
fi
if has_image system-build; then
  # What sbase's commands do unlike POSIX, a patch for each command (upstream's at the pin).
  mkdir -p "${staging}/sbase"
  for path in config/sbase-*.patch; do
    name="${path#config/sbase-}"
    name="${name%.patch}.c"
    patch --silent --fuzz=0 -o "${staging}/sbase/${name}" "${sbase_dir}/${name}" < "${path}"
  done
  sbase_inputs=()
  for path in "${sbase_dir}"/*.[ch1] "${sbase_dir}"/{Makefile,config.mk,libutf,libutil,make}; do
    file="${path}"
    [[ -f "${staging}/sbase/${path##*/}" ]] && file="${staging}/sbase/${path##*/}"
    sbase_inputs+=("${file}" "/tmp/sbase/${path##*/}")
  done
  node scripts/build-source-tar.mjs "${static_dir}/default/sbase.tar" "${sbase_inputs[@]}" \
    "${sbase_dir}/LICENSE" /usr/share/licenses/sbase/LICENSE
fi
if has_image system-build; then
node scripts/build-source-tar.mjs "${static_dir}/default/awk.tar" \
  "${awk_dir}/awk.h" /usr/src/awk/awk.h \
  "${awk_dir}/awkgram.y" /usr/src/awk/awkgram.y \
  "${awk_dir}/b.c" /usr/src/awk/b.c \
  "${awk_dir}/lex.c" /usr/src/awk/lex.c \
  "${awk_dir}/lib.c" /usr/src/awk/lib.c \
  "${awk_dir}/main.c" /usr/src/awk/main.c \
  "${awk_dir}/maketab.c" /usr/src/awk/maketab.c \
  "${awk_dir}/math.c" /usr/src/awk/math.c \
  "${awk_dir}/parse.c" /usr/src/awk/parse.c \
  "${awk_dir}/proto.h" /usr/src/awk/proto.h \
  "${awk_dir}/run.c" /usr/src/awk/run.c \
  "${awk_dir}/tran.c" /usr/src/awk/tran.c \
  "${awk_generated_dir}" /usr/src/awk \
  "${awk_dir}/LICENSE" /usr/share/licenses/awk/LICENSE \
  "${awk_dir}/awk.1" /usr/share/man/man1/awk.1
fi
if has_image zig-build; then
  zig_sdk_inputs=()
  while IFS= read -r entry; do
    [[ -z "${entry}" || "${entry}" == \#* ]] && continue
    zig_sdk_inputs+=("${zig_dir}/lib/${entry}" "/usr/lib/zig/${entry}")
  done < config/zig-sdk-files.txt
  node scripts/build-source-tar.mjs "${static_dir}/default/zig.tar" \
    "${zig_sdk_inputs[@]}" \
    "${zig_dir}/src" /tmp/zig/src \
    "${zig_dir}/stage1/zig1.wasm" /tmp/zig/stage1/zig1.wasm \
    "${zig_dir}/stage1/wasi.c" /tmp/zig/stage1/wasi.c \
    "${zig_dir}/stage1/panic.h" /tmp/zig/stage1/panic.h \
    programs/zig/config.zig /tmp/zig/config.zig \
    "${zig_dir}/LICENSE" /usr/share/licenses/zig/LICENSE
  node scripts/build-source-tar.mjs "${static_dir}/default/wamr.tar" \
    "${wamr_dir}/core" /tmp/wamr/core \
    "${wamr_dir}/LICENSE" /tmp/wamr/LICENSE \
    programs/zig/zig1.c /tmp/wamr/zig1.c \
    programs/zig/wamr-platform.c /tmp/wamr/wamr-platform.c \
    programs/zig/platform_internal.h /tmp/wamr/platform_internal.h
fi
if has_image ghostty-build; then
node scripts/build-source-tar.mjs "${static_dir}/default/ghostty.tar" \
  "${ghostty_dir}/src" /usr/src/ghostty/src \
  "${ghostty_dir}/include/ghostty" /usr/include/ghostty \
  "${ghostty_dir}/include/ghostty.h" /usr/include/ghostty.h \
  "${ghostty_dir}/LICENSE" /usr/share/licenses/ghostty/LICENSE \
  "${project_dir}/programs/ghostty/generated" /usr/src/ghostty/generated \
  "${ghostty_dir}/pkg/wuffs/src" /usr/src/ghostty/pkg/wuffs/src \
  "${vendor_dir}/wuffs/release/c/wuffs-v0.4.c" /usr/src/wuffs/wuffs-v0.4.c \
  "${vendor_dir}/wuffs/LICENSE-APACHE" /usr/share/licenses/wuffs/LICENSE-APACHE \
  "${vendor_dir}/wuffs/LICENSE-MIT" /usr/share/licenses/wuffs/LICENSE-MIT \
  "${vendor_dir}/translate_c/lib" /usr/src/translate_c/lib \
  "${vendor_dir}/translate_c/LICENSE" /usr/share/licenses/translate-c/LICENSE
node scripts/build-source-tar.mjs "${static_dir}/default/uucode.tar" \
  "${uucode_dir}/src" /usr/src/uucode/src \
  "${uucode_dir}/ucd" /usr/src/uucode/ucd \
  "${uucode_dir}/LICENSE.md" /usr/share/licenses/uucode/LICENSE.md \
  "${uucode_dir}/licenses/LICENSE_unicode" /usr/share/licenses/uucode/LICENSE_unicode
fi

if [[ -d "${project_dir}/dist/static" ]]; then
  mv -- "${project_dir}/dist/static" "${staging}/previous"
fi
if ! mv -- "${static_dir}" "${project_dir}/dist/static"; then
  if [[ -d "${staging}/previous" ]]; then
    mv -- "${staging}/previous" "${project_dir}/dist/static"
  fi
  exit 1
fi
node scripts/update-recipe-pins.mjs --sources
