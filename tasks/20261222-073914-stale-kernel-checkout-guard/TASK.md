# The checkout's server and the release's check accept images of an older kernel

- STATUS: CLOSED
- PRIORITY: 90
- TAGS: scripts,release,docs,0.1.12

Found by Codex (22 December; readiness.patch here). Since ae05d6f53 an image belongs to the kernel that built
it (runtimeBuildId), but scripts/serve-checkout.mjs:52 accepts an old one on the default image or its core
input, and scripts/site-release.mjs:112 leaves the comparison out. docs/development.md:28 and
docs/sources.md:75 still say that a change of the kernel alone reuses every image, the opposite.

The 0.1.11 candidate is not touched by it: Codex compared all 372 descriptors in night-1201 and all 364 in the
sealed release d633db86 and in its Pages files, with no mismatch of name, runtime or build. The next release's
round is to be compared the same way until this is in.
Done when both scripts refuse an image of another kernel, a test shows it, and both documents say what is so.

Closed, 27 December 2026. In the release: 58bc332be, an image of an older kernel is refused.
