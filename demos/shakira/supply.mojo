"""What the house lacks when it is first seen, and fetches while one looks: /etc/shakira/needs says what a command needs, and
/etc/shakira/fetch brings one package at a time with amy. First what was pressed, then for the room of the eye, then the rest, in the
order of the needs. Nothing is fetched unasked while the eye has just come somewhere: what is stopped gives the line free only once
it is down."""

from std.os import listdir, remove
from std.os.path import exists

from finder import SIZES
from front import part_of, told_by_amy
from hall import Hall

comptime COMING = "/tmp/shakira/coming/"
comptime EDITOR = "/tmp/shakira/early/nvim"  # There until the editor is here: it comes before what nobody pressed.
comptime HERE = "/etc/dolly/files/"  # A file for each package that is installed.
comptime NOT_YET = ", not open yet"
comptime AGAIN = ", press: again"
comptime STAYS = 1000  # ms that the eye stays before something is fetched that nobody pressed.
comptime PRESSED = 0
comptime ROOM_OF_EYE = 1
comptime REST = 2
comptime NOBODY = 3


struct Need(Copyable, Movable):
    var key: String  # A word of the command.
    var name: String  # Its picture's, and what it is called until it opens.
    var packages: List[String]

    def __init__(out self, line: String):
        var words = line.split()
        self.key = String(words[0])
        self.name = String(words[1])
        self.packages = List[String]()
        for n in range(2, len(words)):
            self.packages.append(String(words[n]))

    def of(self, command: String) -> Bool:
        for word in command.split():
            if word == self.key:
                return True
        return False


struct Supply(Movable):
    var needs: List[Need]
    var sizes: Dict[String, Float64]  # Megabytes that a package fetches.
    var stops: String  # The commands' words of /etc/shakira/stops.
    var here: List[String]
    var coming: String  # The package being fetched,
    var said: String  # and what amy has said of it.
    var stopped: Bool  # It gives way to another one.
    var failed: List[String]
    var looked: Int  # ms
    var room: Int  # The eye's, -1 before the house.
    var since: Int  # ms, when the eye came there.

    def __init__(out self):
        self.needs = List[Need]()
        self.sizes = Dict[String, Float64]()
        self.stops = text_of("/etc/shakira/stops")
        self.here = List[String]()
        self.coming = String()
        self.said = String()
        self.stopped = False
        self.failed = List[String]()
        self.looked = 0
        self.room = -2
        self.since = 0

    def read(mut self, path: String):
        try:
            with open(path, "r") as f:
                for line in f.read().splitlines():
                    if len(line.split()) > 2:
                        self.needs.append(Need(String(line)))
            with open(SIZES, "r") as f:
                var words = f.read().split()
                for n in range(0, len(words) - 1, 2):
                    self.sizes[String(words[n])] = atof(words[n + 1])
            for name in listdir(COMING):  # The house before this one was fetching it.
                if name.endswith(".pid") and not exists(String(COMING, name.removesuffix(".pid"), ".over")):
                    self.coming = String(name.removesuffix(".pid"))
        except:
            pass

    def need(self, command: String) -> Int:
        for n in range(len(self.needs)):
            if self.needs[n].of(command):
                return n
        return -1

    def has(mut self, package: String) -> Bool:
        if package in self.here:
            return True
        if package == self.coming or not exists(HERE + package):
            return False
        self.here.append(package)
        return True

    def lacks(mut self, command: String) -> String:
        """The first package that the command needs and that is not here; empty: it can start."""
        var n = self.need(command)
        if n >= 0:
            for package in self.needs[n].packages.copy():
                if not self.has(package):
                    return package
        return String()

    def rank(self, hall: Hall, package: String) -> Int:
        """Who waits for it."""
        var best = NOBODY
        for wish in hall.wishes:
            if wish.lacks == package and not wish.poster:
                best = min(best, PRESSED if not wish.waits else (ROOM_OF_EYE if wish.room == self.room else REST))
        return best

    def next(self, hall: Hall) -> String:
        """The package to fetch now."""
        var next = String()
        var best = (PRESSED + 1 if hall.now - self.since < STAYS or exists(EDITOR) else NOBODY, 0)
        for wish in hall.wishes:
            if wish.waits and not hall.rests():
                continue
            if wish.lacks and not wish.poster and wish.lacks not in self.failed:
                var rank = (self.rank(hall, wish.lacks), self.need(wish.command))
                if rank[0] < best[0] or (rank[0] == best[0] and rank[1] < best[1]):
                    best = rank
                    next = wish.lacks
        return next^

    def pressed(mut self, mut hall: Hall):
        """The still that was pressed: its program comes first, also where its fetch had failed."""
        for n in range(len(hall.wishes)):
            if hall.wishes[n].still == hall.pressed and hall.wishes[n].began == 0:
                var wish = hall.wishes.pop(n)
                wish.waits = False
                wish.typed = False
                if wish.poster:
                    wish.poster = False
                    wish.posted = True
                    hall.one_due(wish.room)
                self.again(wish.lacks)
                hall.ask(wish^)
                break
        hall.pressed = 0

    def again(mut self, package: String):
        for n in range(len(self.failed)):
            if self.failed[n] == package:
                _ = self.failed.pop(n)
                return

    def look(mut self, mut hall: Hall):
        """What each wish still lacks."""
        var room = -1 if hall.out else hall.room
        if room != self.room:
            self.room = room
            self.since = hall.now
        for n in range(len(hall.wishes)):
            hall.wishes[n].lacks = self.lacks(hall.wishes[n].command)
            var stops = False
            for word in hall.wishes[n].command.split():
                for stopping in self.stops.split():
                    stops = stops or word == stopping
            hall.wishes[n].stops = stops

    def step(mut self, mut hall: Hall, busy: Bool) -> String:
        """What to start now, if anything. BUSY: somebody's own fetch (/etc/shakira/bring) has the way."""
        self.look(hall)
        if self.coming:
            self.said = text_of(String(COMING, self.coming, ".said"))
            if exists(String(COMING, self.coming, ".over")):
                var package = self.coming
                self.coming = String()
                if not self.has(package) and not self.stopped:
                    self.failed.append(package)
                    print("shakira: fetch of", package, "failed:", self.said)
                self.stopped = False
                self.look(hall)
        var next = self.next(hall)
        if not self.coming and next and not busy:
            self.coming = next^
            self.said = String()
            try:
                remove(String(COMING, self.coming, ".over"))  # The last try's, or this one would be over before it began.
            except:
                pass
            return "/etc/shakira/fetch " + self.coming
        if self.coming and not self.stopped and self.part() < 0.9 and (busy or (next and self.rank(hall, next) < self.rank(hall, self.coming))):
            self.stopped = True
            return "/etc/shakira/fetch stop " + self.coming
        return String()

    def part(self) -> Float32:
        return part_of(self.telling(self.coming))

    def telling(self, name: String) -> String:
        return told_by_amy(name, self.coming, (self.sizes.get(self.coming, 0.0), 0.0), self.said)

    def megabytes(self, package: String) -> String:
        var size = self.sizes.get(package, 0.0)
        return String(", ", max(Int(size + 0.5), 1), " MB") if size > 0 else String()

    def whole(self, command: String) -> String:
        """What the command still needs, together."""
        var n = self.need(command)
        var size = 0.0
        if n < 0:
            return String()
        for package in self.needs[n].packages:
            if package not in self.here:
                size += self.sizes.get(package, 0.0)
        return String(", ", Int(size + 0.5), " MB") if size >= 1 else String()

    def name(self, command: String) -> String:
        """What the command's program is called: by /etc/shakira/needs, else by its first word that sets no variable."""
        var n = self.need(command)
        if n >= 0:
            return self.needs[n].name
        for word in command.split():
            if "=" in word and "/" not in word:
                continue
            var parts = word.split("/")
            return String(parts[len(parts) - 1])
        return String()

    def tell(self, mut hall: Hall, mut lines: List[String]):
        """How far each is, on its still's title; of what was pressed also among the LINES over the bar."""
        for wish in hall.wishes:
            var name = self.name(wish.command)
            var title = name + NOT_YET
            if wish.poster:
                title = String(name, self.whole(wish.command), ", press to open")
            elif wish.lacks in self.failed:
                title = name + AGAIN
            elif wish.lacks and wish.lacks == self.coming:
                var part = Int(self.part() * 100)  # amy counts from when all of it is down.
                title = String(name, ", ", part, " %") if part > 0 else String(name, self.megabytes(wish.lacks), ", being fetched")
            if not wish.waits and wish.lacks:
                if wish.lacks in self.failed:
                    lines.append(name + " did not come: press its picture to try again")
                elif wish.lacks == self.coming:
                    lines.append(self.telling(name))
                else:
                    lines.append(name + " is asked for")
            var i = hall.find(wish.still)
            if wish.still != 0 and i >= 0 and hall.windows[i].title != title:
                hall.windows[i].title = title^
                hall.windows[i].relabel = True
                hall.changed = True


def text_of(path: String) -> String:
    try:
        with open(path, "r") as f:
            return f.read()
    except:
        return String()
