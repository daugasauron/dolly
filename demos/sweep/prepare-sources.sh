# Sourced by scripts/prepare-image-sources.sh. sweep's sources, with cher's and tina's it is built on, and the files it searches.
if has_image sweep-build; then
  files=()
  for name in sweep.mojo town.mojo acts.mojo pi-extension.js city.mojo stage.mojo space.mojo tree.c tree.h; do files+=("demos/sweep/${name}" "/tmp/sweep/${name}"); done
  for name in held.mojo pace.mojo text.c text.h; do files+=("demos/cher/${name}" "/tmp/sweep/${name}"); done
  files+=(demos/shakira/plain.c /tmp/sweep/plain.c demos/tina/tina /tmp/sweep/tina/tina)
  node scripts/build-source-tar.mjs "${static_dir}/sweep/source.tar" "${files[@]}"
fi
if has_image agents-repo; then
  mkdir -p "${static_dir}/sweep"
  git archive --format=tar --prefix=usr/src/dolly/ edf8418461f71e88d8ab90ee2785e11343e07170 -- . ':!tasks' ':!demos/home-planner' \
    ':!*.jpg' ':!*.png' ':!*.gz' ':!*.pdf' | gzip -n9 > "${static_dir}/sweep/repo.tar.gz"
  copy_static demos/sweep/agents.acts sweep/agents.acts
fi
if has_image sweep-tree; then
  # demos/llvm's staging makes this checkout. GNU tar's archive, the same for the same files, kept once made.
  tree_archive=build/sweep/tree-6k.tar.gz
  if [[ ! -e "${tree_archive}" ]]; then
    mkdir -p build/sweep
    (cd .cache/llvm-project && find llvm clang lld -type f -size -6145c -print0 | LC_ALL=C sort -z |
      tar --no-recursion --format=ustar --mtime=@0 --owner=0 --group=0 --numeric-owner --mode=u=rw,go=r \
        --transform='s,^,usr/src/llvm-project/,' --null -cf - -T - | gzip -n9) > "${tree_archive}.part"
    mv "${tree_archive}.part" "${tree_archive}"
  fi
  copy_static "${tree_archive}" sweep/tree.tar.gz
fi
if has_image compile-git; then copy_static demos/sweep/seen-cc sweep/seen-cc; fi
if has_image agent-beside; then copy_static demos/sweep/pi-extension.js sweep/pi-extension.js; fi
