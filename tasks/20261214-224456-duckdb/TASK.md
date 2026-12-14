# DuckDB as a package: SQL straight over CSV, JSON, Parquet and SQLite files

- STATUS: OPEN
- PRIORITY: 450
- TAGS: packages,building-block,0.1.11

The owner, 14 December: building blocks like ffmpeg are "exactly what I'm talking about. This is the
product." DuckDB is to data what ffmpeg is to media: one tool an agent already knows (SQL) that reads
CSV, JSON, Parquet, Excel and SQLite files in place, joins and aggregates them fast.

Done when: `duckdb` (CLI) runs in Dolly from amy, with the Python module if cheap; a browser test
queries a CSV, a Parquet and a JSON file and joins them, 10 of 10 alone per browser; size and speed
against native on this machine recorded here. Upstream builds for Wasm (duckdb-wasm, wasm32): note
what wasm64 and threads needed.
