# The duckdb demo's upstream source pins, sourced by config/source-pins.sh.

# DuckDB: GitHub's archive of its release tag, v2.0.1 (commit 8d78114e90a5, which the recipe names).
DOLLY_DUCKDB_VERSION=2.0.1
DOLLY_DUCKDB_URL='https://github.com/duckdb/duckdb/archive/refs/tags/v2.0.1.tar.gz'
DOLLY_DUCKDB_SHA256=1deae9d4917bd069c46c25c6ddbe51a2ef06cc7c12e6a10132af4fa0fb834a14

# DuckDB's SQLite reader (sqlite_scanner) at the commit v2.0.1's .github/config pins, and its
# database-connector submodule, which GitHub's archive of it leaves out.
DOLLY_DUCKDB_SQLITE_COMMIT=ce0987fda4f6393231c6783ee32f72ab873a6d3e
DOLLY_DUCKDB_SQLITE_URL='https://codeload.github.com/duckdb/duckdb-sqlite/tar.gz/ce0987fda4f6393231c6783ee32f72ab873a6d3e'
DOLLY_DUCKDB_SQLITE_SHA256=833acb8115e0e95fa06f6a186f1529f8ac5c9744b4e0ee4453c770cc4307c71c
DOLLY_DUCKDB_DBCONNECTOR_COMMIT=c305670b5729cc6dbda8d395eeb63b4d1487c064
DOLLY_DUCKDB_DBCONNECTOR_URL='https://codeload.github.com/duckdb/database-connector/tar.gz/c305670b5729cc6dbda8d395eeb63b4d1487c064'
DOLLY_DUCKDB_DBCONNECTOR_SHA256=34ec9b87023960e9286ce23351c926a21efff44ae137e5a1409ad2b3c6e365cf
# DuckDB's Excel reader and writer (read_xlsx, COPY ... (FORMAT xlsx)) at the commit v2.0.1's
# .github/config pins.
DOLLY_DUCKDB_EXCEL_COMMIT=81bb84b115b97cc4edec4827714cac80da0127e1
DOLLY_DUCKDB_EXCEL_URL='https://codeload.github.com/duckdb/duckdb-excel/tar.gz/81bb84b115b97cc4edec4827714cac80da0127e1'
DOLLY_DUCKDB_EXCEL_SHA256=a3ded4838fcba53aa15f78bc3dc4d2258284e30d7e6d17d1cab2ece305188759
