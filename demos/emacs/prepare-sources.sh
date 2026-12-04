# Sourced by scripts/prepare-image-sources.sh.
if has_image emacs; then
  # The release with emacs-dolly.patch, less its bytecode, which Dollyfile-emacs compiles
  # from the Lisp sources once it has configured and built Emacs.
  mkdir "${staging}/emacs"
  tar -xzf "$(bash scripts/fetch-pinned-archive.sh emacs)" --strip-components=1 -C "${staging}/emacs"
  patch --silent --fuzz=0 --no-backup-if-mismatch -d "${staging}/emacs" -p1 < demos/emacs/emacs-dolly.patch
  find "${staging}/emacs/lisp" -name '*.elc' -delete
  node scripts/build-source-tar.mjs "${static_dir}/emacs/emacs.tar.gz" "${staging}/emacs" /tmp/emacs
fi
