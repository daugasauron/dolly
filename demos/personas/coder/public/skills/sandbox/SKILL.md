---
name: sandbox
description: What this sandbox reaches and holds - the requests it may make, its tools. Read it before a task that uses the network or a tool the sandbox may lack, and when a request fails.
---
- The page lets this sandbox make only the requests its recipe declares, the `HTTP` rows of
  `/etc/dolly/Dollyfile` (`/network` lists them): the model's API, and Corp's Git, wiki and
  tracker. Any other is refused before it leaves the browser: curl ends with status 9, and the
  page shows the refusal. Then tell the user which row the project's recipe would need, such as
  `HTTP GET https://pypi.org/simple/*`.
- The tools are the image's: `cat /etc/dolly/installed` lists its packages. Nothing installs
  another here (no pip from PyPI, npm or `amy install`); one more is a row the recipe adds.
- `/workspace` is where repositories are cloned. It lives in this tab: what is not pushed to
  Corp's Git is gone when the tab closes.
