# Sourced by scripts/prepare-image-sources.sh.
if has_image typst; then
  python3 demos/typst/prepare-typst-sources.py
  copy_static build/typst-sources/typst.tar.gz typst/typst.tar.gz
fi
# The fonts and their licence at the paths they are installed at.
if has_image noto-sans-jp; then
  (source config/source-pins.sh
  base="https://raw.githubusercontent.com/notofonts/noto-cjk/${DOLLY_NOTO_SANS_JP_COMMIT}/Sans"
  fetch() { bash scripts/fetch-verified-file.sh "${base}/$1" "$2" ".cache/noto-sans-jp-$2"; }
  node scripts/build-source-tar.mjs "${static_dir}/typst/noto-sans-jp.tar.gz" \
    "$(fetch SubsetOTF/JP/NotoSansJP-Regular.otf "${DOLLY_NOTO_SANS_JP_REGULAR_SHA256}")" /usr/share/fonts/noto-sans-jp/NotoSansJP-Regular.otf \
    "$(fetch SubsetOTF/JP/NotoSansJP-Bold.otf "${DOLLY_NOTO_SANS_JP_BOLD_SHA256}")" /usr/share/fonts/noto-sans-jp/NotoSansJP-Bold.otf \
    "$(fetch LICENSE "${DOLLY_NOTO_SANS_JP_LICENSE_SHA256}")" /usr/share/licenses/noto-sans-jp/LICENSE)
fi
