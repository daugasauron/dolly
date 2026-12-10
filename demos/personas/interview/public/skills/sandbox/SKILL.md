---
name: sandbox
description: What this sandbox reaches and holds - the one service it may request, its tools. Read it before a task that uses the network or a tool the sandbox may lack, and when a request fails.
---
- The page lets this sandbox make only the requests its recipe declares, the `HTTP` rows of
  `/etc/dolly/Dollyfile`: Corp's hiring service, for the model and the interview's record.
  Any other is refused before it leaves the browser: curl ends with status 9, and the page
  shows the refusal. Say so to the candidate; documentation is in `man`, and Python's in
  `python3 -m pydoc`.
- The tools are the image's: `cat /etc/dolly/installed` lists its packages. Nothing installs
  another here (no pip from PyPI, no `amy install`).
- The exercise is in `/workspace/stock-service`, a Git repository as deployed. It lives in this
  tab: it is gone when the tab closes.
