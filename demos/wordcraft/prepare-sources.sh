# Sourced by scripts/prepare-image-sources.sh.
if has_image wordcraft; then
  python3 demos/wordcraft/prepare-wordcraft-sources.py
  for part in build/wordcraft-source-parts/*.part; do
    copy_static "${part}" "wordcraft/$(basename "${part}")"
  done
  copy_static demos/wordcraft/link-response.c wordcraft/link-response.c
fi
