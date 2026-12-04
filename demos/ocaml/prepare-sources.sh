# Sourced by scripts/prepare-image-sources.sh.
if has_image ocaml; then
  # The release with ocaml-dolly.patch; Dollyfile-ocaml configures and builds it.
  mkdir "${staging}/ocaml"
  tar -xzf "$(bash scripts/fetch-pinned-archive.sh ocaml)" --strip-components=1 -C "${staging}/ocaml"
  patch --silent --fuzz=0 --no-backup-if-mismatch -d "${staging}/ocaml" -p1 < demos/ocaml/ocaml-dolly.patch
  node scripts/build-source-tar.mjs "${static_dir}/ocaml/ocaml.tar.gz" "${staging}/ocaml" /tmp/ocaml
fi
