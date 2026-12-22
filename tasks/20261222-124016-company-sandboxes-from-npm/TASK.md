# A company makes its own sandbox from the npm packages, by pointing an agent at one file

- STATUS: OPEN
- PRIORITY: 100
- TAGS: npm,docs,workspace,0.1.12

"One thing I really want to focus on, and tell the agents to focus on, is the ability to use the npm packages to create customized
sandboxes. I feel now with the new cher stuff and pi desktops it should be very easy for a company to set it up against their backend
(bedrock or whatever) so they have a customized sandbox for different use cases. The important thing to make this work is to have GREAT
documentation. I want someone to be able to point their agent to one readme file, and then tell it how to connect to the company internal
LLM backend, what APIs are important etc (jira, confluence, github, etc. etc.) such that they have a safe workspace where their agent can
operate in. For this to be useful, the ecosystem and apps have to be reliable without any bugs, so that's part of the story."


The owner's words, 22 December. The ten agents of 20261222-113711-demo-swarm work on it in parts (work/swarm/FOCUS.md), on branches.

Done when: an agent given only the guide and the published packages builds, from an empty folder, a workspace on a stand-in LLM backend
with a ticket tracker, a wiki and a Git host, and the run is a test; the guide says what the browser cannot reach and what an administrator
must set; each program it names has passed its tests ten times in Chrome and Firefox.

## The owner's decisions

- 22 December, about 21:51: the agents are encouraged to make demo videos of what they achieve; "if I like the demo videos, I will
  prioritize merging that branch". They are in work/swarm/videos, unpublished, listed in its INDEX.md.
