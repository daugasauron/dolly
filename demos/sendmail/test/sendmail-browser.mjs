// sendmail in a session against a stand-in JMAP server (no mail is sent): `sendmail -t` uploads the
// message without its Bcc, imports it into the Sent mailbox and submits it with every To, Cc and
// Bcc address and the From address as its envelope, with the token as a Bearer credential that the
// page's policy admits. A wrong token fails with the server's refusal; so does a policy without
// Authorization among its credential headers.
// Usage: [DOLLY_BROWSER=firefox] node demos/sendmail/test/sendmail-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { demoTest } from "../../browser.mjs";
import { workbench } from "../../../test/browser.mjs";

const token = "token-for-the-test";
function jmap(seen) {
  const body = request => new Promise(done => {
    const parts = [];
    request.on("data", part => parts.push(part)).on("end", () => done(Buffer.concat(parts)));
  });
  const json = (response, headers, value, status = 200) => {
    response.writeHead(status, { ...headers, "content-type": "application/json" });
    response.end(JSON.stringify(value));
  };
  return async (request, response, path, headers) => {
    if (!path.startsWith("/fixture/jmap/")) return false;
    const origin = `http://${request.headers.host}`;
    seen.authorizations.push(request.headers.authorization ?? "");
    if (request.headers.authorization !== `Bearer ${token}`) return json(response, headers, { status: 401 }, 401), true;
    if (path === "/fixture/jmap/session") {
      json(response, headers, { apiUrl: `${origin}/fixture/jmap/api`, uploadUrl: `${origin}/fixture/jmap/upload/{accountId}/`,
        primaryAccounts: { "urn:ietf:params:jmap:mail": "A1", "urn:ietf:params:jmap:submission": "A1" } });
    } else if (path === "/fixture/jmap/upload/A1" && request.method === "POST") { // the server strips the final slash
      seen.uploaded = (await body(request)).toString();
      json(response, headers, { accountId: "A1", blobId: "B1", type: request.headers["content-type"], size: seen.uploaded.length });
    } else if (path === "/fixture/jmap/api" && request.method === "POST") {
      const { methodCalls } = JSON.parse(await body(request));
      json(response, headers, { methodResponses: methodCalls.map(([name, args, tag]) => {
        seen.calls.push([name, args]);
        if (name === "Mailbox/query") return [name, { ids: ["sent-1"] }, tag];
        if (name === "Identity/get") return [name, { list: [{ id: "other", email: "other@example.com" }, { id: "I1", email: "me@example.com" }] }, tag];
        if (name === "Email/import") return [name, { created: { m: { id: "E1" } } }, tag];
        if (name === "EmailSubmission/set") return [name, { created: { s: { id: "S1" } } }, tag];
        return ["error", { type: "unknownMethod" }, tag];
      }) });
    } else return false;
    return true;
  };
}

const message = "From: Me <me@example.com>\nTo: You <you@example.org>, other@example.net\nCc: c@example.com\n" +
  "Bcc: b@example.com,\n  hidden@example.com\nSubject: from Dolly\n\nThe body.\n";

for (const browser of browsers) {
  const seen = { authorizations: [], calls: [], uploaded: "" };
  await demoTest("sendmail", { image: "system", browser, server: { handle: jmap(seen) } }, async ({ server, open }) => {
    const credentialed = { origin: server.origin, pathPrefix: "/fixture/jmap/", methods: ["GET", "POST"], credentialHeaders: ["authorization"] };
    const { submit, text } = await open({ ...await workbench(["http"], ["sendmail"]), policy: { rules: [credentialed] } });
    const run = async command => assert.equal(await submit(command), 0, await text());
    await run(`printf '%s\\n' ${token} > /tmp/token && printf 'session %s\\ntoken /tmp/token\\n' ` +
      `${server.origin}/fixture/jmap/session > /tmp/sendmail.conf`);
    // The message typed as one printf line: its newlines as \n, its % doubled.
    await run(`printf '${message.replaceAll("%", "%%").replaceAll("\n", "\\n")}' > /tmp/message`);
    await run("SENDMAIL_CONFIG=/tmp/sendmail.conf sendmail -t < /tmp/message");
    assert.equal(seen.uploaded, message.replace("Bcc: b@example.com,\n  hidden@example.com\n", ""));
    const submission = seen.calls.find(([name]) => name === "EmailSubmission/set")[1].create.s;
    assert.equal(submission.identityId, "I1");
    assert.deepEqual(submission.envelope, { mailFrom: { email: "me@example.com" }, rcptTo: ["b@example.com", "c@example.com",
      "hidden@example.com", "other@example.net", "you@example.org"].map(email => ({ email })) });
    assert.deepEqual(seen.calls.find(([name]) => name === "Email/import")[1].emails.m.mailboxIds, { "sent-1": true });
    // A recipient as an argument, the headers' left alone.
    seen.calls.length = 0;
    await run("SENDMAIL_CONFIG=/tmp/sendmail.conf sendmail one@example.org < /tmp/message");
    assert.deepEqual(seen.calls.find(([name]) => name === "EmailSubmission/set")[1].create.s.envelope.rcptTo, [{ email: "one@example.org" }]);
    // A wrong token: refused, and sendmail says so.
    await run("printf 'wrong\\n' > /tmp/token");
    assert.notEqual(await submit("SENDMAIL_CONFIG=/tmp/sendmail.conf sendmail -t < /tmp/message"), 0);
    assert.match(await text(), /sendmail: the session at .* did not answer/);
  });
  assert.ok(seen.authorizations.includes(`Bearer ${token}`) && seen.authorizations.includes("Bearer wrong"));
}

// Without Authorization among the policy's credential headers the broker drops it: the server sees no
// token and sendmail fails.
for (const browser of browsers) {
  const seen = { authorizations: [], calls: [], uploaded: "" };
  await demoTest("sendmail without the credential", { image: "system", browser, server: { handle: jmap(seen) } }, async ({ server, open }) => {
    const { submit, text } = await open({ ...await workbench(["http"], ["sendmail"]),
      policy: { rules: [{ origin: server.origin, pathPrefix: "/fixture/jmap/", methods: ["GET", "POST"] }] } });
    assert.equal(await submit(`printf '%s\\n' ${token} > /tmp/token && printf 'session %s\\ntoken /tmp/token\\n' ` +
      `${server.origin}/fixture/jmap/session > /tmp/sendmail.conf`), 0, await text());
    assert.notEqual(await submit("printf 'To: a@example.org\\nFrom: me@example.com\\n\\nx\\n' | SENDMAIL_CONFIG=/tmp/sendmail.conf sendmail -t"), 0);
  });
  assert.ok(!seen.authorizations.some(value => value.includes(token)));
  assert.equal(seen.calls.length, 0);
}
