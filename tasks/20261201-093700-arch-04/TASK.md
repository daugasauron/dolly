# Trusted page code grew from 10.9k to 16.3k lines since its ledger stopped; gpu@0's Worker is 1,712

- STATUS: CLOSED
- PRIORITY: 240
- TAGS: audit,boundary,host-modules

From the audit of 2026-12-01 (`work/audit-1201/REPORT.md`, host modules and bloat).

## What it is

The JavaScript that runs with the page's authority (`page/`, `site/`, `host/**/*.mjs`) was last
counted in a task on 2026-10-24: 10,888 lines (`tasks/20260930-100000-audit-24/TASK.md:69`).
Counted the same way at the tags: 11,549 (v0.1.4), 13,474 (v0.1.5), 15,400 (v0.1.6), 16,310
(v0.1.9). That is 50% in five weeks, and nothing records the number any more
(`work/audit-1201-evidence/arch/modules-table.txt`, `growth-per-tag.txt`).

Where it went: `host/gpu` is the largest module at 2,544 lines and grew 1,328 since v0.1.5;
`host/gpu/worker.mjs` alone is 1,712 lines (699 at the audit of 2026-10-13) and is the most
changed core file of 0.1.9 (7 commits, `work/audit-1201-evidence/growth/numstat-v0.1.8-v0.1.9.txt`).
The other large trusted units: the `DollyProcessSupervisor` class, 917 lines
(`page/process-supervisor.mjs`); `host/input/input.mjs` `browser()`, 442; `host/modules.mjs`
`createHost`, 349.

## Why it is so

The growth is ports' needs settled in the module rather than in each port: Godot's explicit
records, Xonotic's offscreen surface and SHOW (v0.1.9), Firefox's gpu@0, textures counted in
quotas. Each is a generic gpu@0 feature. The cost is in AGENTS.md's Development rules: "Keep
browser authority decisions short and directly reviewable by a human". A 1,712-line Worker that
validates a guest's WebGPU commands is neither short nor reviewed line by line by anyone.

## The question

Is the trusted line count a number the project tracks per release (the ledger back, in
`docs/browser-boundary.md`), and does gpu@0 get a bound or a split (validation apart from
transport)? Or is growth of the GPU bridge accepted as the price of running Godot and Blender?

## What would settle it

The owner's answer. For a split, first measure what share of `worker.mjs` is authority
(validation, quotas, object tables) and what is transport and bookkeeping; the audit did not.

## State, 1 December 2026

The integrator's to do: count the trusted JavaScript again and keep the count per release in docs/browser-boundary.md; no split of the GPU Worker (the owner: GPU is mostly for show). arch-03's audit covers what of it is Tier 1. Not started.

## Closed, 2 December 2026

Counted again, the audit's way (`page/`, `site/`, `host/**/*.mjs`, and `src/` while it existed;
generated `abi.mjs` included): 11,549 (v0.1.4), 13,474 (v0.1.5), 15,400 (v0.1.6, v0.1.7),
16,064 (v0.1.8), 16,310 (v0.1.9), 16,356 on main today. `docs/browser-boundary.md` keeps the count
per release ("Size") with its command; each release adds its column. No split of the GPU Worker
(the owner: GPU is mostly for show); what of the trusted code is Tier 1 is arch-03's audit.
