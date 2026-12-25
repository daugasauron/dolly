# Text beyond a US keyboard comes out wrong in an X window when the program reads its keys late

- STATUS: OPEN
- PRIORITY: 45
- TAGS: x11,input,0.1.12

`demos/desktop/test/desktop-text-browser.mjs`, Firefox, 25 December 09:35, load average about 60 (the
round's images building), input@0 at 0e47e8924 on the images of before the round: of the iroha's 47
kana typed at once into Ghostty, 15 were wrong. Chrome passed just before (36.2 s).

    typed  いろはにほへとちりぬるをわかよたれそつねならむうゐのおくやまけふこえてあさきゆめみしゑひもせす
    came   いろはにほわかよたぬるをわかよたれそつねならふこえてあくやまめみしゑひもさきゆめみしゑひもせす

Every wrong character is a later one of the same text: 7 places later in the first run of four, 9 in the
others. So the characters were not lost or mistyped: `sdlTypeText` (demos/x11/xsdl/sdl.c) gives each a
spare keycode, uses a keycode again once `SPARE_HOLD` (250 ms) has passed, and the client, which reads
the keymap as it is when it looks, looked later than that. A fixed time stands for "the client has read
it", which a loaded machine breaks.

Not measured: whether the text sent at once by 0e47e8924 makes it more frequent, and how often it
happens on a quiet machine (10 of 10 passed in both browsers on 11 December, at a load of 25 to 40).

Done when the reuse of a spare key waits for the client instead of for a time, and the test passes ten
times in both browsers beside a build that loads every core.
