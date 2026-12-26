# Draw me: the picture is garbled when the page gets smaller or the phone is turned

- STATUS: OPEN
- PRIORITY: 100
- TAGS: release,draw-me,gpu,phone

Found 26 December 2026 by agent 03 on the release's images: the picture is garbled after the page is made smaller or a phone is turned, and in
Firefox once in three plays from the start. Cause by the commit: the surface takes its size once, when it is named, and the picture's buffer was
replaced only when it grew, so the rows were shown at the old width. The test had never changed the page's size.

Mend: 5934b5a0c (Draw me's picture code, two recipes, its test, which now turns the page). At 18:07 approved to be merged and built again
(draw-me-build, draw-me).

Done when: the new test is red on the old image and green ten times per browser on the new one; a phone-sized page turned back and forth while
a picture is drawn stays whole; the other demos of the landing page are looked over for the same fault.
