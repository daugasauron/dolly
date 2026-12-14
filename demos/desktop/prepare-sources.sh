# Sourced by scripts/prepare-image-sources.sh.
# The release the desktop is built for (page/version.mjs): Ladybird's home page is its demos page.
if has_image desktop; then
  sed -n 's/^export const DOLLY_VERSION = "\(.*\)";$/\1/p' page/version.mjs > "${staging}/release"
  copy_static "${staging}/release" desktop/release
fi
# Release archives as published; the xz and tar packages read them in Dolly.
if has_image libxft; then
  copy_static "$(bash scripts/fetch-pinned-archive.sh libxft)" desktop/libXft-2.3.9.tar.xz
fi
if has_image icewm; then
  copy_static "$(bash scripts/fetch-pinned-archive.sh icewm)" desktop/icewm-4.1.0.tar.gz
  copy_static demos/desktop/icewm-dolly.patch desktop/icewm-dolly.patch
fi
if has_image dmenu; then
  copy_static "$(bash scripts/fetch-pinned-archive.sh dmenu)" desktop/dmenu-5.3.tar.gz
fi
if has_image cimgui; then
  copy_static "$(bash scripts/fetch-pinned-archive.sh cimgui)" desktop/cimgui-1.92.9b.tar.gz
fi
if has_image amy-gui; then
  for source in amy-gui.zig amy-gui.h amy-gui-io.c build.zig; do
    copy_static "demos/desktop/amy-gui/${source}" "desktop/amy-gui/${source}"
  done
  # The category view's icons: PNGs stb_image reads (the core stages it for Ghostty too), SVGs nanosvg draws.
  copy_static "$(bash scripts/fetch-stb.sh stb_image.h)" default/stb_image.h
  (source config/source-pins.sh
  for header in nanosvg nanosvgrast; do
    url="DOLLY_${header^^}_URL" sha="DOLLY_${header^^}_SHA256"
    copy_static "$(bash scripts/fetch-verified-file.sh "${!url}" "${!sha}" ".cache/nanosvg-${DOLLY_NANOSVG_COMMIT}/${header}.h")" "desktop/amy-gui/${header}.h"
  done)
fi
if has_image system-monitor; then
  for source in system-monitor.zig system-monitor.h system-monitor-io.c build.zig; do
    copy_static "demos/desktop/system-monitor/${source}" "desktop/system-monitor/${source}"
  done
fi
if has_image desktop-wallpaper; then
  copy_static demos/desktop/wallpaper.c desktop/wallpaper.c
fi
if has_image fullscreen-bar; then
  copy_static demos/desktop/fullscreen-bar.c desktop/fullscreen-bar.c
fi
if has_image amy-categories; then
  # Each tile's icon for amy-gui's category view, the package's name and the file's extension, its
  # licence in upstreams.json. The project's own: a file of a pinned archive (the name, the archive's
  # pin, the path in it) ...
  mkdir -p "${staging}/icons"
  while read -r name pin path; do
    tar -xf "$(bash scripts/fetch-pinned-archive.sh "${pin}")" -O --wildcards "${path}" > "${staging}/icons/${name}.${path##*.}"
    copy_static "${staging}/icons/${name}.${path##*.}" "desktop/icons/${name}.${path##*.}"
  done <<'ICONS'
ladybird ladybird */UI/Icons/ladybird.png
netsurf netsurf */netsurf/frontends/gtk/res/netsurf.xpm
mousepad mousepad */icons/128x128/org.xfce.mousepad.png
nvim neovim */runtime/nvim.png
emacs-gtk emacs */etc/images/icons/hicolor/128x128/apps/emacs.png
geany geany */icons/scalable/geany.svg
galculator galculator */pixmaps/galculator.png
go go go/misc/chrome/gophertool/gopher.png
classicube-game classicube */misc/CCicon.png
seven-kingdoms seven_kingdoms */doc/assets/7kicongray.png
mtpaint mtpaint */doc/mtpaint.png
gpicview gpicview */gpicview.png
evince evince */data/icons/scalable/apps/org.gnome.Evince.svg
pcmanfm adwaita_icon_theme_legacy */AdwaitaLegacy/48x48/legacy/system-file-manager.png
godot-editor godot */misc/logo/icon.png
ICONS
  # ... or a file of its repository at a commit (source-pins.sh). OCaml's logo keeps its colours in
  # a style sheet, which nanosvg does not read: each shape gets its class's rule as its style.
  (source config/source-pins.sh
  for name in python tmux zig-llvm rust mojo ocaml truck-town dodge-the-creeps lean; do
    key="DOLLY_ICON_${name//-/_}"; key="${key^^}"; url="${key}_URL" sha="${key}_SHA256"
    file="$(bash scripts/fetch-verified-file.sh "${!url}" "${!sha}" ".cache/icon-${!sha}")"
    if [[ "${name}" == ocaml ]]; then
      node -e 'const fs = require("fs"), svg = fs.readFileSync(process.argv[1], "utf8"), rules = {};
        for (const [, name, rule] of svg.matchAll(/\.(st\d+)\{([^}]*)\}/g)) rules[name] = rule;
        fs.writeFileSync(process.argv[2], svg.replace(/class="(st\d+)"/g, (_, name) => `style="${rules[name]}"`));' \
        "${file}" "${staging}/icons/ocaml.svg"
      file="${staging}/icons/ocaml.svg"
    fi
    copy_static "${file}" "desktop/icons/${name}.${!url##*.}"
  done)
  # Dolly's own Godot games'.
  copy_static demos/godot/lantern-drift/icon.svg desktop/icons/lantern-drift.svg
  copy_static demos/godot/voxel-flyover/icon.svg desktop/icons/voxel-flyover.svg
  copy_static demos/godot/airtime/icon.svg desktop/icons/airtime-godot.svg
  # The ArtCraft apps', from their pinned archives (demos/NAME/config/sources.json).
  for name in photocraft gridcraft wordcraft deckcraft; do
    read -r url sha < <(python3 -I -c 'import json, sys; pin = json.load(open(f"demos/{sys.argv[1]}/config/sources.json"))[sys.argv[1]]; print(pin["url"], pin["sha256"])' "${name}")
    tar -xzOf "$(bash scripts/fetch-verified-file.sh "${url}" "${sha}" ".cache/rust-sources/${sha}")" --wildcards \
      "*/assets/app-icon/hicolor/128x128/apps/ai.storyteller.${name}.png" > "${staging}/icons/${name}.png"
    copy_static "${staging}/icons/${name}.png" "desktop/icons/${name}.png"
  done
  # Blender's, from the release's source archive, which demos/blender/prepare-build-sources.sh unpacks.
  (source demos/blender/source-pins.sh
  tar -xJOf "$(bash scripts/fetch-verified-file.sh "${DOLLY_BLENDER_URL}" "${DOLLY_BLENDER_SHA256}" \
    ".cache/blender/downloads/blender-${DOLLY_BLENDER_VERSION}.tar.xz")" "blender-${DOLLY_BLENDER_VERSION}/release/freedesktop/icons/scalable/apps/blender.svg" \
    > "${staging}/icons/blender.svg")
  copy_static "${staging}/icons/blender.svg" desktop/icons/blender.svg
  # Xonotic's, from the release's source archive, which demos/xonotic/prepare-xonotic.sh unpacks.
  (source config/source-pins.sh
  unzip -p "$(bash scripts/fetch-verified-file.sh "${DOLLY_XONOTIC_SOURCE_URL}" "${DOLLY_XONOTIC_SOURCE_SHA256}" \
    ".cache/xonotic/xonotic-${DOLLY_XONOTIC_VERSION}-source.zip")" Xonotic/misc/logos/icons_png/xonotic_128.png \
    > "${staging}/icons/xonotic-game.png")
  copy_static "${staging}/icons/xonotic-game.png" desktop/icons/xonotic-game.png
  # 0 A.D.'s, from the release's source archive, which demos/zero-ad/prepare-build-sources.sh unpacks.
  (source config/source-pins.sh
  tar -xOf "$(bash scripts/fetch-verified-file.sh "${DOLLY_0AD_SOURCE_URL}" "${DOLLY_0AD_SOURCE_SHA256}" \
    ".cache/0ad/0ad-${DOLLY_0AD_VERSION}-unix-build.tar.xz")" "0ad-${DOLLY_0AD_VERSION}/build/resources/0ad.png" \
    > "${staging}/icons/zero-ad-game.png")
  copy_static "${staging}/icons/zero-ad-game.png" desktop/icons/zero-ad-game.png
  # Donna's, from its pinned commit as its own sources are (demos/donna/prepare-sources.sh).
  copy_static "$("${project_dir}/scripts/fetch-pinned-checkout.sh" donna)/dolly/donna.svg" desktop/icons/donna.svg
  copy_static demos/desktop/system-monitor/system-monitor.svg desktop/icons/system-monitor.svg
  # Pi's logo drawn from its grid, and Codex's prompt mark: their sources ship no image.
  node demos/desktop/drawn-icons.mjs "${staging}/icons"
  copy_static "${staging}/icons/pi.png" desktop/icons/pi.png
  copy_static "${staging}/icons/codex.png" desktop/icons/codex.png
fi
