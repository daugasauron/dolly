# Sourced by scripts/prepare-image-sources.sh. whitney's fonts: Iosevka Term Nerd Font Mono's
# regular, bold, italic and bold italic faces, with the glyphs a program can draw, as the terminal's
# font (scripts/fetch-iosevka.sh): every character's and every icon's. The variants no character
# reaches are 45 of the release's 59 MB, which every cher session unpacked at its start. With the
# release's licence and its list of icon sets and their licences.
if has_image whitney-fonts; then
  (source demos/whitney/source-pins.sh
  source config/source-pins.sh
  fonttools=".cache/fonts/fonttools-${DOLLY_FONTTOOLS_VERSION}-py3-none-any.whl"
  bash scripts/fetch-verified-file.sh "${DOLLY_FONTTOOLS_URL}" "${DOLLY_FONTTOOLS_SHA256}" "${fonttools}" >/dev/null
  archive="$(bash scripts/fetch-verified-file.sh \
    "https://github.com/ryanoasis/nerd-fonts/releases/download/${DOLLY_NERD_FONTS_VERSION}/IosevkaTerm.tar.xz" \
    "${DOLLY_NERD_FONTS_IOSEVKA_TERM_SHA256}" ".cache/nerd-fonts-${DOLLY_NERD_FONTS_VERSION}-IosevkaTerm.tar.xz")"
  unpacked=".cache/nerd-fonts-${DOLLY_NERD_FONTS_VERSION}-IosevkaTerm"
  faces=(Regular Bold Italic BoldItalic)
  mkdir -p "${unpacked}"
  tar -xJf "${archive}" -C "${unpacked}" LICENSE.md README.md $(printf "IosevkaTermNerdFontMono-%s.ttf " "${faces[@]}")
  files=()
  for face in "${faces[@]}"; do
    drawn="${unpacked}/IosevkaTermNerdFontMono-${face}-drawn-fonttools-${DOLLY_FONTTOOLS_VERSION}.ttf"
    if [[ ! -s "${drawn}" ]]; then
      temporary="$(mktemp "${unpacked}/.subset.XXXXXX")"
      python3 -I -c 'import sys; sys.path.insert(0, sys.argv.pop(1)); from fontTools.subset import main; sys.exit(main())' \
        "${fonttools}" "${unpacked}/IosevkaTermNerdFontMono-${face}.ttf" --unicodes='*' --notdef-outline --name-IDs='*' \
        --name-languages='*' --drop-tables+=PfEd --output-file="${temporary}"
      mv -f -- "${temporary}" "${drawn}"
    fi
    files+=("${drawn}" "/usr/share/fonts/iosevka-term-nerd/IosevkaTermNerdFontMono-${face}.ttf")
  done
  node scripts/build-source-tar.mjs "${static_dir}/whitney/whitney-fonts.tar.gz" "${files[@]}" \
    "${unpacked}/LICENSE.md" /usr/share/licenses/iosevka-term-nerd-font/LICENSE.md \
    "${unpacked}/README.md" /usr/share/licenses/iosevka-term-nerd-font/README.md)
fi
# whitney's package: its sources with aretha's and tina's.
if has_image whitney; then
  files=()
  for name in glyphs.c abi.mojo whitney.h; do files+=("demos/whitney/${name}" "/tmp/whitney/${name}"); done
  for name in __init__ draw text window; do files+=("demos/whitney/whitney/${name}.mojo" "/tmp/whitney/whitney/whitney/${name}.mojo"); done
  for name in __init__ compose compositor draws; do files+=("demos/aretha/aretha/${name}.mojo" "/tmp/whitney/aretha/aretha/${name}.mojo"); done
  for name in __init__ clip device errors files leases pixels processes shown triangles windows; do files+=("demos/tina/tina/${name}.mojo" "/tmp/whitney/tina/tina/${name}.mojo"); done
  node scripts/build-source-tar.mjs "${static_dir}/whitney/source.tar" "${files[@]}"
fi
# ImGui's example on whitney: ImGui's backend for it and the example's windows, for imgui-whitney.
if has_image imgui-whitney; then
  files=()
  for name in imgui_impl_whitney.h imgui_impl_whitney.cpp main.cpp; do files+=("demos/whitney/imgui/${name}" "/tmp/imgui-whitney/${name}"); done
  mkdir -p "${static_dir}/imgui-whitney"
  node scripts/build-source-tar.mjs "${static_dir}/imgui-whitney/source.tar" "${files[@]}"
fi
