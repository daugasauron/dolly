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
if has_image pcmanfm; then
  copy_static "$(bash scripts/fetch-pinned-archive.sh menu_cache)" gtk-apps/menu-cache-1.1.1.tar.gz
  copy_static "$(bash scripts/fetch-pinned-archive.sh libfm)" gtk-apps/libfm-1.4.0.tar.gz
  copy_static "$(bash scripts/fetch-pinned-archive.sh pcmanfm)" gtk-apps/pcmanfm-1.4.0.tar.gz
  copy_static demos/gtk-apps/libfm-dolly.patch gtk-apps/libfm-dolly.patch
  copy_static demos/gtk-apps/pcmanfm-dolly.patch gtk-apps/pcmanfm-dolly.patch
  copy_static demos/gtk-apps/menu-cache-dolly.patch gtk-apps/menu-cache-dolly.patch
fi
if has_image emacs-gtk; then
  # Emacs configured for GTK (prepare-emacs-gtk.sh); its Lisp and data are the emacs package's.
  emacs_gtk_dir="$(bash demos/gtk-apps/prepare-emacs-gtk.sh)"
  emacs_gtk_inputs=()
  for path in COPYING config.status configure.ac m4 admin build-aux lib lib-src lwlib src lisp/Makefile leim/Makefile; do
    emacs_gtk_inputs+=("${emacs_gtk_dir}/${path}" "/tmp/emacs/${path}")
  done
  node scripts/build-source-tar.mjs "${static_dir}/gtk-apps/emacs-gtk.tar.gz" "${emacs_gtk_inputs[@]}"
fi
if has_image poppler; then
  copy_static "$(bash scripts/fetch-pinned-archive.sh poppler)" gtk-apps/poppler-26.11.0.tar.xz
fi
if has_image evince; then
  copy_static "$(bash scripts/fetch-pinned-archive.sh evince)" gtk-apps/evince-48.1.tar.xz
  copy_static demos/gtk-apps/evince-dolly.patch gtk-apps/evince-dolly.patch
fi
if has_image mtpaint; then
  copy_static "$(bash scripts/fetch-pinned-archive.sh mtpaint)" gtk-apps/mtpaint-8304376e.tar.gz
fi
if has_image geany; then
  copy_static "$(bash scripts/fetch-pinned-archive.sh geany)" gtk-apps/geany-2.1.0.tar.gz
  copy_static demos/gtk-apps/geany-dolly.patch gtk-apps/geany-dolly.patch
fi
if has_image netsurf; then
  # NetSurf as the Wine demo prepares it, with the GTK front end of the same release beside its Windows one.
  netsurf_core_dir="$(bash demos/wine/prepare-netsurf.sh)"
  node scripts/build-source-tar.mjs "${static_dir}/gtk-apps/netsurf-gtk.tar.gz" \
    "${netsurf_core_dir}" /tmp/netsurf \
    "$(bash demos/gtk-apps/prepare-netsurf-gtk.sh)" /tmp/netsurf/netsurf/frontends/gtk \
    demos/wine/programs/netsurf/curl-dolly.h /tmp/netsurf/curl-dolly.h
fi
