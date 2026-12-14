# sendmail: send email from Dolly through a mail provider's HTTPS API over http@0 (JMAP, Gmail API, Microsoft Graph)

- STATUS: OPEN
- PRIORITY: 230
- TAGS: commands,http,network,programs

## State (10 December 2026)

Open, not started. The owner asked on 10 December whether Dolly can send email and what the
lowest-level mechanism would be, then: "Add sendmail as a tatr task."

Ranked up on 15 December (the backlog audit): an agent that can send what it made is the kind of
composition the owner wants, and it lives in a package over http@0, with no core change. The first
step, measuring each provider's CORS, decides whether it can be done at all.

## Known

- SMTP is out. A browser tab has no TCP to the outside: Dolly's local sockets stay in kernel
  memory, between processes (`runtime@0`, docs/browser-boundary.md). Chrome's Direct Sockets API
  is only for Isolated Web Apps. AGENTS.md rules out WebSocket and WebRTC shortcuts and any path
  around the broker.
- The lowest mechanism is http@0: an HTTPS request through `env.dolly_http_dispatch`, admitted by
  the page's HTTP policy.
  - The mail host goes in a policy row, and `Authorization` in its `credentialHeaders`.
  - The token stays in the sandbox, as Pi's API key does (a file uploaded by the page's dialog).
  - No new browser authority.
- HTTPS mail APIs:
  - JMAP (RFC 8620 and RFC 8621, with `EmailSubmission`): the open standard; Fastmail and
    Stalwart implement it;
  - Gmail API `users.messages.send`: takes the raw RFC 5322 message, base64url;
  - Microsoft Graph `sendMail`.
  - Transactional APIs (SendGrid, Mailgun, Postmark, Resend) are meant for servers and likely
    refuse browser CORS.
- The gate is CORS: the provider must answer the page's cross-origin requests. Not yet measured
  for any provider.

## Work

1. Measure CORS for each candidate from a Dolly page: preflight with `Authorization` and a JSON or
   `message/rfc822` body.
2. Decide the sign-in for each provider without a redirect into the guest: a token made outside
   and uploaded, or a device-code flow where the provider has one.
3. A `sendmail` command, in the core or a package: it reads an RFC 5322 message on standard input
   (`sendmail -t` takes the recipients from its headers), and sends it through the configured API
   with http@0. Its configuration is a file: provider, endpoint, token path.
   - JMAP first, then Gmail and Graph.
   - Errors stated plainly: refused by the policy, CORS, auth, quota.
4. A browser test against a fixture server that stands in for the API (no real mail sent), in
   Chrome and Firefox. One real send to the owner's own address only if the owner asks.

## Done when

- `printf 'To: …\nSubject: …\n\nbody\n' | sendmail -t` sends through at least one measured
  provider.
- Programs that call `sendmail` (`git send-email`, scripts) work unchanged.
- The test passes 10 of 10 alone per browser.
- docs say how to configure it.
- No new browser authority.
