# recv refuses MSG_NOSIGNAL with ENOTSUP, where Linux ignores it on receive

- STATUS: CLOSED
- PRIORITY: 120
- TAGS: bug,libc,seed,0.1.9

Ladybird's LibCore receives with `MSG_NOSIGNAL` (`port/ladybird`, found 2026-11-25). Dolly's
sockets client (`host/sockets/client.c:146`) takes only `MSG_DONTWAIT | MSG_NOSIGNAL` on send and
refuses any other flag with `ENOTSUP`; on receive the flag is refused too, where Linux ignores it
(a receive raises no `SIGPIPE`). Ladybird's patch drops the flag on Dolly for now.

## Done when

`recv` and `recvmsg` with `MSG_NOSIGNAL` behave as without it, in a test of the sockets client
that failed before, and Ladybird's patch no longer drops the flag.

## State (2026-11-25, night)

The client takes the flag (`fix/core-0.1.9`): `recv`, and through it `recvfrom` and `recvmsg`, accept
`MSG_NOSIGNAL` and do as without it. `test/fixtures/sockets.c` receives with it in its `vectors` step:
before the fix that step failed (`recvmsg ... MSG_NOSIGNAL`, errno 138, in a Chromium session with the
round 019e package), after it `test/sockets-browser.mjs` passes in Chromium and Firefox. The packages that
link `libdolly-sockets` are repinned; the round rebuilds them.

Left: Ladybird's patch stops dropping the flag once a Ladybird build takes the new `libdolly-sockets`
(the Ladybird agent's patch); then this task closes.

## State (2026-11-26)

The client's half is on main (round 019f, `2f2e563da`; `test/sockets-browser.mjs` passed in both
browsers). Left: `demos/ladybird/ladybird-dolly.patch` still strips `MSG_NOSIGNAL` from LibCore's
receives (`receiving_flags`), which can go now; it rides with port/ladybird's next build.

## Closed (1 December 2026)

Released in v0.1.9 (tag on `99f462dbf`, round 019z2, https://github.com/daugasauron/dolly/releases/tag/v0.1.9): `b952089e3` (recv takes MSG_NOSIGNAL) and `6bcf80dc0` (Ladybird's patch no longer strips it), built in every round since 019h.
