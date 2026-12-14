# Sourced by scripts/prepare-image-sources.sh.
if has_image imagemagick; then
  copy_static "$(bash scripts/fetch-pinned-archive.sh imagemagick)" imagemagick/ImageMagick-7.1.2-38.tar.gz
fi
