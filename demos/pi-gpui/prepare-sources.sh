# Sourced by scripts/prepare-image-sources.sh.
if has_image pi-gpui; then
  python3 demos/pi-gpui/prepare-pi-gpui-sources.py
  for part in build/pi-gpui/parts/*.part; do
    copy_static "${part}" "pi-gpui/$(basename "${part}")"
  done
  copy_static demos/pi-gpui/theme.json pi-gpui/theme.json
  copy_static demos/pi-gpui/settings.json pi-gpui/settings.json
fi
