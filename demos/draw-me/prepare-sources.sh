# Sourced by scripts/prepare-image-sources.sh. Draw me's programs and the words it is asked with.
if has_image draw-me-model; then copy_static demos/draw-me/writer.cpp draw-me/writer.cpp; fi
if has_image draw-me-build; then
  for file in main.cpp pictures.hpp things.cpp things.wgsl things.h processors.hpp processors.sed ask.txt looks.txt; do copy_static "demos/draw-me/${file}" "draw-me/${file}"; done
fi
if has_image draw-me; then
  copy_static demos/draw-me/recorded draw-me/recorded
  copy_static demos/local-llm/fetch.slop draw-me/fetch.slop
  copy_static demos/local-llm/licenses/Qwen-LICENSE draw-me/Qwen-LICENSE
fi
