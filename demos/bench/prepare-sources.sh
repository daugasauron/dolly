# Sourced by scripts/prepare-image-sources.sh. The header jumping-jack and snow-globe draw with.
if has_image jumping-jack-build || has_image snow-globe-build; then copy_static demos/bench/bench.hpp bench/bench.hpp; fi
