# The tesseract demo's upstream source pins, sourced by config/source-pins.sh.

# Leptonica's release archive, and GitHub's archive of Tesseract's release tag.
DOLLY_LEPTONICA_VERSION=1.87.0
DOLLY_LEPTONICA_URL='https://github.com/DanBloomberg/leptonica/releases/download/1.87.0/leptonica-1.87.0.tar.gz'
DOLLY_LEPTONICA_SHA256=c73363397f96eb1295602bf44d708a994ad42046c791bf03ea0505d829bdb6a7
DOLLY_TESSERACT_VERSION=5.5.5
DOLLY_TESSERACT_URL='https://github.com/tesseract-ocr/tesseract/archive/refs/tags/5.5.5.tar.gz'
DOLLY_TESSERACT_SHA256=b02cf6f37cfc95be5bf7e4b2d39e51997b1ac41f7beb4e2bd16777bb67561c79
# tessdata_fast's models at its last commit (1 August 2024): English, Japanese, vertical Japanese,
# and orientation and script detection.
DOLLY_TESSDATA_COMMIT=87416418657359cb625c412a48b6e1d6d41c29bd
DOLLY_TESSDATA_ENG_SHA256=7d4322bd2a7749724879683fc3912cb542f19906c83bcc1a52132556427170b2
DOLLY_TESSDATA_JPN_SHA256=1f5de9236d2e85f5fdf4b3c500f2d4926f8d9449f28f5394472d9e8d83b91b4d
DOLLY_TESSDATA_JPN_VERT_SHA256=bf1e2640954691797e2dc14f38533e601b59ee37958698ae0f0b81dc6f09c71b
DOLLY_TESSDATA_OSD_SHA256=9cf5d576fcc47564f11265841e5ca839001e7e6f38ff7f7aacf46d15a96b00ff
