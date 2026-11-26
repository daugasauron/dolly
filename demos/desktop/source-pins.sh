# The desktop demo's upstream source pins, sourced by config/source-pins.sh.

# libXft from X.Org's release archive; IceWM from the archive GitHub makes of
# its release tag (its release tarball is lzip, which no package reads).
DOLLY_LIBXFT_VERSION=2.3.9
DOLLY_LIBXFT_URL='https://www.x.org/releases/individual/lib/libXft-2.3.9.tar.xz'
DOLLY_LIBXFT_SHA256=60a25b78945ed6932635b3bb1899a517d31df7456e69867ffba27f89ff3976f5
DOLLY_ICEWM_VERSION=4.1.0
DOLLY_ICEWM_URL='https://github.com/ice-wm/icewm/archive/refs/tags/4.1.0.tar.gz'
DOLLY_ICEWM_SHA256=3ca0e7c29939e0a3d532dbe6e70a1e3b3bd7ce13fa7194a34ae1fe12a7aded32
# dmenu from suckless.org; cimgui, Dear ImGui's C binding, at the tag of the
# imgui package's version, as GitHub archives it.
DOLLY_DMENU_VERSION=5.3
DOLLY_DMENU_URL='https://dl.suckless.org/tools/dmenu-5.3.tar.gz'
DOLLY_DMENU_SHA256=1a8f53e6fd2d749839ec870c5e27b3e14da5c3eeacbfcb945d159e1d5433795f
DOLLY_CIMGUI_VERSION=1.92.9b
DOLLY_CIMGUI_URL='https://github.com/cimgui/cimgui/archive/refs/tags/1.92.9b.tar.gz'
DOLLY_CIMGUI_SHA256=40dce520cbe0859b25cc92a4406e1117f0f49e106e13119084b9cb767330a88b

# amy-gui's category view: nanosvg draws the icons that are SVG. The icons
# whose projects keep them in their repositories, not in the archives Dolly
# builds from, each a file at a commit (demos/desktop/prepare-sources.sh).
DOLLY_NANOSVG_COMMIT=239e102ec2c691f2902e20ace2ed36ee4a35cfe6
DOLLY_NANOSVG_URL="https://raw.githubusercontent.com/memononen/nanosvg/${DOLLY_NANOSVG_COMMIT}/src/nanosvg.h"
DOLLY_NANOSVG_SHA256=e34fd5d084be106cea972d19ce5d27fd96d17ba89f8d06bdceee058420c8b2b0
DOLLY_NANOSVGRAST_URL="https://raw.githubusercontent.com/memononen/nanosvg/${DOLLY_NANOSVG_COMMIT}/src/nanosvgrast.h"
DOLLY_NANOSVGRAST_SHA256=79a9c5f4db19debf9f3a648a1589e96d92854f245a5cb4f3d823f263785234d8
DOLLY_ICON_PYTHON_URL='https://raw.githubusercontent.com/python/cpython/823f0323ee6ec1402088b73bce1a38473cac36dc/PC/icons/logox128.png'
DOLLY_ICON_PYTHON_SHA256=62d100a9fbf3b03d25d8c0ba8ccfabea48388d1f0bd559b885c3a11f7c6fad1a
DOLLY_ICON_TMUX_URL='https://raw.githubusercontent.com/tmux/tmux/fd663d983c4340d26f64bea7e61c901013f93c3b/logo/tmux-logomark.svg'
DOLLY_ICON_TMUX_SHA256=bdc956f2193c3cf4a49d304b76f43d6c6e69670224a45e0422b3e8066de8e358
DOLLY_ICON_ZIG_LLVM_URL='https://raw.githubusercontent.com/ziglang/logo/4f97e7a9ebce12fa48511c0b6502b6190005bc0e/zig-mark.svg'
DOLLY_ICON_ZIG_LLVM_SHA256=ecc0a34fa5f753e5bb1730f97dea337b6df2722b59aa52696ea90e2ea6e45ed4
DOLLY_ICON_RUST_URL='https://raw.githubusercontent.com/rust-lang/rust/bc9132daa5c0be572ebb81304f6039d947298e67/src/librustdoc/html/static/images/favicon-32x32.png'
DOLLY_ICON_RUST_SHA256=eab170b8849fbedeee8a1489dadb213eb28620345d7b4e58bab34f336b844f94
DOLLY_ICON_MOJO_URL='https://raw.githubusercontent.com/modular/modular/cdf1ad928d192d9f2a154d9c748d53e5409b7cd0/Mojo/utils/jupyter-mojo/kernel/logo-64x64.png'
DOLLY_ICON_MOJO_SHA256=49a9c54da22948331c02141d029c01c70d85c693636f8d3b37de33f6ef1bc97f
DOLLY_ICON_OCAML_URL='https://raw.githubusercontent.com/ocaml/ocaml.org/59c8c4b66c888a47eca9ee5daf7261a7cbbe54d5/asset/logo.svg'
DOLLY_ICON_OCAML_SHA256=e742781b356796b272871bf7ea246dbc97fcd26cf12de41ce0489e1f8c4c402e
# Lean's: its VS Code extension's logo, a white card with the wordmark. lean4's own
# images/lean.png is thin black lines on transparency, noise on a dark tile.
DOLLY_ICON_LEAN_URL='https://raw.githubusercontent.com/leanprover/vscode-lean4/9ac77ca57bf7b7ee5907269142a5bef979aa15bf/vscode-lean4/images/lean_logo.png'
DOLLY_ICON_LEAN_SHA256=4928a4b4514e72964475c74b75eef1ec83b0727b08055834fcb6a619b1236239
# Godot's demo projects ship their icons as WebP, which amy-gui does not draw: the same icons as
# PNG, at the commit before upstream converted them (#885).
DOLLY_ICON_TRUCK_TOWN_URL='https://raw.githubusercontent.com/godotengine/godot-demo-projects/4bbf04129a5923232f92ec5a735e23d9150f6334/3d/truck_town/icon.png'
DOLLY_ICON_TRUCK_TOWN_SHA256=5e31797667e0ba188ccd26300ddc8d02c0ef8c9a3dbcb6357403fd6c0191e20f
DOLLY_ICON_DODGE_THE_CREEPS_URL='https://raw.githubusercontent.com/godotengine/godot-demo-projects/4bbf04129a5923232f92ec5a735e23d9150f6334/2d/dodge_the_creeps/icon.png'
DOLLY_ICON_DODGE_THE_CREEPS_SHA256=c900115c670bbcbd360459bdcb92002c67871f9dc037c2e7e4bb27fe5d376f41
