# An HTTP rule names an address, not whose account it is

- STATUS: OPEN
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
- To decide: whether `init` writes no public provider unless asked; whether the page's policy can hold a credential itself
  (page side only, no image rebuilt), so that a small company needs no gateway.
- Done when: the guide is merged, and the released READMEs say this where they show an `HTTP` row.
