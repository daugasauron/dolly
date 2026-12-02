# Sourced by scripts/prepare-image-sources.sh.
# Stages an LLVM tree to OUTPUT, with any further INPUT ARCHIVE-PATH pairs:
# everything CMake configures and the libraries compile; no tests, docs,
# examples or benchmarks. LLD always adds docs; mlgo-utils links three scripts
# to their real copies under mlgo/.
stage_llvm() {
  local llvm_dir="$1" output="$2" path
  shift 2
  llvm_inputs=("$@")
  stage_tree() {
    local tree="$1" entry
    shift
    for entry in "${llvm_dir}/${tree}"/*; do
      case " $* " in *" ${entry##*/} "*) continue ;; esac
      llvm_inputs+=("${entry}" "/tmp/llvm-project/${tree}/${entry##*/}")
    done
  }
  stage_tree llvm test unittests docs examples benchmarks utils
  stage_tree llvm/utils mlgo-utils gn
  stage_tree llvm/utils/mlgo-utils combine_training_corpus.py extract_ir.py make_corpus.py
  stage_tree clang test unittests docs www examples
  stage_tree lld test
  stage_tree cmake
  stage_tree third-party benchmark unittest
  # LLD's Mach-O port includes libunwind's <mach-o/compact_unwind_encoding.h> from the tree.
  for path in libc/shared libc/src/__support libc/hdr libc/include libc/LICENSE.TXT libunwind/include; do
    llvm_inputs+=("${llvm_dir}/${path}" "/tmp/llvm-project/${path}")
  done
  node scripts/build-source-tar.mjs "${output}" "${llvm_inputs[@]}"
}
if has_image llvm-tablegen; then
  # The seed compiler's source: the pinned commit plus the LLD patch.
  llvm_dir="${project_dir}/.cache/llvm-project"
  llvm_commit="$(source config/source-pins.sh && echo "${DOLLY_LLVM_COMMIT}")"
  if [[ ! -d "${llvm_dir}/.git" ]]; then
    git init --quiet "${llvm_dir}"
    git -C "${llvm_dir}" remote add origin "$(source config/source-pins.sh && echo "${DOLLY_LLVM_URL}")"
    git -C "${llvm_dir}" sparse-checkout init --cone
    git -C "${llvm_dir}" sparse-checkout set llvm clang lld libc cmake third-party
    git -C "${llvm_dir}" fetch --depth=1 origin "${llvm_commit}"
    git -C "${llvm_dir}" checkout --detach FETCH_HEAD
    patch --batch --forward --fuzz=0 -d "${llvm_dir}" -p1 < demos/llvm/lld-dolly.patch > /dev/null
  fi
  bash scripts/verify-git-source.sh "${llvm_dir}" "${llvm_commit}" "${project_dir}/demos/llvm/lld-dolly.patch"
  stage_llvm "${llvm_dir}" "${static_dir}/llvm/llvm-project.tar.gz"
  copy_static demos/llvm/llvm-host-triple.patch llvm/llvm-host-triple.patch
  copy_static demos/llvm/llvm-dolly-os.patch llvm/llvm-dolly-os.patch
fi
if has_image llvm22-tablegen; then
  llvm22_archive="$(bash scripts/fetch-pinned-archive.sh llvm22)"
  llvm22_dir="build/generated/llvm-project-$(source config/source-pins.sh && echo "${DOLLY_LLVM22_VERSION}").src"
  if [[ ! -d "${llvm22_dir}" ]]; then mkdir -p build/generated && tar -xJf "${llvm22_archive}" -C build/generated; fi
  # Clang 22 always configures its examples directory.
  stage_llvm "${llvm22_dir}" "${static_dir}/llvm22/llvm-project.tar.gz" \
    "${llvm22_dir}/clang/examples" /tmp/llvm-project/clang/examples
  copy_static demos/llvm/llvm-host-triple.patch llvm22/llvm-host-triple.patch
  for project in llvm clang lld; do copy_static "${llvm22_dir}/${project}/LICENSE.TXT" "llvm22/licenses/${project}"; done
fi
if has_image llvm-cc; then
  # The seed's driver and bootstrap, and the contract digests npm run build:runtime generates.
  copy_static programs/compiler.cpp llvm/compiler.cpp
  copy_static programs/bootstrap.c llvm/bootstrap.c
  copy_static programs/compiler-main.c llvm/compiler-main.c
  copy_static programs/commands/toolchain.h llvm/toolchain.h
  copy_static build/generated/dolly-process-abi-digest.h llvm/dolly-process-abi-digest.h
  copy_static build/generated/dolly-kernel-plugin-abi-digest.h llvm/dolly-kernel-plugin-abi-digest.h
fi
if has_image llvm; then
  copy_static "${project_dir}/.cache/llvm-project/llvm/LICENSE.TXT" llvm/licenses/llvm
fi
if has_image llvm-runtimes; then
  # The runtime sources at the Emscripten pin, read from the checkout's objects
  # (its sparse work tree omits compiler-rt), with their __EMSCRIPTEN__ tests
  # renamed as the installed libc++ headers' are (scripts/prepare-image-sources.sh).
  emscripten_checkout="$("${project_dir}/scripts/fetch-pinned-checkout.sh" emscripten)"
  mkdir "${staging}/llvm-runtimes"
  git -C "${emscripten_checkout}" archive HEAD \
    system/lib/libcxx/src system/lib/libcxxabi system/lib/libunwind system/lib/llvm-libc \
    system/lib/compiler-rt system/lib/libc/emscripten_internal.h |
    tar -x -C "${staging}/llvm-runtimes"
  # The sanitizers are not built.
  rm -r "${staging}"/llvm-runtimes/system/lib/compiler-rt/{include/sanitizer,lib/{asan,interception,lsan,sanitizer_common,ubsan,ubsan_minimal}}
  # The sysroot's Emscripten headers, which the runtimes' threading and
  # internal calls are declared in, where Emscripten's own build reads them.
  mkdir -p "${staging}/llvm-runtimes/cache/sysroot/include"
  cp -r -- "${project_dir}/.cache/emscripten/sysroot/include/emscripten" "${staging}/llvm-runtimes/cache/sysroot/include/"
  grep -rlZw __EMSCRIPTEN__ "${staging}/llvm-runtimes" | xargs -0 sed -i 's/\b__EMSCRIPTEN__\b/__dolly__/g'
  node scripts/build-source-tar.mjs "${static_dir}/llvm/runtimes.tar" "${staging}/llvm-runtimes" /tmp/llvm-runtimes \
    "${staging}/llvm-runtimes/system/lib/libunwind/LICENSE.TXT" /usr/share/licenses/libunwind/LICENSE \
    "${staging}/llvm-runtimes/system/lib/compiler-rt/LICENSE.TXT" /usr/share/licenses/compiler-rt/LICENSE
fi
