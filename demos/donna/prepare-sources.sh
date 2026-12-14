# Sourced by scripts/prepare-image-sources.sh.
# The pinned commit of Donna writes the archive (README.md): the same bytes for the same commit and contracts.
if has_image donna; then
  mkdir -p build
  donna_dir="$("${project_dir}/scripts/fetch-pinned-checkout.sh" donna)"
  PATH="${HOME}/.cargo/bin:${PATH}" python3 "${donna_dir}/dolly/build.py" source \
    --dolly "${project_dir}" --work "${project_dir}/build/donna-work" --out build/donna.tar.gz >&2
  copy_static build/donna.tar.gz donna/donna.tar.gz
fi
