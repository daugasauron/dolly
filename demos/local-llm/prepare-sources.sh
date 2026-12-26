# Sourced by scripts/prepare-image-sources.sh.
# Stage the weights of each selected model package.
node demos/local-llm/prepare-local-llm-weights.mjs "${static_dir}/llm" $(node scripts/list-images.mjs | cut -f1)
if has_image llama-cpp; then
  bash demos/local-llm/prepare-local-llm.sh "${static_dir}/llama/source.tar"
fi
if has_image llama; then
  node scripts/build-source-tar.mjs "${static_dir}/llama/engine.tar" demos/local-llm/main.cpp /tmp/dolly-llama/main.cpp
fi
if has_image pi-llm; then
  mkdir -p "${static_dir}/llama"
  (source demos/local-llm/source-pins.sh; echo "${DOLLY_LLAMACPP_VERSION}") > "${static_dir}/llama/llama.cpp-version"
  node scripts/build-source-tar.mjs "${static_dir}/llama/provider.tar" \
    demos/local-llm/client.mjs /usr/lib/dolly-llm/client.mjs \
    demos/local-llm/model.mjs /usr/lib/dolly-llm/model.mjs \
    demos/local-llm/SYSTEM.md /usr/lib/dolly-llm/SYSTEM.md \
    "${static_dir}/llama/llama.cpp-version" /usr/lib/dolly-llm/llama.cpp-version \
    demos/local-llm/choices.json /usr/lib/dolly-llm/choices.json \
    demos/local-llm/skills /usr/lib/dolly-llm/skills \
    demos/local-llm/gpu-room.c /tmp/gpu-room.c \
    demos/local-llm/models /usr/share/dolly/llm \
    demos/local-llm/licenses /usr/lib/dolly-llm/licenses \
    demos/local-llm/local-model-provider.js /home/dolly/.pi/agent/extensions/local-model-provider.js
fi
