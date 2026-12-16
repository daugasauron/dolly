# Sourced by scripts/prepare-image-sources.sh. The window managers' sources, for cher-build.
if has_image cher-build; then
  files=()
  for name in bindings.mojo desk.mojo shell.mojo screen.mojo held.mojo pace.mojo titles.mojo wm.mojo phone-shell.mojo solo.mojo \
    nest.mojo nest.c text.c text.h launcher.c bar.c wm.keys; do
    files+=("demos/cher/${name}" "/tmp/cher/${name}")
  done
  files+=(demos/tina/tina.h /tmp/cher/tina/tina.h)
  for name in __init__ compositor cpu draws gpu pixels triangles; do files+=("demos/aretha/aretha/${name}.mojo" "/tmp/cher/aretha/aretha/${name}.mojo"); done
  for name in __init__ clip errors files leases processes windows; do files+=("demos/tina/tina/${name}.mojo" "/tmp/cher/tina/tina/${name}.mojo"); done
  for name in __init__ draw text window; do files+=("demos/whitney/whitney/${name}.mojo" "/tmp/cher/whitney/whitney/${name}.mojo"); done
  node scripts/build-source-tar.mjs "${static_dir}/cher/source.tar" "${files[@]}"
fi
