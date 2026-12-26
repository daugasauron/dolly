# Sourced by scripts/prepare-image-sources.sh.
# shaders/ is Godot's translation of every shader the game uses (README.md): the game finds it in its project.
# The models apart from the game: a change of the game bakes nothing again.
pack_sleepers() {
  mkdir -p "${project_dir}/build/generated"
  tar --sort=name --mtime=@0 --owner=0 --group=0 --numeric-owner --mode=u=rwX,go=rX -C "${project_dir}/demos/sleepers" \
    --exclude=.godot --exclude='*.blend' --transform='s,^shaders,game/.godot/shader_cache,' --exclude=__pycache__ -cf "${project_dir}/build/generated/sleepers-$1.tar" "${@:2}"
  copy_static "build/generated/sleepers-$1.tar" "sleepers/$1.tar"
}
if has_image sleepers-models; then pack_sleepers models models sounds; fi
if has_image sleepers; then pack_sleepers sleepers game shaders; fi
