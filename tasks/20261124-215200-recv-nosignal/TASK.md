# recv refuses MSG_NOSIGNAL with ENOTSUP, where Linux ignores it on receive

- STATUS: OPEN
- PRIORITY: 120
- TAGS: bug,libc,seed,0.1.9

Ladybird's LibCore receives with `MSG_NOSIGNAL` (`port/ladybird`, found 2026-11-25). Dolly's
sockets client (`host/sockets/client.c:146`) takes only `MSG_DONTWAIT | MSG_NOSIGNAL` on send and
refuses any other flag with `ENOTSUP`; on receive the flag is refused too, where Linux ignores it
(a receive raises no `SIGPIPE`). Ladybird's patch drops the flag on Dolly for now.

## Done when

`recv` and `recvmsg` with `MSG_NOSIGNAL` behave as without it, in a test of the sockets client
that failed before, and Ladybird's patch no longer drops the flag.
