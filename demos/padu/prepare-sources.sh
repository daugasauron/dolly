# Sourced by scripts/prepare-image-sources.sh.
if has_image padu; then
  python3 demos/padu/prepare-padu-sources.py
  for part in build/padu-source-parts/*.part; do
    copy_static "${part}" "padu/$(basename "${part}")"
  done
fi
