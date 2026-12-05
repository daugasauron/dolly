# Network

`http@0` is the sandbox's one way out: HTTP(S) requests, each judged by the
page's policy. Programs get no sockets, DNS or TLS; libcurl, Git, pip and
Janis's `fetch` all go through it.

```mermaid
flowchart LR
  P["curl · git · pip · fetch"] -- "HTTP_START, HTTP_POLL" --> K["kernel<br/>16 slots of 64 KiB"]
  K -- "dolly_http_dispatch" --> W["runtime Worker"]
  W --> B["page: broker"]
  B --> POL{"policy"}
  POL -- "admitted" --> F(("fetch()"))
  POL -- "refused: EACCES" --> P
  B -- "relay, if mapped" --> RL(("your relay"))
```

| Part | Code |
| --- | --- |
| Contract and kernel slots | [`host/http/dolly-http-0.wat`](../host/http/dolly-http-0.wat), [`host/http/kernel.c`](../host/http/kernel.c) |
| Broker | [`host/http/broker.mjs`](../host/http/broker.mjs) |
| Policy | [`page/http-policy.mjs`](../page/http-policy.mjs), [`page/network.mjs`](../page/network.mjs) |
| libcurl over the broker | [`host/http/libcurl.c`](../host/http/libcurl.c) |

## Policy

Without one (the public site), any HTTP(S) URL is admitted, with a 10-minute
timeout. **That does not prevent exfiltration.** An embedding restricts it:

```js
boot(element, { images, image, modules, http: { policy: {
  maxRequests: 64,
  rules: [{ origin: "https://openrouter.ai", path: "/api/v1/chat/completions",
            methods: ["POST"], credentialHeaders: ["authorization"] }],
} } });
```

- An image narrows the page's policy with `HTTP` rows in its recipe; it can
  never widen it.
- Headers a rule does not list as credentials are removed. Fetch runs with
  `credentials: "omit"`. Explicit rules refuse redirects.
- Each refusal shows as a notice in the page ([`page/http-refusals.mjs`](../page/http-refusals.mjs)).

## Errors

| Error | |
| --- | --- |
| `EACCES` | The policy refused it |
| `EDQUOT` | Past the quota |
| `E2BIG` | Over a size cap (URL 8 KiB, headers 64 KiB, body 64 MiB) |
| `ETIMEDOUT` | Nothing arrived for the timeout |
| `EIO` | The browser could not fetch: no CORS headers, DNS, TLS, offline |

## CORS and relays

A page reads only hosts that send CORS headers; Git's hosts send none. An
embedding maps such an origin to a relay it trusts
(`http: { relays: [{ origin, through }] }`). Programs keep the real URL; the
policy judges that URL first. `amy`'s other directories and a build's `SOURCE`
rows go through the relay too. The public sites set no relay.
