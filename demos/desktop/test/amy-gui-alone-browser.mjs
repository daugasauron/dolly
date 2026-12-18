// amy-gui without an X server: the build the desktop runs as a window draws
// its list on Dolly's display, with the categories' icons the desktop and cher
// install. Usage: node demos/desktop/test/amy-gui-alone-browser.mjs
import { browsers } from "../../browsers.mjs";
import { demoTest, installProbe, waitForDisplay } from "../../browser.mjs";

for (const browser of browsers) await demoTest("amy-gui alone", { browser, image: "amy-gui", timeout: 600_000 }, async ({ open }) => {
  const { page, start } = await open(await installProbe("amy", "amy-gui", "amy-categories"));
  start("amy-gui");
  // Package names in the text's colour, on the page's ground.
  await waitForDisplay(page, () => {
    const data = displaySnapshot.getContext("2d").getImageData(0, 0, displaySnapshot.width, displaySnapshot.height).data;
    let words = 0;
    for (let i = 0; i < data.length; i += 4) words += Math.abs(data[i] - 0xe8) + Math.abs(data[i + 1] - 0xe3) + Math.abs(data[i + 2] - 0xd7) < 30;
    return __dolly.transport.graphicsActive() && data[0] === 0x26 && words > 500;
  }, null, { timeout: 120_000 });
});
