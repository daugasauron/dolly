# default declares nena@0: a compromised guest can enable http@0 and gpu@0 without a click

- STATUS: CLOSED
- PRIORITY: 280
- TAGS: audit,security,boundary,host-modules

## State, 1 December 2026: decided; the work is here

The owner (2026-12-01), asked whether the public `default` image keeps `nena@0`: "yes. I want it
to be useful, explicit sandbox setups using the npm package should not have nena enabled when they
are configured, and thats where the security is important."

So the site's `default` keeps switching modules; a page that configures its own sandbox with the
npm package (`boot(element, { modules, ... })`, docs/embedding.md) has nena only if it lists it.
Today it cannot leave it out: `default` declares `nena@0` (`Dollyfile:3-10`) and an image's
`REQUIRES HOST` must be among the page's modules.

Done when: an embedding whose `modules` leave out nena boots `default`, and there `nena enable`
of any module is refused and amy says it cannot enable modules; the site's pages behave as
before; browser tests of both in Chromium and Firefox; docs/embedding.md and
docs/browser-boundary.md say who adds nena.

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

## Closed (1 December 2026)

Done on `night/2026-12-01` (`8dbc591d5`): boot() leaves out a declared module whose manifest
`switches` where the page does not give it, the runtime Worker requires and admits what the page
settled, and the npm image packages' and dolly-build's `index.mjs` list no switching module.
`test/npm-browser.mjs`: the guide's page runs default without nena and `nena enable gpu` is
refused; a page that names nena enables gpu. Passed in Chromium and Firefox, with core-browser in
both. The site's own pages are unchanged: `default` there still switches modules. The documents
(`docs/embedding.md`, `docs/browser-boundary.md`) say who gives nena in the documentation rewrite
(`20261201-101714-docs-rewrite`).

