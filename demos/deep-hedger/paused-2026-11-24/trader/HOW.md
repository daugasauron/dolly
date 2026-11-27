# How to use the screen

You have one browser window, and one command, `ui`, to see it and to use its mouse and keyboard.
Type each line as it stands; nothing else is needed.

    /home/daug/dev/dolly/work/dh-trader/ui open ADDRESS     open the page (give the address you were told)
    /home/daug/dev/dolly/work/dh-trader/ui WORD look             take a picture of the window; it answers with the picture's file: open that file to see the screen
    /home/daug/dev/dolly/work/dh-trader/ui WORD click X Y        click at a point
    /home/daug/dev/dolly/work/dh-trader/ui WORD move X Y         put the pointer on a point without clicking (some things show details under the pointer)
    /home/daug/dev/dolly/work/dh-trader/ui WORD drag X1 Y1 X2 Y2 press at the first point, release at the second
    /home/daug/dev/dolly/work/dh-trader/ui WORD scroll X Y DY    turn the wheel at a point: DY 300 goes down a little, -300 up
    /home/daug/dev/dolly/work/dh-trader/ui WORD type TEXT        type text where the cursor is (click a field first)
    /home/daug/dev/dolly/work/dh-trader/ui WORD key NAME         press one key: Enter, Tab, Escape, Backspace, ArrowDown, Control+A ...
    /home/daug/dev/dolly/work/dh-trader/ui WORD wait SECONDS     do nothing for a while (300 at most)
    /home/daug/dev/dolly/work/dh-trader/ui WORD close            close the window when you are done

- `open` answers with your window's word, four letters. Put it in place of WORD in every other
  command: the window answers nobody else. If `open` says a session is already open, someone else
  is using the window: wait and try again, and do not use any command until your own `open` worked.
- A point is where it is in the last picture: X counts from the left edge, Y from the top edge. The
  picture is 1536 wide and 864 high, so its middle is 768 432.
- You do not see anything happen until you `look` again. Look after every step or two.
- `open` can take a few minutes: the page starts a small computer of its own, and the graphics card
  is shared, so it may wait its turn first. That is not a fault.
- The window closes by itself 45 minutes after it opened. `open` again starts afresh.
- If a command answers "no browser is open", start again with `open`.
