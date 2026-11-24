// Dolly's deliberately small Node-shaped JavaScript environment. This file is
// evaluated inside QuickJS. Its only native authority is the in-Wasm `Dolly`
// object installed by quickjs-main.c; it never reaches browser JavaScript.

console.warn ??= console.error;
console.info ??= console.log;
console.debug ??= console.log;

const envTarget = Object.create(null);
const env = new Proxy(envTarget, {
  get(_target, property) {
    if (typeof property !== "string") return undefined;
    return Dolly.getenv(property);
  },
  set(_target, property, value) {
    if (typeof property !== "string") return false;
    Dolly.setenv(property, String(value));
    return true;
  },
  deleteProperty(_target, property) {
    if (typeof property !== "string") return false;
    Dolly.setenv(property, undefined);
    return true;
  },
  ownKeys() { return [...new Set(Dolly.envKeys())]; },
  has(_target, property) {
    return typeof property === "string" && Dolly.getenv(property) !== undefined;
  },
  getOwnPropertyDescriptor(_target, property) {
    if (typeof property !== "string") return undefined;
    const value = Dolly.getenv(property);
    return value === undefined ? undefined : { value, writable: true, enumerable: true, configurable: true };
  },
  defineProperty(_target, property, descriptor) {
    if (typeof property !== "string" || !descriptor.configurable ||
        !descriptor.enumerable || !descriptor.writable || !("value" in descriptor)) {
      throw new TypeError("environment properties must be configurable, enumerable, writable values");
    }
    Dolly.setenv(property, String(descriptor.value));
    return true;
  },
  preventExtensions() { return false; },
});

globalThis.process = {
  argv: [
    globalThis.scriptExecutable ?? "janis",
    ...(globalThis.scriptPath ? [globalThis.scriptPath] : []),
    ...(globalThis.scriptArgs ?? []),
  ],
  env,
  pid: Dolly.pid,
  ppid: Dolly.ppid,
  title: "janis",
  exitCode: undefined,
  cwd: () => Dolly.cwd(),
  chdir: (path) => Dolly.chdir(String(path)),
  nextTick: (callback, ...args) => queueMicrotask(() => callback(...args)),
  emitWarning() {},
};

class DollyAbortSignal {
  aborted = false;
  reason = undefined;
  #listeners = new Set();

  addEventListener(type, listener) {
    if (type === "abort") this.#listeners.add(listener);
  }

  removeEventListener(type, listener) {
    if (type === "abort") this.#listeners.delete(listener);
  }

  throwIfAborted() {
    if (this.aborted) throw this.reason ?? new Error("This operation was aborted");
  }

  _abort(reason) {
    if (this.aborted) return;
    this.aborted = true;
    this.reason = reason === undefined ? new DOMException("This operation was aborted", "AbortError") : reason;
    for (const listener of this.#listeners) listener.call(this, { type: "abort", target: this });
    this.#listeners.clear();
  }

  static abort(reason) {
    const signal = new DollyAbortSignal();
    signal._abort(reason);
    return signal;
  }

  static timeout(milliseconds) {
    if (!Number.isSafeInteger(milliseconds) || milliseconds < 0 || milliseconds > 0x7fffffff)
      throw new RangeError("abort timeout is out of range");
    const signal = new DollyAbortSignal();
    const timer = setTimeout(() => signal._abort(new DOMException("The operation timed out", "TimeoutError")), milliseconds);
    timer.unref?.();
    return signal;
  }

  static any(signals) {
    const controller = new DollyAbortController();
    const listeners = new Map();
    const abort = signal => {
      for (const [other, listener] of listeners) other.removeEventListener("abort", listener);
      listeners.clear();
      controller.abort(signal.reason);
    };
    for (const signal of signals) {
      if (signal.aborted) {
        abort(signal);
        break;
      }
      if (!listeners.has(signal)) {
        const listener = () => abort(signal);
        listeners.set(signal, listener);
        signal.addEventListener("abort", listener);
      }
    }
    return controller.signal;
  }
}

class DollyAbortController {
  signal = new DollyAbortSignal();
  abort(reason) { this.signal._abort(reason); }
}

globalThis.AbortSignal = DollyAbortSignal;
globalThis.AbortController = DollyAbortController;

// Values QuickJS's serializer cannot represent fail as the DOM's DataCloneError.
globalThis.structuredClone = (value, options = undefined) => {
  const refuse = message => { throw new DOMException(message, "DataCloneError"); };
  if (options?.transfer?.length) refuse("Janis structuredClone does not support transfer");
  if (typeof value === "symbol") refuse(`${String(value)} could not be cloned.`);
  try { return Dolly.cloneValue(value); } catch (error) { refuse(error.message); }
};

// WebAssembly: modules run in an interpreter inside this process
// (quickjs-wasm.c), with the instance's memory as an ArrayBuffer over the
// interpreter's own. Functions are imported and exported; a memory, table or
// global is one an instance exports.
{
  const failure = name => {
    const type = class extends Error {};
    Object.defineProperty(type, "name", { value: name });
    Object.defineProperty(type.prototype, "name", { value: name, writable: true, configurable: true });
    return type;
  };
  const CompileError = failure("CompileError"), LinkError = failure("LinkError"), RuntimeError = failure("RuntimeError");
  const bytesOf = source => {
    if (source instanceof ArrayBuffer) return new Uint8Array(source);
    if (ArrayBuffer.isView(source)) return new Uint8Array(source.buffer, source.byteOffset, source.byteLength);
    throw new TypeError("WebAssembly: a module's bytes are an ArrayBuffer or a typed array");
  };
  const compiled = new WeakMap();
  const compiledOf = module => compiled.get(module) ?? (() => { throw new TypeError("WebAssembly: not a WebAssembly.Module"); })();
  const exported = Symbol("exported");
  const exportedOnly = (key, type) => {
    if (key !== exported) throw new TypeError(`WebAssembly.${type}: only one that an instance exports is supported`);
  };
  class Module {
    constructor(source) {
      const module = Dolly.wasmCompile(bytesOf(source), true);
      if (typeof module === "string") throw new CompileError(module);
      compiled.set(this, module);
    }
    static imports(module) { return compiledOf(module).imports.map(([module, name, kind]) => ({ module, name, kind })); }
    static exports(module) { return compiledOf(module).exports.map(([name, kind]) => ({ name, kind })); }
  }
  class Memory {
    #instance;
    constructor(key, instance) { exportedOnly(key, "Memory"); this.#instance = instance; }
    get buffer() { return Dolly.wasmBuffer(this.#instance); }
    grow(pages) { return Dolly.wasmGrow(this.#instance, pages); }
  }
  class Table {
    #instance;
    #name;
    constructor(key, instance, name) { exportedOnly(key, "Table"); this.#instance = instance; this.#name = name; }
    get length() { return Dolly.wasmTable(this.#instance, this.#name); }
    get(index) { return Dolly.wasmTable(this.#instance, this.#name, index); }
  }
  class Global {
    #instance;
    #name;
    constructor(key, instance, name) { exportedOnly(key, "Global"); this.#instance = instance; this.#name = name; }
    get value() { return Dolly.wasmGlobal(this.#instance, this.#name); }
    set value(value) { Dolly.wasmGlobal(this.#instance, this.#name, value); }
    valueOf() { return this.value; }
  }
  class Instance {
    constructor(module, imports) {
      const { handle, imports: wanted, exports: offered } = compiledOf(module);
      const functions = wanted.map(([space, name, kind]) => {
        const namespace = imports?.[space];
        if (namespace === null || !["object", "function"].includes(typeof namespace))
          throw new TypeError(`WebAssembly.Instance: import module ${space} is not an object`);
        const value = namespace[name];
        if (kind !== "function") throw new LinkError(`import ${space}.${name}: an imported ${kind} is not supported`);
        if (typeof value !== "function") throw new LinkError(`import ${space}.${name} is not a function`);
        return value;
      });
      const instance = Dolly.wasmInstantiate(handle, functions);
      if (typeof instance === "string") throw new (instance.includes("link") ? LinkError : RuntimeError)(instance);
      const exports = Object.create(null);
      for (const [name, kind] of offered) {
        exports[name] = kind === "function" ? Dolly.wasmFunction(instance, name)
          : kind === "memory" ? new Memory(exported, instance)
          : kind === "table" ? new Table(exported, instance, name) : new Global(exported, instance, name);
      }
      this.exports = Object.freeze(exports);
    }
  }
  globalThis.WebAssembly = {
    Module, Instance, Memory, Table, Global, CompileError, LinkError, RuntimeError,
    validate: source => Dolly.wasmCompile(bytesOf(source), false) === undefined,
    compile: async source => new Module(source),
    instantiate: async (source, imports) => {
      if (source instanceof Module) return new Instance(source, imports);
      const module = new Module(source);
      return { module, instance: new Instance(module, imports) };
    },
    [Symbol.toStringTag]: "WebAssembly",
  };
}

globalThis.TextEncoder = class TextEncoder {
  get encoding() { return "utf-8"; }
  encode(value = "") { return Dolly.encode(String(value)); }
};

globalThis.TextDecoder = class TextDecoder {
  #fatal;
  #ignoreBOM;
  #stream = false;
  #bomSeen = false;
  #remaining = 0;
  #point = 0;
  #lower = 0x80;
  #upper = 0xbf;
  constructor(label = "utf-8", options = {}) {
    label = String(label).replace(/^[\t\n\f\r ]+|[\t\n\f\r ]+$/g, "").toLowerCase();
    if (!["utf-8", "utf8", "unicode-1-1-utf-8", "unicode11utf8", "unicode20utf8", "x-unicode20utf8"].includes(label)) {
      throw new RangeError("Dolly supports only UTF-8");
    }
    this.#fatal = Boolean(options?.fatal);
    this.#ignoreBOM = Boolean(options?.ignoreBOM);
  }
  get encoding() { return "utf-8"; }
  get fatal() { return this.#fatal; }
  get ignoreBOM() { return this.#ignoreBOM; }
  decode(value = new Uint8Array(), options = {}) {
    if (ArrayBuffer.isView(value)) value = new Uint8Array(value.buffer, value.byteOffset, value.byteLength);
    else if (value instanceof ArrayBuffer ||
        typeof SharedArrayBuffer !== "undefined" && value instanceof SharedArrayBuffer) value = new Uint8Array(value);
    else throw new TypeError("TextDecoder input must be an ArrayBuffer or byte view");
    if (!this.#stream) {
      this.#remaining = this.#point = 0;
      this.#lower = 0x80; this.#upper = 0xbf; this.#bomSeen = false;
    }
    this.#stream = Boolean(options?.stream);
    const chunks = []; const points = [];
    const emit = point => {
      const skip = !this.#bomSeen && !this.#ignoreBOM && point === 0xfeff;
      this.#bomSeen = true;
      if (skip) return;
      points.push(point);
      if (points.length === 4096) { chunks.push(String.fromCodePoint(...points)); points.length = 0; }
    };
    const invalid = () => {
      if (this.#fatal) throw new TypeError("The encoded data was not valid UTF-8");
      emit(0xfffd);
    };
    // WHATWG UTF-8 decoder: incomplete scalars survive chunks; an invalid
    // continuation is reprocessed, so it cannot swallow an ASCII delimiter.
    // https://encoding.spec.whatwg.org/#utf-8-decoder
    for (let index = 0; index < value.length; index++) {
      const byte = value[index];
      if (this.#remaining === 0) {
        if (byte <= 0x7f) emit(byte);
        else if (byte >= 0xc2 && byte <= 0xdf) { this.#point = byte & 0x1f; this.#remaining = 1; }
        else if (byte >= 0xe0 && byte <= 0xef) {
          this.#point = byte & 0x0f; this.#remaining = 2;
          if (byte === 0xe0) this.#lower = 0xa0;
          if (byte === 0xed) this.#upper = 0x9f;
        } else if (byte >= 0xf0 && byte <= 0xf4) {
          this.#point = byte & 7; this.#remaining = 3;
          if (byte === 0xf0) this.#lower = 0x90;
          if (byte === 0xf4) this.#upper = 0x8f;
        } else invalid();
      } else if (byte < this.#lower || byte > this.#upper) {
        this.#remaining = this.#point = 0;
        this.#lower = 0x80; this.#upper = 0xbf;
        index--;
        invalid();
      } else {
        this.#lower = 0x80; this.#upper = 0xbf;
        this.#point = (this.#point << 6) | (byte & 0x3f);
        if (--this.#remaining === 0) emit(this.#point);
      }
    }
    if (!this.#stream && this.#remaining !== 0) { this.#remaining = 0; invalid(); }
    if (points.length) chunks.push(String.fromCodePoint(...points));
    return chunks.join("");
  }
};

function bytesToBinary(bytes) {
  let result = "";
  for (let index = 0; index < bytes.length; index++) {
    result += String.fromCharCode(bytes[index]);
  }
  return result;
}

class DollyBuffer extends Uint8Array {
  static from(value, encoding = "utf8") {
    if (typeof value === "string") {
      if (encoding === "base64") {
        const binary = atob(value);
        return new DollyBuffer([...binary].map((character) => character.charCodeAt(0)));
      }
      if (encoding === "hex") {
        const bytes = [];
        for (let index = 0; index + 1 < value.length; index += 2) {
          bytes.push(Number.parseInt(value.slice(index, index + 2), 16));
        }
        return new DollyBuffer(bytes);
      }
      return new DollyBuffer(Dolly.encode(value));
    }
    if (value instanceof ArrayBuffer) return new DollyBuffer(value);
    return new DollyBuffer(value);
  }
  static alloc(size, fill = 0) {
    const result = new DollyBuffer(size);
    result.fill(fill);
    return result;
  }
  static allocUnsafe(size) { return new DollyBuffer(size); }
  static isBuffer(value) { return value instanceof DollyBuffer; }
  static byteLength(value) { return Dolly.encode(String(value)).length; }
  static concat(values, length) {
    const size = length ?? values.reduce((sum, value) => sum + value.length, 0);
    const result = new DollyBuffer(size);
    let offset = 0;
    for (const value of values) {
      const count = Math.min(value.length, size - offset);
      result.set(value.subarray(0, count), offset);
      offset += count;
      if (offset >= size) break;
    }
    return result;
  }
  toString(encoding = "utf8", start = 0, end = this.length) {
    const bytes = this.subarray(start, end);
    if (encoding === "base64") return btoa(bytesToBinary(bytes));
    if (encoding === "hex") return [...bytes].map((byte) => byte.toString(16).padStart(2, "0")).join("");
    return new TextDecoder("utf-8", { ignoreBOM: true }).decode(bytes);
  }
}

globalThis.Buffer = DollyBuffer;

function randomUUID() {
  const bytes = Dolly.random(16);
  bytes[6] = (bytes[6] & 15) | 64;
  bytes[8] = (bytes[8] & 63) | 128;
  const hex = [...bytes].map((byte) => byte.toString(16).padStart(2, "0")).join("");
  return `${hex.slice(0, 8)}-${hex.slice(8, 12)}-${hex.slice(12, 16)}-${hex.slice(16, 20)}-${hex.slice(20)}`;
}

globalThis.crypto = {
  getRandomValues(array) {
    const bytes = Dolly.random(array.byteLength);
    new Uint8Array(array.buffer, array.byteOffset, array.byteLength).set(bytes);
    return array;
  },
  randomUUID,
};

function decodeUrlComponent(value) {
  try {
    return decodeURIComponent(String(value).replace(/\+/g, " "));
  } catch {
    return String(value);
  }
}

function encodeUrlComponent(value) {
  return encodeURIComponent(String(value)).replace(/%20/g, "+");
}

class DollyURLSearchParams {
  #entries = [];
  #onChange;

  constructor(init = "", onChange = undefined) {
    this.#onChange = onChange;
    if (typeof init === "string") {
      const query = init.startsWith("?") ? init.slice(1) : init;
      for (const field of query.split("&")) {
        if (!field) continue;
        const equals = field.indexOf("=");
        const name = equals < 0 ? field : field.slice(0, equals);
        const value = equals < 0 ? "" : field.slice(equals + 1);
        this.#entries.push([decodeUrlComponent(name), decodeUrlComponent(value)]);
      }
    } else if (init instanceof DollyURLSearchParams || init?.[Symbol.iterator]) {
      for (const pair of init) this.#entries.push([String(pair[0]), String(pair[1])]);
    } else if (init) {
      for (const [name, value] of Object.entries(init)) {
        this.#entries.push([String(name), String(value)]);
      }
    }
  }

  #changed() { this.#onChange?.(this.toString()); }
  append(name, value) { this.#entries.push([String(name), String(value)]); this.#changed(); }
  delete(name, value = undefined) {
    name = String(name);
    this.#entries = this.#entries.filter(([entryName, entryValue]) =>
      entryName !== name || (value !== undefined && entryValue !== String(value)));
    this.#changed();
  }
  get(name) { return this.#entries.find(([entryName]) => entryName === String(name))?.[1] ?? null; }
  getAll(name) { return this.#entries.filter(([entryName]) => entryName === String(name)).map(([, value]) => value); }
  has(name, value = undefined) {
    return this.#entries.some(([entryName, entryValue]) =>
      entryName === String(name) && (value === undefined || entryValue === String(value)));
  }
  set(name, value) {
    name = String(name);
    value = String(value);
    const first = this.#entries.findIndex(([entryName]) => entryName === name);
    this.#entries = this.#entries.filter(([entryName]) => entryName !== name);
    this.#entries.splice(first < 0 ? this.#entries.length : first, 0, [name, value]);
    this.#changed();
  }
  sort() { this.#entries.sort(([a], [b]) => a.localeCompare(b)); this.#changed(); }
  entries() { return this.#entries[Symbol.iterator](); }
  keys() { return this.#entries.map(([name]) => name)[Symbol.iterator](); }
  values() { return this.#entries.map(([, value]) => value)[Symbol.iterator](); }
  forEach(callback, thisArg) {
    for (const [name, value] of this.#entries) callback.call(thisArg, value, name, this);
  }
  toString() {
    return this.#entries.map(([name, value]) =>
      `${encodeUrlComponent(name)}=${encodeUrlComponent(value)}`).join("&");
  }
  [Symbol.iterator]() { return this.entries(); }
}

function normalizeUrlPath(path) {
  const absolute = path.startsWith("/");
  const trailingSlash = path.endsWith("/");
  const parts = [];
  for (const part of path.split("/")) {
    if (!part || part === ".") continue;
    if (part === "..") parts.pop();
    else parts.push(part);
  }
  let result = `${absolute ? "/" : ""}${parts.join("/")}`;
  if (trailingSlash && result !== "/") result += "/";
  return result || (absolute ? "/" : "");
}

class DollyURL {
  #protocol = "";
  #username = "";
  #password = "";
  #hostname = "";
  #port = "";
  #pathname = "";
  #search = "";
  #hash = "";
  #hasAuthority = false;

  constructor(input, base = undefined) {
    let value = String(input);
    if (!/^[A-Za-z][A-Za-z0-9+.-]*:/.test(value)) {
      if (base === undefined) throw new TypeError(`Invalid URL: ${value}`);
      const parent = base instanceof DollyURL ? base : new DollyURL(base);
      if (value.startsWith("//")) {
        value = `${parent.protocol}${value}`;
      } else if (value.startsWith("#")) {
        value = `${parent.href.split("#")[0]}${value}`;
      } else if (value.startsWith("?")) {
        value = `${parent.origin}${parent.pathname}${value}`;
      } else {
        const suffix = value.match(/^([^?#]*)(\?[^#]*)?(#.*)?$/);
        const relativePath = suffix?.[1] ?? "";
        const path = relativePath.startsWith("/")
          ? relativePath
          : `${parent.pathname.slice(0, parent.pathname.lastIndexOf("/") + 1)}${relativePath}`;
        value = `${parent.origin}${normalizeUrlPath(path)}${suffix?.[2] ?? ""}${suffix?.[3] ?? ""}`;
      }
    }

    const match = value.match(/^([A-Za-z][A-Za-z0-9+.-]*:)(?:\/\/([^/?#]*))?([^?#]*)(\?[^#]*)?(#.*)?$/);
    if (!match) throw new TypeError(`Invalid URL: ${value}`);
    this.#protocol = match[1].toLowerCase();
    this.#hasAuthority = match[2] !== undefined;
    this.#pathname = normalizeUrlPath(match[3] || (this.#hasAuthority ? "/" : ""));
    this.#search = match[4] ?? "";
    this.#hash = match[5] ?? "";

    let authority = match[2] ?? "";
    const at = authority.lastIndexOf("@");
    if (at >= 0) {
      const userInfo = authority.slice(0, at);
      authority = authority.slice(at + 1);
      const colon = userInfo.indexOf(":");
      this.#username = decodeURIComponent(colon < 0 ? userInfo : userInfo.slice(0, colon));
      this.#password = decodeURIComponent(colon < 0 ? "" : userInfo.slice(colon + 1));
    }
    if (authority.startsWith("[")) {
      const bracket = authority.indexOf("]");
      if (bracket < 0) throw new TypeError(`Invalid URL: ${value}`);
      this.#hostname = authority.slice(0, bracket + 1).toLowerCase();
      this.#port = authority[bracket + 1] === ":" ? authority.slice(bracket + 2) : "";
    } else {
      const colon = authority.lastIndexOf(":");
      this.#hostname = (colon >= 0 ? authority.slice(0, colon) : authority).toLowerCase();
      this.#port = colon >= 0 ? authority.slice(colon + 1) : "";
    }
  }

  static canParse(input, base = undefined) {
    try { new DollyURL(input, base); return true; } catch { return false; }
  }
  static parse(input, base = undefined) {
    try { return new DollyURL(input, base); } catch { return null; }
  }
  get protocol() { return this.#protocol; }
  set protocol(value) { this.#protocol = `${String(value).replace(/:$/, "")}:`.toLowerCase(); }
  get username() { return this.#username; }
  set username(value) { this.#username = String(value); }
  get password() { return this.#password; }
  set password(value) { this.#password = String(value); }
  get hostname() { return this.#hostname; }
  set hostname(value) { this.#hostname = String(value).toLowerCase(); }
  get port() { return this.#port; }
  set port(value) { this.#port = String(value); }
  get host() { return `${this.#hostname}${this.#port ? `:${this.#port}` : ""}`; }
  set host(value) {
    const parsed = new DollyURL(`${this.#protocol}//${String(value)}/`);
    this.#hostname = parsed.hostname;
    this.#port = parsed.port;
  }
  get pathname() { return this.#pathname; }
  set pathname(value) { this.#pathname = normalizeUrlPath(String(value)); }
  get search() { return this.#search; }
  set search(value) {
    value = String(value);
    this.#search = !value ? "" : (value.startsWith("?") ? value : `?${value}`);
  }
  get searchParams() {
    return new DollyURLSearchParams(this.#search, (value) => { this.#search = value ? `?${value}` : ""; });
  }
  get hash() { return this.#hash; }
  set hash(value) {
    value = String(value);
    this.#hash = !value ? "" : (value.startsWith("#") ? value : `#${value}`);
  }
  get origin() {
    return this.#hasAuthority ? `${this.#protocol}//${this.host}` : "null";
  }
  get href() {
    const userInfo = this.#username
      ? `${encodeURIComponent(this.#username)}${this.#password ? `:${encodeURIComponent(this.#password)}` : ""}@`
      : "";
    const authority = this.#hasAuthority ? `//${userInfo}${this.host}` : "";
    return `${this.#protocol}${authority}${this.#pathname}${this.#search}${this.#hash}`;
  }
  set href(value) {
    const parsed = new DollyURL(value);
    this.#protocol = parsed.#protocol;
    this.#username = parsed.#username;
    this.#password = parsed.#password;
    this.#hostname = parsed.#hostname;
    this.#port = parsed.#port;
    this.#pathname = parsed.#pathname;
    this.#search = parsed.#search;
    this.#hash = parsed.#hash;
    this.#hasAuthority = parsed.#hasAuthority;
  }
  toString() { return this.href; }
  toJSON() { return this.href; }
}

globalThis.URLSearchParams = DollyURLSearchParams;
globalThis.URL = DollyURL;

// The OpenAI-compatible client checks for FormData even for ordinary JSON
// requests. Dolly does not expose multipart uploads yet, but defining the
// nominal type keeps that feature test side-effect free.
globalThis.FormData = class DollyFormData {};

class DollyHeaders {
  #values = new Map();
  constructor(init = undefined) {
    if (init instanceof DollyHeaders) {
      for (const [name, value] of init) this.append(name, value);
    } else if (Array.isArray(init)) {
      for (const [name, value] of init) this.append(name, value);
    } else if (init) {
      for (const [name, value] of Object.entries(init)) this.append(name, value);
    }
  }
  append(name, value) {
    name = String(name).toLowerCase();
    value = String(value);
    const previous = this.#values.get(name);
    this.#values.set(name, previous === undefined ? value : `${previous}, ${value}`);
  }
  set(name, value) { this.#values.set(String(name).toLowerCase(), String(value)); }
  get(name) { return this.#values.get(String(name).toLowerCase()) ?? null; }
  has(name) { return this.#values.has(String(name).toLowerCase()); }
  delete(name) { return this.#values.delete(String(name).toLowerCase()); }
  entries() { return this.#values.entries(); }
  keys() { return this.#values.keys(); }
  values() { return this.#values.values(); }
  forEach(callback, thisArg) {
    for (const [name, value] of this.#values) callback.call(thisArg, value, name, this);
  }
  [Symbol.iterator]() { return this.entries(); }
}

function parseResponseHeaders(block) {
  const headers = new DollyHeaders();
  for (const line of String(block).split(/\r?\n/)) {
    const colon = line.indexOf(":");
    if (colon > 0 && !line.startsWith("HTTP/")) {
      headers.append(line.slice(0, colon).trim(), line.slice(colon + 1).trim());
    }
  }
  return headers;
}

class DollyResponse {
  constructor(body = null, init = {}) {
    this.status = Number(init.status ?? 200);
    if (!Number.isInteger(this.status) || this.status < 200 || this.status > 599) {
      throw new RangeError("invalid response status");
    }
    this.statusText = String(init.statusText ?? "");
    if (/[^\t\x20-\x7e\x80-\xff]/.test(this.statusText)) throw new TypeError("invalid response status text");
    if (body !== null && [204, 205, 304].includes(this.status)) throw new TypeError("response status forbids a body");
    this.ok = this.status >= 200 && this.status < 300;
    this.url = "";
    this.redirected = false;
    this.type = "default";
    this.headers = new DollyHeaders(init.headers);
    if (body !== null && !(body instanceof ReadableStream)) {
      let bytes, contentType;
      if (ArrayBuffer.isView(body)) bytes = new Uint8Array(body.buffer, body.byteOffset, body.byteLength).slice();
      else if (body instanceof ArrayBuffer) bytes = new Uint8Array(body.slice(0));
      else {
        bytes = new TextEncoder().encode(String(body));
        contentType = body instanceof URLSearchParams ? "application/x-www-form-urlencoded;charset=UTF-8" : "text/plain;charset=UTF-8";
      }
      if (contentType && !this.headers.has("content-type")) this.headers.set("content-type", contentType);
      body = new ReadableStream({ start(controller) { controller.enqueue(bytes); controller.close(); } });
    }
    this.body = body;
    this.bodyUsed = false;
  }
  async #consume() {
    if (this.body === null) return new Uint8Array();
    if (this.bodyUsed) throw new TypeError("response body was already consumed");
    this.bodyUsed = true;
    const chunks = [];
    let length = 0;
    const reader = this.body.getReader();
    for (;;) {
      const item = await reader.read();
      if (item.done) break;
      const bytes = item.value instanceof Uint8Array
        ? item.value : new Uint8Array(item.value);
      chunks.push(bytes);
      length += bytes.length;
    }
    const result = new Uint8Array(length);
    let offset = 0;
    for (const bytes of chunks) {
      result.set(bytes, offset);
      offset += bytes.length;
    }
    return result;
  }
  async text() { return new TextDecoder().decode(await this.#consume()); }
  async json() { return JSON.parse(await this.text()); }
  async arrayBuffer() {
    const bytes = await this.#consume();
    return bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength);
  }
  clone() { throw new TypeError("Janis cannot clone a streaming response"); }
}

globalThis.Headers = DollyHeaders;
globalThis.Response = DollyResponse;
const pendingHttp = new Set();

function releaseHttp(request, cancel = false) {
  pendingHttp.delete(request);
  request.signal?.removeEventListener("abort", request.abort);
  if (cancel && request.sequence !== null) {
    try { Dolly.httpCancel(request.sequence); }
    catch (error) { if (error.code !== "ESTALE") throw error; }
  }
}

function failHttp(request, error, cancel = true) {
  try { releaseHttp(request, cancel); }
  finally {
    if (request.resolved) request.controller.error(error);
    else request.reject(error);
  }
}

function resolveHttpHeaders(request) {
  if (request.resolved) return;
  request.resolved = true;
  const body = request.method === "HEAD" || [204, 205, 304].includes(request.status) ? null : request.body;
  const response = new DollyResponse(body, {
    status: request.status,
    headers: parseResponseHeaders(request.headers),
  });
  response.url = request.effectiveUrl || request.requestUrl;
  response.type = "basic";
  request.resolve(response);
}

// Polling never crosses the browser boundary itself: it only consumes the
// next record already published in shared Wasm memory by dolly_http_dispatch.
// Janis calls this hook between QuickJS microtask batches, which lets timers,
// input, and streamed response chunks make progress in one synchronous worker.
globalThis.__dollyHttpPump = () => {
  for (const request of pendingHttp) {
    if (request.sequence === null) {
      try {
        request.sequence = Dolly.httpStart(request.method, request.requestUrl,
          request.headerBlock, request.requestBody, request.followRedirects);
        request.requestBody = null;
      } catch (error) {
        // Keep polling active transfers while admission waits for pool capacity.
        // Retry on a later event-loop turn; queued aborts remain immediate.
        if (error.code === "EBUSY") continue;
        failHttp(request, error);
        continue;
      }
    }
    let chunk;
    try {
      chunk = Dolly.httpPoll(request.sequence);
    } catch (error) {
      failHttp(request, error);
      continue;
    }
    if (chunk === null) continue;
    request.status = chunk.status;
    if (chunk.kind === 1) {
      request.effectiveUrl += Dolly.decode(chunk.data);
    } else if (chunk.kind === 2) {
      const line = Dolly.decode(chunk.data);
      request.headers += line;
      if (line === "\r\n" || line === "\n" || line === "") {
        resolveHttpHeaders(request);
      }
    } else if (chunk.kind === 3 && chunk.data.length !== 0) {
      resolveHttpHeaders(request);
      request.controller.enqueue(chunk.data);
    }
    if (chunk.eof) {
      resolveHttpHeaders(request);
      request.controller.close();
      releaseHttp(request);
    }
  }
  return pendingHttp.size !== 0;
};

globalThis.fetch = (input, init = {}) => {
  const url = typeof input === "string" ? input : String(input.url ?? input);
  const method = String(init.method ?? input.method ?? "GET").toUpperCase();
  const headers = new DollyHeaders(input.headers);
  if (init.headers) {
    for (const [name, value] of new DollyHeaders(init.headers)) headers.set(name, value);
  }
  let body = init.body ?? input.body ?? null;
  if (ArrayBuffer.isView(body)) {
    body = new Uint8Array(body.buffer, body.byteOffset, body.byteLength).slice();
  } else if (body instanceof ArrayBuffer) {
    body = new Uint8Array(body.slice(0));
  } else if (body !== null) {
    body = new TextEncoder().encode(String(body));
  }
  const headerBlock = [...headers].map(([name, value]) => `${name}: ${value}\r\n`).join("");
  const signal = init.signal === undefined ? input.signal : init.signal;
  // The broker either follows redirects or fails them; it never exposes one.
  const redirect = init.redirect ?? input.redirect ?? "follow";
  if (redirect !== "follow" && redirect !== "error") {
    return Promise.reject(new TypeError(`Janis fetch does not support redirect: "${redirect}"`));
  }
  return new Promise((resolve, reject) => {
    if (signal?.aborted) {
      reject(signal.reason);
      return;
    }
    let controller, request;
    const stream = new ReadableStream({
      start(value) { controller = value; },
      cancel() { if (pendingHttp.has(request)) releaseHttp(request, true); },
    });
    request = {
      sequence: null,
      method,
      headerBlock,
      requestBody: body,
      followRedirects: redirect === "follow",
      resolve,
      reject,
      controller,
      body: stream,
      requestUrl: url,
      effectiveUrl: "",
      status: 0,
      headers: "",
      resolved: false,
      signal,
      abort: () => failHttp(request, signal.reason),
    };
    pendingHttp.add(request);
    signal?.addEventListener("abort", request.abort);
  });
};
