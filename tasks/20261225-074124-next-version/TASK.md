# The next version: five things

- STATUS: OPEN
- PRIORITY: 300
- TAGS: release,demos,cher,landing,npm,docs

## The owner's words, 25 December 2026, about 07:41

> Continue working like this. I want to reconcile towards a new version. The main things should be: 1. the new demos, 5~10 different ones. 2. Improve
> cher, amy in cher etc. 3. Improve the landing page, its not smooth. Scrolling was off and had trouble with it on the phone, it should be PRISTINE.
> 4. Reconcile the different pages of what gets deployed, it's a bit weird to keep the terminal/X11/windows page now. I want everything to be reachable
> from the landing page. Also, on the landing page I want things to start in a window, never fullscreen. 5. The npm packaging for agentic sandboxes,
> documentation etc. It should be enough to point at ONE readme file on github to be able to spin up a customized sandbox quickly. ~~ Keep the 15 total
> agents, and start working towards this target.

A minute later:

> Also, feel free to redesign/refactor the whole build/release workflow. It's very slow and timeconsuming as it is right now. I want shorter cycles.

## State

No release, tag, npm publish, deploy or push without the owner's word. The base is `round/unlock` once its waves are green
(`tasks/20261225-052317-unlock-round`); everything below is a branch until then.

| | What | Who | Done when |
| --- | --- | --- | --- |
| 1 | 5 to 10 demos, on the round's images | the demo agents | each plays on a PC and on a phone's size, starts in seconds, has a test; the owner has picked them |
| 2 | cher, and amy in it | 01, R5, R2 | what is good in the house of windows (programs started through amy, one leader key, tiles) is cher's own; first tap and second finger right |
| 3 | The landing page | R1 | scrolling native and without a dropped frame on an emulated phone and a PC, in Chrome, Firefox and WebKit where it can be tested |
| 4 | One site: everything reached from the landing page, each thing starts in a window | 08 | no page of its own for terminal, X11 or windows that a visitor has to know; old addresses still lead somewhere |
| 5 | npm sandboxes from ONE readme on GitHub | 03 | somebody (and an agent) with only that file makes a sandbox of their own that runs |
| 6 | The build and release workflow, redesigned for short cycles | R4 | measured before and after: a change of the kernel, of libc, of one demo and of the page, each from commit to a tested candidate |
