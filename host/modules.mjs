import { hostRequirement, hostRequirements } from "./requirements.mjs";
import { DOLLY_ERRNO as E } from "../page/process-constants.mjs";

// A page's host modules, from the URLs of their manifests. The embedding, trusted
// code, names them; images select no JS or Worker URLs, and each module's provider
// is the file its manifest names. A runtime is a module that provides the kernel
// (README.md); an image declares exactly one, by the same line as any module.
export async function hostRegistry(urls) {
  const definitions = await Promise.all(urls.map(async url => {
    const { default: manifest } = await import(url, { with: { type: "json" } });
    const contract = Object.freeze({ ...manifest, url });
    // A module's provider is imported when the page or a Worker first needs it:
    // its module attached or admitted, or a session route's boot selected.
    let provider;
    return { contract, provider: () => provider ??= import(new URL(contract.host, url).href) };
  }));
  const byName = new Map(), owners = new Map();
  for (const module of definitions) {
    if (byName.has(module.contract.name)) throw new Error(`duplicate host module: ${module.contract.name}`);
    byName.set(module.contract.name, module);
    for (const name of module.contract.imports) {
      if (owners.has(name)) throw new Error(`duplicate host import owner: ${name}`);
      owners.set(name, module.contract.name);
    }
  }
  const contracts = Object.freeze(definitions.map(module => module.contract));
  const requirementsOf = keep => Object.freeze(contracts.filter(keep).map(({ name, version }) => `${name}@${version}`));
  const runtimes = requirementsOf(contract => contract.provides === "kernel");
  // What a build enables beside the runtime its image declares: the modules
  // whose manifests say `build` (README.md).
  const buildHost = requirementsOf(contract => contract.build);
  const registry = { byName, owners, contracts, runtimes };
  return Object.freeze({
    urls: Object.freeze([...urls]),
    has: value => byName.get(hostRequirement(value).name)?.contract.version === hostRequirement(value).version,
    buildHostFor: declared => [...declared.filter(value => runtimes.includes(value)), ...buildHost],
    load: values => loadProviders(byName, values),
    selectBoot: route => selectBoot(definitions, route),
    createHost: (...values) => createHost(registry, ...values),
  });
}

// A module may select what a session route boots, as a saved session names its
// image: at most one does, and the page then requires it. The selection carries
// the image, a bootstrap label, the custom image record it restores and the
// module's configuration, keyed for createHost.
async function selectBoot(definitions, route) {
  if (!route.loadSession) return null;
  let selection = null;
  for (const module of definitions) {
    const selected = await (await module.provider()).boot?.(route);
    if (!selected) continue;
    if (selection) throw new Error("two host modules selected the boot");
    const { name, version } = module.contract;
    selection = { ...selected, module: `${name}@${version}`, configuration: { [name]: selected.configuration } };
  }
  return selection;
}

// The providers of these modules and their dependencies start loading together; createHost
// attaches them in order.
function loadProviders(byName, values, seen = new Set()) {
  for (const value of values) {
    const { name, version } = hostRequirement(value), module = byName.get(name);
    if (seen.has(name) || module?.contract.version !== version) continue;
    seen.add(name);
    module.provider().catch(() => {});
    loadProviders(byName, module.contract.dependencies, seen);
  }
}

async function createHost({ byName, owners, contracts, runtimes }, side, enabled,
  { send: post, resources = {}, configuration = {} } = {}) {
  if (!["browser", "worker"].includes(side)) throw new TypeError("invalid host side");
  const selected = hostRequirements(enabled), instances = new Map(), reasons = new Map(), messages = new Map();
  // A message goes after what a module would report of the page only at its next frame (display@0's
  // canvas, which a ResizeObserver reports then): a command it starts reads the page as it was laid
  // out when the message was sent.
  const send = (message, transfers) => {
    for (const instance of instances.values()) instance.beforeSend?.();
    post(message, transfers);
  };
  // The kernel is the one requested module that provides it; a module others
  // only depend on does not make it one.
  const kernels = selected.filter(value => runtimes.includes(value));
  const started = new Set(), pending = new Map(), transfers = [], config = {};
  // nena@0: the acknowledgements of the Worker's side of a switch, the
  // switches in order, the context its providers start with and whether the
  // image ENTRY has started.
  const switched = new Map();
  let switching = Promise.resolve(), startContext, entryContext;
  // The page API (window.__dolly) by property descriptor, so module getters
  // stay live.
  const page = {};
  // What executables may require: name@version -> the ABI digest its provider
  // implements, for exactly the modules the image declares (see admit) and
  // those its session enabled since (nena@0).
  const admittedAbi = new Map();
  let disposed = false;
  // ask(message) sends a message to the other side and resolves to what its
  // handler returns there (or rejects with what it throws).
  const answers = new Map();
  let asked = 0;
  const ask = (message, transfers = []) => new Promise((resolve, reject) => {
    if (disposed) return reject(new Error("host providers closed"));
    answers.set(++asked, { resolve, reject });
    send({ ...message, answer: asked }, transfers);
  });
  function requireModules(requirements) {
    for (const value of hostRequirements(requirements)) {
      const { name, version } = hostRequirement(value), module = byName.get(name);
      const reason = !module ? "unknown host module" : module.contract.version !== version
        ? `host provides ABI ${module.contract.version}` : reasons.get(name) ?? (!instances.has(name) ? "not enabled by the host" : null);
      if (reason) throw new Error(`Required host module ${value} is unavailable: ${reason}`);
    }
  }
  const get = name => instances.get(name);
  // Page UI across modules: the page's own (resources.claimsKey) or the first
  // module that claims a key event takes it from the guest's input and may act
  // on it; a module drawing over the display canvas reports the pixel size of its frame.
  function claimsKey(event) {
    if (resources.claimsKey?.(event)) return true;
    for (const instance of instances.values()) {
      const claim = instance.claimsKey?.(event);
      if (claim) return claim;
    }
    return false;
  }
  // The page's own actions that a key chord has elsewhere, as buttons { label, press } for input@0's bar on a phone.
  const pageButtons = () => [...instances.values()].map(instance => instance.pageButton?.()).filter(Boolean);
  // The frame's size in pixels: a module drawing over the display canvas reports its own. On the page it is the
  // frame its canvas shows, in the Worker the one last published, which the page's canvas follows later.
  const frameSize = () => [...instances.values()].find(instance => instance.surfaceSize)?.surfaceSize ??
    resources.canvas ?? get("display")?.publishedSize;
  // A pointer's position in pixels of the frame shown, which the canvas fits
  // within its box at the frame's own shape, centred (object-fit: contain): the
  // display's canvas's box, which a module's canvas over it shares (page/browser.mjs),
  // as the page's view of it (input@0's zoom) shows it.
  function framePoint({ clientX, clientY }) {
    const bounds = resources.canvas.getBoundingClientRect(), { width, height } = frameSize();
    const scale = Math.min(bounds.width / width, bounds.height / height);
    if (!(scale > 0)) return { x: 0, y: 0 };
    return { x: (clientX - bounds.left - (bounds.width - width * scale) / 2) / scale,
      y: (clientY - bounds.top - (bounds.height - height * scale) / 2) / scale };
  }
  async function attach(value, visiting = new Set(), checked = false) {
    const { name, version } = hostRequirement(value), module = byName.get(name);
    if (instances.has(name) || reasons.has(name)) return;
    if (!module || version !== module.contract.version) {
      reasons.set(name, !module ? "unknown host module" : `host provides ABI ${module.contract.version}`); return;
    }
    if (visiting.has(name)) throw new Error(`host module dependency cycle: ${name}`);
    visiting.add(name);
    for (const dependency of module.contract.dependencies) await attach(dependency, visiting);
    visiting.delete(name);
    try { requireModules(module.contract.dependencies); }
    catch (error) { reasons.set(name, error.message); return; }
    const provider = await module.provider();
    if (side === "browser" && !checked) {
      const reason = await provider.check?.(resources);
      if (reason) { reasons.set(name, reason); return; }
    }
    const dependency = name => {
      if (!module.contract.dependencies.some(value => hostRequirement(value).name === name)) {
        throw new Error(`${module.contract.name} accessed undeclared dependency ${name}`);
      }
      return get(name);
    };
    // `switched`: the page enabled the module after boot (nena@0), not the image.
    const instance = provider[side]?.({ ...resources, switched: checked, send, ask, get: dependency,
      service: () => { for (const instance of instances.values()) instance.service?.(); },
      claimsKey, pageButtons, framePoint, frameSize, expectFrame: () => get("display")?.expectFrame(),
      abi: admittedAbi, modules: module.contract.switches && side === "browser" ? { list, enable, disable } : undefined,
      configuration: configuration[name] ?? {} }) ?? {};
    instances.set(name, instance);
    for (const [type, handler] of Object.entries(instance.messages ?? {})) {
      if (messages.has(type)) throw new Error(`duplicate host message: ${type}`);
      messages.set(type, handler);
    }
    config[name] = instance.configuration ?? {};
    transfers.push(...instance.transfers ?? []);
    for (const [key, descriptor] of Object.entries(Object.getOwnPropertyDescriptors(instance.page ?? {}))) {
      if (key in page) throw new Error(`duplicate page API member: ${key}`);
      Object.defineProperty(page, key, descriptor);
    }
  }
  // What attach registered for one module, undone. Its provider lets go first,
  // as when the page ends, and then of what a runtime that goes on must not
  // keep: a service it registered, the thread provider.
  function detach(name) {
    const instance = instances.get(name);
    instance.dispose?.();
    instance.disabled?.();
    for (const type of Object.keys(instance.messages ?? {})) messages.delete(type);
    for (const key of Object.keys(instance.page ?? {})) delete page[key];
    delete config[name];
    instances.delete(name);
    started.delete(name);
    admittedAbi.delete(`${name}@${byName.get(name).contract.version}`);
  }
  // The Worker's side of a module starts once; a descriptor it returns is the
  // page side's to acknowledge.
  async function startProvider(name, instance, context) {
    if (started.has(name)) throw new Error(`host provider ${name} initialized twice`);
    started.add(name);
    const descriptor = await instance.start(context);
    if (descriptor === undefined) return;
    await new Promise((resolve, reject) => {
      const timer = setTimeout(() => { pending.delete(name); reject(new Error(`host provider ${name} did not acknowledge initialization`)); }, 10_000);
      pending.set(name, { resolve: () => { clearTimeout(timer); resolve(); }, reject: error => { clearTimeout(timer); reject(error); } });
      send({ type: "host-ready", module: name, descriptor });
    });
  }
  // Switching a module after boot, for the page side of the one module whose
  // manifest says `switches` (nena@0): an image without that module has no
  // caller, so its set stays what the page chose.
  // The page decides and goes first when enabling, last when disabling; the
  // Worker's side follows by message. Each resolves to null, or to one line
  // saying why not. A module whose manifest says `fixed` is never switched;
  // a module an enabled one depends on is not disabled.
  const requirementOf = ({ name, version }) => `${name}@${version}`;
  const list = () => contracts.map(contract => ({ name: contract.name, version: contract.version,
    gives: contract.gives ?? "", fixed: contract.fixed ?? "", enabled: instances.has(contract.name),
    declared: selected.includes(requirementOf(contract)) }));
  // Enabling hands the Worker's side what boot would have: the page side's
  // configuration and what it transfers, such as a canvas.
  const workerSwitch = (value, enabling, name = hostRequirement(value).name) => new Promise(resolve => {
    switched.set(value, resolve);
    if (enabling) send({ type: "host-switch", module: value, enabling, configuration: config[name] }, instances.get(name).transfers ?? []);
    else send({ type: "host-switch", module: value, enabling });
  });
  const serially = task => switching = switching.then(task, task);
  const enable = value => serially(async () => {
    const { name, version } = hostRequirement(value), module = byName.get(name);
    if (!module || module.contract.version !== version) return "this page has no such host module";
    if (instances.has(name)) return null;
    if (module.contract.fixed) return `fixed: ${module.contract.fixed}`;
    const missing = module.contract.dependencies.find(dependency => !instances.has(hostRequirement(dependency).name));
    if (missing) return `it needs ${missing}`;
    reasons.delete(name);
    try {
      // A browser that never answers a module's check must not hold every
      // later switch: after five seconds the switch is refused and the check
      // told so, that an answer coming later shows nothing on the page.
      const abandoned = new AbortController(), timer = setTimeout(() => abandoned.abort(), 5000);
      const unavailable = await Promise.race([(await module.provider()).check?.({ ...resources, signal: abandoned.signal }), new Promise(resolve =>
        abandoned.signal.addEventListener("abort", () => resolve("the browser did not answer in time")))]);
      clearTimeout(timer);
      if (unavailable) return unavailable;
      await attach(value, new Set(), true);
      if (!instances.has(name)) return reasons.get(name);
      const refusal = await workerSwitch(value, true);
      if (refusal) { detach(name); return refusal; }
      if (entryContext) await instances.get(name).entryStarted?.(entryContext);
    } catch (error) {
      if (instances.has(name)) { await workerSwitch(value, false); detach(name); }
      return error.message;
    }
    return null;
  });
  const disable = value => serially(async () => {
    const { name, version } = hostRequirement(value), module = byName.get(name);
    if (!module || module.contract.version !== version) return "this page has no such host module";
    if (!instances.has(name)) return null;
    if (module.contract.fixed) return `fixed: ${module.contract.fixed}`;
    const dependent = [...instances.keys()].map(other => byName.get(other).contract)
      .find(contract => contract.dependencies.some(dependency => hostRequirement(dependency).name === name));
    if (dependent) return `${requirementOf(dependent)} needs it`;
    const refusal = await workerSwitch(value, false);
    if (refusal) return refusal;
    detach(name);
    return null;
  });
  function dispose() {
    if (disposed) return;
    disposed = true;
    for (const wait of [...pending.values(), ...answers.values()]) wait.reject(new Error("host providers closed"));
    pending.clear();
    answers.clear();
    for (const instance of [...instances.values()].reverse()) instance.dispose?.();
  }
  try {
    loadProviders(byName, selected);
    for (const value of selected) await attach(value);
    if (kernels.length !== 1) {
      // A requested module this page lacks may be the runtime the image declares.
      requireModules(selected);
      throw new Error(kernels.length ? `${kernels.join(" and ")} both provide the kernel`
        : `no enabled host module provides the kernel: add REQUIRES HOST ${runtimes.join(" or ")}`);
    }
    requireModules(kernels);
  } catch (error) { dispose(); throw error; }
  const kernel = hostRequirement(kernels[0]).name;
  return {
    transfers, configuration: config, page,
    kernel: instances.get(kernel),
    get enabled() { return [...instances.keys()].map(name => requirementOf(byName.get(name).contract)); },
    require: requireModules, dispose,
    // Executables may use only the modules the image declares. A declared module
    // this host does not enable (a build host) answers its calls with ENOSYS.
    async admit(requirements) {
      const admitted = new Map();
      for (const value of hostRequirements(requirements)) {
        const { name, version } = hostRequirement(value), module = byName.get(name);
        const digest = module?.contract.version === version ? (await module.provider()).digest : undefined;
        if (digest) admitted.set(value, digest);
      }
      admittedAbi.clear();
      for (const [value, digest] of admitted) admittedAbi.set(value, digest);
    },
    // The Worker asks this before it restores the image: a module that restores
    // the whole filesystem itself (a saved session, host/snapshot) says so, and
    // no image is loaded.
    async restoreFilesystem(context) {
      for (const instance of instances.values()) if (await instance.restoreFilesystem?.(context)) return true;
      return false;
    },
    // Whether restoreFilesystem will restore one, known from the configuration,
    // before a kernel exists.
    restoresFilesystem() {
      return [...instances.values()].some(instance => instance.restoresFilesystem?.());
    },
    // The Worker calls this after restoring the system image and before starting
    // image-phase modules, in registry order.
    async imageRestored(context) {
      for (const instance of instances.values()) await instance.imageRestored?.(context);
    },
    // The page calls this once the image ENTRY may run, right before it lets
    // the Worker start it: modules may then show their UI and admit services.
    entryStarted(context) {
      entryContext = context;
      return Promise.all([...instances.values()].map(instance => instance.entryStarted?.(context)));
    },
    // The page asks this when the image has ended, before it lets go of the
    // modules: the links ({ text, href }) each one offers beside "start again".
    ended: () => [...instances.values()].flatMap(instance => instance.ended?.() ?? []),
    // The kernel's whole import object: each import is the binding of the
    // module whose manifest owns it.
    imports(module) {
      const imports = {};
      for (const entry of WebAssembly.Module.imports(module)) {
        const name = `${entry.module}.${entry.name}`, owner = owners.get(name);
        // The import of a module this page does not have answers as a disabled one does.
        if (!owner) { (imports[entry.module] ??= {})[entry.name] = () => -E.ENOSYS; continue; }
        const binding = instances.has(owner) ? instances.get(owner).bindings?.[name] : () => -E.ENOSYS;
        if (binding === undefined) throw new Error(`missing host binding: ${name}`);
        // The kernel is instantiated once. An import of a module that can be
        // switched asks at each call who answers it now; a disabled one is ENOSYS.
        (imports[entry.module] ??= {})[entry.name] = byName.get(owner).contract.fixed ? binding
          : (...values) => instances.has(owner) ? instances.get(owner).bindings[name](...values) : -E.ENOSYS;
      }
      return imports;
    },
    async handle(message) {
      if (disposed) return false;
      if (message.type === "host-ready-ack" && side === "worker") {
        const wait = pending.get(message.module);
        if (!wait) throw new Error("unexpected host acknowledgement");
        pending.delete(message.module);
        if (message.error) wait.reject(new Error(message.error)); else wait.resolve();
        return true;
      }
      if (message.type === "host-ready" && side === "browser") {
        try {
          const instance = get(message.module);
          if (!instance?.start || started.has(message.module)) throw new Error("invalid host provider handshake");
          started.add(message.module);
          await instance.start(message.descriptor);
          send({ type: "host-ready-ack", module: message.module });
        } catch (error) {
          send({ type: "host-ready-ack", module: message.module, error: error.message });
          throw error;
        }
        return true;
      }
      if (message.type === "host-switch" && side === "worker") {
        const { name } = hostRequirement(message.module);
        let refusal = null;
        try {
          if (message.enabling) {
            configuration[name] = message.configuration;
            reasons.delete(name);
            await attach(message.module);
            const instance = instances.get(name);
            if (!instance) throw new Error(reasons.get(name));
            if (instance.start) await startProvider(name, instance, startContext);
            const { digest } = await byName.get(name).provider();
            if (digest) admittedAbi.set(message.module, digest);
          } else if (instances.has(name)) detach(name);
        } catch (error) {
          if (instances.has(name)) detach(name);
          refusal = error.message;
        }
        send({ type: "host-switch-ack", module: message.module, refusal });
        return true;
      }
      if (message.type === "host-switch-ack" && side === "browser") {
        switched.get(message.module)?.(message.refusal);
        switched.delete(message.module);
        return true;
      }
      if (message.type === "host-answer") {
        const waiting = answers.get(message.answer);
        answers.delete(message.answer);
        if (message.error === undefined) waiting?.resolve(message.result); else waiting?.reject(new Error(message.error));
        return true;
      }
      const handler = messages.get(message.type);
      if (!handler) return false;
      if (message.answer === undefined) {
        await handler(message);
        return true;
      }
      try { send({ type: "host-answer", answer: message.answer, result: await handler(message) }); }
      catch (error) { send({ type: "host-answer", answer: message.answer, error: error.message }); }
      return true;
    },
    async start(phase, context) {
      if (side !== "worker" || disposed) throw new Error("host cannot initialize providers");
      startContext = context;
      for (const [name, instance] of [...instances]) {
        if (byName.get(name).contract.phase === phase && instance.start) await startProvider(name, instance, context);
      }
    },
  };
}
