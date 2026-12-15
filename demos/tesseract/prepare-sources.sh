# Sourced by scripts/prepare-image-sources.sh.
if has_image leptonica; then
  leptonica_dir="$(bash scripts/fetch-pinned-source.sh leptonica)"
  node scripts/build-source-tar.mjs "${static_dir}/tesseract/leptonica.tar.gz" "${leptonica_dir}" /tmp/leptonica \
    "${leptonica_dir}/leptonica-license.txt" /usr/share/licenses/leptonica/leptonica-license.txt
fi
# Tesseract's sources, its licence and the models it reads, in /usr/share/tessdata.
if has_image tesseract; then
  tesseract_dir="$(bash scripts/fetch-pinned-source.sh tesseract)"
  tesseract_parts=("${tesseract_dir}" /tmp/tesseract "${tesseract_dir}/LICENSE" /usr/share/licenses/tesseract/LICENSE)
  (source config/source-pins.sh
  for model in eng jpn jpn_vert osd; do
    hash_key="DOLLY_TESSDATA_${model^^}_SHA256"
    tesseract_parts+=("$(bash scripts/fetch-verified-file.sh \
      "https://github.com/tesseract-ocr/tessdata_fast/raw/${DOLLY_TESSDATA_COMMIT}/${model}.traineddata" \
      "${!hash_key}" ".cache/tessdata-${model}-${!hash_key}.traineddata")" "/usr/share/tessdata/${model}.traineddata")
  done
  node scripts/build-source-tar.mjs "${static_dir}/tesseract/tesseract.tar.gz" "${tesseract_parts[@]}")
fi
