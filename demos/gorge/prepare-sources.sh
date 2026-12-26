# Sourced by scripts/prepare-image-sources.sh.
if has_image gorge-build || has_image gorge; then
  python3 demos/gorge/prepare-gorge-sources.py
  copy_static build/gorge-sources.tar.gz gorge/sources.tar.gz
fi
