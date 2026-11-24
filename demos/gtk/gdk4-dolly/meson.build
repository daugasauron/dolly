gdk_dolly_sources = files(
  'gdkclipboard-dolly.c',
  'gdkdisplay-dolly.c',
  'gdkevents-dolly.c',
  'gdkkeys-dolly.c',
  'gdksurface-dolly.c',
)

gdk_dolly_deps = [
  cc.find_library('dolly-display'),
  cc.find_library('dolly-input'),
  cc.find_library('dolly-clipboard'),
]

libgdk_dolly = static_library('gdk-dolly',
  sources: [gdk_gen_headers, gdk_dolly_sources],
  include_directories: [confinc, gdkinc],
  c_args: [
    '-DGTK_COMPILATION',
    '-DG_LOG_DOMAIN="Gdk"',
  ] + common_cflags,
  dependencies: [gdk_deps, gdk_dolly_deps],
  gnu_symbol_visibility: symbol_visibility,
)
