# After a phone call the sound can stay off until the page is reloaded

- STATUS: OPEN
- PRIORITY: 100
- TAGS: audit,audio,microphone,mobile,page

## State
Found by reading, 24 December 2026, at main 069e5a4c0. Not run. Nothing is changed. Still so on round/0.1.12 (edf841846).

**The sound's half is mended on `round/speed`, 25 December** (way 1, in `host/audio/audio.mjs`): a touch or key resumes the sound in every state
but running and closed. The microphone's half and the iPhone are open.

## The finding
The page may play sound only after a touch or a key, so `host/audio/provider.mjs:30-37` starts the sound again at each one, but only when its state is `"suspended"`. There is a third state, `"interrupted"`: Safari on the iPhone gives it when a call, an alarm or another program takes the sound, and the Web Audio standard has taken it over. In that state `resume()` is never called here.

If the browser does not go on by itself afterwards, every touch is ignored and the sound is off for good. The clock of the sound stands too, so the queue never empties and each write answers EAGAIN (`:76-79`). A game that waits for room in its sound queue then stands still. While merely suspended the same happens, but the next touch ends it.

The microphone is alike in small: `resume()` is called once, at the start (`host/microphone/provider.mjs:61`), and only a track's `ended` is watched (`:56-58`), not `mute`. During a call the page goes on showing "Microphone on", and the program hears silence or nothing, with no way to tell.

**Read:** the comparison with one word. **From memory, not tried:** that Safari uses the other word, and that it does not always go on by itself.

## Ways to reconcile
1. **Recommended:** ask for `state !== "running" && state !== "closed"`. One line, page only, no image rebuilt. For the microphone, resume at the same events.
2. A new state in the microphone's contract for "muted by the system". Changes the contract; only if a program needs it.

## Done when
A unit test gives the provider a context whose state is `"interrupted"`: a touch calls `resume()`. On an iPhone, sound comes back after a call.
