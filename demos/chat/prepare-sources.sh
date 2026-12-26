# Sourced by scripts/prepare-image-sources.sh. The models' descriptions and licences, and the program that fetches one.
if has_image chat; then
  node scripts/build-source-tar.mjs "${static_dir}/chat/models.tar" demos/local-llm/fetch.slop /usr/bin/local-llm-fetch \
    demos/local-llm/models /usr/share/dolly/llm demos/chat/models /usr/share/dolly/llm demos/local-llm/licenses /usr/share/licenses/local-llm
fi
