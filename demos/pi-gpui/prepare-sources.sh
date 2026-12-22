# Sourced by scripts/prepare-image-sources.sh.
if has_image pi-gpui-crates; then
  python3 demos/pi-gpui/prepare-pi-gpui-sources.py
  for part in build/pi-gpui/crates/*.part; do
    copy_static "${part}" "pi-gpui/$(basename "${part}")"
  done
fi
if has_image pi-gpui; then
  copy_static build/pi-gpui/app/app.tar.gz pi-gpui/app.tar.gz
  copy_static demos/pi-gpui/theme.json pi-gpui/theme.json
  copy_static demos/pi-gpui/settings.json pi-gpui/settings.json
fi
