# Sourced by scripts/prepare-image-sources.sh.
# The home planner's Godot project and its commands, each file as its recipe takes it.
if has_image home-planner; then
  for file in demos/home-planner/app/* demos/home-planner/bin/* demos/home-planner/pi/*; do
    copy_static "${file}" "home-planner/$(basename "${file}")"
  done
fi
