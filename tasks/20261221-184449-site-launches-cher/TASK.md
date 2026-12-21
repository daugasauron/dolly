# slopshare.dev launches straight into cher, Ladybird showing what Dolly is, on phone and PC

- STATUS: OPEN
- PRIORITY: 900
- TAGS: site,cher,ladybird,design,owner

## The owner (21 December 2026, about 18:45)

"I'm kind of thinking I want to reword the website completely to have more impact. Would be bool if
slopshare.dev launched directly into the cher environment with ladybird in a window that shows a
demo of what dolly actually is and how it works. Ideally it can be launched both on phone and PC.
I'm thinking it might be worth it to add a "href" as a separate host module that will open a link
from within dolly in a new tab. Have fable scetch this out thoroughly, I want it to be impressive
and showcase the system live at launch instead of the frontpage being a static html page. It's
important that its small in size so it launches quickly and it should work on phone and PC."

## Plan

1. A Fable sketch (SKETCH.md beside this file): what the front page loads and in what order, the
   bytes before the first frame on a phone and a PC (measured from the catalog), cher and Ladybird
   on whitney as they are, the demo document Ladybird shows, phone and PC input, and href.
2. href and AGENTS.md's hard constraint ("No value of the userspace reaches a browser sink that
   loads or runs code, markup or a URL"): the sketch designs it within the rule (the page owns the
   links; Dolly names one) or states the exact change the rule would need, for the owner.
3. The owner reads the sketch; then implementation tasks. Not for 0.1.11 (its candidate is in its
   round); the site's next version.

## The owner (about 18:50)

"I want to keep the demo videos page and the licence/source/tribute list as static HTML I just want
the landing page to be more eye catching."

So only the landing page becomes the live launch; the showcase (demo videos) and the licence,
source and tribute lists stay static HTML. Passed to the Fable sketch while it runs.

## The owner (about 19:00): implement it, further

"The result of the fable agent is a good start. I want fable to implement it but take it further.
The key I think is nena/amy, to keep the base image small but able to add stuff depending on what
the user is doing. Don't assume that the user knows anything about dolly. The cool thing here is
that its static files that runs in the phone at good speed, and familiar stuff works (python,
photoshop, word, excel.. whatever). Everything should be SNAPPY. Also, we have a good catalog of
showcases that it can link to."

The Fable agent continues as implementer: worktree work/landing, branch feature/landing from main;
quiet machine (edits only) until round21f and rc0111-chain11 end (about 21:00); no core changes;
tests 10x alone; never DISPLAY :1. Checkpoint: the first version booting from static files in
Chromium and Firefox, PC and phone, with measured bytes and seconds.

## The owner (21 December, about 22:00): max it overnight, three Fable agents

"I like the draft of the landing page. I want to max this concept until tomorrow morning. What is the
status of whitney ports of programs? Everything should run okay ish on cher? When I try sheets/decks
etc it becomes fullscreen, ideally all apps have a close bar on the top with like mininize, window
and fullscreen like windows/mac just to highlight that multiple apps can run side by side in the same
system. It hsould be very minimalistic though. Nothing works on the iphone, I can load the page and I
like the style, but the apps don't work.. Also, for phone: 1. The scroll is not smooth/snappy. Making
the scroll feel nice is EXTREMELY IMPORTANT. 2: I like that apps launch in a new workspace if you
press them. I want a swipe from left to right etc to move apps gradually such that half way you can
see half of each app. ~~ Also, I want the app list here to be the same as in the X11 demo, but
running on cher. This is both for PC and phone. The MOST IMPORTANT THING is that it's snappy and
smooth. I want you to use fable and subagents and focus on the landing page, work on this
overnight. I will check in at 7am tomorrow morning. Use up to 3 subagents."

Three Fable agents (22:05), each in its own worktree and branch from feature/landing, notes in its
own file here; I merge verified branches into feature/landing:
- lead (work/landing, feature/landing; TASK.md): the X11 demo's app list (amy-categories, about 30
  apps) running on cher with a per-app table, the iPhone (apps fail; the WebKit iPhone mode), and
  integration; GPU display :148.
- cher windows (work/landing-cher, feature/landing-cher; notes-cher.md): a minimal title bar
  (minimize, window, fullscreen, close) on every app window, apps windowed side by side; the phone's
  finger-following workspace swipe; :149.
- smooth (work/landing-smooth, feature/landing-smooth; notes-smooth.md): phone scrolling with
  momentum at the display's rate, input latency, frame pacing; :150.
Rules: quiet (edits only) until round21g and rc0111-chain12 end (about 00:30); no core changes;
tests 10x alone; /home above 25 GB; never DISPLAY :1. Reports at their checkpoints and at 06:00; the
owner's check-in at 07:00.

## The owner (about 22:40): Fable plans, Opus executes, three agents; the target is the release

"Don't use 3 fable agents continuously over night. Plan everything with fabe and use opus55 for
execution, but use 3 agents in total. Remember, the target here is a new release. I just want to
redesign the landing page to use the app. I do want to be able to use the home planner and cher and
whatever else got developed in this release as well somehow, so it should get deployed somehow
without cluttering the landing page. I think it would make sense to keep the old list of demo images
that used to be the landing page, but have the new landing page just link to it."

The two newer Fable agents stop and commit their notes; the Fable lead writes PLAN-RELEASE.md (three
Opus workstreams, files, steps, tests, done-when) and stops; three Opus 5.5 agents then execute it.
The new front page is the live landing; the old demo list stays as a static page it links to; every
image of the release keeps its address. Verified by about 06:00 to join the release's final round.
