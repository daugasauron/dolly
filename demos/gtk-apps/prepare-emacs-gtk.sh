#!/usr/bin/env bash
# Patches and configures the pinned GNU Emacs release for GTK 3 on X, as
# demos/emacs/prepare-emacs.sh does for the terminal, with its patch: configure
# runs in the pinned Emscripten container, and Dolly compiles every object.
# Prints the configured tree.
set -euo pipefail
project_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
source "${project_dir}/config/source-pins.sh"
archive="$(bash "${project_dir}/scripts/fetch-pinned-archive.sh" emacs)"
recipe_hash="$({
  printf '%s\n' "emsdk=${DOLLY_EMSDK_IMAGE}"
  cd "${project_dir}" && sha256sum demos/gtk-apps/prepare-emacs-gtk.sh demos/gtk-apps/emacs-gtk-pkg-config \
    demos/emacs/emacs-dolly.patch
} | sha256sum | cut -c1-16)"
output="${project_dir}/build/generated/emacs-gtk-${DOLLY_EMACS_SHA256:0:16}-${recipe_hash}"
if [[ -d "${output}" ]]; then
  printf '%s\n' "${output}"
  exit 0
fi

mkdir -p "${project_dir}/build/generated"
temporary="$(mktemp -d "${project_dir}/build/generated/.emacs-gtk.XXXXXX")"
trap 'rm -rf -- "${temporary}"' EXIT
tree="${temporary}/tree"
mkdir -p "${tree}" "${temporary}/bin"
tar -xzf "${archive}" --strip-components=1 -C "${tree}"
patch --silent --fuzz=0 --no-backup-if-mismatch -d "${tree}" -p1 \
  < "${project_dir}/demos/emacs/emacs-dolly.patch"

# Configure records the command names Dolly runs. The container has neither
# GTK nor X: emacs-gtk-pkg-config answers for the modules as pkg-config does
# in gtk-build with the gtk3 package, and the results below say that X is in
# the standard directories, that a GTK program links, with GLib, and that Xlib has the
# five functions in whose place Emacs would read Xlib's private structures.
# Every other check of an X library finds none there and Emacs leaves the
# feature out (XRender, XKB, session management, the extensions).
# The libraries those answers name are empty archives here, so that a check of
# libc made after configure has added them still links (without them it found
# no snprintf or select, and Emacs built its own): cc leaves out the flag that
# is Dolly's cc's alone and the ones that ask for a symbol of those libraries
# (--undefined, and --wrap, whose wrappers of statx and sigaction are gtk3's).
printf '%s\n' '#!/bin/sh' 'for argument; do shift; case $argument in --dolly-cast-emulation|-Wl,--undefined=*|-Wl,--wrap=*) ;; *) set -- "$@" "$argument" ;; esac; done' \
  'exec emcc -m64 "$@"' > "${temporary}/bin/cc"
cp "${project_dir}/demos/gtk-apps/emacs-gtk-pkg-config" "${temporary}/bin/pkg-config"
chmod +x "${temporary}/bin/cc" "${temporary}/bin/pkg-config"
mkdir "${temporary}/lib"
for library in $(grep -o -- '-l[A-Za-z0-9_.+-]*' "${temporary}/bin/pkg-config" | sort -u); do
  ar rc "${temporary}/lib/lib${library#-l}.a"
done
if command -v podman >/dev/null 2>&1; then
  container=(podman run --rm --userns=keep-id)
elif command -v docker >/dev/null 2>&1; then
  container=(docker run --rm -u "$(id -u):$(id -g)")
else
  echo "dolly: podman or docker is required to configure Emacs" >&2
  exit 1
fi
container+=(-v "${tree}:/tmp/emacs" -v "${temporary}/bin:/dolly-bin:ro" -v "${temporary}/lib:/dolly-lib:ro"
  -v "${project_dir}/.cache/emscripten:/emsdk/upstream/emscripten/cache"
  -w /tmp/emacs "${DOLLY_EMSDK_IMAGE}" /usr/bin/env
  PATH="/dolly-bin:/emsdk:/emsdk/upstream/emscripten:/emsdk/node/24.19.0_64bit/bin:/usr/bin:/bin")
# The other stated results and -O0 are prepare-emacs.sh's, for its reasons.
"${container[@]}" CONFIG_SHELL=/bin/sh PKG_CONFIG=/dolly-bin/pkg-config \
  ac_cv_have_x='have_x=yes ac_x_includes= ac_x_libraries=' emacs_cv_gtk_compiles=yes emacs_cv_links_glib=yes \
  ac_cv_func_XrmSetDatabase=yes ac_cv_func_XScreenResourceString=yes ac_cv_func_XScreenNumberOfScreen=yes \
  ac_cv_func_XDisplayCells=yes ac_cv_func_XDestroySubwindows=yes \
  ac_cv_func_getrandom=yes ac_cv_func_malloc_trim=no emacs_cv_linux_sysinfo=no \
  gl_cv_func_fchmodat_works=yes emacs_cv_pthread_lib=no emacs_cv_usable_FIONREAD=no \
  emacs_cv_tputs_lib='none required' \
  /bin/sh ./configure \
    --host=wasm64-unknown-emscripten --build=x86_64-pc-linux-gnu --prefix=/usr \
    --disable-autodepend --disable-build-details --without-all \
    --with-x --with-x-toolkit=gtk3 --with-cairo --with-harfbuzz --with-png --with-toolkit-scroll-bars \
    --without-xim --without-xdbe --without-xinput2 --without-ns \
    --with-dumping=pdumper --without-native-compilation --without-modules \
    --without-threads --without-compress-install --without-pop \
    --without-libsystemd --without-dbus --without-selinux --without-gpm \
    --with-sound=no --without-file-notification --disable-acl \
    CC=cc AR=ar RANLIB=: MKDIR_P='mkdir -p' INSTALL='install -c' \
    AWK=awk GREP=grep EGREP='grep -E' SED=sed CFLAGS='-O0' LDFLAGS=-L/dolly-lib >/dev/null
rm -f "${tree}/config.log" "${tree}/configure.lineno" "${tree}/a.wasm"

mv -T -- "${tree}" "${output}"
printf '%s\n' "${output}"
