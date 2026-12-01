# packages@0 sends GET requests to a guest-named directory without http@0

- STATUS: OPEN
- PRIORITY: 300
- TAGS: security,boundary

Found on 1 December by reading, while answering the owner on `20261201-093700-arch-03`; not yet
run in a browser. The owner, on such paths: "it's not close to as unsecure as it is to be able
to send HTTP requests or execute arbitrary Javascript, read files from the host etc. etc. This is
important."

## What the code does

- `packages@0` fetches a directory URL the guest writes into its mailbox
  (`host/packages/transport.mjs:83`, `:107`).
- The page's own image directory is fetched as the site's files; any other directory's files are
  admitted file by file by the page's HTTP policy (`page/network.mjs:27-34`, via
  `host/packages/packages.mjs` `packages-admit`), whether or not the image has `http@0`: the
  manifest (`host/packages/module.json`) depends on `runtime@0` only.
- An unconfigured policy admits any URL (`page/http-policy.mjs:170`, `:188`).

So an image given `packages@0` and not `http@0` can send GET requests with a path of its choosing
wherever the policy admits, including from an npm embedding that left `http@0` out to have no
network. 8 recipes declare `packages@0`.

## Done when

A browser test, both browsers: an image with `packages@0` and without `http@0` asks for another
directory (a 127.0.0.1 listener records what arrives) and nothing arrives; with `http@0` it works
under the policy as before. The fix the integrator proposed: another directory needs `http@0`
too, so `http@0` is the one way to the network. Part of the arch-03 plan when that resumes.

## State, 1 December 2026

Recorded; waits for arch-03's audit and plan (stopped tonight for arch-06).
