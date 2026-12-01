# Sourced by scripts/prepare-image-sources.sh.
if has_image libc-test; then
  libc_test_dir="$(bash scripts/fetch-pinned-checkout.sh libc-test)"
  node scripts/build-source-tar.mjs "${static_dir}/libc-test/libc-test.tar.gz" \
    "${libc_test_dir}/Makefile" /usr/src/libc-test/Makefile \
    "${libc_test_dir}/config.mak.def" /usr/src/libc-test/config.mak.def \
    "${libc_test_dir}/src" /usr/src/libc-test/src \
    "${libc_test_dir}/COPYRIGHT" /usr/share/licenses/libc-test/COPYRIGHT
fi
