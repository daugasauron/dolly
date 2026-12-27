# A company's coding-agent workspace on cher, the agent a window and not a terminal

- STATUS: CLOSED
- PRIORITY: 300
- TAGS: cher,pi,workspace,owner,0.1.11,parked

The owner, 22 December 2026, 14:00, leaving for the day: "Keep swarming with 5 opus56 agents focusing on
getting the release ready. I want to be able to ship a cher based company coding agent workspace using
a more "user friendly" non-terminal pi agent in one workspace that has access to all the programs
from amy etc. GO!!!!"

So the release (0.1.11, unpublished) is held for: the landing (done), Pi GPUI, Padu
(20261222-035650-pi-gpui-and-padu), and this. The candidate of ca6ac9516 stays publishable.

## What it is
An image, `workspace`: cher opens with the agent's window (Pi GPUI; Padu if it turns out better) in
workspace 1, ready to type into, no terminal in sight. The agent installs with amy what a job needs and
opens it for the person, in a window beside it or a workspace of its own: a browser, an editor,
documents, a spreadsheet, a terminal when asked. A company makes it its own with a short recipe of its
own: its model endpoint, repositories, instructions and skills, the hosts it may reach, the packages it
starts with; served by itself, from npm packages, with nothing going to a third party.

## Done when
- A person who has never seen Dolly opens it, signs in or uses the company's endpoint, asks for work on a
  repository and gets it, sees and uses what the agent opens, on a PC and passably on a phone.
- The agent finds and installs any amy package, and opens, lists, focuses and closes windows.
- A company's example built with dolly-build from npm packages alone, its page's policy admitting its own
  endpoint and no other host, tested to refuse the rest.
- Work survives: saving, restoring, and getting files out.
- Tests 10 times alone in both browsers; a guide; tiles and lists; the round passes with it.

Restore (Codex, 22 December): ENTRY runs again on a restored session, so the workspace must reopen the
conversation that was active, its last answer shown before any request and with the model unreachable,
a second conversation present as a control. The agents W and G have it.

Agent W, 22 December 14:25 (feature/workspace 4167142db, notes-W.md there): built inside Dolly,
cher-apps (one list of how each program starts on cher, with cherctl and the tab bar, from the
landing), workspace-session and workspace; the agent's tools (find, install, open, list, show, close,
look, click, type) and their skill; the company's persona and a model gateway that keeps the provider's
key out of the sandbox. Nothing of it has run in a browser yet. The branch moves the landing to
cher-apps: not merged before the landing's own tests pass on it.

22 December, afternoon (feature/workspace c3d266caf; single headless runs, scripted model): Pi GPUI is the
agent's window in workspace 1 and opens nine programs beside itself, each with its file (Chrome). The agent
types and saves in an editor, checked in the file, and a saved workspace opens again with its conversation
and no request to the model (Chrome and Firefox). Ready to type after 17.5 s in Chrome and 21-23 s in
Firefox, the test's own recipe included. Open: the persona and its hostile-repository test, Git from the
agent, a phone, a real GPU, 10 of 10, the landing on cher-apps (its X programs are never resized to their
window on main). Rough for someone who is no programmer: X programs' title bars say "Xsdl", and Pi GPUI shows
a tool's call as JSON.

Codex, on c3d266caf with a scripted Pi (CPU path, Chromium and Firefox, a local server, not offline): the
browser closed and opened again on the same profile, the named save restored: the newest conversation, a
right continuation, the staged Git file, and no request to the blocked model during the restore. A message
typed but not sent is not in the save.

Codex, c3d266caf, Chrome, CPU path, a scripted local model: with the workspace's real tools Pi reproduced and
fixed a pi-pane staging fault in an offline 900 KiB sparse checkout of ca6ac9516, committed it, and downloaded
the same patch as the host's control. The browser was restarted twice on the way: the unstaged edit and then the
clean commit came back, with no request to the model. The patch stays Codex's, for after the release.
For the guide: a .git directory brought in from Linux by tar has core.filemode=true, and since Dolly keeps no
permission bits Git shows every 100644 file as changed to 100755. `git config core.filemode false` in that
copy mends it; a repository made or cloned in Dolly has it already.

22 December, 16:22 (feature/workspace bb25536e6, Pi GPUI d8615720e; one or two runs each, no 10 of 10 yet):
- The persona, built with dolly-build from npm packages of a local registry alone (49 s with the install),
  passes its test in Chrome (31 s) and Firefox (48 s, in a window with the GPU). A hostile repository whose every
  word the model obeys reached nothing outside the recipe's rows: other hosts, ports, paths and methods, a
  lookalike host, a redirect, git push elsewhere, a Pi extension, Ladybird's page, amy from another server. The test
  first shows that its recorder sees a request that does get out.
- Not protected, and said in the personas README: what the rows admit. Such a repository can push a branch to
  the company's Git, comment on a task and put text before the model.
- The agent clones, commits and pushes to Corp's Git; the test reads the commit on the server.
- Field ready on the persona's site: 3.8 s in Chrome, 9.6 s in Firefox, from the browser's start.
- The landing on cher-apps passes its tests in both browsers except landing-gpu, not run. X programs carry their
  own titles (xsdl), so the images over xorg-server rebuild in the round.
- GridCraft needs WebGPU: without it the agent is to say so and make a page; not yet tested.

22 December, 17:23 (feature/workspace a4fd36a24 and after): the persona with Evince passes in Chrome (49 s) and headless Firefox
(67 s, a copy to read where GridCraft cannot open); a phone's size by finger passes once in each browser; the tour in
Firefox 9 of 9. The shipped image's field is there after 2.8 to 3.3 s in Chrome and 3.1 to 5.5 s in Firefox, Pi ready after
4.6 to 12.1 s (five loads each, load about 26). first-click 20 of 20. The tens started over on the rebuilt image.
Known and left: adele's text is very small on a phone; it does not follow the screen's scale.

The tens on the rebuilt image, 17:45: programs, the persona (corp) and first-click 10 of 10 in Chrome and Firefox, the
phone 10 of 10 in Firefox and 8 of 10 in Chrome; keeping at 6 of 6 and the tour still to run. The phone's two failures:
the test read adele's window once, before the program had answered cher's request for the full size (760x520, its
first size; Codex's reading, confirmed in desk.mojo). The test is to wait for the size and log how long it takes.

Every workspace test 10 of 10 in Chrome and Firefox, 18:21: phone, programs, first-click, landing and tour after the
tests' change (0b0540e66, in round/22), keeping and the persona before it, all on the same images, headless. adele's window
fills a phone's screen 13 to 92 ms after it opens (20 runs, load 5 to 8). On WebGPU: landing-gpu twice in each browser,
the persona once in Firefox. Not shown: a real model, a real account, a real phone. adele's text is very small on a phone.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
