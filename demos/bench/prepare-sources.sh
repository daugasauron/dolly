# Sourced by scripts/prepare-image-sources.sh. The header forest and jumping-jack draw with.
if has_image forest-build || has_image jumping-jack-build || has_image snow-globe-build; then copy_static demos/bench/bench.hpp bench/bench.hpp; fi
