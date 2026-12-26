# Sourced by scripts/prepare-image-sources.sh.
if has_image mariah-crates-1; then
  python3 demos/mariah/prepare-mariah-sources.py
  for part in build/mariah/crates/*.part; do
    copy_static "${part}" "mariah/$(basename "${part}")"
  done
fi
if has_image mariah; then
  copy_static build/mariah/app/app.tar.gz mariah/app.tar.gz
  copy_static demos/mariah/mariah.svg mariah/mariah.svg
fi
if has_image editor; then
  python3 demos/mariah/prepare-mariah-sources.py
  # A file of 5,000 lines beside its own: GPUI's window.
  tar -xzOf build/mariah/app/app.tar.gz opt/mariah/gpui/gpui-0.2.2/src/window.rs > build/mariah/window.rs
  node scripts/build-source-tar.mjs build/mariah/source.tar demos/mariah/src /workspace/src demos/mariah/README.md /workspace/README.md build/mariah/window.rs /workspace/gpui/window.rs
  copy_static build/mariah/source.tar mariah/source.tar
fi
