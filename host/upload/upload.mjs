import { UploadTransport, chooseUploadFile, showUploadProgress } from "./transport.mjs";
import { pageDrops, workerDrops } from "./drop.mjs";
import { DOLLY_UPLOAD_WORD_REQUEST, DOLLY_UPLOAD_WORD_CANCELLED } from "./abi.mjs";
export { DOLLY_UPLOAD_ABI_DIGEST as digest } from "./abi.mjs";

// The page shows the picker and the progress; the Worker asks for a file,
// reads it and writes it into the mailbox. The user's Cancel reaches the
// Worker, and the Worker's end of a transfer closes the dialog. A file dropped on
// the page needs no picker (drop.mjs).
export function browser({ mount, keyboard, indicators, send }) {
  let controller = null;
  const drops = pageDrops({ mount, keyboard, indicators, send });
  return {
    messages: {
      "upload-choose"() {
        const current = controller = new AbortController();
        current.signal.addEventListener("abort", () => {
          if (controller !== current) return;
          controller = null;
          send({ type: "upload-cancel" });
        }, { once: true });
        return chooseUploadFile(mount, current);
      },
      "upload-progress"({ sent, size }) { showUploadProgress(sent, size); },
      "upload-close"() {
        const current = controller;
        controller = null;
        current?.abort();
      },
      ...drops.messages,
    },
    entryStarted() { drops.ready(); },
    // The open dialog takes every key; the interrupt key still interrupts the program that asked.
    claimsKey: event => document.querySelector("#file-upload[open]") ? "interrupt" : drops.claims(event),
    dispose() { drops.dispose(); controller?.abort(); },
  };
}

// The kernel's mailbox reports each new request and each retired one (its
// process ended or cancelled) at the service tick.
export function worker({ send, ask, get }) {
  let transport, reported, retired, drops;
  function choose(controller) {
    controller.signal.addEventListener("abort", () => send({ type: "upload-close" }), { once: true });
    return ask({ type: "upload-choose" });
  }
  return {
    messages: { "upload-cancel"() { transport?.active?.controller.abort(); },
      "upload-dropped"({ files }) { return drops?.add(files); }, "upload-drop-cancel"() { drops?.cancel(); } },
    service() {
      if (!transport) return;
      const { words } = transport;
      const request = Atomics.load(words, DOLLY_UPLOAD_WORD_REQUEST), cancelled = Atomics.load(words, DOLLY_UPLOAD_WORD_CANCELLED);
      if (request !== reported) {
        reported = request;
        void transport.poll();
      }
      if (cancelled !== retired) {
        retired = cancelled;
        transport.retire();
      }
    },
    async start({ kernel, memory }) {
      transport = new UploadTransport(memory.buffer, Number(kernel.dolly_upload_mailbox_address()), choose,
        (sent, size) => send({ type: "upload-progress", sent, size }));
      const supervisor = await get("runtime").supervisor(kernel);
      // No standard streams: the command would write over the program on the terminal.
      drops = workerDrops({ transport, send, spawn: command => supervisor.spawn(command, { start: size => kernel.dolly_process_spawn_serialized(size) }) });
      reported = Atomics.load(transport.words, DOLLY_UPLOAD_WORD_REQUEST);
      retired = Atomics.load(transport.words, DOLLY_UPLOAD_WORD_CANCELLED);
    },
    dispose() { drops?.cancel(); transport?.close(); },
  };
}
