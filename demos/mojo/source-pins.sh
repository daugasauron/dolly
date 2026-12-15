# The mojo demo's upstream source pins, sourced by config/source-pins.sh.

# Mojo: tag mojo/v1.2.0 of Modular's repository, the LLVM it pins
# (bazel/public-patches/llvm_source.bzl) and what its compiler takes besides
# LLVM (bazel/common.MODULE.bazel): xxHash, OpenTelemetry C++, {fmt} and Zstandard
# (with which LLVM compresses a precompiled package), each a package.
DOLLY_MODULAR_VERSION=1.2.0
DOLLY_MODULAR_COMMIT=527d069ee11a41ac5320af1f9402db0a66b2b868
DOLLY_MODULAR_URL='https://github.com/modular/modular.git'
DOLLY_MOJO_LLVM_COMMIT=8d4fc8f1d17e64e1826346a0230a87b50ec371e4
DOLLY_MOJO_LLVM_URL='https://github.com/llvm/llvm-project.git'
# Only the trees a recipe stages, of max/ the max package and layout (since 26.7 the
# whole repository is Apache-2.0 with LLVM's exception): neither repository is wanted whole.
DOLLY_MODULAR_SPARSE='Mojo AsyncRT Support Cache Config Init bazel Licenses max/mojo max/kernels/src/layout'
DOLLY_MOJO_LLVM_SPARSE='llvm mlir clang cmake third-party libc'
DOLLY_XXHASH_VERSION=0.8.3
DOLLY_XXHASH_URL='https://github.com/Cyan4973/xxHash/archive/refs/tags/v0.8.3.tar.gz'
DOLLY_XXHASH_SHA256=aae608dfe8213dfd05d909a57718ef82f30722c392344583d3f39050c7f29a80
DOLLY_OPENTELEMETRY_VERSION=1.19.0
DOLLY_OPENTELEMETRY_URL='https://github.com/open-telemetry/opentelemetry-cpp/archive/refs/tags/v1.19.0.tar.gz'
DOLLY_OPENTELEMETRY_SHA256=e0330194b72f2fe4c0ce3ece06b02dc4aa0ab491eb75bf42c6f5e283912e468c
