# sendmail

`sendmail` sends mail from Dolly through a mail provider's HTTPS API over http@0: SMTP needs TCP,
which a browser tab does not have. It speaks JMAP (RFC 8620, RFC 8621's EmailSubmission), the open
standard Fastmail and Stalwart serve, with an API token the user makes in the provider's settings and
uploads. Its manual page says how to configure it (`man sendmail`).

- `sendmail`: `sendmail -t` and `sendmail ADDRESS...` over JMAP; a script over curl and jq.

Which providers a page can reach at all (their CORS, measured) and how each signs in:
`tasks/20261210-064513-sendmail`. Test: [`test/sendmail-browser.mjs`](test/sendmail-browser.mjs),
against a stand-in JMAP server; no mail is sent.
