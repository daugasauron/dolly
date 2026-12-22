// The applications that draw on gpu@0, each opened from amy-gui into an X window, its frames read back
// into it (x11-window), and closed: Blender, which also draws again fullscreen, and the four Craft programs.
// In Chrome: desktop-gpu-window-browser.mjs and desktop-airtime-browser.mjs have the browsers' part.
// Usage: DISPLAY=:N node demos/desktop/test/desktop-category-apps-browser.mjs
import { openFromAmy } from "./amy-apps.mjs";
import { desktop } from "./gpu-desktop.mjs";

await desktop("chromium", page => openFromAmy(page, "chromium", [["blender", 1], ["photocraft", 1], ["gridcraft", 1], ["wordcraft", 1], ["deckcraft", 1]]));
