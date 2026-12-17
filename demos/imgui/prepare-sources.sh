# Sourced by scripts/prepare-image-sources.sh: upstream's release, the backends and SDL2's example
# included, for imgui, imgui-sdl2, imgui-x11 and cimgui.
if has_image imgui || has_image imgui-sdl2 || has_image imgui-x11 || has_image cimgui; then
  imgui_archive="$(bash scripts/fetch-pinned-archive.sh imgui)"
  imgui_dir="build/generated/imgui-$(source config/source-pins.sh && echo "${DOLLY_IMGUI_VERSION}")"
  if [[ ! -d "${imgui_dir}" ]]; then mkdir -p build/generated && tar -xzf "${imgui_archive}" -C build/generated; fi
  imgui_inputs=()
  for entry in imgui.cpp imgui_draw.cpp imgui_tables.cpp imgui_widgets.cpp imgui_demo.cpp imgui.h imgui_internal.h \
    imconfig.h imstb_rectpack.h imstb_textedit.h imstb_truetype.h backends/imgui_impl_sdl2.cpp backends/imgui_impl_sdl2.h \
    backends/imgui_impl_sdlrenderer2.cpp backends/imgui_impl_sdlrenderer2.h examples/example_sdl2_sdlrenderer2/main.cpp; do
    imgui_inputs+=("${imgui_dir}/${entry}" "/tmp/imgui/source/${entry}")
  done
  node scripts/build-source-tar.mjs "${static_dir}/imgui/source.tar" \
    "${imgui_inputs[@]}" \
    "${imgui_dir}/LICENSE.txt" /usr/share/licenses/imgui/LICENSE.txt
fi
