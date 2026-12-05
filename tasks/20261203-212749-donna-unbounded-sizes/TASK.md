# Donna follows the contracts that lost their size limits

- STATUS: OPEN
- PRIORITY: 200
- TAGS: donna,abi,0.1.10

Round 2 (`round/seed-2`) fails `donna`: `cargo` stops with E0425 on `abi::DOLLY_DSO_LIMIT`,
`DOLLY_PACKAGES_MAX_SIZE`, `DOLLY_DOWNLOAD_MAX_SIZE` and `DOLLY_UPLOAD_MAX_SIZE`
(`build/round-seed2-images-1.log` in `work/night-1201`). Commits 3021edb20 and 328cb71a5 removed
them, and `packages@0` and `upload@0` gained a size-high word (`DOLLY_PACKAGES_WORD_SIZE_HIGH` 12,
`DOLLY_UPLOAD_WORD_SIZE_HIGH` 10).

In `~/dev/donna`:

- `src/transfer.rs`: `Chunked` gains `size_high`, and `publish` stores the size's high 32 bits there.
- Drop the checks in `src/transfer.rs` (download write, upload send), `src/packages.rs` (keep
  `size == 0` as EFBIG) and `src/dso.rs` (two).
- Its upload test of a file over the limit becomes one of an unreadable file.

Then bump `DOLLY_DONNA_COMMIT` in `demos/donna/source-pins.sh`. Owner (3 Dec): not a focus now;
the rounds leave `donna` out (`ROUND_EXCLUDE`) until this is done.
