# Sourced by scripts/prepare-image-sources.sh.
if has_image cyndi; then
  for source in cyndi.zig cyndi.h cyndi-io.c cyndi-console.c build.zig kernel.py record.py pi-skill.md; do
    copy_static "demos/cyndi/${source}" "cyndi/${source}"
  done
fi
# Its icon, which is also its tile's in amy-gui's category view (amy-categories).
if has_image cyndi || has_image amy-categories; then
  copy_static demos/cyndi/cyndi.svg cyndi/cyndi.svg
fi
