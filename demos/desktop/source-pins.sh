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
