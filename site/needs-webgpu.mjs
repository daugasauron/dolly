// The page of a demo that cannot run without WebGPU (scripts/package-domain.mjs, needsWebgpu): the demo's own
// page lies in a template, whose links and scripts the browser does not touch, and its picture stands here until
// there is a graphics adapter. Without one a sentence and a way back come under it, and nothing of the demo is fetched.
const adapter = await navigator.gpu?.requestAdapter({ powerPreference: "high-performance" }).catch(() => null);
if (adapter) {
  const page = document.importNode(document.querySelector("#demo").content, true);
  const links = [...page.querySelectorAll("link")], styles = links.filter(({ rel }) => rel === "stylesheet");
  // The scripts measure the page, so its styles come first, as they do for the browser's own reading.
  const styled = Promise.all(styles.map(link => new Promise(resolve => { link.onload = link.onerror = resolve; })));
  document.head.append(...links);
  await styled;
  // In the order they are written in.
  for (const script of page.querySelectorAll("script")) Object.assign(script, { async: false, src: script.dataset.src });
  document.body.replaceChildren(page);
} else {
  document.documentElement.dataset.dollyStatus = "no-webgpu";
  document.querySelector(".no-webgpu p").hidden = false;
}
