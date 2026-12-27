# Sourced by scripts/prepare-image-sources.sh. The window managers' sources, for cher-build.
if has_image cher-build; then
  files=()
  for name in bindings.mojo desk.mojo tiles.mojo shell.mojo screen.mojo held.mojo pace.mojo titles.mojo cher.mojo phone-shell.mojo solo.mojo \
    nest.mojo nest.c text.c text.h launcher.c bar.c drain-input.c keys; do
    files+=("demos/cher/${name}" "/tmp/cher/${name}")
  done
  for name in __init__ compose compositor draws; do files+=("demos/aretha/aretha/${name}.mojo" "/tmp/cher/aretha/aretha/${name}.mojo"); done
  for name in __init__ clip device errors files leases pixels processes shown triangles windows; do files+=("demos/tina/tina/${name}.mojo" "/tmp/cher/tina/tina/${name}.mojo"); done
  for name in __init__ draw text window; do files+=("demos/whitney/whitney/${name}.mojo" "/tmp/cher/whitney/whitney/${name}.mojo"); done
  node scripts/build-source-tar.mjs "${static_dir}/cher/source.tar" "${files[@]}"
fi
# The bar with tabs and cherctl, for cher-apps.
if has_image cher-apps; then
  files=()
  for name in cherctl.c cherctl.h cherctl-main.c tabs.c ui.c ui.h icon.h; do files+=("demos/cher/${name}" "/tmp/cher-apps/${name}"); done
  node scripts/build-source-tar.mjs "${static_dir}/cher-apps/source.tar" "${files[@]}"
fi
