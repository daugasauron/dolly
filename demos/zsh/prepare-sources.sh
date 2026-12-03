# Sourced by scripts/prepare-image-sources.sh.
if has_image zsh; then
  # The release with zsh-dolly.patch; Dollyfile-zsh configures and builds it.
  mkdir "${staging}/zsh"
  tar -xJf "$(bash scripts/fetch-pinned-archive.sh zsh)" --strip-components=1 -C "${staging}/zsh"
  patch --silent --fuzz=0 --no-backup-if-mismatch -d "${staging}/zsh" -p1 < demos/zsh/zsh-dolly.patch
  node scripts/build-source-tar.mjs "${static_dir}/zsh/zsh.tar.gz" "${staging}/zsh" /tmp/zsh
fi
