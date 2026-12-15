# Sourced by scripts/prepare-image-sources.sh. The window managers' sources, for cher-build.
if has_image cher-build; then
  files=()
  for name in desk.mojo shell.mojo screen.mojo held.mojo pace.mojo wm.mojo phone-shell.mojo solo.mojo text.c text.h win.h launcher.c; do
    files+=("demos/cher/${name}" "/tmp/cher/${name}")
  done
  for name in __init__ compositor cpu draws gpu pixels triangles; do files+=("demos/aretha/aretha/${name}.mojo" "/tmp/cher/aretha/aretha/${name}.mojo"); done
  for name in __init__ clip errors files leases processes windows; do files+=("demos/tina/tina/${name}.mojo" "/tmp/cher/tina/tina/${name}.mojo"); done
  node scripts/build-source-tar.mjs "${static_dir}/cher/source.tar" "${files[@]}"
fi
