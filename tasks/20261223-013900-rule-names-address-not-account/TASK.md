# An HTTP rule names an address, not whose account it is

- STATUS: CLOSED
- PRIORITY: 80
- TAGS: security,http,npm,docs,0.1.12

- A sandbox whose rules admit a public model's address sent a file there with an attacker's own key, and the stand-in model
  received it: Chromium and Firefox, one run each (swarm agent 05). A hostile page or document can ask an agent to do this.
  The same holds for any host many customers share, such as `api.github.com` with POST.
- This is the design, not a broken check: a row names a header, not the key in it. Other paths, an admin page asked for
  directly and hosts without a rule were refused.
- `dolly-build init` writes 21 such rows, for 16 model providers.
- Today's answer: one row, to the company's gateway, which holds the key and drops what the sandbox sends. The company guide
  does this, explains it, and its `check.mjs` refuses a recipe with any other row (`swarm/company-guide`, not merged).
- Done on `swarm/company-init-providers` (813163d86, 10 of 10 in both browsers, not merged): `init` writes no public provider;
  `--model NAME` adds one. Projects that exist keep their rows.
- Later, if a small company asks for it: the page's policy holding a credential itself, so that no gateway is needed.
- Done when: the guide is merged, and the released READMEs say this where they show an `HTTP` row.

Closed, 27 December 2026. In the release: 813163d86; `init` writes no public provider unless `--model` names it.
