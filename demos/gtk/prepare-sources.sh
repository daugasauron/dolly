# Sourced by scripts/prepare-image-sources.sh.
# Release archives as published; the xz and tar packages read them in Dolly.
if has_image pcre2; then
  copy_static "$(bash scripts/fetch-pinned-archive.sh pcre2)" gtk/pcre2-10.49.tar.gz
fi
if has_image glib; then
  copy_static "$(bash scripts/fetch-pinned-archive.sh glib)" gtk/glib-2.90.1.tar.xz
  copy_static demos/gtk/glib-dolly.patch gtk/glib-dolly.patch
fi
if has_image libepoxy; then
  copy_static "$(bash scripts/fetch-pinned-archive.sh libepoxy)" gtk/libepoxy-1.5.10.tar.xz
fi
if has_image gtk-build; then
  while read -r pin archive; do
    copy_static "$(bash scripts/fetch-pinned-archive.sh "${pin}")" "gtk/${archive}"
  done <<'ARCHIVES'
fribidi fribidi-1.0.17.tar.xz
harfbuzz harfbuzz-14.6.0.tar.xz
fontconfig fontconfig-2.18.3.tar.xz
cairo cairo-1.18.6.tar.xz
graphene graphene-1.10.8.tar.xz
gdk_pixbuf gdk-pixbuf-2.44.8.tar.xz
pango pango-1.58.2.tar.xz
gtk gtk-4.24.1.tar.xz
ARCHIVES
  copy_static demos/gtk/fontconfig-dolly.patch gtk/fontconfig-dolly.patch
  copy_static demos/gtk/gtk-dolly.patch gtk/gtk-dolly.patch
  copy_static demos/gtk/gdk-pixbuf-dolly.patch gtk/gdk-pixbuf-dolly.patch
  # GDK 4's dolly backend, which the patch adds to GTK 4's build.
  node scripts/build-source-tar.mjs "${static_dir}/gtk/gtk-4-dolly-backend.tar" \
    demos/gtk/gdk4-dolly /tmp/gtk/gtk-4.24.1/gdk/dolly
fi
if has_image gtk4-check; then
  copy_static demos/gtk/gtk4-check/gtk4-check.c gtk/gtk4-check.c
fi
if has_image gtk3; then
  copy_static "$(bash scripts/fetch-pinned-archive.sh at_spi2_core)" gtk/at-spi2-core-2.62.1.tar.xz
  copy_static "$(bash scripts/fetch-pinned-archive.sh gtk3)" gtk/gtk-3.24.52.tar.xz
  copy_static demos/gtk/gtk3-dolly.patch gtk/gtk3-dolly.patch
  # GDK's dolly backend, which the patch adds to GTK 3's build.
  node scripts/build-source-tar.mjs "${static_dir}/gtk/gtk-3-dolly-backend.tar" \
    demos/gtk/gdk-dolly /tmp/gtk3/gtk-3.24.52/gdk/dolly
fi
if has_image gtksourceview4; then
  copy_static "$(bash scripts/fetch-pinned-archive.sh gtksourceview4)" gtk/gtksourceview-4.8.4.tar.xz
fi
if has_image gtk-runtime; then
  copy_static "$(bash scripts/fetch-pinned-archive.sh hicolor_icon_theme)" gtk/hicolor-icon-theme-0.18.tar.xz
fi
if has_image adwaita-icon-theme-legacy; then
  copy_static "$(bash scripts/fetch-pinned-archive.sh adwaita_icon_theme_legacy)" gtk/adwaita-icon-theme-legacy-46.2.tar.xz
fi
if has_image shared-mime-info; then
  copy_static "$(bash scripts/fetch-pinned-archive.sh shared_mime_info)" gtk/shared-mime-info-2.5.1.tar.gz
fi
if has_image desktop-file-utils; then
  copy_static "$(bash scripts/fetch-pinned-archive.sh desktop_file_utils)" gtk/desktop-file-utils-0.29.tar.xz
fi
if has_image librsvg2.40; then
  copy_static "$(bash scripts/fetch-pinned-archive.sh librsvg_c)" gtk/librsvg-2.40.21.tar.xz
  copy_static "$(bash scripts/fetch-pinned-archive.sh libcroco)" gtk/libcroco-0.6.13.tar.xz
fi
if has_image libhandy; then
  copy_static "$(bash scripts/fetch-pinned-archive.sh libhandy)" gtk/libhandy-1.8.3.tar.xz
fi
if has_image urw-base35-fonts; then
  copy_static "$(bash scripts/fetch-pinned-archive.sh urw_base35_fonts)" gtk/urw-base35-fonts-20200910.tar.gz
fi
