# nested input lease misses resize on rotate

- STATUS: CLOSED
- PRIORITY: 100
- TAGS: 0.1.12,cher,input

Found by Codex (22 December, reviewing the release's cher fix a0f3118a5), reproduced with the kernel
and today's browser callback in a controlled fixture: when the screen rotates while a program holds
a nested input lease (a program over cher), the lease's holder at the bottom (cher) gets only FOCUS
when the lease comes back and misses the new size: it keeps drawing for the old orientation.
Not a blocker for 0.1.11 unless the owner's phone test hits it; reference:
~/dev/auto/codex/overnight/dimensions.md.

Wanted: a holder that resumes the lease learns the surface as it is (a RESIZE on resume when the
size changed, as touch@0's resume synthesizes its cancels), with a test that rotates under a nested
lease.

Closed, 27 December 2026. Not done: nobody met it, and a turned phone gives a program its new size today when the program over it ends and draws. Next core round if seen.
