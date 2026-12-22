// An embedding's page around Dolly's element is left alone: its own text
// field keeps the keys typed into it (neither the shell nor a module's chord
// takes them) and the modules' controls lie inside the element, not on the
// embedder's page. The terminal still reads the keys typed into it. Each request the HTTP
// policy refuses is a line in the console and a notice in the element's top right corner,
// without the URL's query, until the user closes it: one notice and a count for refusals of one
// method and URL, the five newest with a line for the rest, × and Close all.
import assert from "node:assert/strict";
import { browserTest, workbench } from "./browser.mjs";

await browserTest("embedding", { image: "system" }, async ({ server, open }) => {
  const warnings = [];
  const { page, result, submit, waitForText } = await open({ policy: { rules: [{ origin: server.origin, pathPrefix: "/fixture/", methods: ["GET"] }] },
    ...await workbench([], [], { setup: page => page.addInitScript(() =>
    document.addEventListener("DOMContentLoaded", () => {
      document.head.append(Object.assign(document.createElement("style"), { textContent:
        "#terminal { position: absolute; left: 0; top: 60px; width: 640px; height: 400px; } #outside { position: absolute; top: 10px; left: 10px; }" }));
      document.body.append(Object.assign(document.createElement("input"), { id: "outside" }));
    })) }) });
  page.on("console", message => { if (message.type() === "warning") warnings.push(message.text()); });
  await page.click("#outside");
  await page.keyboard.type("hello");
  // snapshot@0's Ctrl+Shift+S would open the save dialog.
  await page.keyboard.press("Control+Shift+S");
  assert.equal(await page.inputValue("#outside"), "hello");
  assert.equal(await page.locator("#session-dialog").evaluate(dialog => dialog.open), false);
  await page.locator("#keyboard").focus();
  assert.equal(await result(() => page.keyboard.type("echo TYPED-$((40 + 2))\n")), 0);
  await waitForText(/^TYPED-42$/m);

  // download@0's offer, inside the element.
  assert.equal(await submit("download /etc/dolly/Dollyfile"), 0);
  const outside = await page.evaluate(() => {
    const box = document.querySelector("#terminal").getBoundingClientRect();
    return ["#downloads"].filter(selector => {
      const { left, top, right, bottom } = document.querySelector(selector).getBoundingClientRect();
      return left < box.left || top < box.top || right > box.right || bottom > box.bottom;
    });
  });
  assert.deepEqual(outside, []);
  await page.getByRole("button", { name: "Dismiss" }).click();

  const notices = page.locator("#http-refusals li:not(.rest)");
  const texts = () => notices.locator("span").allInnerTexts();
  assert.equal(await submit(`curl -fsS ${server.origin}/fixture/http.txt > /dev/null`), 0);
  assert.equal(await page.locator("#http-refusals").isHidden(), true);
  for (let time = 0; time < 2; time++) assert.notEqual(await submit("curl -fsS 'https://example.com/private?key=secret'"), 0);
  assert.deepEqual(await texts(), ["The HTTP policy refused GET https://example.com/private (2 times)"]);
  const corner = await page.evaluate(() => {
    const list = document.querySelector("#http-refusals").getBoundingClientRect();
    const box = document.querySelector("#terminal").getBoundingClientRect();
    return { right: box.right - list.right, top: list.top - box.top, left: list.left - box.left };
  });
  assert.ok(corner.right >= 0 && corner.right < 16 && corner.top >= 0 && corner.top < 16 && corner.left > 0, JSON.stringify(corner));
  assert.deepEqual(warnings.filter(text => text.includes("example.com/private")),
    Array(2).fill("Dolly HTTP policy denied the request: GET https://example.com/private"));
  assert.equal(warnings.some(text => text.includes("secret")), false);
  for (const path of ["a", "b", "c", "d", "e", "f"]) assert.notEqual(await submit(`curl -fsS https://example.com/${path}`), 0);
  assert.deepEqual(await texts(), ["f", "e", "d", "c", "b"].map(path => `The HTTP policy refused GET https://example.com/${path}`));
  assert.match(await page.locator("#http-refusals li.rest").innerText(), /2 more refused/);
  await notices.first().getByRole("button").click();
  assert.deepEqual(await texts(), ["e", "d", "c", "b", "a"].map(path => `The HTTP policy refused GET https://example.com/${path}`));
  await page.getByRole("button", { name: "Close all refusals" }).click();
  assert.equal(await page.locator("#http-refusals").isHidden(), true);
  assert.equal(await submit("true"), 0, "the terminal has the keyboard again");
});
