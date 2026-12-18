# sendmail: send email from Dolly through a mail provider's HTTPS API over http@0 (JMAP, Gmail API, Microsoft Graph)

- STATUS: CLOSED
- PRIORITY: 230
- TAGS: commands,http,network,programs

## State (10 December 2026)

Steps 1-4 done on feature/sendmail (17 December, 05:54; def29e20b): demos/sendmail, a package
`sendmail` (FROM system-build, jq; the script /usr/bin/sendmail over core curl and jq, its manual
page), JMAP first: `sendmail -t` and `sendmail ADDRESS…`, Bcc left out of what is sent, the session
URL and the token file in ~/.config/sendmail (or SENDMAIL_CONFIG). Built on round 11q's images
(work/sendmail). demos/sendmail/test/sendmail-browser.mjs against a stand-in JMAP server (no mail
sent): the upload without Bcc, the Sent mailbox, the identity matching From, the envelope (5 rcptTo),
an argument recipient, a wrong token refused with a message; and a policy without Authorization
among its credential headers keeps the token from the server. Passes in Chrome and Firefox, 10 of
10 runs, both browsers and both cases each (work/evidence-2026-12-16/sendmail-series, 05:54-06:29).
Merged into main (its next round builds the package). Left: Gmail and Graph
(tokens made outside: a try, not to keep); `git send-email` through it (its sendemail.smtpServer
set to /usr/bin/sendmail); one real send only if the owner asks. The owner asked on 10 December whether Dolly can send email and what the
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

## CORS, measured (17 December 2026, 05:35)

A preflight from a local page's origin (`Origin: http://127.0.0.1:9045`, `Access-Control-Request-
Method: POST` (GET for JMAP's session), `Access-Control-Request-Headers: authorization,content-type`),
by curl from the host, no credentials, nothing sent:

| API | Answer | Allow-Origin | Allows Authorization | Verdict |
| --- | --- | --- | --- | --- |
| Fastmail JMAP, /jmap/session and /jmap/api/ | 204 | the origin, reflected | yes (listed) | possible |
| Gmail API, users.messages.send | 200 | the origin, reflected | yes | possible |
| Microsoft Graph, /me/sendMail | 200 | `*` | yes (listed) | possible |
| Mailgun, /v3/DOMAIN/messages | 200 | `*` | yes (listed) | possible |
| SendGrid, /v3/mail/send | 200 | only https://sendgrid.api-docs.io | - | refused |
| Resend, /emails | 401 to the preflight | none | - | refused |
| Postmark, /email | 200 | none (its token header is allowed, no origin) | - | refused |

So the gate is open for the three standard APIs the plan names, and Mailgun. Not measured: the
actual responses' own Allow-Origin with a real token (only the owner's account could), which the
fixture test stands in for.

Sign-in (step 2), the same way measured:
- Fastmail (JMAP) and Mailgun take a long-lived API token, made in the provider's settings and
  uploaded as Pi's key is: nothing more is needed. JMAP first, as planned.
- Microsoft: the device-code endpoint (login.microsoftonline.com/…/devicecode) answers the
  preflight with no Allow-Origin, so a page cannot start the flow; its token endpoint allows `*`.
  So Graph takes a token made outside, which expires within the hour: usable for a try, not to
  keep.
- Google: oauth2.googleapis.com's device and token endpoints allow the page, but Google's device flow
  takes only a fixed list of scopes, and gmail.send is, as far as I know, not on it (to confirm).
  Same as Microsoft until then.
Next: step 3, `sendmail -t` over JMAP with a token file, its fixture test.

## Done when

- `printf 'To: …\nSubject: …\n\nbody\n' | sendmail -t` sends through at least one measured
  provider.
- Programs that call `sendmail` (`git send-email`, scripts) work unchanged.
- The test passes 10 of 10 alone per browser.
- docs say how to configure it.
- No new browser authority.

## Closed (18 December 2026, 18:59)

Not done as written: the package is built (demos/sendmail) and in the site's images; its 10 runs and its docs line were not confirmed.
