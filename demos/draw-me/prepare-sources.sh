# Sourced by scripts/prepare-image-sources.sh. Draw me's programs, the words it is asked with, and its smallest model.
if has_image draw-me-model; then copy_static demos/draw-me/writer.cpp draw-me/writer.cpp; fi
if has_image draw-me-build; then
  for file in main.cpp pictures.hpp things.cpp things.wgsl things.h processors.hpp processors.sed ask.txt looks.txt; do copy_static "demos/draw-me/${file}" "draw-me/${file}"; done
fi
if has_image draw-me; then copy_static demos/draw-me/recorded draw-me/recorded; fi
if has_image qwen3.5-800m; then
  source demos/draw-me/source-pins.sh
  weights="${root_dir:-${PWD}}/.cache/Qwen3.5-0.8B-${DOLLY_QWEN_SMALL_SHA256}.gguf"
  bash scripts/fetch-verified-file.sh "${DOLLY_QWEN_SMALL_URL}" "${DOLLY_QWEN_SMALL_SHA256}" "${weights}"
  mkdir -p "${static_dir}/thought"
  # The cached file itself where one filesystem holds both: a model is on disk once.
  ln -f "$(realpath "${weights}")" "${static_dir}/thought/qwen3.5-800m.gguf" 2>/dev/null || cp -f "${weights}" "${static_dir}/thought/qwen3.5-800m.gguf"
  cp -f demos/local-llm/licenses/Qwen-LICENSE "${static_dir}/thought/Qwen-LICENSE"
fi
