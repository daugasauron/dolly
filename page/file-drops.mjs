// A file dragged onto a page and let go makes the browser leave the page and open the file, and the sandbox is gone.
// Here such a drop does nothing, and the pointer says so, unless something took it before (upload@0, a text field its text).
export function refuseDrops(target, options) {
  for (const type of ["dragover", "drop"]) target.addEventListener(type, event => {
    if (event.defaultPrevented || !carriesFiles(event) && event.target.matches?.("input, textarea")) return;
    event.preventDefault();
    if (event.dataTransfer) event.dataTransfer.dropEffect = "none";
  }, options);
}

export const carriesFiles = event => event.dataTransfer?.types.includes("Files") === true;
