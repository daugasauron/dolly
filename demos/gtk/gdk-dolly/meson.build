gdk_dolly_sources = files(
  'gdkcursor-dolly.c',
  'gdkdisplay-dolly.c',
  'gdkevents-dolly.c',
  'gdkkeys-dolly.c',
  'gdkselection-dolly.c',
  'gdkwindow-dolly.c',
)

gdk_dolly_deps = [
  cc.find_library('dolly-display'),
  cc.find_library('dolly-input'),
  cc.find_library('dolly-clipboard'),
]

libgdk_dolly = static_library('gdk-dolly',
  gdk_dolly_sources, gdkconfig, gdkenum_h,
  include_directories: [confinc, gdkinc],
  c_args: [
    '-DGDK_COMPILATION',
    '-DG_LOG_DOMAIN="Gdk"',
  ] + common_cflags,
  link_args: common_ldflags,
  dependencies: [gdk_deps, gdk_dolly_deps])
