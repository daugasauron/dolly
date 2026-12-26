// The page's HTTP policy: boot()'s `http` option, which judges every request of
// the guest's that leaves the page (page/network.mjs).
import { DOLLY_ERRNO } from "./process-constants.mjs";

export class HttpError extends Error {
  constructor(errno, message) { super(message); this.errno = errno; }
}

const credentialHeaderNames = new Set([
  "authorization",
  "cookie",
  "proxy-authorization",
  "x-api-key",
  "api-key",
  "x-goog-api-key",
]);

// Fetch owns these transport headers. Forwarding native libcurl values is not
// merely ineffective: engines disagree about whether to discard them or turn
// the request into a CORS preflight. In particular Firefox preflights a
// caller-supplied User-Agent, which makes otherwise CORS-enabled PyPI GETs
// fail. Normalize that browser variance at Dolly's broker boundary.
const browserOwnedTransportHeaderNames = new Set([
  "accept-encoding",
  "connection",
  "content-length",
  "host",
  "transfer-encoding",
  "user-agent",
]);

// What an ordinary request carries: under a hardened rule these and the
// headers the rule names leave the sandbox, and nothing else does, a token in
// a header of any other name included.
const ordinaryHeaderNames = new Set(["accept", "accept-language", "content-encoding", "content-language", "content-type",
  "range", "if-match", "if-none-match", "if-modified-since", "if-unmodified-since", "if-range",
  "cache-control", "pragma"]);

export function isDollyCredentialHeader(name) {
  return credentialHeaderNames.has(String(name).toLowerCase());
}

export function stripDollyBrowserOwnedHeaders(headers) {
  for (const name of browserOwnedTransportHeaderNames) headers.delete(name);
  return headers;
}

const defaultLimits = Object.freeze({
  // As much as the broker carries (dolly-http-0.wat, MAX_BODY).
  maxRequestBytes: 64 * 1024 * 1024,
  maxResponseBytes: Infinity,
  timeoutMilliseconds: 600_000,
});

// Timers wait at most this long; a longer timeout would fire early.
const longestTimeout = 2 ** 31 - 1;

function positiveInteger(value, fallback, name, maximum = Number.MAX_SAFE_INTEGER) {
  const result = value ?? fallback;
  if (!Number.isSafeInteger(result) || result <= 0 || result > maximum) {
    throw new TypeError(`invalid Dolly HTTP policy ${name}`);
  }
  return result;
}

// A misspelt key would leave open what its writer means to close.
export function refuseUnknownKeys(value, known, name) {
  if (value === null || typeof value !== "object") throw new TypeError(`invalid Dolly ${name}`);
  const unknown = Object.keys(value).find(key => !known.includes(key));
  if (unknown !== undefined) throw new TypeError(`unknown key "${unknown}" in Dolly ${name}${known.length ? `; known: ${known.join(", ")}` : ""}`);
}

function headerNames(values = []) {
  return new Set(values.map((value) => {
    const name = String(value).toLowerCase();
    if (!/^[!#$%&'*+.^_`|~0-9a-z-]+$/.test(name)) {
      throw new TypeError(`invalid Dolly HTTP header name: ${name}`);
    }
    return name;
  }));
}

function normalizeRule(rule) {
  refuseUnknownKeys(rule, ["origin", "path", "pathPrefix", "methods", "credentialHeaders", "maxRequestBytes",
    "maxResponseBytes", "timeoutMilliseconds", "credential"], "HTTP policy rule");
  const origin = new URL(rule.origin).origin;
  if (origin !== rule.origin || !/^https?:$/.test(new URL(origin).protocol)) {
    throw new TypeError("Dolly HTTP policy origins must be exact HTTP(S) origins");
  }
  if (rule.path !== undefined && rule.pathPrefix !== undefined) {
    throw new TypeError("Dolly HTTP policy rules cannot combine path and pathPrefix");
  }
  const path = rule.path === undefined ? null : String(rule.path);
  const pathPrefix = rule.pathPrefix ?? "/";
  if (path !== null && !path.startsWith("/")) {
    throw new TypeError("Dolly HTTP policy paths must start with /");
  }
  if (typeof pathPrefix !== "string" || !pathPrefix.startsWith("/")) {
    throw new TypeError("Dolly HTTP policy path prefixes must start with /");
  }
  const methods = new Set((rule.methods ?? ["GET", "HEAD"]).map((method) => {
    if (typeof method !== "string" || !/^[A-Z]+$/.test(method)) {
      throw new TypeError("Dolly HTTP policy methods must be uppercase tokens");
    }
    return method;
  }));
  if (rule.credential !== undefined) {
    throw new TypeError(
      "Dolly HTTP credentials belong inside the sandbox; use credentialHeaders",
    );
  }
  return Object.freeze({
    origin,
    path,
    pathPrefix,
    methods,
    credentialHeaders: headerNames(rule.credentialHeaders),
    maxRequestBytes: positiveInteger(
      rule.maxRequestBytes,
      defaultLimits.maxRequestBytes,
      "maxRequestBytes",
    ),
    maxResponseBytes: rule.maxResponseBytes == null ? Infinity :
      positiveInteger(rule.maxResponseBytes, undefined, "maxResponseBytes"),
    timeoutMilliseconds: positiveInteger(
      rule.timeoutMilliseconds,
      defaultLimits.timeoutMilliseconds,
      "timeoutMilliseconds",
      longestTimeout,
    ),
  });
}

// Whole segments only: "/v1" admits "/v1" and "/v1/x", never "/v1-admin".
// Encoded separators could re-segment the path on the server, and a Java server (Tomcat, which
// Jira and Confluence run on) drops a segment's ";parameters" before it resolves "..": "/v1/..;/admin"
// is "/admin" there, and no dot segment to the browser's URL parser.
const ambiguousPath = /%(?:2f|5c)|\/(?:\.|%2e){1,2}(?:;|%3b)/i;
function pathWithin(pathname, prefix) {
  if (ambiguousPath.test(pathname)) return false;
  return pathname === prefix || pathname.startsWith(prefix.endsWith("/") ? prefix : `${prefix}/`);
}

// A relay is the embedding's transport for an origin whose responses the
// browser will not let a page read (no CORS headers). The policy still judges
// the real destination; an admitted request is then fetched from
// `through` + host + path + query. The relay sees the whole request, so it gets
// no credential header the embedding did not name for it.
function normalizeRelay(relay) {
  refuseUnknownKeys(relay, ["origin", "through", "credentialHeaders"], "HTTP relay");
  const origin = new URL(relay.origin).origin;
  const through = new URL(relay.through);
  if (origin !== relay.origin || !/^https?:$/.test(new URL(origin).protocol) ||
      through.href !== relay.through || !/^https?:$/.test(through.protocol) ||
      !through.pathname.endsWith("/") || through.search || through.hash ||
      through.username || through.password) {
    throw new TypeError("a Dolly HTTP relay maps an exact origin to an HTTP(S) URL prefix ending in /");
  }
  return [origin, Object.freeze({ through: through.href, credentialHeaders: headerNames(relay.credentialHeaders) })];
}

// Where a request that RULES admit for a relayed origin is fetched from. A header a rule names is a credential here too.
function relayUrl(relays, target, headers, rules) {
  const relay = relays.get(target.origin);
  if (!relay) return undefined;
  for (const name of [...credentialHeaderNames, ...rules.flatMap(rule => [...rule.credentialHeaders ?? []])]) {
    if (!relay.credentialHeaders.has(name)) headers.delete(name);
  }
  return `${relay.through}${target.host}${target.pathname}${target.search}`;
}

export class DollyHttpPolicy {
  constructor(configuration, relays = []) {
    if (!Array.isArray(relays) || relays.length > 64) throw new TypeError("invalid Dolly HTTP relays");
    this.relays = new Map(relays.map(normalizeRelay));
    this.hardened = configuration !== undefined;
    if (this.hardened) refuseUnknownKeys(configuration, ["rules"], "HTTP policy");
    this.rules = this.hardened
      ? Object.freeze((configuration.rules ?? []).map(normalizeRule))
      : Object.freeze([]);
  }

  authorize(target, method, headers, requestBytes) {
    const upperMethod = method.toUpperCase();
    let rule;
    if (this.hardened) {
      rule = this.rules.find((candidate) =>
        candidate.origin === target.origin &&
        (candidate.path === null
          ? pathWithin(target.pathname, candidate.pathPrefix)
          : target.pathname === candidate.path) &&
        candidate.methods.has(upperMethod));
      if (!rule) throw new HttpError(DOLLY_ERRNO.EACCES, "Dolly HTTP policy denied the request");
    } else {
      rule = {
        followRedirects: true,
        credentialHeaders: null,
        maxRequestBytes: defaultLimits.maxRequestBytes,
        maxResponseBytes: defaultLimits.maxResponseBytes,
        timeoutMilliseconds: defaultLimits.timeoutMilliseconds,
      };
    }
    if (requestBytes > rule.maxRequestBytes) {
      throw new HttpError(DOLLY_ERRNO.E2BIG, "Dolly HTTP request exceeds its size limit");
    }

    // Credentials are ordinary sandbox state. Development mode preserves
    // them. A hardened destination rule names every header beyond an
    // ordinary request's that may leave for that exact destination.
    if (rule.credentialHeaders !== null) {
      for (const name of [...headers.keys()]) {
        if (!ordinaryHeaderNames.has(name) && !rule.credentialHeaders.has(name)) headers.delete(name);
      }
    }
    const relay = relayUrl(this.relays, target, headers, [rule]);
    return relay ? { ...rule, followRedirects: false, relay } : rule;
  }
}

// Trusted browser state for an explicitly opened result tab, never Wasm data.
export function httpPolicyConfigurations(policy) {
  if (policy.configurations) return policy.configurations;
  return [policy.hardened ? { rules: policy.rules.map(rule => ({
    origin: rule.origin, ...(rule.path === null ? { pathPrefix: rule.pathPrefix } : { path: rule.path }),
    methods: [...rule.methods], credentialHeaders: [...rule.credentialHeaders],
    maxRequestBytes: rule.maxRequestBytes,
    ...(Number.isFinite(rule.maxResponseBytes) ? { maxResponseBytes: rule.maxResponseBytes } : {}),
    timeoutMilliseconds: rule.timeoutMilliseconds,
  })) } : null];
}

export function restrictDollyHttpPolicy(policy, inherited) {
  if (!Array.isArray(inherited) || inherited.length === 0 || inherited.length > 16 ||
      new TextEncoder().encode(JSON.stringify(inherited)).byteLength > 65536) {
    throw new Error("Invalid inherited image HTTP policy");
  }
  const configurations = [...new Set([...httpPolicyConfigurations(policy), ...inherited].map(value => JSON.stringify(value)))].map(value => JSON.parse(value));
  const policies = configurations.map(configuration => new DollyHttpPolicy(configuration ?? undefined));
  return {
    configurations,
    // Relays are this page's transport, not inherited authority.
    relays: policy.relays,
    authorize(target, method, headers, bytes) {
      // Every policy must allow it. Sequential header stripping intersects
      // credentials too; neither the parent nor the new embedding can widen it.
      const rules = policies.map(policy => policy.authorize(target, method, headers, bytes));
      const relay = relayUrl(policy.relays, target, headers, rules);
      return {
        ...(relay && { relay }),
        followRedirects: !relay && rules.every(rule => rule.followRedirects === true),
        maxRequestBytes: Math.min(...rules.map(rule => rule.maxRequestBytes)),
        maxResponseBytes: Math.min(...rules.map(rule => rule.maxResponseBytes)),
        timeoutMilliseconds: Math.min(...rules.map(rule => rule.timeoutMilliseconds)),
      };
    },
  };
}
