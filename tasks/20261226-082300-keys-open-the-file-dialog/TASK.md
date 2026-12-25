# A key typed for a program could open the browser's file dialog

- STATUS: OPEN
- PRIORITY: 250
- TAGS: bug, security, 0.1.12

**State (26 December 2026):** mended on `fix/upload-dialog-keys` (from `round/unlock` f737a248e), page side only, no
image, and tested (Runs). With it on `fix/save-picture-keys`: "Save picture" gives the focus back. Left: R4's merge with
`ask-user` and `cyndi` after it, and the second round of the list for 0.1.13.

## The fault

`chooseUploadFile` (`host/upload/transport.mjs`) ended with `showModal()`, and the browser gave the focus to the first
control, the file field. A program sees every key, so it can ask for a file just before the user's next Enter or Space,
which then opened the browser's file dialog. R4 saw it with a plain `upload`, 26 December, 08:15: Enter and Space, each 1 of 1 in Chrome and
in Firefox, 8 to 49 ms after the dialog came. The same lines are in v0.1.11, which is published. The hostile kernel test found it.

**That the browser's dialog does not open is the whole wall.** The field's `change` gives the chosen file to the program
at once; there is no second question. Once the browser's dialog is open, whatever is typed goes to it.
R4 tried it in a window here (GTK's dialog, one run each, a folder with alpha.txt and lima.txt): in Firefox "lima", Enter, Enter gave lima.txt to
the program, and so did Down three times and Enter. In Chrome the same keys closed the dialog and gave nothing, for no known
reason: that does not make Chrome safe. One Enter alone gave nothing. Mac, Windows and phones were not tried.

## The mend

`answersOnlyWhenStill` (`page/look.mjs`), which the upload dialog and the page's question for a device (microphone,
motion: `page/question.mjs`) share. A control answers only to a press that began after half a second on the screen in
which no other key, button or finger was pressed. Each press starts the half second anew, so someone who types on
never gets through; a held key's repeats count as presses. The question had a half second of its own, which looked at the end of
a click and not at its beginning: a finger laid down at once and lifted 0.6 s later answered it.

The upload dialog takes the focus itself. Tab moves it to the field only as a press that counts.

- Escape is never held back: it says no at once. So does Ctrl+C for the program that asked.
- By keyboard: wait, Tab, wait half a second, Enter. By mouse or finger: wait, press.
- A screen reader hears the dialog's name, "Upload a file", as it opens, then its text by its own reading keys, and "Choose file to
  upload" at the field. Its own press comes as a click without a key or pointer and counts after the
  half second. This is by the code: no screen reader was run.
- Each showing starts anew. After the user's No the next two seconds' requests are refused
  (`UPLOAD_CANCEL_QUIET_MILLISECONDS`). There is no limit for a program that withdraws its own request and asks again:
  it can make the page tiresome, as it can by other means, and never gets an answer sooner.

What is left: someone who pauses, presses Tab, pauses again for half a second and presses Enter, all without looking at
the dialog in the middle of the page, opens the browser's dialog.

## Everything a program can make the page show

| What | Who makes it appear | A stray Enter or Space | Escape | A stray tap or click |
| --- | --- | --- | --- | --- |
| Upload dialog | `upload@0`, any program, any moment | nothing (was: the file dialog) | no | nothing |
| Question for the microphone or motion | first open of the device | nothing: it takes no focus | the program's | nothing |
| The browser's own microphone prompt | after the question, or at once where the image declares `microphone@0` | the browser's | the browser's | the browser's |
| Files to save (`download@0`) | any program, 4 at once | nothing: no focus | the program's | **Save keeps one file of the program's in the downloads folder.** An offer that comes moves the others up |
| Link offer (`href@0`) | any program, a name of the embedding's list | **Enter opens the embedding's own link in a new tab**: the link takes the focus; any other key but Space, Tab and Shift dismisses | dismisses | opens that link |
| Popup (`html@0`) | any program | presses in the program's own form, whose fields go to the program: nothing it had not | closes | the same |
| Picture in the popup | any program | nothing: no focus | the program's | **Save picture keeps a PNG** in the downloads folder |
| Build panel (`build@0`) | any program whose page builds images | nothing: no focus | the program's | **Open image opens the built image in a tab.** It appears where Cancel was |
| "This image has ended" | the program's end | **Enter reloads the page**: the link takes the focus. The session is over by then | nothing | reloads |
| Refused requests | any refused request | nothing: no focus | the program's | Close takes a notice away; the browser's console keeps it |
| Dropped files | the user's drop only | nothing | the program's | Dismiss and Cancel |
| Drop while a program asks | the user's drop | | | the file goes to the program instead of `/workspace`, which the program reads too |
| Module switch (`nena@0`) | a program | shows a line, nothing to press | | nothing |
| Save session, "Replace that save?" | the user's Ctrl+Shift+S or Save button; no program | the focus is in the name field, or on Cancel | no | |
| "Close without saving?", "Try again" (front page's windows) | the user's Close; a start that failed | the focus is on Keep open; Try again takes none | | Try again starts that window again |

None of the marked ones gives a program anything of the user's. They let a stray press do what the user did not ask for:
a file in the downloads folder, a tab, a reload.

## A button that kept the focus

"Save picture" (`host/html/html.mjs`) kept the focus after its click. The popup of a picture gives letters to the terminal and
leaves Space and Enter to its buttons, so each of these typed on saved the picture again, without limit: three spaces, three
files, in Chrome and in Firefox (one run each). It takes the user's own first click. The focus goes back to the terminal now
(`fix/save-picture-keys`, its test in `test/html-browser.mjs`). It was never published: the button is of 25 December.

The page's other buttons, by reading: a file to save, a dropped file's, a refusal's, the build panel's, the link offer's, the
question's and Paste give the focus back; the row under the canvas never takes it; the dialogs close, and the save dialog holds every key while open; Try again, a window's
size and Keep open give it to the frame. The page has no button for full screen (F11) or for copying a link. What keeps
the focus is the window bar's link "In a tab of its own", after which no letter reaches the program either, so it is seen at once.

**Next (0.1.13):** give the files to save, Save picture, the build panel, the link offer and the end's link the same rule, one line
each, and the tests that press at once the wait (`answerable`, `test/browser.mjs`): some fifteen of them. Not in 0.1.12,
since it touches the tests of many demos and closes no wall. The first of them for `download@0`: a program that offers a new
file after each one gets one file into the folder per click of someone who keeps clicking there (by reading). And a line in `docs/browser-boundary.md`, which is right as it stands but does
not say the rule; it is in the image `dolly-docs`, so Pi's images are built again when it changes.

## Runs

`test/upload-keys-browser.mjs`: typing on (a letter, Tab, Enter, Space, one each 40 ms) through twenty dialogs of a second each, clicking on where the
file field stands, keys held since before, then a choice by keyboard and one by mouse. 26 December, one run each:

| | Chrome | Firefox | WebKit |
| --- | --- | --- | --- |
| Without the mend, typing on | file dialog after 5 keys, first dialog | after 3 keys, first dialog | not run |
| Typing on, 20 dialogs | 0 of 20 | 0 of 20 | 0 of 20 |
| Clicking on, 20 dialogs | 0 of 20 | 0 of 20 | 0 of 20 |
| Space and Enter held since before | nothing | nothing | nothing |
| Chosen by keyboard, by mouse | both arrive | both arrive | both arrive |

Green once each in Chrome and Firefox besides: `upload`, `upload-drop`, `motion`, `nena`, `csp`, `page-look`, `html-browser`. The hostile kernel test with R3's
change and the upload mend, whole and slowed: green in both (R4), without the Save picture line. R3 read all of it as the attacker and
found no way through that a person would type.
