#!/usr/bin/env bash
# Cargo from the sources the cargo image builds (prepare-rust-sources.py cargo) against the
# seed's library, its libgit2 and SQLite compiled by their crates' build scripts with Dolly's cc,
# and linked with zlib and libcurl over the HTTP broker built as Dollyfile-zlib and Dollyfile-curl
# build them, from what prepare-image-sources.sh staged for those two.
source "$(dirname -- "${BASH_SOURCE[0]}")/cross.sh"
cd "${project_dir}"
install_seed_library
libraries="${port_dir}/cargo-libraries"
rm -rf "${libraries}" "${port_dir}/cargo-target" && mkdir -p "${libraries}/root"
tar -xf dist/static/default/zlib.tar -C "${libraries}/root"
tar -xf dist/static/default/curl-headers.tar -C "${libraries}/root"
for name in $(sed -n 's/^    NAMES := //p' Dollyfile-zlib); do
  "${native}/bin/cc" -std=c17 -O2 -I "${libraries}/root/usr/src/zlib" -DZ_HAVE_UNISTD_H \
    -c "${libraries}/root/usr/src/zlib/${name}.c" -o "${libraries}/${name}.o"
done
"${native}/bin/ar" rcs "${libraries}/libz.a" "${libraries}"/*.o
"${native}/bin/cc" -I "${libraries}/root/usr/include" -c host/http/libcurl.c -o "${libraries}/libcurl-fetch.o"
"${native}/bin/ar" rcs "${libraries}/libcurl.a" "${libraries}/libcurl-fetch.o"
stage="${project_dir}/build/rust-sources/cargo"
cd "${stage}"/cargo-*/
# libgit2 includes the zlib it links.
CFLAGS="-O1 -I${libraries}/root/usr/include" "${cargo}" rustc -j 8 --offline -p cargo --bin cargo "${target[@]}" \
  --target-dir "${port_dir}/cargo-target" --config "source.vendored-sources.directory=\"${stage}/vendor\"" \
  --config "target.wasm64-emscripten-probe.curl.rustc-link-search=[\"${libraries}\"]" \
  --config "target.wasm64-emscripten-probe.z.rustc-link-search=[\"${libraries}\"]" -- "${linker[@]}"
mkdir -p "${port_dir}/seed/usr/bin"
cp "${port_dir}/cargo-target/wasm64-emscripten-probe/debug/cargo" "${port_dir}/seed/usr/bin/cargo"
rm -rf "${libraries}" "${port_dir}/cargo-target"
