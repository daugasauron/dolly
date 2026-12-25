# Sourced by scripts/prepare-image-sources.sh. sweep's sources, with cher's and tina's it is built on, and the files it searches.
if has_image sweep-build; then
  files=()
  for name in sweep.mojo town.mojo acts.mojo pi-extension.js city.mojo stage.mojo space.mojo tree.c tree.h; do files+=("demos/sweep/${name}" "/tmp/sweep/${name}"); done
  for name in held.mojo pace.mojo text.c text.h; do files+=("demos/cher/${name}" "/tmp/sweep/${name}"); done
  files+=(demos/tina/tina /tmp/sweep/tina/tina)
  node scripts/build-source-tar.mjs "${static_dir}/sweep/source.tar" "${files[@]}"
fi
if has_image agents-repo; then
  mkdir -p "${static_dir}/sweep"
  git archive --format=tar --prefix=usr/src/dolly/ edf8418461f71e88d8ab90ee2785e11343e07170 -- . ':!tasks' ':!demos/home-planner' \
    ':!*.jpg' ':!*.png' ':!*.gz' ':!*.pdf' | gzip -n9 > "${static_dir}/sweep/repo.tar.gz"
  copy_static demos/sweep/agents.acts sweep/agents.acts
fi
