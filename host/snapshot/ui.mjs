import { DOLLY_IMAGE_BUILD_ID } from "../../page/generated.mjs";
import { DOLLY_IMAGES } from "../../page/images.mjs";
import {
  DOLLY_SESSION_FORMAT_VERSION,
  customSessionIdentity,
  encodeSessionStream,
  loadStoredSession,
  saveIfUnchanged,
  sessionImageIdentity,
  sessionLoadUrl,
  validSessionName,
} from "./session-store.mjs";
import { keepRuntime } from "./offline.mjs";
import { ask as askUser } from "../../page/look.mjs";

const markup = `<dialog id="session-dialog" class="dolly-ui" aria-labelledby="session-title">
  <form id="session-form">
    <h2 id="session-title">Save session</h2>
    <div>
      <p id="session-detail" role="status"></p>
      <progress id="session-progress" aria-label="Saving" hidden></progress>
      <p>Keep the program’s latest checkpoint, files and agent history in this browser.
        Save again to keep later changes. A key typed into /login is in it, not encrypted.</p>
      <label>Session name
        <input id="session-name" name="name" required minlength="1" maxlength="64"
          pattern="[A-Za-z0-9._\\-]+" autocomplete="off" spellcheck="false"></label>
      <nav>
        <a id="session-list" target="_blank" rel="noopener">Saved sessions ↗</a>
        <button id="session-close" type="button">Close</button>
        <button id="session-save" class="primary" type="submit">Save</button>
      </nav>
    </div>
  </form>
</dialog>`;

// Whether a save of that many bytes goes with the window: Chrome counts the saves of an ordinary window
// whole, and of an incognito one some 5 MB, whatever they hold. Firefox gives no sign. An ordinary window's
// count of its first save was 2 KB more than the save's 38 MB: half of it leaves room for a count that lags
// or a store that compresses, since a false warning is worse than none, which a save under 10 MB gets.
async function forgets(bytes) {
  const { usageDetails } = await navigator.storage.estimate().catch(() => ({}));
  return usageDetails?.indexedDB < bytes / 2;
}

// Ctrl+Shift+S and its dialog, and the status line says how a save went. On a
// phone, whose keyboard has no such chord, input@0's bar has Save. A save captures the session
// delta through the snapshot mailbox and keeps it in this browser. The page
// describes the running image once its ENTRY starts; restored names the
// session this page booted from, if any. A save names itself in the tab's URL
// (the site's session route, or ?session= on a page of one's own), and on a
// page with a site the dialog links the site's list of saves.
export function mountSessionSave({ mount, keyboard, showStatus, site }, transport, restored) {
  mount.insertAdjacentHTML("beforeend", markup);
  const dialog = document.querySelector("#session-dialog");
  const nameField = document.querySelector("#session-name");
  const detail = document.querySelector("#session-detail");
  const saveButton = document.querySelector("#session-save"), progress = document.querySelector("#session-progress");
  const dataset = document.documentElement.dataset;
  let base, sessionName = null, lastSave = null, saveError = "";
  let saving = null, controller = null;
  // When the save this tab restored or last made was stored: a later one is another tab's.
  let knownSave = null;
  // Whether processes changed files since the last capture began (the kernel's
  // count, snapshot.mjs), and whether any change was reported since the last save
  // that was stored: a failed save leaves it set.
  let changed = false, unsaved = false;
  let recoveredIn;
  // A tab of the site whose session was saved or restored asks, with the
  // browser's own prompt, before it is left with changes no save holds.
  if (site) addEventListener("beforeunload", event => { if (sessionName !== null && (changed || unsaved)) event.preventDefault(); });

  // `state` colours the line: "failed", or "saved".
  function update(message, state = message ? "" : lastSave ? "saved" : "") {
    detail.dataset.state = state;
    detail.textContent = message ?? (lastSave
      ? `${sessionName} · Last saved ${lastSave.toLocaleTimeString()}.`
      : sessionName ? `Restored ${sessionName}. Later changes need another save.`
      : "Not saved yet. Refreshing or closing this tab loses its changes.");
  }

  // byFinger leaves the name alone, which is there already: its field would open the phone's keyboard over the dialog.
  let byFinger = false;
  function open(name = sessionName ?? base?.image ?? "session") {
    if (document.pointerLockElement) document.exitPointerLock();
    nameField.value = name;
    if (dataset.sessionStatus === "failed") update(`Save failed: ${saveError}`, "failed"); else update();
    if (!dialog.open) dialog.showModal();
    if (byFinger) return saveButton.focus();
    nameField.focus();
    nameField.select();
  }

  document.querySelector("#session-close").addEventListener("click", () => dialog.close());
  // Closed, the browser gives the focus back to where it was: the phone's keyboard, if it was open.
  dialog.addEventListener("close", () => { if (!byFinger) keyboard.focus({ preventScroll: true }); });
  const list = document.querySelector("#session-list");
  if (site) list.href = new URL("sessions/", site).href; else list.remove();
  document.querySelector("#session-form").addEventListener("submit", event => {
    event.preventDefault();
    void save(nameField.value.trim()).catch(() => {});
  });

  // quiet: a save the page makes by itself. It asks nothing, for a key meant for the work would
  // answer, but fails where another tab's save is in its way; and it shows no notice but that.
  async function save(requestedName, { quiet = false } = {}) {
    if (saving) return saving;
    // A save asks the browser to keep the origin's storage: the saves and the
    // packs images start from (page/pack-store.mjs). Chrome answers from the
    // site's engagement, Firefox asks the user; the save does not wait.
    navigator.storage.persist().catch(() => {});
    saving = (async () => {
      if (!base) throw new Error("Dolly is not ready to save a session");
      let name = requestedName ?? sessionName;
      if (name === null) {
        name = await askUser({ mount, title: "Save session", text: "Kept in this browser, on this site.", label: "Session name", value: "", yes: "Save" });
        if (name === null) return null;
        name = name.trim();
      }
      if (!validSessionName(name)) {
        throw new Error("Session names use 1-64 letters, numbers, '.', '_' or '-'");
      }
      const before = dataset.sessionStatus;
      dataset.sessionStatus = "capturing";
      const stored = await loadStoredSession(name);
      if (quiet && stored !== null && (name !== sessionName || stored.updatedAt !== knownSave)) {
        throw new Error(`'${name}' was saved from another tab. Save here to choose between them`);
      }
      const inTheWay = stored === null ? null : name !== sessionName ? `There is a saved session '${name}' already.`
        : stored.updatedAt !== knownSave ? `'${name}' was saved from another tab at ${new Date(stored.updatedAt).toLocaleTimeString()}.` : null;
      if (inTheWay && !await askUser({ mount, title: "Replace that save?", yes: "Replace",
        text: `${inTheWay} Replacing it keeps this tab's files instead of the save's.` })) {
        if (before === undefined) delete dataset.sessionStatus; else dataset.sessionStatus = before;
        return null;
      }
      if (!quiet) showStatus(`Saving ${name}…`, true);
      update(`Saving ${name}…`);
      progress.hidden = false;
      nameField.disabled = saveButton.disabled = true;
      controller = new AbortController();
      const capture = async onChunk => {
        const result = await transport().capture({ signal: controller.signal, onChunk });
        dataset.sessionUncompressedBytes = String(onChunk ? result : result.byteLength);
        dataset.sessionStatus = "compressing";
        return result;
      };
      const encoded = await encodeSessionStream(capture);
      dataset.sessionStatus = "storing";
      // Even when the browser rounds the clock, a successor must have a new stamp.
      const encodedSize = encoded.bytes.size, updatedAt = Math.max(Date.now(), (stored?.updatedAt ?? 0) + 1);
      const saved = await saveIfUnchanged({
        name,
        formatVersion: DOLLY_SESSION_FORMAT_VERSION,
        buildId: DOLLY_IMAGE_BUILD_ID,
        image: base.image,
        imageIdentity: base.identity,
        ...(base.custom ? { customImage: base.custom } : {}),
        updatedAt,
        encoding: encoded.encoding,
        bytes: encoded.bytes,
      }, stored?.updatedAt ?? null);
      if (!saved) {
        dataset.sessionStatus = "failed";
        saveError = `Another tab changed '${name}' during this save. Use another name to keep both, ` +
          `or save again as '${name}' to confirm replacement.`;
        showStatus(`Save failed: ${saveError}`, true);
        nameField.disabled = saveButton.disabled = false;
        open(name);
        return null;
      }
      knownSave = updatedAt;
      unsaved = false;
      sessionName = name;
      lastSave = new Date();
      dataset.session = name;
      dataset.sessionBytes = String(encodedSize);
      dataset.sessionStatus = "saved";
      // A reload opens the save again: the site's session route, or on a page of
      // one's own the address's ?session=, which the page gives boot().
      const address = new URL(location.href);
      address.searchParams.set("session", name);
      history.replaceState(null, "", site ? sessionLoadUrl(name, site) : address);
      if (await forgets(encodedSize)) {
        dataset.sessionForgets = "true";
        showStatus("This private window forgets your work when it closes. Use an ordinary window, or take your files out first.", true);
      } else if (!quiet) showStatus(`Saved ${name} locally${site ? " · /sessions lists your saves" : ""}`);
      update();
      // The status line says it was saved; a failed save keeps the dialog open with its reason.
      if (!quiet) dialog.close();
      // The site's runtime is kept beside the save, which then opens without a
      // network (offline.mjs); the save does not wait for it.
      if (site) void keepRuntime(site).then(() => "kept", () => "failed").then(state => { dataset.sessionOffline = state; });
      return name;
    })().catch((error) => {
      dataset.sessionStatus = "failed";
      // Chrome's error for a full store has no text.
      saveError = error?.name === "QuotaExceededError"
        ? "this browser has no room left for the site. Delete saves or clear downloads on the sessions page; the previous save is unchanged"
        : error instanceof Error ? error.message : String(error);
      showStatus(`Save failed: ${saveError}`, true);
      update(`Save failed: ${saveError}`, "failed");
      throw Object.assign(new Error(saveError, { cause: error }), { name: error?.name });
    }).finally(() => {
      saving = null;
      controller = null;
      progress.hidden = true;
      nameField.disabled = saveButton.disabled = false;
    });
    return saving;
  }

  // The first save goes through the dialog.
  function ask(finger) {
    byFinger = finger;
    if (sessionName === null) open();
    else void save().catch(() => {});
  }
  const button = { label: "Save", press: () => ask(true) };

  return {
    get name() { return sessionName; },
    pageButton: () => base && button,
    get unsaved() { return changed || unsaved; },
    save,
    changed(value) { changed = value; unsaved ||= value; },
    recovered(directory) { recoveredIn = directory; },
    // The dialog keeps its keys.
    claimsKey(event) {
      if (dialog.open) return true;
      if (event.target !== document.body && !mount.contains(event.target)) return false;
      if (!base || !event.ctrlKey || !event.shiftKey || event.altKey || event.metaKey || event.code !== "KeyS") return false;
      event.preventDefault();
      event.stopImmediatePropagation();
      if (event.type === "keydown" && !event.repeat) {
        ask(false);
      }
      return true;
    },
    // custom is the running custom image record (Dollyfile, artifact and
    // what the tab inherited); the identity names the image the save was made on.
    entryStarted({ image, custom }) {
      base = { image, custom,
        identity: custom ? customSessionIdentity(custom) : sessionImageIdentity(DOLLY_IMAGES, image) };
      if (recoveredIn) {
        dataset.sessionStatus = "recovered";
        showStatus(`Recovered files in ${recoveredIn}. Ctrl+Shift+S saves this as a new session.`, true);
      } else if (restored && !restored.recovering) {
        sessionName = restored.name;
        knownSave = restored.updatedAt;
        dataset.session = restored.name;
        dataset.sessionStatus = "restored";
      }
      update();
    },
    abort() { controller?.abort(new Error("The runtime stopped; the previous save is unchanged")); },
  };
}
