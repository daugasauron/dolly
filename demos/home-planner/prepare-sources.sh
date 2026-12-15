# Sourced by scripts/prepare-image-sources.sh.
# The home planner's Godot project and its commands, each file as its recipe takes it.
if has_image home-planner; then
  for file in demos/home-planner/app/* demos/home-planner/bin/* demos/home-planner/pi/*; do
    copy_static "${file}" "home-planner/$(basename "${file}")"
  done
  # IKEA's models, which the package carries (catalog.py): each from IKEA's URL, as pinned.
  node -e 'for (const m of JSON.parse(require("fs").readFileSync(process.argv[1], "utf8")).models)
    for (const f of m.files ?? []) if (f.from) console.log(f.from, f.sha256, f.path.split("/").pop())' \
    demos/home-planner/app/catalog.json | while read -r url sha256 name; do
    copy_static "$(bash scripts/fetch-verified-file.sh "${url}" "${sha256}" ".cache/ikea-${sha256}.glb")" "home-planner/${name}"
  done
fi
