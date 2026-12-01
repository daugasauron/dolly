# default declares nena@0: a compromised guest can enable http@0 and gpu@0 without a click

- STATUS: OPEN
- PRIORITY: 280
- TAGS: audit,security,boundary,host-modules

From the audit of 2026-12-01 (`work/audit-1201/REPORT.md`, host modules). Recurs from the
security audit of 2026-11-07 (`work/audit-security-2026-11-07/REPORT.md`, F4).

## What it is

`Dollyfile:3-10`, the image people open, declares `runtime`, `display`, `input`, `download`,
`nena`, `packages`, `snapshot` and `upload`. Because it declares `nena@0`, a program in it may
enable any switchable module while it runs. AGENTS.md's Hard constraints say so ("Only an image
that declares `nena@0` may enable and disable modules"), and the page makes each switch. What the
page asks of the person differs by module: the microphone needs the browser's own prompt and a
click; `http@0`, `gpu@0` and `audio@0` enable with a status line only (read in `host/nena/` and
`host/modules.mjs`; the review map `docs/browser-boundary.md` describes it as it is).

With `http@0` enabled and no rules given by an embedding, the page's policy admits any HTTPS
origin: `page/http-policy.mjs:188-197`, the branch for a policy that is not `hardened`.

So under AGENTS.md's own assumption ("Assume total compromise of the in-Wasm userspace"), the
set of modules `default` declares does not bound what code in it reaches: it reaches the network
through the broker and the GPU through gpu@0, after a status line. Leaving `http@0` out of
`default` (`tasks/20261104-143110-modules-r5`, the owner's "http only on pi images") changed what
is on at boot, not what can be reached.

## Why it is so

`nena` exists so that a person in the default image can turn on what a package needs
(`amy install` of a program that draws or fetches) without another image; a prompt for each
module was judged noise. The broker still enforces quota, redirects and credentials.

## The question

In the public default image, is a status line enough before code that may be hostile reaches the
network or the GPU, or does enabling `http@0` (and `gpu@0`) take a click as the microphone does?
A second option is that `nena@0` in `default` lists what it may enable.

## What would settle it

The owner's decision. To see the present behaviour: in `default` on the served release, run
`nena enable http` and then `curl https://example.com/`; record what the page shows and whether
anything asks. If a click is wanted, a browser test that the enable fails without one, in both
browsers.
