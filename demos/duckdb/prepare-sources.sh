# Sourced by scripts/prepare-image-sources.sh.
# What DuckDB's CMake build reads of its release (the tree without its tests, benchmarks and data),
# and its licence and those of the libraries it vendors, for the package.
if has_image duckdb; then
  duckdb_dir="$(bash scripts/fetch-pinned-source.sh duckdb)"
  duckdb_parts=("${duckdb_dir}/LICENSE" /usr/share/licenses/duckdb/LICENSE)
  for part in CMakeLists.txt DuckDBConfig.cmake.in DuckDBConfigVersion.cmake.in src extension third_party tools scripts .github/config; do
    duckdb_parts+=("${duckdb_dir}/${part}" "/tmp/duckdb/${part}")
  done
  for licence in "${duckdb_dir}"/third_party/*/LICENSE "${duckdb_dir}"/tools/shell/linenoise/LICENSE; do
    duckdb_parts+=("${licence}" "/usr/share/licenses/duckdb/${licence#"${duckdb_dir}/"}")
  done
  node scripts/build-source-tar.mjs "${static_dir}/duckdb/duckdb.tar.gz" "${duckdb_parts[@]}"
fi
