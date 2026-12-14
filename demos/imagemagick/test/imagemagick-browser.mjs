// ImageMagick in default, as a person installs it, on two photographs (NASA's Earthrise and Blue
// Marble, test/fixtures): read as JPEG, written as PNG, WebP and TIFF and read back at their size,
// resized, one composed over the other with a caption in a named font, and a contact sheet.
// Usage: [DOLLY_BROWSER=firefox] node demos/imagemagick/test/imagemagick-browser.mjs
import { browsers } from "../../browsers.mjs";
import { demoTest } from "../../browser.mjs";

const fixtures = { "earthrise.jpg": "demos/imagemagick/test/fixtures/earthrise.jpg",
  "blue-marble.jpg": "demos/imagemagick/test/fixtures/blue-marble.jpg" };
const identify = (files, expected) => `test "$(magick identify -format '%m %wx%h\\n' ${files})" = ` +
  `"$(printf '%s\\n' ${expected.map(line => `'${line}'`).join(" ")})"`;

for (const browser of browsers) {
  await demoTest("imagemagick", { image: "default", timeout: 900_000, browser, server: { fixtures } }, async ({ server, open }) => {
    const { run } = await open({ policy: { rules: [{ origin: server.origin, pathPrefix: "/fixture/", methods: ["GET"] }] } });
    await run("amy install imagemagick && amy install curl");
    await run(`mkdir /tmp/photos && cd /tmp/photos && curl -fsS -O ${server.origin}/fixture/earthrise.jpg && ` +
      `curl -fsS -O ${server.origin}/fixture/blue-marble.jpg`);
    // Across formats: each written and read back at the photograph's size.
    await run("cd /tmp/photos && magick earthrise.jpg earthrise.png && magick earthrise.jpg -quality 80 earthrise.webp && " +
      "magick earthrise.webp -compress lzw earthrise.tif && " +
      identify("earthrise.jpg earthrise.png earthrise.webp earthrise.tif", ["JPEG 640x640", "PNG 640x640", "WEBP 640x640", "TIFF 640x640"]));
    // WebP's and TIFF's pixels are the photograph's: TIFF from WebP losslessly, WebP near the JPEG.
    await run("cd /tmp/photos && test \"$(magick compare -metric AE earthrise.webp earthrise.tif null: 2>&1 | cut -d' ' -f1)\" = 0 && " +
      "test \"$(magick compare -metric PSNR earthrise.jpg earthrise.webp null: 2>&1 | cut -d. -f1)\" -gt 30");
    // Resized, then the Blue Marble composed into Earthrise's corner with a caption in Helvetica.
    await run("cd /tmp/photos && magick blue-marble.jpg -resize 25% marble-small.png && " +
      "magick earthrise.jpg marble-small.png -gravity northeast -geometry +10+10 -composite " +
      "-font Helvetica -pointsize 28 -fill white -gravity south -annotate +0+12 'Earthrise, 1968' postcard.jpg && " +
      identify("marble-small.png postcard.jpg", ["PNG 160x160", "JPEG 640x640"]));
    // The inset is the resized Blue Marble, pixel for pixel near enough; the caption made the
    // bottom lighter than the photograph's.
    await run("cd /tmp/photos && magick postcard.jpg -crop 160x160+470+10 +repage inset.png && " +
      "test \"$(magick compare -metric PSNR inset.png marble-small.png null: 2>&1 | cut -d. -f1)\" -gt 25 && " +
      "test \"$(magick postcard.jpg -crop 640x60+0+580 -format '%[fx:int(1000*mean)]' info:)\" -gt " +
      "\"$(magick earthrise.jpg -crop 640x60+0+580 -format '%[fx:int(1000*mean)]' info:)\"");
    // A contact sheet of both, labelled.
    await run("cd /tmp/photos && magick montage -font Helvetica -label '%f' earthrise.jpg blue-marble.jpg -tile 2x1 " +
      "-geometry 200x200+4+4 sheet.png && " + identify("sheet.png", ["PNG 416x225"]));
  });
}
