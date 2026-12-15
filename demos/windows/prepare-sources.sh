# Sourced by scripts/prepare-image-sources.sh. The window managers' sources, for windows-build.
if has_image windows-build; then
  files=()
  for name in desk.mojo shell.mojo screen.mojo held.mojo wm.mojo phone-shell.mojo solo.mojo text.c text.h win.h launcher.c; do
    files+=("demos/windows/${name}" "/tmp/windows/${name}")
  done
  for name in __init__ compositor cpu draws gpu pixels; do files+=("demos/aretha/aretha/${name}.mojo" "/tmp/windows/aretha/aretha/${name}.mojo"); done
  for name in __init__ clip errors files leases processes windows; do files+=("demos/tina/tina/${name}.mojo" "/tmp/windows/tina/tina/${name}.mojo"); done
  node scripts/build-source-tar.mjs "${static_dir}/windows/source.tar" "${files[@]}"
fi
