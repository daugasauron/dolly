# Sourced by scripts/prepare-image-sources.sh.
# Release archives as published; the xz, gzip and tar packages read them in Dolly.
if has_image mousepad; then
  copy_static "$(bash scripts/fetch-pinned-archive.sh mousepad)" gtk-apps/mousepad-0.7.0.tar.xz
  copy_static demos/gtk-apps/mousepad-dolly.patch gtk-apps/mousepad-dolly.patch
fi
if has_image galculator; then
  copy_static "$(bash scripts/fetch-pinned-archive.sh galculator)" gtk-apps/galculator-2.1.4.tar.gz
fi
if has_image gpicview; then
  copy_static "$(bash scripts/fetch-pinned-archive.sh gpicview)" gtk-apps/gpicview-0.3.1.tar.gz
fi
