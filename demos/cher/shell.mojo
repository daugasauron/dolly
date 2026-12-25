"""The phone shell's desk, without its files: one app at a time at the screen's size under a gesture
bar, the home screen (the window titled as it is told, a launcher's) when no app is, the switcher of
every app scaled.

It takes /dev/win/wm's changes (`manage`), touch@0's records (`touch`) and input@0's (`key`), and
leaves the records it sends to windows in `outbox`. Fingers that start at an edge are its gestures:
up from the bottom, a short swipe goes home and a long one to the switcher; along the bottom, the app
before or the oldest; in from a side, the app's back (the key BrowserBack). The first other finger
reaches the app shown, or the home screen, as a pointer record with its contact. It draws through
aretha's compositor, which holds the windows' pixels: a list of draws and the damage, only what
changed. It only manages windows.
"""

from aretha import Compositor, Draw, Rect
from tina import (
    CLOSE, DAMAGE, FOCUS, GONE, KEY, MOVE, NEW, POINTER, PRESS, PRIMARY, RELEASE, RESIZE, SHOWN, Change, Record,
    Sent,
)
from tina import TEXT as TEXT_RECORD
from tina import space as program_space
from tina.leases import BUTTON, CANCEL, DOWN, UP, Touch

comptime BAR = 48  # The gesture bar's height, and the bottom edge's band.
comptime EDGE = 32  # The sides' bands.
comptime GAP = 24
comptime BACKGROUND: UInt32 = 0xFF1C1C1C
comptime DIM: UInt32 = 0xFF101010
comptime HANDLE: UInt32 = 0xFFD7E3E8


@fieldwise_init
struct App(Copyable, Movable):
    var id: UInt64
    var width: Int
    var height: Int
    var shown: Bool
    var used: UInt64  # When it was last the app shown: the switcher's and the bottom edge's order.
    var image: Int  # Its pixels in the compositor.
    var drawn: Bool  # Its damage is on the screen: it is told FRAME, to draw its next.
    var surface: UInt64  # Its surface, which its image is; 0 for its frame file.


struct Shell(Movable):
    var apps: List[App]  # By use, the most recent first.
    var home: List[App]  # The home screen's window, if one is open.
    var front: UInt64  # The app shown, or 0: the home screen or the switcher.
    var switcher: Bool
    var uses: UInt64
    var width: Int
    var height: Int
    var scale: UInt32  # The screen's, in thousandths: 0 until the page says.
    var home_title: String  # The home screen's window's title.
    var outbox: List[Sent]
    var framed: List[UInt64]  # Windows drawn into the screen's last frame: told FRAME once it is shown.
    var compositor: Compositor
    var surfaced: Dict[Int, UInt64]  # The handles of the windows' surfaces that changed, the last of each, by its
    # image: the program imports them (compositor.surface, Dolly's alone).
    var damage: List[Rect]  # What changed since the last frame.
    var files: Bool  # A window's pixels are its frame file's (else written to the compositor).
    var space: String  # The window space it manages, whose directories hold the windows' files.
    # The first finger down, until it is up: where it started, and which band.
    var finger: Int  # Its id, or -1.
    var finger_x: Int
    var finger_y: Int
    var contacts: List[Tuple[Int, UInt64]]  # Each finger that went down in a window (0: none, or closed since), and that window.
    var edge: Int  # 0 content, 1 the bottom, 2 a side.

    def __init__(out self, width: Int, height: Int, home: String = "", files: Bool = True, space: String = ""):
        self.apps = List[App]()
        self.home = List[App]()
        self.front = 0
        self.switcher = False
        self.uses = 0
        self.width = width
        self.height = height
        self.scale = 0
        self.home_title = home
        self.outbox = List[Sent]()
        self.framed = List[UInt64]()
        self.compositor = Compositor(width, height)
        self.surfaced = Dict[Int, UInt64]()
        self.damage = [Rect(0, 0, width, height)]
        self.files = files
        self.space = space if space else program_space()  # The program's own, by default.
        self.finger = -1
        self.finger_x = 0
        self.finger_y = 0
        self.contacts = []
        self.edge = 0

    def dirty(self) -> Bool:
        return len(self.damage) != 0

    def everything(mut self):
        """The whole screen to draw again: what is shown changed."""
        self.damage.append(Rect(0, 0, self.width, self.height))

    def damaged(mut self, id: UInt64, top: Int, rows: Int) raises:
        """A window's rows changed (its pixels are in the compositor's image): where it is shown at
        its own size those rows, else what shows it."""
        var at = self.find(id)
        if at >= 0:
            self.compositor.rows_changed(self.apps[at].image, top, rows)
            self.apps[at].drawn = True
            if self.switcher:
                self.sort_recent()
                self.damage.append(self.card(self.find(id)))
            elif self.front == id:
                if self.apps[at].width == self.width and self.apps[at].height == self.height:
                    self.damage.append(Rect(0, top, self.width, rows))
                else:
                    self.everything()
        elif len(self.home) != 0 and self.home[0].id == id:
            self.compositor.rows_changed(self.home[0].image, top, rows)
            self.home[0].drawn = True
            if self.home[0].shown:
                self.everything()

    def find(self, id: UInt64) -> Int:
        for i in range(len(self.apps)):
            if self.apps[i].id == id:
                return i
        return -1

    def send(mut self, id: UInt64, var record: Record):
        self.outbox.append(Sent(id, record^))

    def target(self) -> UInt64:
        """What the fingers and keys reach: the app in front, or the home screen without one."""
        if self.front != 0:
            return self.front
        if self.switcher or len(self.home) == 0:
            return 0
        return self.home[0].id

    def fit(mut self, id: UInt64):
        """At the screen's size."""
        self.send(id, Record.of_resize(self.width, self.height, self.scale))

    def show(mut self):
        """Which windows are on the screen: the app in front, every app in the switcher, or home."""
        for i in range(len(self.apps)):
            var shown = self.switcher or self.apps[i].id == self.front
            if shown != self.apps[i].shown:
                self.apps[i].shown = shown
                self.send(self.apps[i].id, Record.of(SHOWN, UInt32(Int(shown))))
        if len(self.home) != 0:
            var shown = self.front == 0 and not self.switcher
            if shown != self.home[0].shown:
                self.home[0].shown = shown
                self.send(self.home[0].id, Record.of(SHOWN, UInt32(Int(shown))))
        self.everything()

    def sort_recent(mut self):
        for i in range(1, len(self.apps)):
            var j = i
            while j > 0 and self.apps[j - 1].used < self.apps[j].used:
                self.apps.swap_elements(j - 1, j)
                j -= 1

    def bring(mut self, id: UInt64):
        """The app (or 0, home) in front."""
        if self.front != 0 and self.front != id:
            self.send(self.front, Record.of(FOCUS, 0))
        if id != 0 and id != self.front:
            self.send(id, Record.of(FOCUS, 1))
        self.front = id
        self.switcher = False
        var at = self.find(id)
        if at >= 0:
            self.uses += 1
            self.apps[at].used = self.uses
        self.show()

    def let_go(mut self, image: Int):
        self.compositor.release_image(image)
        _ = self.surfaced.pop(image, 0)

    def manage(mut self, change: Change) raises:
        """A change of /dev/win/wm; DAMAGE's rows are the files' side's (`damaged`)."""
        var id = change.id
        var is_home = len(self.home) == 0 and self.home_title != "" and change.title == self.home_title
        if change.kind == NEW:
            var image = self.compositor.file_image(String(self.space, "/", id, "/frame"), change.width, change.height) if self.files else self.compositor.image(change.width, change.height)
            var app = App(id, change.width, change.height, False, 0, image, False, change.surface)
            if change.surface != 0:
                self.surfaced[image] = change.surface
            self.fit(id)
            if is_home:
                self.home.append(app^)
                self.show()
                return
            self.apps.append(app^)
            self.bring(id)
        elif change.kind == GONE:
            for i in range(len(self.contacts)):
                if self.contacts[i][1] == id:
                    self.contacts[i] = (self.contacts[i][0], UInt64(0))
            if len(self.home) != 0 and self.home[0].id == id:
                self.let_go(self.home.pop().image)
            var at = self.find(id)
            if at >= 0:
                self.let_go(self.apps.pop(at).image)
                if self.front == id:
                    self.front = 0
                self.sort_recent()
                if not self.switcher and self.front == 0 and len(self.apps) != 0:
                    self.bring(self.apps[0].id)
            self.show()
        elif change.kind != DAMAGE:
            var at = self.find(id)
            if at >= 0:
                var resized = self.apps[at].width != change.width or self.apps[at].height != change.height
                if resized:
                    self.apps[at].width = change.width
                    self.apps[at].height = change.height
                    self.compositor.resize_image(self.apps[at].image, change.width, change.height)
                    self.everything()
                if resized or change.surface != self.apps[at].surface:
                    self.apps[at].surface = change.surface
                    self.surfaced[self.apps[at].image] = change.surface
            elif len(self.home) != 0 and self.home[0].id == id:
                var resized = self.home[0].width != change.width or self.home[0].height != change.height
                if resized:
                    self.home[0].width = change.width
                    self.home[0].height = change.height
                    self.compositor.resize_image(self.home[0].image, change.width, change.height)
                    self.everything()
                if resized or change.surface != self.home[0].surface:
                    self.home[0].surface = change.surface
                    self.surfaced[self.home[0].image] = change.surface
            # A program names its window after opening it, which may be after its new line: the
            # app titled as the home screen becomes it.
            if at >= 0 and is_home:
                var app = self.apps.pop(at)
                if self.front == app.id:
                    self.front = 0
                self.home.append(app^)
                self.show()

    def card(self, index: Int) -> Rect:
        """The switcher's card of the Nth app by use."""
        var width = (self.width - GAP * 3) // 2
        var height = width * self.height // self.width
        return Rect(GAP + index % 2 * (width + GAP), GAP * 2 + index // 2 * (height + GAP), width, height)

    def pointer(mut self, record: Touch, primary: Bool = True):
        """A finger, to the window it went down in until it lifts, whatever is in front by then: its
        contact (from 1) and pressure, and whether it is the first."""
        if record.phase == DOWN:
            self.contacts.append((Int(record.id), self.target()))
        var ended = record.phase == UP or record.phase == CANCEL
        for i in range(len(self.contacts)):
            if self.contacts[i][0] == Int(record.id):
                var id = self.contacts[i][1]
                if ended:
                    _ = self.contacts.pop(i)
                if id != 0:
                    var pointer = Record.of(POINTER, PRESS if record.phase == DOWN else RELEASE if ended else MOVE, Int(record.x), Int(record.y))
                    pointer.flags = PRIMARY if primary else 0
                    pointer.a = record.id + 1
                    pointer.b = record.pressure
                    self.send(id, pointer^)
                return

    def back(mut self):
        """Back, the shell's gesture or the page's button: the key BrowserBack to the app, or from
        the switcher home."""
        if self.front != 0:
            self.send(self.front, Record.of_key("BrowserBack", PRESS))
            self.send(self.front, Record.of_key("BrowserBack", RELEASE))
        elif self.switcher:
            self.bring(0)

    def touch(mut self, record: Touch):
        var x = Int(record.x)
        var y = Int(record.y)
        if record.phase == BUTTON:
            self.back()  # The bar's one button.
            return
        if record.phase == DOWN and self.finger < 0:
            self.finger = Int(record.id)
            self.finger_x = x
            self.finger_y = y
            if y >= self.height - BAR:
                self.edge = 1
            elif self.front != 0 and (x < EDGE or x >= self.width - EDGE):
                self.edge = 2
            else:
                self.edge = 0
                self.pointer(record)
            return
        if Int(record.id) != self.finger:
            # Beside the first in an app, a contact of its own.
            if record.phase != DOWN or (self.finger >= 0 and self.edge == 0 and self.front != 0):
                self.pointer(record, primary=False)
            return
        var dx = x - self.finger_x
        var dy = self.finger_y - y
        var ended = record.phase == UP or record.phase == CANCEL
        if self.edge == 0:
            self.pointer(record)
        if not ended:
            return
        self.finger = -1
        if self.edge == 1:
            self.sort_recent()
            if abs(dx) > 80 and abs(dx) > dy and self.front != 0 and len(self.apps) > 1:
                # Along the bar: rightward the app used before this one, leftward the oldest.
                self.bring(self.apps[1 if dx > 0 else len(self.apps) - 1].id)
            elif dy > self.height * 35 // 100 and len(self.apps) != 0:
                if self.front != 0:
                    self.send(self.front, Record.of(FOCUS, 0))
                self.front = 0
                self.switcher = True
                self.show()
            elif dy > 40:
                self.bring(0)
        elif self.edge == 2:
            if abs(dx) > 60:
                self.back()
        elif self.switcher:
            for i in range(len(self.apps)):
                var c = self.card(i)
                if (
                    self.finger_x >= c.x and self.finger_x < c.x + c.width
                    and self.finger_y >= c.y and self.finger_y < c.y + c.height
                ):
                    # A card swiped up closes its app; tapped, it is shown.
                    if dy > c.height // 3:
                        self.send(self.apps[i].id, Record.of(CLOSE))
                    else:
                        self.bring(self.apps[i].id)
                    return
            self.bring(0)

    def key(mut self, var record: Record) raises:
        if record.type == RESIZE and record.x > 0 and record.y > 0:
            # The page turned or resized: every window takes the new screen.
            self.width = Int(record.x)
            self.height = Int(record.y)
            self.scale = record.scale()
            for i in range(len(self.apps)):
                self.fit(self.apps[i].id)
            if len(self.home) != 0:
                self.fit(self.home[0].id)
            self.compositor.resize(self.width, self.height)
            self.everything()
        elif self.switcher and record.type == KEY and record.key() == "BrowserBack":
            # The browser's Back (a phone's back gesture) closes the switcher; else it is the app's key.
            if record.action == PRESS:
                self.bring(0)
        elif record.type == KEY or record.type == TEXT_RECORD:
            var id = self.target()
            if id != 0:
                self.send(id, record^)

    def draws(mut self) -> List[Draw]:
        """The app in front at the screen's size, or every app's card, or the home screen; the bar's
        handle over it."""
        var whole = Rect(0, 0, self.width, self.height)
        var draws = List[Draw]()
        if self.front != 0:
            draws.append(Draw.image(whole, self.apps[self.find(self.front)].image))
        elif self.switcher:
            draws.append(Draw.fill(whole, DIM))
            self.sort_recent()
            for i in range(len(self.apps)):
                draws.append(Draw.image(self.card(i), self.apps[i].image))
        elif len(self.home) != 0:
            draws.append(Draw.image(whole, self.home[0].image))
        else:
            draws.append(Draw.fill(whole, BACKGROUND))
        draws.append(Draw.fill(Rect(self.width // 2 - 60, self.height - BAR // 2 - 3, 120, 6), HANDLE))
        return draws^

    def draw(mut self) raises -> List[Rect]:
        """What changed, drawn: the damage, given back for the display to show."""
        var damage = self.damage^
        self.damage = List[Rect]()
        self.compositor.draw(self.draws(), damage)
        for i in range(len(self.apps)):
            if self.apps[i].drawn and self.apps[i].shown:
                self.apps[i].drawn = False
                self.framed.append(self.apps[i].id)
        if len(self.home) != 0 and self.home[0].drawn and self.home[0].shown:
            self.home[0].drawn = False
            self.framed.append(self.home[0].id)
        return damage^
