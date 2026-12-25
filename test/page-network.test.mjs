import assert from "node:assert/strict";
import test from "node:test";
import { pageNetwork } from "../page/network.mjs";

const rule = { origin: "https://files.example", methods: ["GET"], paths: ["/"], maxResponseBytes: 8 };
const quiet = t => t.mock.method(console, "warn", () => {});
const network = options => pageNetwork({ applicationBase: "https://page.example/", ...options });

test("a module fetches for the guest only while http@0 is enabled, and only what the page's policy admits", t => {
  const warned = quiet(t), page = network({ embedding: { policy: { rules: [rule] } } }), url = new URL("https://files.example/a?key=secret");
  assert.throws(() => page.admit(url), /http@0 is not enabled/);
  const close = page.openGuestRequests();
  assert.equal(page.admit(url).maxResponseBytes, 8);
  assert.throws(() => page.admit(new URL("https://elsewhere.example/a")));
  close();
  assert.throws(() => page.admit(url), /http@0 is not enabled/);
  assert.equal(warned.mock.callCount(), 3);
  assert.ok(warned.mock.calls.every(({ arguments: [line] }) => !line.includes("secret")), "a refusal shows the query");
});

test("a policy inherited or declared narrows the page's, and a tab that inherits none is refused", t => {
  quiet(t);
  const open = { rules: [rule, { ...rule, origin: "https://other.example" }] }, one = { rules: [rule] }, embedding = { policy: open };
  for (const options of [{ declared: one }, { inherited: { policies: [one] } }]) {
    const page = network({ embedding, ...options });
    page.openGuestRequests();
    page.admit(new URL("https://files.example/a"));
    assert.throws(() => page.admit(new URL("https://other.example/a")), undefined, JSON.stringify(options));
  }
  for (const inherited of [{}, { policies: [] }]) assert.throws(() => network({ embedding, inherited }));
});

test("a build's SOURCE goes without the page's credentials or its address, follows no redirect and stops at the rule's size", async t => {
  quiet(t);
  const asked = [], fetchRequest = async (url, init) => { asked.push({ url: url.href, ...init }); return new Response(new Uint8Array(9)); };
  const page = network({ embedding: { policy: { rules: [rule] } }, fetchRequest });
  await assert.rejects(page.fetch("https://files.example/a", 100));
  await assert.rejects(page.fetch("https://elsewhere.example/a", 100));
  assert.equal(asked.length, 1);
  const { credentials, redirect, referrerPolicy } = asked[0];
  assert.deepEqual({ credentials, redirect, referrerPolicy }, { credentials: "omit", redirect: "error", referrerPolicy: "no-referrer" });
});
