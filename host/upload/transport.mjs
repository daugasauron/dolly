import { DOLLY_ERRNO as errno } from "./abi.mjs";
import { DOLLY_UPLOAD_CHUNK_CAPACITY as chunkCapacity, DOLLY_UPLOAD_HEADER_SIZE as headerSize,
  DOLLY_UPLOAD_WORD_REQUEST as REQUEST, DOLLY_UPLOAD_WORD_CANCELLED as CANCELLED, DOLLY_UPLOAD_WORD_COMPLETED as COMPLETED,
  DOLLY_UPLOAD_WORD_CHUNK as CHUNK, DOLLY_UPLOAD_WORD_CONSUMED as CONSUMED, DOLLY_UPLOAD_WORD_LENGTH as LENGTH,
  DOLLY_UPLOAD_WORD_ERROR as ERROR, DOLLY_UPLOAD_WORD_EOF as EOF, DOLLY_UPLOAD_WORD_ENABLED as ENABLED,
  DOLLY_UPLOAD_WORD_SIZE as SIZE, DOLLY_UPLOAD_WORD_SIZE_HIGH as SIZE_HIGH, DOLLY_UPLOAD_WORD_NAME as NAME } from "./abi.mjs";

// After the user cancels, requests are refused briefly so the page stays usable.
export const UPLOAD_CANCEL_QUIET_MILLISECONDS = 2000;
const mebibytes = bytes => (bytes / 1048576).toFixed(1);

// Mailbox words as dolly-upload-0.wat names them, the Worker's end: a user-selected
// file's name, then its bytes, one chunk at a time. The browser never receives a path.
// chooseFile(controller) resolves to the file or null; the user's Cancel aborts
// the controller, before or during the transfer.
export class UploadTransport {
  constructor(buffer, address, chooseFile, showProgress = () => {}) {
    if (!(buffer instanceof SharedArrayBuffer) || !Number.isSafeInteger(address) ||
        address <= 0 || address % 4 || address > buffer.byteLength - headerSize - chunkCapacity) {
      throw new TypeError("invalid upload mailbox");
    }
    this.words = new Int32Array(buffer, address, 16);
    this.bytes = new Uint8Array(buffer, address + headerSize, chunkCapacity);
    this.chooseFile = chooseFile;
    this.showProgress = showProgress;
    this.active = null;
    // A file the user dropped (drop.mjs): the next request takes it, once, in place of the picker.
    this.offered = null;
    this.quietUntil = 0;
    Atomics.store(this.words, ENABLED, 1);
  }

  async poll() {
    const words = this.words;
    const sequence = Atomics.load(words, REQUEST);
    if (this.active || sequence === Atomics.load(words, COMPLETED)) return;
    const controller = new AbortController();
    // The kernel retired this request (its process ended or a new one began):
    // the Worker reports it through retire(), which ends any chunk wait.
    let retire;
    const retirement = new Promise(resolve => { retire = resolve; });
    const retired = () => this.retired(sequence), offer = retired() ? null : this.offered;
    let finish;
    this.active = { sequence, controller, retire, offer, finished: new Promise(resolve => { finish = resolve; }) };
    if (offer) {
      this.offered = null;
      offer.taken = true;
    }
    let size = 0;
    const publish = async (bytes, eof, error = 0, name = false) => {
      // The kernel notifies the consumed word after writing each chunk.
      for (let consumed; (consumed = Atomics.load(words, CONSUMED)) !== Atomics.load(words, CHUNK);) {
        if (retired()) return false;
        await Promise.race([Atomics.waitAsync(words, CONSUMED, consumed).value, retirement]);
      }
      if (retired()) return false;
      this.bytes.set(bytes);
      Atomics.store(words, LENGTH, bytes.length);
      Atomics.store(words, ERROR, error);
      Atomics.store(words, EOF, eof ? 1 : 0);
      Atomics.store(words, SIZE, size % 2 ** 32);
      Atomics.store(words, SIZE_HIGH, Math.floor(size / 2 ** 32));
      Atomics.store(words, NAME, name ? 1 : 0);
      Atomics.add(words, CHUNK, 1);
      return true;
    };
    // The user's Cancel, in the picker or during the transfer.
    const cancel = () => {
      if (!retired() && !offer) this.quietUntil = performance.now() + UPLOAD_CANCEL_QUIET_MILLISECONDS;
      return publish(new Uint8Array(), true, errno.ECANCELED);
    };
    try {
      if (retired()) return;
      if (!offer && performance.now() < this.quietUntil) {
        await publish(new Uint8Array(), true, errno.ECANCELED);
        return;
      }
      const file = offer ? offer.file : await this.chooseFile(controller);
      if (!file) await cancel();
      else if (!(file instanceof Blob) || !Number.isSafeInteger(file.size)) {
        await publish(new Uint8Array(), true, errno.EFBIG);
      } else {
        // One reused staging buffer: reading allocates nothing per chunk. The
        // transfer holds its reader: Chrome collects a Blob's stream that only
        // its pending BYOB read reaches, and that read never ends.
        const reader = this.active.reader = file.stream().getReader({ mode: "byob" });
        let staging = new ArrayBuffer(chunkCapacity), sent = 0;
        size = file.size;
        // Its name first: in a directory, the file keeps it (the kernel checks it).
        const name = new TextEncoder().encode(file.name);
        if (name.length > chunkCapacity) throw new Error("the file's name is too long");
        if (await publish(name, false, 0, true) && offer) offer.name = Atomics.load(words, CHUNK);
        do {
          const length = Math.min(chunkCapacity, size - sent);
          for (let filled = 0; filled < length;) {
            const { value, done } = await reader.read(new Uint8Array(staging, filled, length - filled));
            if (done) throw new Error("the file changed while uploading");
            staging = value.buffer;
            filled += value.length;
          }
          if (controller.signal.aborted) {
            void reader.cancel().catch(() => {});
            break;
          }
          sent += length;
          const published = await publish(new Uint8Array(staging, 0, length), sent === size);
          if (!offer) this.showProgress(sent, size);
          else if (published) offer.progress(offer.sent = sent);
        } while (sent < size);
        if (sent < size) await cancel();
      }
    } catch {
      if (offer) offer.unreadable = true;
      await publish(new Uint8Array(), true, errno.EIO);
    } finally {
      controller.abort();
      Atomics.store(words, COMPLETED, sequence);
      this.active = null;
      finish();
    }
  }
  // Resolves once no request is being answered.
  async idle() { while (this.active) await this.active.finished; }

  // Whether the kernel took OFFER's name and none of its bytes: a file there has that name. A small file's bytes may
  // stand in the mailbox before the kernel has said so.
  refusedName({ name }) { return name !== undefined && Atomics.load(this.words, CONSUMED) === name; }

  retired(sequence) {
    return Atomics.load(this.words, REQUEST) !== sequence || Atomics.load(this.words, CANCELLED) === sequence;
  }
  retire() {
    const active = this.active;
    if (!active || !this.retired(active.sequence)) return;
    active.retire();
    active.controller.abort();
  }
  close() { Atomics.store(this.words, ENABLED, 0); this.active?.controller.abort(); }
}

// The open picker that still waits for its file, as a function that gives it one; null while there is none.
export function waitingPicker(mount) {
  const input = mount.querySelector("#file-upload[open] input:not([hidden])");
  return input && (file => {
    const list = new DataTransfer();
    list.items.add(file);
    input.files = list.files;
    input.dispatchEvent(new Event("change"));
    return true;
  });
}

// One modal dialog per request: the picker, then progress until the transfer ends. A file chosen in the browser's own
// dialog goes to the program at once, so no key or tap meant for the program may open that one: this dialog takes the
// focus itself, none of its controls does, and GUARD, the page's answersOnlyWhenStill, holds back what is pressed too early.
// On a page that gives none this throws before there is a dialog, and the upload fails.
export function chooseUploadFile(mount, controller, guard) {
  return new Promise(resolve => {
    const { signal } = controller;
    if (signal.aborted) { resolve(null); return; }
    const dialog = document.createElement("dialog");
    dialog.id = "file-upload";
    dialog.className = "dolly-ui";
    dialog.ariaLabel = "Upload a file";
    dialog.tabIndex = -1;
    dialog.innerHTML = `<form method="dialog"><h2>Upload one file into Dolly</h2>
      <div><p>Only the file you choose, or drop here, enters the sandbox.</p>
      <input type="file" aria-label="Choose file to upload"><progress hidden></progress>
      <output></output><nav><button>Cancel</button></nav></div></form>`;
    const cancel = event => { event?.preventDefault(); controller.abort(); };
    dialog.addEventListener("cancel", cancel);
    dialog.querySelector("form").addEventListener("submit", cancel);
    const title = dialog.querySelector("h2"), note = dialog.querySelector("p");
    const input = dialog.querySelector("input");
    input.addEventListener("cancel", cancel);
    input.addEventListener("change", () => {
      const file = input.files[0];
      if (!file) { cancel(); return; }
      title.textContent = `Uploading ${file.name}`;
      note.hidden = input.hidden = true;
      dialog.querySelector("progress").hidden = false;
      showUploadProgress(0, file.size);
      resolve(file);
    });
    signal.addEventListener("abort", () => {
      dialog.close();
      dialog.remove();
      resolve(null);
    }, { once: true });
    guard(dialog);
    mount.append(dialog);
    if (document.pointerLockElement) document.exitPointerLock();
    dialog.showModal();
    dialog.focus();
  });
}

export function showUploadProgress(sent, size) {
  const progress = document.querySelector("#file-upload progress");
  if (!progress) return;
  progress.max = size;
  progress.value = sent;
  document.querySelector("#file-upload output").textContent = `${mebibytes(sent)} of ${mebibytes(size)} MiB`;
}
