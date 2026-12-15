# Sourced by scripts/prepare-image-sources.sh. whitney's fonts: Iosevka Term Nerd Font Mono's
# regular, bold, italic and bold italic faces, unchanged, with the release's licence and its list of
# icon sets and their licences.
if has_image whitney-fonts; then
  (source demos/whitney/source-pins.sh
  archive="$(bash scripts/fetch-verified-file.sh \
    "https://github.com/ryanoasis/nerd-fonts/releases/download/${DOLLY_NERD_FONTS_VERSION}/IosevkaTerm.tar.xz" \
    "${DOLLY_NERD_FONTS_IOSEVKA_TERM_SHA256}" ".cache/nerd-fonts-${DOLLY_NERD_FONTS_VERSION}-IosevkaTerm.tar.xz")"
  unpacked=".cache/nerd-fonts-${DOLLY_NERD_FONTS_VERSION}-IosevkaTerm"
  faces=(Regular Bold Italic BoldItalic)
  mkdir -p "${unpacked}"
  tar -xJf "${archive}" -C "${unpacked}" LICENSE.md README.md $(printf "IosevkaTermNerdFontMono-%s.ttf " "${faces[@]}")
  files=()
  for face in "${faces[@]}"; do
    files+=("${unpacked}/IosevkaTermNerdFontMono-${face}.ttf" "/usr/share/fonts/iosevka-term-nerd/IosevkaTermNerdFontMono-${face}.ttf")
  done
  node scripts/build-source-tar.mjs "${static_dir}/whitney/whitney-fonts.tar.gz" "${files[@]}" \
    "${unpacked}/LICENSE.md" /usr/share/licenses/iosevka-term-nerd-font/LICENSE.md \
    "${unpacked}/README.md" /usr/share/licenses/iosevka-term-nerd-font/README.md)
fi
