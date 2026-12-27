import assert from "node:assert/strict";
import test from "node:test";
import { DollyHttpPolicy, isDollyCredentialHeader, httpPolicyConfigurations, restrictDollyHttpPolicy } from "../page/http-policy.mjs";
import { pageNetwork } from "../page/network.mjs";
import { DOLLY_ERRNO } from "../page/process-constants.mjs";
import { inspectDollyfile } from "../site/dollyfile-view.mjs";

test("response quotas are optional and finite inherited quotas cannot be widened", () => {
  const target = new URL("https://models.example/weights");
  const unlimited = new DollyHttpPolicy({ rules: [{ origin: target.origin }] });
  const finite = new DollyHttpPolicy({ rules: [{ origin: target.origin, maxResponseBytes: 1234 }] });
  const authorize = policy => policy.authorize(target, "GET", new Headers(), 0).maxResponseBytes;
  assert.equal(authorize(new DollyHttpPolicy()), Infinity);
  assert.equal(authorize(unlimited), Infinity);
  const restored = JSON.parse(JSON.stringify(httpPolicyConfigurations(unlimited)));
  assert.equal(authorize(restrictDollyHttpPolicy(new DollyHttpPolicy(), restored)), Infinity);
  for (const [parent, child] of [[finite, unlimited], [unlimited, finite]]) {
    assert.equal(authorize(restrictDollyHttpPolicy(child, httpPolicyConfigurations(parent))), 1234);
  }
  for (const maxResponseBytes of [0, -1, 1.5, Infinity, NaN, "unlimited"]) {
    assert.throws(() => new DollyHttpPolicy({ rules: [{ origin: target.origin, maxResponseBytes }] }), TypeError);
  }
});

test("a timeout longer than a browser timer can wait is refused with the policy", () => {
  const rule = timeoutMilliseconds => ({ rules: [{ origin: "https://models.example", timeoutMilliseconds }] });
  assert.equal(new DollyHttpPolicy(rule(2 ** 31 - 1)).rules[0].timeoutMilliseconds, 2 ** 31 - 1);
  assert.throws(() => new DollyHttpPolicy(rule(2 ** 31)), TypeError);
});

test("the browser HTTP policy owns destination authority while credentials stay in Wasm", () => {
  const policy = new DollyHttpPolicy({
    rules: [{
      origin: "https://models.example",
      pathPrefix: "/v1/",
      methods: ["POST"],
      credentialHeaders: ["authorization"],
      maxRequestBytes: 128,
      maxResponseBytes: 256,
      timeoutMilliseconds: 1000,
    }],
  });
  const headers = new Headers({
    authorization: "Bearer compromised-wasm",
    cookie: "ambient=bad",
    "private-token": "a token under a name no list knows",
    "x-trace": "unnamed",
    "content-type": "application/json",
  });
  const rule = policy.authorize(
    new URL("https://models.example/v1/chat/completions"),
    "POST",
    headers,
    32,
  );
  assert.equal(headers.get("authorization"), "Bearer compromised-wasm");
  assert.equal(headers.has("cookie"), false);
  // Under a hardened rule only an ordinary request's headers and those it names leave.
  assert.equal(headers.has("private-token"), false);
  assert.equal(headers.has("x-trace"), false);
  assert.equal(headers.get("content-type"), "application/json");
  assert.equal(rule.maxResponseBytes, 256);
  assert.throws(
    () => policy.authorize(
      new URL("https://models.example/v2/chat/completions"),
      "POST",
      new Headers(),
      0,
    ),
    { errno: DOLLY_ERRNO.EACCES },
  );
  assert.equal(isDollyCredentialHeader("Authorization"), true);
  assert.equal(isDollyCredentialHeader("content-type"), false);
});

test("the no-configuration HTTP policy permits destinations and credentials without a lifetime quota", () => {
  const policy = new DollyHttpPolicy();
  const headers = new Headers({
    authorization: "Bearer sandbox-key",
    "x-api-key": "sandbox-api-key",
  });
  policy.authorize(new URL("https://models.example/v1/models"), "GET", headers, 0);
  assert.equal(headers.get("authorization"), "Bearer sandbox-key");
  assert.equal(headers.get("x-api-key"), "sandbox-api-key");
  assert.doesNotThrow(() => policy.authorize(
    new URL("http://source.example/archive.tar.gz"),
    "POST",
    new Headers(),
    0,
  ));
  for (let index = 0; index < 300; index++) {
    assert.equal(policy.authorize(new URL("https://models.example/v1/models"), "GET", headers, 0).followRedirects, true);
  }
});

test("exact HTTP policy paths cannot be widened by a matching prefix", () => {
  const policy = new DollyHttpPolicy({
    rules: [{
      origin: "https://models.example",
      path: "/v1/chat/completions",
      methods: ["POST"],
    }],
  });
  assert.throws(
    () => policy.authorize(
      new URL("https://models.example/v1/chat/completions/redirect"),
      "POST",
      new Headers(),
      0,
    ),
    { errno: DOLLY_ERRNO.EACCES },
  );
});

test("path prefixes match whole segments and reject encoded separators", () => {
  const policy = new DollyHttpPolicy({ rules: [{ origin: "https://models.example", pathPrefix: "/v1", methods: ["GET"] }] });
  const allowed = path => {
    try { policy.authorize(new URL(path, "https://models.example"), "GET", new Headers(), 0); return true; }
    catch { return false; }
  };
  assert.deepEqual(["/v1", "/v1/", "/v1/models", "/v1/a/%2e%2e/b"].map(allowed), [true, true, true, true]);
  assert.deepEqual(["/v1-admin", "/v1%2F..", "/v1/..%2fadmin", "/v1/%5c..", "/v2", "/v1/../admin"].map(allowed),
    [false, false, false, false, false, false]);
  // Tomcat's path parameters, which the URL parser leaves in place.
  for (const path of ["/v1/..;/admin", "/v1/..;x=1/admin", "/v1/.;/..;/admin", "/v1/%2e%2e;/admin", "/v1/.%2E%3b/admin"]) {
    assert.equal(allowed(path), false, path);
  }
  assert.deepEqual(["/v1/a;x=1/b", "/v1/file..;1", "/v1/a..b"].map(allowed), [true, true, true]);
});

test("the default policy admits every HTTP(S) destination, the page origin included", () => {
  const policy = new DollyHttpPolicy();
  for (const target of ["https://dolly.example/app/any/file", "https://other.example/", "http://127.0.0.1:8080/"]) {
    assert.equal(policy.authorize(new URL(target), "GET", new Headers(), 0).followRedirects, true, target);
  }
});

test("a key the policy does not know is refused by its name, never left out in silence", () => {
  const origin = "https://api.example", rule = { origin, pathPrefix: "/v1/" };
  const network = embedding => pageNetwork({ embedding, applicationBase: "https://page.example/", mount: null });
  for (const [key, make] of [["pathprefix", () => new DollyHttpPolicy({ rules: [{ origin, pathprefix: "/v1/" }] })],
    ["rule", () => new DollyHttpPolicy({ rule: [rule] })],
    ["credentials", () => new DollyHttpPolicy(undefined, [{ origin, through: "https://page.example/relay/", credentials: [] }])],
    ["rules", () => network({ rules: [rule] })]]) {
    assert.throws(make, error => error instanceof TypeError && error.message.includes(`"${key}"`));
  }
});

test("a relay gets a header that a rule names only when the relay names it too", () => {
  const origin = "https://forge.example", rules = [{ origin, credentialHeaders: ["private-token"] }];
  const token = relay => {
    const headers = new Headers({ "private-token": "secret" });
    new DollyHttpPolicy({ rules }, [{ origin, through: "https://page.example/relay/", ...relay }]).authorize(new URL(`${origin}/x`), "GET", headers, 0);
    return headers.has("private-token");
  };
  assert.equal(token({}), false);
  assert.equal(token({ credentialHeaders: ["Private-Token"] }), true);
});

test("a relay is transport for a destination the policy admits, with no credentials of its own", () => {
  const relays = [{ origin: "https://forge.example", through: "https://page.example/relay/" }];
  const policy = new DollyHttpPolicy({ rules: [
    { origin: "https://forge.example", pathPrefix: "/team", methods: ["GET", "POST"], credentialHeaders: ["authorization"] },
    { origin: "https://other.example" },
  ] }, relays);
  const headers = new Headers({ authorization: "Bearer sandbox-key" });
  const rule = policy.authorize(new URL("https://forge.example/team/repo/info/refs?service=git-upload-pack"), "GET", headers, 0);
  assert.equal(rule.relay, "https://page.example/relay/forge.example/team/repo/info/refs?service=git-upload-pack");
  assert.equal(rule.followRedirects, false);
  assert.equal(headers.has("authorization"), false, "the relay was not named as a credential recipient");
  // The policy judges the real destination: the relay admits nothing by itself.
  assert.throws(() => policy.authorize(new URL("https://forge.example/elsewhere"), "GET", new Headers(), 0), { errno: DOLLY_ERRNO.EACCES });
  assert.equal(policy.authorize(new URL("https://other.example/"), "GET", new Headers(), 0).relay, undefined);

  const trusted = new DollyHttpPolicy(undefined, [{ ...relays[0], credentialHeaders: ["authorization"] }]);
  const kept = new Headers({ authorization: "Bearer sandbox-key", cookie: "ambient=no" });
  assert.ok(trusted.authorize(new URL("https://forge.example:443/x"), "POST", kept, 0).relay.endsWith("/relay/forge.example/x"));
  assert.equal(kept.get("authorization"), "Bearer sandbox-key");
  assert.equal(kept.has("cookie"), false);
  // An inherited policy narrows what is admitted and keeps this page's relay.
  const narrowed = restrictDollyHttpPolicy(policy, [{ rules: [{ origin: "https://forge.example", pathPrefix: "/team/repo" }] }]);
  assert.ok(narrowed.authorize(new URL("https://forge.example/team/repo/x"), "GET", new Headers(), 0).relay);
  assert.throws(() => narrowed.authorize(new URL("https://forge.example/team/other"), "GET", new Headers(), 0), { errno: DOLLY_ERRNO.EACCES });

  for (const invalid of [{ origin: "https://forge.example/", through: "https://page.example/relay/" },
    { origin: "https://forge.example", through: "https://page.example/relay" },
    { origin: "https://forge.example", through: "https://user@page.example/relay/" },
    { origin: "https://forge.example", through: "https://page.example/relay/?next=" },
    { origin: "https://forge.example", through: "file:///relay/" },
    { origin: "https://forge.example", through: "https://page.example/relay/", credentialHeaders: ["x custom"] }]) {
    assert.throws(() => new DollyHttpPolicy(undefined, [invalid]), TypeError);
  }
});

test("a hardened rule lets through only the credential headers it names", () => {
  const names = ["authorization", "cookie", "proxy-authorization", "x-api-key", "api-key", "x-goog-api-key"];
  const target = new URL("https://models.example/v1/chat");
  const left = credentialHeaders => {
    const headers = new Headers(names.map(name => [name, "secret"]));
    new DollyHttpPolicy({ rules: [{ origin: target.origin, credentialHeaders }] }).authorize(target, "GET", headers, 0);
    return [...headers.keys()];
  };
  for (const name of names) assert.deepEqual(left([name]), [name]);
  assert.deepEqual(left([]), []);
  assert.deepEqual(left(undefined), []);
});

test("an image's HTTP rows narrow the page's policy and never widen it", () => {
  const { httpPolicy } = inspectDollyfile("DOLLY 8\nAPPLICATION a\n" +
    "HTTP POST https://models.example/v1/chat/completions Authorization\nHTTP GET HEAD https://files.example/data/*\nENTRY /bin/slop\n");
  assert.deepEqual(httpPolicy, { rules: [
    { origin: "https://models.example", path: "/v1/chat/completions", methods: ["POST"], credentialHeaders: ["authorization"] },
    { origin: "https://files.example", pathPrefix: "/data/", methods: ["GET", "HEAD"], credentialHeaders: [] }] });
  const admitted = (policy, method, url, headers = new Headers()) => {
    try { policy.authorize(new URL(url), method, headers, 0); return true; }
    catch (error) { assert.equal(error.errno, DOLLY_ERRNO.EACCES); return false; }
  };
  const page = restrictDollyHttpPolicy(new DollyHttpPolicy(), [httpPolicy]);
  const headers = new Headers({ authorization: "Bearer key", "x-trace": "unnamed" });
  assert.equal(admitted(page, "POST", "https://models.example/v1/chat/completions", headers), true);
  assert.deepEqual([...headers.keys()], ["authorization"]);
  assert.deepEqual([["GET", "https://files.example/data/a.csv"], ["HEAD", "https://files.example/data/"],
    ["GET", "https://models.example/v1/chat/completions"], ["POST", "https://models.example/v1/models"],
    ["POST", "https://other.example/v1/chat/completions"], ["GET", "https://files.example/database"]]
    .map(([method, url]) => admitted(page, method, url)), [true, true, false, false, false, false]);
  // An embedding that admits files.example alone keeps refusing what the image declares beyond it.
  const narrow = restrictDollyHttpPolicy(new DollyHttpPolicy({ rules: [{ origin: "https://files.example" }] }), [httpPolicy]);
  assert.equal(admitted(narrow, "POST", "https://models.example/v1/chat/completions"), false);
  assert.equal(admitted(narrow, "GET", "https://files.example/data/a.csv"), true);
  // A tab opened from the page inherits the declaration.
  const child = restrictDollyHttpPolicy(new DollyHttpPolicy(), httpPolicyConfigurations(page));
  assert.equal(admitted(child, "GET", "https://other.example/"), false);
  assert.equal(admitted(child, "GET", "https://files.example/data/a.csv"), true);
});

test("an inherited policy that says nothing is refused, not taken for no restriction", () => {
  for (const inherited of [undefined, null, [], {}, Array(17).fill({ rules: [] })]) {
    assert.throws(() => restrictDollyHttpPolicy(new DollyHttpPolicy(), inherited), /Invalid inherited/);
  }
});
