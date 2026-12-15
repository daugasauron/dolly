"""The phone shell's desk, without its files: one app at a time at the screen's size under a gesture
bar, the home screen (the window of kind home, a launcher's) when no app is, the switcher of every
app scaled.

It takes the lines of /dev/win/wm (`manage`), touch@0's records (`touch`) and input@0's
(`key`), and leaves the events it sends to windows in `outbox`. Fingers that start at an edge
are its gestures: up from the bottom, a short swipe goes home and a long one to the switcher; along
the bottom, the app before or the oldest; in from a side, the app's back. Other fingers reach the
app shown, or the home screen, as pointer records. It draws through aretha's compositor, which
holds the windows' pixels: a list of draws and the damage, only what changed. It only manages
windows.
"""

from layout import MutTileTensor, TensorLayout

from aretha import Compositor, Draw, Rect

from win import (
    BACK, BUTTON, CANCEL, CLOSE, DOWN, FOCUS, FRAME, INSETS, KEY, POINTER, PRESS, RELEASE, SHOWN, SURFACE,
    TEXT_EVENT, UP, Event, Sent, Touch, fields, number,
)

comptime BAR = 48  # The gesture bar's height, and the bottom edge's band.
comptime EDGE = 32  # The sides' bands.
comptime GAP = 24
comptime BACKGROUND: UInt32 = 0xFF1C1C1C
comptime DIM: UInt32 = 0xFF101010
comptime HANDLE: UInt32 = 0xFFD7E3E8
comptime DRAG: UInt32 = 2


@fieldwise_init
struct App(Copyable, Movable):
    var id: UInt64
    var width: Int
    var height: Int
    var shown: Bool
    var used: UInt64  # When it was last the app shown: the switcher's and the bottom edge's order.
    var image: Int  # Its pixels in the compositor.
    var drawn: Bool  # Its damage is on the screen: it is told FRAME, to draw its next.


struct Shell(Movable):
    var apps: List[App]  # By use, the most recent first.
    var home: List[App]  # The home screen's window, if one is open.
    var front: UInt64  # The app shown, or 0: the home screen or the switcher.
    var switcher: Bool
    var uses: UInt64
    var width: Int
    var height: Int
    var outbox: List[Sent]
    var compositor: Compositor
    var damage: List[Rect]  # What changed since the last frame.
    var previous: List[Rect]  # What the last frame drew: the display's other buffer lacks it.
    var files: Bool  # A window's pixels are its frame file's (else written to the compositor).
    # The first finger down, until it is up: where it started, and which band.
    var finger: Int  # Its id, or -1.
    var finger_x: Int
    var finger_y: Int
    var edge: Int  # 0 content, 1 the bottom, 2 a side.

    def __init__(out self, width: Int, height: Int, files: Bool = True):
        self.apps = List[App]()
        self.home = List[App]()
        self.front = 0
        self.switcher = False
        self.uses = 0
        self.width = width
        self.height = height
        self.outbox = List[Sent]()
        self.compositor = Compositor()
        self.damage = [Rect(0, 0, width, height)]
        self.previous = [Rect(0, 0, width, height)]
        self.files = files
        self.finger = -1
        self.finger_x = 0
        self.finger_y = 0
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

    def send(mut self, id: UInt64, var event: Event):
        self.outbox.append(Sent(id, event^))

    def target(self) -> UInt64:
        """What the fingers and keys reach: the app in front, or the home screen without one."""
        if self.front != 0:
            return self.front
        if self.switcher or len(self.home) == 0:
            return 0
        return self.home[0].id

    def fit(mut self, id: UInt64):
        """At the screen's size, above the gesture bar's inset."""
        self.send(id, Event.simple(SURFACE, 0, self.width, self.height))
        var insets = Event.simple(INSETS)
        insets.data[12] = UInt8(BAR & 0xFF)  # The fourth int32, the bottom, little-endian.
        self.send(id, insets^)

    def show(mut self):
        """Which windows are on the screen: the app in front, every app in the switcher, or home."""
        for i in range(len(self.apps)):
            var shown = self.switcher or self.apps[i].id == self.front
            if shown != self.apps[i].shown:
                self.apps[i].shown = shown
                self.send(self.apps[i].id, Event.simple(SHOWN, UInt32(Int(shown))))
        if len(self.home) != 0:
            var shown = self.front == 0 and not self.switcher
            if shown != self.home[0].shown:
                self.home[0].shown = shown
                self.send(self.home[0].id, Event.simple(SHOWN, UInt32(Int(shown))))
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
            self.send(self.front, Event.simple(FOCUS, 0))
        if id != 0 and id != self.front:
            self.send(id, Event.simple(FOCUS, 1))
        self.front = id
        self.switcher = False
        var at = self.find(id)
        if at >= 0:
            self.uses += 1
            self.apps[at].used = self.uses
        self.show()

    def manage(mut self, line: StringSlice) raises:
        """A line of /dev/win/wm."""
        var parts = fields(line, 5)
        ref words = parts[0]
        if words[0] == "new" and len(words) == 5:
            var id = UInt64(number(words[1]))
            var width = number(words[2])
            var height = number(words[3])
            var image = self.compositor.file_image(String("/dev/win/", id, "/frame"), width, height) if self.files else self.compositor.image(width, height)
            var app = App(id, width, height, False, 0, image, False)
            self.fit(id)
            if words[4] == "home" and len(self.home) == 0:
                self.home.append(app^)
                self.show()
                return
            self.apps.append(app^)
            self.bring(id)
        elif words[0] == "ctl" and len(words) == 5:
            var at = self.find(UInt64(number(words[1])))
            var width = number(words[2])
            var height = number(words[3])
            if at >= 0 and (self.apps[at].width != width or self.apps[at].height != height):
                self.apps[at].width = width
                self.apps[at].height = height
                self.compositor.resize_image(self.apps[at].image, width, height)
                self.everything()
            elif len(self.home) != 0 and self.home[0].id == UInt64(number(words[1])):
                self.home[0].width = width
                self.home[0].height = height
                self.compositor.resize_image(self.home[0].image, width, height)
                self.everything()
            # A program says its kind after its window is open, which may be after its new line:
            # an app that is the launcher's becomes the home screen.
            if at >= 0 and words[4] == "home" and len(self.home) == 0:
                var app = self.apps.pop(at)
                if self.front == app.id:
                    self.front = 0
                self.home.append(app^)
                self.show()
        elif words[0] == "raise":
            var id = UInt64(number(words[1]))
            if self.find(id) >= 0:
                self.bring(id)
        elif words[0] == "gone":
            var id = UInt64(number(words[1]))
            if len(self.home) != 0 and self.home[0].id == id:
                self.compositor.release_image(self.home.pop().image)
            var at = self.find(id)
            if at >= 0:
                self.compositor.release_image(self.apps.pop(at).image)
                if self.front == id:
                    self.front = 0
                self.sort_recent()
                if not self.switcher and self.front == 0 and len(self.apps) != 0:
                    self.bring(self.apps[0].id)
            self.show()

    def card(self, index: Int) -> Rect:
        """The switcher's card of the Nth app by use."""
        var width = (self.width - GAP * 3) // 2
        var height = width * self.height // self.width
        return Rect(GAP + index % 2 * (width + GAP), GAP * 2 + index // 2 * (height + GAP), width, height)

    def pointer(mut self, action: UInt32, x: Int, y: Int):
        var id = self.target()
        if id != 0:
            self.send(id, Event.simple(POINTER, action, x, y))

    def back(mut self):
        """Back: the app's, or from the switcher home."""
        if self.front != 0:
            self.send(self.front, Event.simple(BACK))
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
                self.pointer(PRESS, x, y)
            return
        if self.finger < 0 or Int(record.id) != self.finger:
            return
        var dx = x - self.finger_x
        var dy = self.finger_y - y
        var ended = record.phase == UP or record.phase == CANCEL
        if self.edge == 0:
            self.pointer(RELEASE if ended else DRAG, x, y)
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
                    self.send(self.front, Event.simple(FOCUS, 0))
                self.front = 0
                self.switcher = True
                self.show()
            elif dy > 40:
                self.bring(0)
        elif self.edge == 2:
            if abs(dx) > 60:
                self.send(self.front, Event.simple(BACK))
        elif self.switcher:
            for i in range(len(self.apps)):
                var c = self.card(i)
                if (
                    self.finger_x >= c.x and self.finger_x < c.x + c.width
                    and self.finger_y >= c.y and self.finger_y < c.y + c.height
                ):
                    # A card swiped up closes its app; tapped, it is shown.
                    if dy > c.height // 3:
                        self.send(self.apps[i].id, Event.simple(CLOSE))
                    else:
                        self.bring(self.apps[i].id)
                    return
            self.bring(0)

    def key(mut self, var event: Event):
        if event.type == SURFACE and event.x > 0 and event.y > 0:
            # The page turned or resized: every window takes the new screen.
            self.width = Int(event.x)
            self.height = Int(event.y)
            for i in range(len(self.apps)):
                self.fit(self.apps[i].id)
            if len(self.home) != 0:
                self.fit(self.home[0].id)
            self.everything()
            self.previous.append(Rect(0, 0, self.width, self.height))
        elif event.type == KEY or event.type == TEXT_EVENT:
            var id = self.target()
            if id != 0:
                self.send(id, event^)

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

    def draw[LT: TensorLayout](mut self, screen: MutTileTensor[DType.uint32, LT, _]):
        """What changed, into the display's frame: this frame's damage and the frame before's."""
        var region = self.damage.copy()
        region.extend(self.previous.copy())
        self.compositor.draw(screen, self.draws(), region)
        self.previous = self.damage^
        self.damage = List[Rect]()
        for i in range(len(self.apps)):
            if self.apps[i].drawn and self.apps[i].shown:
                self.apps[i].drawn = False
                self.send(self.apps[i].id, Event.simple(FRAME))
        if len(self.home) != 0 and self.home[0].drawn and self.home[0].shown:
            self.home[0].drawn = False
            self.send(self.home[0].id, Event.simple(FRAME))
