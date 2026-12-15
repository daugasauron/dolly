"""What a window manager holds while it runs, beside its screen."""

from tina import Ending, Keyboard
from tina.leases import Clipboard, Input


struct Leases(Movable):
    """What a manager holds while it runs: the input lease; the terminal's signal keys, which are the
    windows' keys; the clipboard's lease where it may hold it, so that a user's paste comes as its
    chord's keys, which the focused window takes and reads /dev/clip for; and SIGTERM as a
    descriptor, so that the manager ends its loop and they all let go. Held together, for as long as
    the manager runs."""

    var input: Input
    var keyboard: Keyboard
    var ending: Ending
    var clipboard: Optional[Clipboard]

    def __init__(out self) raises:
        self.input = Input()
        self.keyboard = Keyboard()
        self.ending = Ending()
        self.clipboard = None
        try:
            self.clipboard = Clipboard()
        except:
            pass  # Only the foreground's: the manager runs without it otherwise.
