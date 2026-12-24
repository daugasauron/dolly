# Sourced by scripts/prepare-image-sources.sh. The header of the desks' programs.
if has_image bench; then
  copy_static demos/bench/bench.hpp bench/bench.hpp
  copy_static demos/bench/compute.hpp bench/compute.hpp
  copy_static demos/bench/picture.hpp bench/picture.hpp
fi
