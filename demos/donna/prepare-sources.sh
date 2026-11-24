# Sourced by scripts/prepare-image-sources.sh.
# Donna's checkout writes the archive (README.md): the same bytes for the same checkout and contracts.
if has_image donna; then
  mkdir -p build
  PATH="${HOME}/.cargo/bin:${PATH}" python3 "${DONNA_CHECKOUT:-${HOME}/dev/donna}/dolly/build.py" source \
    --dolly "${project_dir}" --work "${project_dir}/build/donna-work" --out build/donna.tar.gz >&2
  copy_static build/donna.tar.gz donna/donna.tar.gz
fi
