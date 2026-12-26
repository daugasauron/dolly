# Sourced by scripts/prepare-image-sources.sh. The headers jumping-jack, snow-globe and draw-me draw with.
if has_image jumping-jack-build || has_image snow-globe-build || has_image draw-me-build; then copy_static demos/bench/bench.hpp bench/bench.hpp; fi
if has_image draw-me-build; then copy_static demos/bench/compute.hpp bench/compute.hpp; fi
