# Sourced by scripts/prepare-image-sources.sh. furor's source; Box3D's is the box3d package's (demos/slopyard).
if has_image babel-build; then
  files=(); for name in Makefile emmintrin.h patience.h device.h view.h marks.h world.wgsl furor.c machines.h desk.h cable.c cable.h flight.c amber.c cells.h walls.h room.h flesh.h struck.c struck.h speaker.c speaker.h tools.h noises.h belongings.h choice.h fall.h frame.h office.wgsl surface.wgsl light.wgsl room.wgsl haze.wgsl end.wgsl; do files+=("demos/babel/${name}" "/tmp/babel/${name}"); done
  node scripts/build-source-tar.mjs "${static_dir}/babel/source.tar" "${files[@]}"
fi
