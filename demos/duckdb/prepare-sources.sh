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
  # The SQLite reader, built in as Parquet is: its repository and its database-connector submodule.
  sqlite_dir="$(bash scripts/fetch-pinned-source.sh duckdb_sqlite)"
  duckdb_parts+=("${sqlite_dir}" /tmp/duckdb-ext/sqlite_scanner
    "$(bash scripts/fetch-pinned-source.sh duckdb_dbconnector)" /tmp/duckdb-ext/sqlite_scanner/database-connector
    "${sqlite_dir}/LICENSE" /usr/share/licenses/duckdb/sqlite_scanner/LICENSE)
  # The Excel reader, and minizip-ng, which the recipe builds for it as its vcpkg port does.
  excel_dir="$(bash scripts/fetch-pinned-source.sh duckdb_excel)"
  minizip_dir="$(bash scripts/fetch-pinned-source.sh minizip_ng)"
  duckdb_parts+=("${excel_dir}/CMakeLists.txt" /tmp/duckdb-ext/excel/CMakeLists.txt
    "${excel_dir}/src" /tmp/duckdb-ext/excel/src
    demos/duckdb/excel-langinfo-era.patch /tmp/duckdb-dolly/excel-langinfo-era.patch
    "${excel_dir}/LICENSE" /usr/share/licenses/duckdb/excel/LICENSE
    "${minizip_dir}" /tmp/minizip-ng
    "${minizip_dir}/LICENSE" /usr/share/licenses/duckdb/minizip-ng/LICENSE)
  node scripts/build-source-tar.mjs "${static_dir}/duckdb/duckdb.tar.gz" "${duckdb_parts[@]}"
fi
