What each npm package's README shows, run as it stands by `test/npm-browser.mjs` in a sandbox that has them, in this order.

## typst

```sh
printf '= Report\nRain in *Tokyo*: 17 mm.\n' > report.typ
typst compile report.typ report.pdf
```

## noto-sans-jp

```sh
printf '#set text(font: "Noto Sans JP")\nこんにちは\n' > hello.typ
typst compile hello.typ hello.pdf
```

## poppler

```sh
pdftotext -layout report.pdf -
pdftoppm -png -r 100 report.pdf page
```

## duckdb

```sh
printf 'city,rain\nTokyo,12\nOsaka,7\nTokyo,5\n' > rain.csv
duckdb -c "select city, sum(rain) as rain from 'rain.csv' group by city order by rain desc"
```

## imagemagick

```sh
magick rose: rose.png
magick rose.png -resize 200% -colorspace Gray large.png
identify large.png
```

## zip

```sh
zip rain.zip rain.csv report.typ
```

## unzip

```sh
unzip -o rain.zip -d opened
```

## zlib

```sh
printf '#include <stdio.h>\n#include <zlib.h>\nint main(void) { puts(zlibVersion()); }\n' > zlib.c
cc zlib.c -lz -o zlib-version && ./zlib-version
```

## expat

```sh
printf '#include <stdio.h>\n#include <expat.h>\nint main(void) { puts(XML_ExpatVersion()); }\n' > expat.c
cc expat.c -lexpat -o expat-version && ./expat-version
```
