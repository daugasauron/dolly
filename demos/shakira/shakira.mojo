"""shakira: a window manager whose windows hang in a room, all round the one who sits in it. Each is a sheet of
paper or glass in space, its program running in it all the while and answering the pointer or the finger where the
bent sheet shows it. A bar, menus and a finder of programs lie on the screen itself (front.mojo).

It draws with one kernel a pixel (room.mojo) on tina's device. A window drawn into a buffer of the
graphics card is copied to the room's pixels there; one drawn into its frame file goes up as its
damaged rows. shakira COMMAND starts COMMAND as its child. It runs until SIGTERM ends it."""

from std.ffi import external_call
from std.os import getenv, makedirs, remove
from std.os.path import basename, exists
from std.sys import argv
from std.time import perf_counter_ns

from board import GREY, LETTERS, YELLOW, text_width, write_text
from front import BAR, FINDER, HINT, MENU, Front, Item, ago, leader_keys
from hall import Stood, Wish, CARRY, IN_CLOSE, IN_CONTENT, IN_LARGE, IN_SMALL, MARK, NOTHING, ROOMS, STILLS, Hall
from held import Leases
from keepsake import png
from pace import Pace
from same import BRING, own_command, quoted
from sheet import OBJECT
from space import Turn, length, vec
from supply import NOT_YET, Supply
from stage import Strand, Eye, Sheet, Stage
from told import HOME, WINDOWS, Folders, built, told
from tina import (
    CAPTURE, CAPTURED, CLOSE, CONTROL, DAMAGE, FRAME, GONE, KEY, MOTION, POINTER, POLL_IN, PRESS, PRIMARY, READ, RELEASE, REPEAT, RESIZE, SCROLL,
    Change, File, Manager, PollFd, Record, Told, poll,
)
from tina import TEXT as TEXT_RECORD
from tina.device import Buffer
from tina.leases import BUTTON, CANCEL, DOWN, UP, Display, Fingers, Touch
from tina.pixels import Rect
from tina.shown import OnDisplay

comptime ALT: UInt32 = 4
comptime OPEN = "/tmp/shakira/open"  # The windows of the kept house (Hall.opened).
comptime SEA = 40_000_000  # Nanoseconds from picture to picture where only the sea and the light move; more on a slow device,
comptime STAYS = 60_000  # and only so many ms after a hand or a key last did something, for the battery.
comptime TYPING = 1_200_000_000  # Nanoseconds after a key in which somebody still types.
comptime STRIP_GROUND: UInt32 = 0xFF1F1F1F
comptime STRIP_LIT: UInt32 = 0xFF303030  # The front window's,
comptime MARK_GROUND: UInt32 = 0xFF4C4C4C  # and the mark's under the mouse.


struct Pictures(Movable):
    """Where each window's pixels come from: its frame file, or its surface's buffer, imported."""

    var ids: List[UInt64]
    var files: List[File]
    var handles: List[UInt64]
    var surfaces: List[Optional[Buffer]]
    var uploaded: Int  # Bytes that went up from the CPU, and those copied on the device, since the report.
    var copied: Int

    def __init__(out self):
        self.ids = List[UInt64]()
        self.files = List[File]()
        self.handles = List[UInt64]()
        self.surfaces = List[Optional[Buffer]]()
        self.uploaded = 0
        self.copied = 0

    def forget(mut self, id: UInt64):
        for i in range(len(self.ids)):
            if self.ids[i] == id:
                _ = self.ids.pop(i)
                _ = self.files.pop(i)
                _ = self.handles.pop(i)
                _ = self.surfaces.pop(i)
                return

    def bring(mut self, manager: Manager, mut stage: Stage, mut hall: Hall, i: Int) raises -> Bool:
        """The window's damaged rows into the room's pixels; False when nothing was."""
        ref w = hall.windows[i]
        ref s = hall.sheets[i]
        var top = max(w.top, 0)
        var bottom = min(w.bottom, s.height)
        w.top = 0
        w.bottom = 0
        if top >= bottom or s.place < 0 or w.id >= STILLS:  # A still has no window whose rows could come.
            return False
        var at = -1
        for n in range(len(self.ids)):
            if self.ids[n] == w.id:
                at = n
        if at < 0:
            try:
                self.files.append(File.open(manager.file(w.id, "frame"), READ))
            except:
                return False  # The window is gone already; the kernel's word of it comes next.
            self.ids.append(w.id)
            self.handles.append(0)
            self.surfaces.append(None)
            at = len(self.ids) - 1
        var count = (bottom - top) * s.width
        if w.surface != 0:
            if self.handles[at] != w.surface:
                self.surfaces[at] = None
                self.handles[at] = 0
                try:
                    self.surfaces[at] = stage.device.import_surface(w.surface, s.width * s.height)
                    self.handles[at] = w.surface
                except:
                    pass  # A handle of another size, a resize on its way: at its next damage.
            if self.surfaces[at]:
                stage.device.copy(stage.pixels, s.place + top * s.width, self.surfaces[at].value(), top * s.width, count)
                self.copied += count * 4
                return True
        stage.device.write_file(stage.pixels, s.place + top * s.width, self.files[at].fd, top * s.width * 4, count)
        self.uploaded += count * 4
        return True


def label(mut stage: Stage, hall: Hall, i: Int) raises:
    """The window's strip: its title, and the marks that put it away, make it large and close it."""
    ref s = hall.sheets[i]
    ref w = hall.windows[i]
    var ground = STRIP_LIT if s.lit else STRIP_GROUND
    var pixels = List[UInt32](length=s.width * s.strip, fill=ground)
    var size = Float32(s.strip) * 0.62
    var ink = YELLOW if s.lit else GREY
    write_text(pixels, s.width, s.strip, s.strip // 3, Int(Float32(s.strip) * 0.14), size, w.title, ink)
    var wide = Int(Float32(s.strip) * MARK)
    var line = max(s.strip // 15, 1)
    var side = s.strip * 36 // 100

    def dot(mut pixels: List[UInt32], x: Int, y: Int) {imm}:
        if 0 <= x < s.width and 0 <= y < s.strip:
            pixels[y * s.width + x] = ink

    for n in range(3):
        var from_ = s.width - (n + 1) * wide
        var over = hall.over[0] == w.id and hall.over[1] == [IN_CLOSE, IN_LARGE, IN_SMALL][n]
        for y in range(s.strip):
            for x in range(max(from_, 0), max(from_ + wide, 0)):
                pixels[y * s.width + x] = MARK_GROUND if over else ground
        var left = from_ + (wide - side) // 2
        var top = (s.strip - side) // 2
        for a in range(side):
            for b in range(line):
                if n == 0:
                    dot(pixels, left + a + b - line // 2, top + a)
                    dot(pixels, left + side - 1 - a + b - line // 2, top + a)
                elif n == 1:
                    dot(pixels, left + a, top + b)
                    dot(pixels, left + a, top + side - 1 - b)
                    dot(pixels, left + b, top + a)
                    dot(pixels, left + side - 1 - b, top + a)
                else:
                    dot(pixels, left + a, top + side - 1 - b)
    stage.device.write(stage.pixels, s.place + s.mark, pixels.unsafe_ptr(), len(pixels))
    stage.strip_halves(s)


def again(mut hall: Hall):
    """Where the session starts the house again, each program that still has its window is that window's, not started twice."""
    try:
        with open(OPEN, "r") as f:
            var ids = f.read().splitlines()
            for n in range(len(ids)):
                var words = ids[n].split(" ")
                if len(words) == 4:
                    hall.others.append(Stood(UInt64(Int(words[0])), Int(words[1]), Float32(atof(words[2])), Float32(atof(words[3]))))
                elif n < len(hall.wishes):
                    hall.wishes[n].was = UInt64(Int(ids[n]))
    except:
        pass  # The first of this session.


def stills(mut hall: Hall, supply: Supply):
    """Each program that is to open has its picture hung first, where /usr/share/shakira/stills has one of the command's name."""
    for n in range(len(hall.wishes)):
        if hall.wishes[n].still != 0:
            continue
        var name = supply.name(hall.wishes[n].command)
        var path = String(STILL, name, ".png\0")
        var size: List[Int32] = [0, 0]
        if external_call["still_size", Int32](path.unsafe_ptr(), size.unsafe_ptr()) == 0:
            if not hall.wishes[n].poster:
                continue
            size = [960, 600]
        var most = hall.asked(hall.alone(hall.wishes[n].room))
        var by = min(Float32(most[0]) / Float32(size[0]), Float32(most[1]) / Float32(size[1]))
        hall.still_for(n, name + NOT_YET, max(Int(Float32(size[0]) * by), 1), max(Int(Float32(size[1]) * by), 1))


def hang(mut stage: Stage, s: Sheet, title: String) raises:
    var path = String(STILL, title.split(",")[0], ".png\0")
    var pixels = List[UInt32](length=s.width * s.height, fill=0xFF1F1F1F)
    if external_call["still_read", Int32](path.unsafe_ptr(), pixels.unsafe_ptr(), Int32(s.width), Int32(s.height)) == 0:
        var size = Float32(s.height) * 0.12
        var name = String(title.split(",")[0])
        write_text(pixels, s.width, s.height, (s.width - text_width(size, name)) // 2, Int(Float32(s.height) * 0.42), size, name, YELLOW)
    stage.device.write(stage.pixels, s.place, pixels.unsafe_ptr(), len(pixels))
    stage.halves(s)


def late(what: String, since: Int):
    """What kept the house from answering, if it took more than a quarter of a second."""
    var ms = (Int(perf_counter_ns()) - since) // 1_000_000
    if ms > 250:
        print("shakira:", what, "took", ms, "ms")


def start(command: String) -> Int32:
    """The command as a child of this program, its pid: only one of those may take the whole screen from it (docs/display.md)."""
    var line = command + " > /dev/null 2>&1\0"
    var asked = Int(perf_counter_ns())
    var pid = external_call["manager_start", Int32](line.unsafe_ptr())
    late("starting " + command, asked)
    return pid


def escape(action: UInt32, mut hall: Hall, mut front: Front, mut leader: Leader):
    var key = Record.of(KEY, action)
    for i in range(6):
        key.data[i] = "Escape".as_bytes()[i]
    key.key_length = 6
    if not leader.take(key, hall, front) and hall.focused() != 0:
        hall.send(hall.focused(), key^)


def words(hall: Hall) -> List[Tuple[String, String]]:
    """What the finder finds beside programs and files: what the house does."""
    return [
        (String("house: all rooms"), String("house")), (String("tidy the room"), String("tidy")),
        (String("Settings: evening") if hall.to_day < 0.5 else String("Settings: night"), String("day")), (String("Settings: larger letters"), String("larger")),
        (String("Settings: smaller letters"), String("smaller")), (String("Settings: glass windows") if not hall.glass else String("Settings: paper windows"), String("glass")),
        (String("a picture of yours on the wall"), String("picture")), (String("the past of this window"), String("past")),
        (String("window: large"), String("large")), (String("window: onto a wall"), String("wall")), (String("window: onto the terrace"), String("terrace")),
        (String("window: put away"), String("away")), (String("window: close"), String("close")),
    ]


struct Leader(Movable):
    """The keys after the leader, `: one at a time."""

    var begun: Bool

    def __init__(out self):
        self.begun = False

    def take(mut self, record: Record, mut hall: Hall, mut front: Front) -> Bool:
        """Whether the record was the room's."""
        if record.type == TEXT_RECORD:
            if front.finder.open:
                for c in record.text().codepoint_slices():
                    _ = front.finder.key(String(c), False)
                return True
            return self.begun or record.text() == "`" or len(front.menu) > 0
        if record.type != KEY:
            return False
        var key = String(record.key())
        if key == "Shift" or key == "Control" or key == "Alt" or key == "Meta":
            return self.begun
        if front.finder.open:
            if record.action == PRESS or record.action == REPEAT:
                if key == "`":
                    front.shut()
                    return True
                act(front.finder.key(key, record.modifiers & CONTROL != 0), hall, front)
            return True
        if len(front.menu) > 0:
            if record.action == PRESS or record.action == REPEAT:
                act(front.menu_key(key), hall, front)
            return True
        if not self.begun:
            if key == "`" and record.modifiers & (ALT | CONTROL) == 0:
                self.begun = record.action == PRESS or self.begun
                return True
            return False
        if record.action != PRESS:
            return True
        self.begun = False
        self.key(key, hall, front)
        return True

    def key(mut self, key: String, mut hall: Hall, mut front: Front):
        """What the KEY after the leader does; one that means nothing ends it."""
        if key.byte_length() == 1 and "1" <= key <= "6":
            act(String("room ", key), hall, front)
        elif key == "," or key == "." or key == "<" or key == ">":
            hall.beside(-1 if key == "," or key == "<" else 1, key == "<" or key == ">")
        elif key == "h" or key == "ArrowLeft":
            act("left", hall, front)
        elif key == "l" or key == "ArrowRight":
            act("right", hall, front)
        elif key == "k" or key == "ArrowUp":
            act("up", hall, front)
        elif key == "j" or key == "ArrowDown":
            act("down", hall, front)
        elif key == "`":  # The leader again: only its keys go.
            pass
        elif key == "'":
            var typed = Record.of(KEY, PRESS)
            typed.data[0] = UInt8(ord("`"))
            typed.key_length = 1
            if hall.focused() != 0:
                hall.send(hall.focused(), typed^)
        else:
            for item in leader_keys():
                if item.says and item.key == ("Space" if key == " " else ("Tab" if key == "n" else ("+" if key == "=" else key))):
                    act(item.says, hall, front)
                    return


def act(word: String, mut hall: Hall, mut front: Front):
    """Does what a key, a button, a menu's line or the finder says."""
    if not word:
        return
    var parts = word.split(" ", 1)
    var what = String(parts[0])
    var rest = String(parts[1]) if len(parts) > 1 else String()
    if what == "remove":  # The finder stays, and asks once more.
        if front.finder.remove(rest):
            _ = start("/etc/shakira/bring remove " + rest)
        return
    if front.finder.open and front.finder.asks(word):
        return
    if front.finder.open and (what == "day" or what == "larger" or what == "smaller" or what == "glass"):  # The list stays: a setting is tried.
        if what == "day":
            hall.to_day = 1 - hall.to_day
            hall.moving = True
        elif what == "glass":
            hall.glaze()
        else:
            hall.lettered(hall.text * 115 // 100 + 1 if what == "larger" else hall.text * 87 // 100)
        front.finder.again(hall, words(hall))
        return
    var called = front.finder.called(word) if front.finder.open else rest
    var again = front.finder.open and what == "programs"
    var menu = len(front.menu) > 0 and what == "menu"
    front.shut()
    hall.menu_of = 0
    if what == "shut" or again or menu:
        return
    if what == "later":
        return
    if what == "programs":
        if not exists(HOME + "/doing"):
            try:
                makedirs(HOME + "/doing", exist_ok=True)
            except:
                pass
        _ = start("/etc/shakira/bring list")
        front.finder.begin(hall, words(hall))
    elif what == "menu":
        front.open_menu(room_menu(hall), hall.width, hall.height)
    elif what == "house":
        if hall.out:
            hall.enter(hall.pointed if hall.pointed >= 0 else hall.room)
        else:
            hall.hold_model(not hall.doll.held)
    elif what == "day":
        hall.to_day = 1 - hall.to_day
        hall.moving = True
    elif what == "glass":
        hall.glaze()
    elif what == "larger" or what == "smaller":
        hall.lettered(hall.text * 115 // 100 + 1 if what == "larger" else hall.text * 87 // 100)
    elif what == "past":
        if hall.past.open != 0:
            hall.past.open = 0
            hall.arrange()
        else:
            hall.remember()
    elif what == "keep":
        hall.keeps = True
    else:
        # The rest is done in a room.
        if what == "room":
            if hall.doll.held:
                hall.dive((number(rest) - 1).clamp(0, ROOMS - 1))
            else:
                hall.enter(number(rest) - 1)
            return
        if hall.out:
            hall.enter(hall.room)
        if hall.doll.held and what in ["window", "run", "terminal", "files", "web", "picture", "open", "bring", "shell", "next", "left", "right", "up", "down"]:
            hall.hold_model(False)  # To a program: the small house would cover it.
        if what == "window":
            var id = UInt64(number(rest))
            hall.focus(id, see=False)
            if hall.find(id) >= 0:
                hall.look_at(hall.find(id), straight=True)
        elif what == "run" or what == "terminal" or what == "files" or what == "web" or what == "picture":
            var command = rest if what == "run" else front.finder.own(what)
            if not command:
                command = what
            if what == "picture":  # The browser asks for a file first.
                hall.awaits(String())
                _ = start(command)
            else:
                hall.wants(Wish(hall.room, command), called if what == "run" else what)
        elif what == "open":
            hall.wants(Wish(hall.room, String("/etc/shakira/open ", quoted(rest))), String(basename(rest)))
        elif what == "bring" or what == "shell":
            brought(hall, what, rest)
        elif what == "another":
            var i = hall.find(hall.focused())
            if hall.focused() != 0 and hall.windows[i].wish.command:
                again_one(hall, String(hall.windows[i].wish.command), String(hall.windows[i].title))
        elif what == "pipe":
            if hall.focused() != 0:
                hall.box_for(hall.focused(), False, 0, 0)
        elif what == "straight":
            hall.straight()
        elif what == "next":
            hall.next()
        elif what == "tidy":
            hall.tidy(hall.room)
        elif what == "wall":
            hall.onto_wall()
        elif what == "terrace":
            hall.go_out()
        elif what == "away":
            hall.shelve(hall.focused())
        elif what == "large":
            if hall.focused() != 0:
                hall.enlarge(hall.find(hall.focused()))
        elif what == "to":
            if hall.focused() != 0:
                hall.settle(hall.find(hall.focused()), number(rest) - 1)
        elif what == "close":
            if hall.focused() != 0:
                hall.send(hall.focused(), Record.of(CLOSE))
        elif what == "left" or what == "right" or what == "up" or what == "down":
            var id = hall.beside_of(1 if what == "right" else (-1 if what == "left" else 0), 1 if what == "up" else (-1 if what == "down" else 0))
            if id != 0:
                hall.focus(id)


def brought(mut hall: Hall, how: String, package: String):
    """One of amy's programs, or a shell that has the package: the one that is open, else a new one, fetched first."""
    var own = own_command(package) if how == "bring" else String()
    var command = own if own else String(BRING, how, " ", package)
    if own or hall.running(command) >= 0:
        hall.wants(Wish(hall.room, command), package)
    else:
        _ = start(command)


def again_one(mut hall: Hall, command: String, title: String):
    """A second window of a program, wished for as such."""
    if command.startswith(BRING):
        _ = start(command)  # It says itself whose window comes.
        return
    hall.awaits(title)
    hall.ask(Wish(hall.room, command))


def number(text: String) -> Int:
    try:
        return Int(text)
    except:
        return 0


def room_menu(hall: Hall) -> List[Item]:
    return [
        Item("programs, files, all", "programs", "Space"), Item("a terminal", "terminal", "t"), Item("files", "files", "o"), Item("the web", "web", "w"),
        Item("a picture of yours", "picture", "i"), Item("tidy the room", "tidy", "r"), Item("evening" if hall.to_day < 0.5 else "night", "day", "e"),
        Item("larger letters", "larger", "+"), Item("smaller letters", "smaller", "-"),
        Item("paper windows" if hall.glass else "glass windows", "glass", "g"), Item("the house, live and small", "house", "v"),
        Item("keep it all for later", "later", "Ctrl+Shift+S"),  # The page's own key: a program cannot ask for it.
    ]


def window_menu(hall: Hall, i: Int) -> List[Item]:
    ref w = hall.windows[i]
    var items: List[Item] = [Item("as it was" if w.large else "large", "large", "f"), Item("put away", "away", "d"), Item("straight before you", "straight", "c")]
    items.append(Item("onto a wall", "wall", "u"))
    items.append(Item("in from the terrace" if w.outside else "onto the terrace", "terrace", "x"))
    if hall.cables.end(w.id) >= 0 and hall.cables.ends[hall.cables.end(w.id)].pours:
        items.append(Item("into another program", "pipe", "|"))
    items.append(Item("its past", "past", "p"))
    if w.wish.command:
        items.append(Item("another one like it", "another", "a"))
    for room in range(ROOMS):
        if room != hall.room:
            items.append(Item(String("to ", room + 1, " ", hall.names[room]), String("to ", room + 1), String()))
    items.append(Item("close", "close", "q"))
    return items^


comptime PICTURES = "/workspace/pictures"
comptime FIRST_WINDOWS = 1  # The first one can be used: then the room's kernel is asked for.
comptime STILL = "/usr/share/shakira/stills/"


def mark(name: String) raises:
    with open(HOME + name, "w") as f:
        f.write("yes\n")


def waits_for(name: String, tenths: Int) -> Bool:
    for _ in range(tenths):
        if exists(HOME + name):
            return True
        _ = external_call["usleep", Int32](UInt32(100_000))
    return False


def compile_room() raises:
    """`shakira --compile`: the room's kernels drawn once in a process of its own, for a compiling program waits. The
    browser keeps what it compiled while this one lives; it ends once the window manager has drawn with it."""
    var stage = Stage(16, 16)
    stage.set(List[Sheet](), Eye(vec(0, 0, 100), Turn.none(), 0, 0, 100, 0, 1), 0, 0)
    stage.strands.append(Strand(1, True))
    for n in range(2):
        stage.strands[0].points.append(vec(0, 0, Float32(n)))
    stage.draw()
    stage.device.synchronize()
    mark("/built")
    _ = waits_for("/drawn", 6000)


def keep(mut stage: Stage, mut hall: Hall) raises:
    """The picture looked at in a window's past, as a file named by the window and how long ago it was, and framed on the wall."""
    var i = hall.find(hall.past.open)
    var n = hall.past.before()
    var place = hall.past.moments[n].sheet.place if n >= 0 else hall.sheets[i].place
    var width = hall.past.moments[n].sheet.width if n >= 0 else hall.sheets[i].width
    var height = hall.past.moments[n].sheet.height if n >= 0 else hall.sheets[i].height
    if place < 0:
        return
    var name = String()
    for c in String(hall.windows[i].title, " ", ago(hall)).codepoint_slices():
        var one = String(c)
        var plain = one.byte_length() == 1 and (one.is_ascii_digit() or (one.lower() >= "a" and one.lower() <= "z"))
        if plain or not name.endswith("-"):
            name += one if plain else "-"
    var path = String()
    var many = 1
    makedirs(PICTURES, exist_ok=True)
    while many == 1 or exists(path):
        path = String(PICTURES, "/", name, "-" + String(many) if many > 1 else String(), ".png")
        many += 1
    var pixels = List[UInt32](length=width * height, fill=0)
    stage.device.read(stage.pixels, place, pixels.unsafe_ptr(), width * height)
    with open(path, "w") as f:
        f.write_bytes(png(pixels, width, height))
    hall.past.open = 0
    hall.arrange()
    hall.ask(Wish(hall.room, String("/etc/shakira/open '", path, "'")))


def measure(mut stage: Stage) raises -> Float64:
    """Milliseconds a frame of the room takes the device: three less one, so that the way there and
    back is not counted. Another program on the device adds to it, so the least of several is the room's own."""
    var took: List[Int] = [0, 0]
    for n in range(2):
        stage.device.synchronize()
        var start = perf_counter_ns()
        for _ in range(1 + 2 * n):
            stage.draw()
        stage.device.synchronize()
        took[n] = Int(perf_counter_ns() - start)
    return Float64(max(took[1] - took[0], 0)) / 2e6


def sign(mut stage: Stage, mut hall: Hall, room: Int) raises:
    """The room's number and name as a thing without a ground, to hang over its windows."""
    var size: Float32 = 72
    var text = hall.called(room) if room < ROOMS else String("its programs are starting")
    var sheet = Sheet(text_width(size, text) + 8, 96, 0)
    sheet.material = OBJECT
    stage.room_for(sheet)
    var pixels = List[UInt32](length=sheet.width * sheet.height, fill=0xFF000000)
    write_text(pixels, sheet.width, sheet.height, 4, 8, size, text, 0xFFFFFFFF)
    var blue: UInt32 = 0x5C if room == ROOMS or hall.due[room] > 0 else 0xC6  # Yellow while programs start.
    for i in range(len(pixels)):  # Light where ink is, clear elsewhere.
        var p = pixels[i] & 0xFF
        pixels[i] = p << 24 | (p * blue / 255) << 16 | (p * 0xD9 / 255) << 8 | (p * 0xE6 / 255)
    stage.device.write(stage.pixels, sheet.place, pixels.unsafe_ptr(), len(pixels))
    stage.halves(sheet)
    if room < len(hall.signs):
        stage.release(hall.signs[room])
        hall.signs[room] = sheet^
    else:
        hall.signs.append(sheet^)


def signs(mut stage: Stage, mut hall: Hall) raises:
    for room in range(ROOMS + 1):  # The last hangs in each room that is still empty.
        sign(stage, hall, room)
    hall.renamed = False
    hall.changed = True


def in_picture(hall: Hall, stage: Stage, i: Int) -> Bool:
    """Whether anything of the window is on the screen; what is beside it, over or under it, is mirrored in the floor."""
    if hall.windows[i].room != hall.room or hall.out or hall.gone_out > 0 or hall.trip > 0:
        return hall.shows(i) or hall.doll.held
    ref s = hall.sheets[i]
    var left = Float32(1e9)
    var right = Float32(-1e9)
    var before = 0
    for corner in range(4):
        var at = stage.on_screen(s.at + s.turn.of_vec(vec(Float32(s.width) * (Float32(corner % 2) - 0.5), Float32(s.height) * (Float32(corner // 2) - 0.5), 0) * s.scale))
        left = min(left, at[0])
        right = max(right, at[0])
        before += 1 if at[2] > 0 else 0
    return before > 0 and (before < 4 or (right > 0 and left < Float32(stage.width)))


def asked(mut manager: Manager, mut hall: Hall, stage: Stage, mut framed: List[UInt64]) raises -> Bool:
    """The windows whose pictures are on their way asked for the next (Hall.feeds). True: one that is seen waits for its turn."""
    var waits = False
    var later = List[UInt64]()
    for id in framed:
        var i = hall.find(id)
        if i >= 0:
            var seen = in_picture(hall, stage, i)
            if not hall.feeds(i, seen):
                later.append(id)
                waits = waits or seen
                continue
        _ = manager.send(id, Record.of(FRAME))
    framed = later^
    return waits


def press(mut hall: Hall, mut front: Front, x: Float32, y: Float32, finger: Bool) -> Bool:
    """A press on what lies on the screen: whether it was one. Beside an open menu or finder it closes that and is spent."""
    var there = front.at(x, y)
    if there[0] < 0:
        if len(front.menu) > 0 or front.finder.open:
            front.shut()
            return True
        return False
    if there[1] >= 0 and not finger:
        act(front.says(there), hall, front)
    return True


def carries(hall: Hall, contact: Int) -> Bool:
    var n = hall.hand(contact)
    return n >= 0 and hall.hands[n].does == CARRY


def drop(mut hall: Hall, front: Front, contact: Int, x: Float32, y: Float32):
    """A window let go on a room's button in the bar goes into that room."""
    var there = front.at(x, y)
    if not carries(hall, contact) or there[0] != BAR or there[1] < 0:
        return
    ref says = front.spots[BAR][there[1]].says
    if not says.startswith("room "):
        return
    var n = hall.hand(contact)
    var i = hall.find(hall.hands[n].id)
    var room = number(String(says.removeprefix("room "))) - 1
    _ = hall.hands.pop(n)
    if i >= 0:
        hall.hung[i].held = False
        if room != hall.room:
            hall.settle(i, room)


def main() raises:
    if len(argv()) == 2 and argv()[1] == "--compile":
        compile_room()
        return
    var manager = Manager()
    var display = Display()
    var on_display = OnDisplay()
    var leases = Leases()
    var fingers: Optional[Fingers] = None
    try:
        fingers = Fingers()
    except:
        pass  # No fingers here: keys and the pointer alone.
    if external_call["text_open", Int32]() != 0:
        print("shakira: no font: titles go without text")
    var hall = Hall(Int(display.surface.width), Int(display.surface.height))
    var stage = Stage(hall.width, hall.height)
    var pictures = Pictures()
    var pace = Pace()
    var leader = Leader()
    var folders = Folders()
    var tell_me = Told()
    var changes = List[Change]()
    var records = List[Record]()
    var touches = List[Touch]()
    var framed = List[UInt64]()
    var in_turn = False  # One of them is seen and waits only for its turn.
    var flew = 0  # When the picture on its way to the page was drawn.
    var began = Int(perf_counter_ns())
    var last = began
    var tick = began  # The second's.
    var typed = -TYPING  # When a key last came.
    var asked_of = 0  # When the device was asked whether it is still there.
    var drawn = 0  # When the room was last drawn, and whether a window behind the front one has something new since.
    var before_drawn = 0
    var lives = True  # The sea and the light go on by themselves.
    var seconds: Float32 = 0  # For how long they have: where nothing was drawn they stood.
    var waiting = False
    var listed = 0  # ms, when what the finder shows was last looked after.
    var housekept = 0  # ms, when the house was last looked at to be kept.
    var kept = 0  # ms, when the past was last looked after.
    var frames = 0
    var took = List[Int]()
    var judged = 0  # When the device was last timed.
    var timed = List[Float64]()  # What a frame took, since the room was last drawn otherwise.
    var buttoned = False
    var cursor = String("default")
    var front = Front()
    var rested = False
    var covered = False  # Another program has the screen: nothing is drawn until the page's records come again.
    var pulled = -1  # The finger's contact that moves the finder's list,
    var pulled_y: Float32 = 0  # from where, and the line that was first then.
    var pulled_top = 0
    makedirs(WINDOWS, exist_ok=True)
    with open(HOME + "/pid", "w") as f:
        f.write(String(external_call["getpid", Int32]()), "\n")
    stage.built = False
    hall.begin()
    told(hall)  # What was said before it ran.
    var own = getenv("HOME", "/home/dolly") + "/.config/shakira"
    var kept_house = String()  # As it was last written there.
    makedirs(own, exist_ok=True)
    built(hall, own + "/house" if exists(own + "/house") else String("/etc/shakira/house"))
    again(hall)
    var supply = Supply()
    supply.read("/etc/shakira/needs")
    stills(hall, supply)
    front.read_icons("/etc/shakira/icons")
    for name in ["/shown", "/built", "/drawn", "/fingers", "/rests"]:
        if exists(HOME + name):
            remove(HOME + name)
    var shown = 0  # When the first picture was seen.
    var compiling = False
    var starting = 0  # When a room last waited for its first programs, ms.
    var asked_for = began  # When the room was last looked for.
    if len(argv()) > 1:
        var command = String(" ").join(argv()[1:]) + "\0"
        if external_call["manager_start", Int32](command.unsafe_ptr()) < 0:
            print("shakira: its command did not start")
    print("shakira:", hall.width, "x", hall.height, "on", stage.device.name())
    while True:
        var ready: List[PollFd] = [
            PollFd(manager.descriptor(), POLL_IN, 0), PollFd(leases.input.records.fd, POLL_IN, 0),
            PollFd(leases.ending.descriptor(), POLL_IN, 0), PollFd(tell_me.descriptor(), POLL_IN, 0),
        ]
        if fingers:
            ready.append(PollFd(fingers.value().records.fd, POLL_IN, 0))
        hall.tilt.want(True)
        if hall.tilt.file:
            ready.append(PollFd(hall.tilt.file.value().fd, POLL_IN, 0))
        var busy = (hall.moving or hall.changed or (not stage.built and stage.sketch_step > 0)) and not covered
        _ = poll(Span(ready), 1 if pace.flying else (0 if busy else max(pace.timeout(), -1) if pace.timeout() > 0 else (4 if in_turn else 8 if folders.folders or waiting else 20 if lives else 50 if hall.cables.ends else 100)))
        if ready[2].revents & POLL_IN:
            break
        hall.now = Int(perf_counter_ns()) // 1_000_000
        if ready[3].revents & POLL_IN:
            tell_me.taken()
            told(hall)
            while len(hall.brings) > 0:
                var asked = hall.brings.pop(0)
                brought(hall, asked[0], asked[1])
        folders.look(hall)
        if hall.cables.look(hall.now):
            hall.moving = True
        if hall.keeps:
            hall.keeps = False
            keep(stage, hall)
        if hall.tilt.file:
            var before = hall.tilt.to_eye
            hall.tilt.read()
            if length(hall.tilt.to_eye - before) > 0.0006:
                hall.moving = True
        if hall.held and not buttoned:
            buttoned = True
            hall.arrange()
            mark("/fingers")
            if fingers:
                # The page's own bar, for its Paste and Keyboard, which come only beside a button of ours: the key that a
                # phone's keyboard lacks. The room's buttons are the room's (`bar`).
                fingers.value().buttons(["Esc"])
        if fingers and ready[4].revents & POLL_IN:
            touches.clear()
            _ = fingers.value().read(touches)
            hall.held = hall.held or len(touches) > 0
            hall.fingers = hall.fingers or hall.held
            if len(touches) > 0:
                hall.stirred = hall.now
            for touch in touches:
                if touch.phase == BUTTON:
                    for action in [PRESS, RELEASE]:
                        escape(action, hall, front, leader)
                    continue
                var x = Float32(Int(touch.x))
                var y = Float32(Int(touch.y))
                var over = touch.phase == UP or touch.phase == CANCEL
                var record = Record.of(POINTER, PRESS if touch.phase == DOWN else (RELEASE if over else UInt32(2)))
                record.flags = PRIMARY if hall.leads(Int(touch.id), touch.phase == DOWN, over) else 0
                record.a = touch.id + 1
                record.b = touch.pressure
                var contact = Int(touch.id) + 1
                hall.touched_at = Int(touch.time)
                if contact == pulled:
                    if over:
                        pulled = -1
                        if abs(y - pulled_y) < Float32(hall.css(9)):
                            var there = front.at(x, y)
                            if there[0] >= 0 and there[1] >= 0:
                                act(front.says(there), hall, front)
                    elif front.finder.open:
                        front.finder.pull(pulled_top, Int(pulled_y - y))
                    continue
                if touch.phase == DOWN:
                    if press(hall, front, x, y, True):
                        pulled = contact
                        pulled_y = y
                        pulled_top = front.finder.top
                        continue
                    hall.down(stage, contact, x, y, record^, False)
                elif over:
                    drop(hall, front, contact, x, y)
                    hall.up(stage, contact, x, y, record^)
                else:
                    hall.drag(stage, contact, x, y, record^)
        if ready[1].revents & POLL_IN:
            if covered:
                covered = False
                hall.changed = True
            records.clear()
            _ = leases.input.read(records)
            for record in records:
                if record.type == KEY or record.type == TEXT_RECORD or record.type == SCROLL or (record.type == POINTER and record.action != 2):
                    hall.stirred = hall.now
                if record.type == RESIZE:
                    if record.x > 0 and record.y > 0 and (Int(record.x) != hall.width or Int(record.y) != hall.height or record.a != hall.scale):
                        hall.resized(Int(record.x), Int(record.y), record.scale())
                        stage.resize(hall.width, hall.height)
                        hall.tilt.anew()
                        judged = 0
                        timed.clear()
                    continue
                if hall.capture != 0 and (record.type == MOTION or record.type == CAPTURE or record.type == POINTER):
                    hall.send(hall.capture, record.copy())
                    continue
                if leader.take(record, hall, front):
                    continue
                if record.type == POINTER and record.action == PRESS:
                    print("shakira: a press at", (Int(perf_counter_ns()) - began) // 1_000_000, "ms, on", front.at(Float32(Int(record.x)), Float32(Int(record.y)))[0])
                if record.type == KEY or record.type == TEXT_RECORD:
                    typed = Int(perf_counter_ns())
                    if hall.caught(record):
                        continue
                    if hall.focused() != 0:
                        if record.type != KEY or record.action != RELEASE:  # The Enter that opened a program is still let go here.
                            hall.typing()
                        hall.send(hall.focused(), record.copy())
                elif record.type == POINTER:
                    var x = Float32(Int(record.x))
                    var y = Float32(Int(record.y))
                    if record.action == PRESS:
                        leader.begun = False
                        if press(hall, front, x, y, False):
                            continue
                        hall.down(stage, 0, x, y, record.copy(), record.modifiers & ALT != 0)
                    elif record.action == RELEASE:
                        drop(hall, front, 0, x, y)
                        hall.up(stage, 0, x, y, record.copy())
                    else:
                        front.hover = front.at(x, y) if hall.hand(0) < 0 or carries(hall, 0) else (-1, -1)
                        if front.hover[0] < 0 or hall.hand(0) >= 0:
                            hall.drag(stage, 0, x, y, record.copy())
                        hall.pointer_x = x
                        hall.pointer_y = y
                elif record.type == SCROLL and front.finder.open:
                    front.finder.wheel(Int(record.y), record.action != 0)
                elif record.type == SCROLL and front.at(hall.pointer_x, hall.pointer_y)[0] < 0:
                    hall.scroll(stage, record.copy(), record.modifiers & ALT != 0)
        changes.clear()
        manager.changes(changes)
        for change in changes:
            if change.kind == GONE:
                pictures.forget(change.id)
                hall.gone(change.id, stage)
                continue
            var i = hall.find(change.id)
            if change.kind == DAMAGE:
                if i >= 0:
                    ref w = hall.windows[i]
                    if w.top >= w.bottom:
                        w.top = change.y
                        w.bottom = change.y + change.height
                    else:
                        w.top = min(w.top, change.y)
                        w.bottom = max(w.bottom, change.y + change.height)
                    w.owed = True
                    if change.id != hall.focused() and Int(perf_counter_ns()) - typed < TYPING:
                        waiting = True
                    elif hall.shows(i):
                        hall.changed = True
            elif i < 0:
                if change.width > 1 or change.height > 1 or change.title or change.fill:  # Until then it has said nothing by which to know it.
                    hall.open(change)
            else:
                hall.state(i, change)
        if shown == 0 and frames > 0 and not pace.flying:
            shown = Int(perf_counter_ns())
            print("shakira: the first picture after", (shown - began) // 1_000_000, "ms")
            mark("/shown")
        if not compiling and shown > 0 and (hall.started(hall.room) >= FIRST_WINDOWS or Int(perf_counter_ns()) - shown > 6_000_000_000):
            # The page shows nothing new while the card's compiler works, so there is something to look at before.
            compiling = True
            var compiler = String("shakira --compile &\0")
            var began = Int(perf_counter_ns())
            _ = external_call["system", Int32](compiler.unsafe_ptr())
            late("starting the compiler", began)
        if not stage.built and Int(perf_counter_ns()) - asked_for > 100_000_000:
            asked_for = Int(perf_counter_ns())
            if exists(HOME + "/built") or asked_for - began > 120_000_000_000:
                stage.built = True
                hall.changed = True
                print("shakira: the room is built after", (asked_for - began) // 1_000_000, "ms")
        if len(hall.wishes) > 0 and hall.wishes[0].began > 0:
            starting = hall.now
        hall.still = not stage.built or hall.now - starting < 3000
        if hall.awaited and hall.now - hall.awaited_since > (60_000 if len(hall.early) > 0 else 20_000):
            hall.misses()
        if hall.missed and hall.now - hall.awaited_since > 12_000:
            hall.awaits(String())
        if hall.unwanted != 0:
            hall.refuse()
        if shown > 0 and hall.rests() != rested:  # For what works beside the house (/etc/shakira/early).
            rested = not rested
            if rested:
                mark("/rests")
            else:
                remove(HOME + "/rests")
        var status = Int32(0)
        while True:
            var pid = external_call["waitpid", Int32](Int32(-1), UnsafePointer(to=status), Int32(1))
            if pid <= 0:
                break
            hall.exited(pid, status)
        # The house is seen before its programs take the processors; then one after the other, the room before the eye first.
        if len(hall.wishes) > 0 and frames > 0:
            for n in reversed(range(hall.under_way())):
                if hall.now - hall.wishes[n].began > (60_000 if hall.wishes[n].posted else 15_000):
                    hall.waive(n)
            supply.look(hall)
            var next = hall.beside()
            if next >= 0:  # What somebody asks for does not wait for the house's own.
                hall.wishes.insert(0, hall.wishes.pop(next))
            if next >= 0 or (hall.under_way() == 0 and not hall.settles() and hall.next_wish(stage.built and hall.rests() and hall.now - hall.opened_at > 2000)):
                hall.wishes[0].began = hall.now
                hall.renamed = True
                if hall.wishes[0].cable == 0:
                    hall.wishes[0].cable = hall.cables.number()
                hall.wishes[0].pid = start(String("CABLE=", hall.wishes[0].cable, " ", hall.wishes[0].command))
        if shown > 0 and hall.now - housekept > 400 and len(hall.hands) == 0:
            housekept = hall.now
            var text = hall.kept()
            var ids = hall.opened()
            if text + ids != kept_house:
                kept_house = text + ids
                with open(own + "/house", "w") as f:
                    f.write(text)
                with open(OPEN, "w") as f:
                    f.write(ids)
        if hall.now - kept > 500:  # What came too soon after a window's last moment is its next, though nothing follows.
            kept = hall.now
            for i in range(len(hall.windows)):
                if hall.windows[i].news and hall.sheets[i].place >= 0:
                    hall.windows[i].news = not hall.past.keep(stage, hall.windows[i].id, hall.sheets[i], hall.now, hall.still)
        # The pointer held for the front window while it asks.
        var first = hall.find(hall.focused())
        var free = front.finder.open or len(front.menu) > 0 or leader.begun or hall.out
        var wants = hall.focused() if first >= 0 and not free and hall.windows[first].cursor == CAPTURED else UInt64(0)
        if wants != hall.capture:
            try:
                leases.input.relative(wants != 0)
                hall.capture = wants
            except e:
                print("shakira: the pointer not held:", e)
        if not stage.built and stage.sketch_step > 0 and stage.sketch():
            hall.changed = True
        manager.deliver(hall.outbox)
        if hall.menu_of != 0:  # The mouse's right button.
            var of = hall.menu_of
            hall.menu_of = 0
            if of == NOTHING:
                front.open_menu(room_menu(hall), Int(hall.pointer_x), Int(hall.pointer_y))
            else:
                hall.focus(of, see=False)
                front.open_menu(window_menu(hall, hall.find(of)), Int(hall.pointer_x), Int(hall.pointer_y))
        if front.finder.open and hall.now - listed > 300:
            listed = hall.now
            front.finder.refresh(hall)
        if hall.pressed != 0:
            supply.pressed(hall)
        if front.look(hall.now, hall) and shown > 0:
            var fetch = supply.step(hall, len(front.doing) > 0)
            if fetch:
                _ = start(fetch)
            for wish in hall.wishes:
                if wish.still == 0 and (wish.poster or (wish.lacks and not wish.waits)):  # Asked for now, and not here yet; or it did not start.
                    stills(hall, supply)
                    break
            supply.tell(hall, front.doing)
        if front.update(stage, hall, leader.begun):
            hall.changed = True
        var before_over = hall.over
        var shape = String("hidden") if hall.capture != 0 else (String("pointer") if front.hover[0] >= 0 and front.hover[1] >= 0 else String("default"))
        if hall.capture == 0 and front.hover[0] < 0:
            shape = hall.pointer_shape(stage, hall.pointer_x, hall.pointer_y)
        else:
            hall.over = (UInt64(0), IN_CONTENT)
        if hall.over[0] != before_over[0] or hall.over[1] != before_over[1]:
            for id in [hall.over[0], before_over[0]]:
                var i = hall.find(id)
                if i >= 0 and id != 0:
                    hall.windows[i].relabel = True
                    hall.changed = True
        var now = Int(perf_counter_ns())
        # A letter waits for each picture before it. So while someone types, the windows behind have no picture of their own
        # more often than four times a second, and one picture is on its way, not the two that keep a slow page busy.
        if waiting and (now - drawn > 250_000_000 or now - typed > TYPING):
            hall.changed = True
        lives = not covered and stage.built and hall.now - max(hall.stirred, began // 1_000_000) < STAYS and now - typed > TYPING and not hall.filled()
        if lives and now - drawn >= SEA * (1 + stage.thrift):
            hall.changed = True
        if not covered and (hall.moving or hall.changed) and (not pace.flying or not (pace.owes() or now - typed < TYPING)):
            waiting = False
            seconds += Float32(min(now - drawn, 150_000_000)) / 1e9
            drawn = now
            var dt = Float32(min(now - last, 50_000_000)) / 1e9
            hall.passed = Float32(min(now - last, 250_000_000)) / 1e9
            last = now
            for i in range(len(hall.windows)):
                if hall.sheets[i].stale or (hall.sheets[i].place < 0 and hall.windows[i].opened):
                    stage.room_for(hall.sheets[i])
                    hall.windows[i].relabel = True
                    if hall.windows[i].id >= STILLS:
                        hang(stage, hall.sheets[i], hall.windows[i].title)
                if hall.windows[i].relabel and hall.sheets[i].place >= 0:
                    label(stage, hall, i)
                    hall.windows[i].relabel = False
                if pictures.bring(manager, stage, hall, i):
                    stage.halves(hall.sheets[i])
                    hall.windows[i].news = not hall.past.keep(stage, hall.windows[i].id, hall.sheets[i], hall.now, hall.still)
                    hall.past.drew(hall.windows[i].id)
                if hall.windows[i].owed:
                    hall.windows[i].owed = False
                    framed.append(hall.windows[i].id)
            if hall.renamed:
                signs(stage, hall)
            _ = hall.step(max(dt, Float32(0.001)))
            for n in range(len(hall.ended)):
                stage.release(hall.ended[n])
            hall.ended.clear()
            hall.changed = False
            var then = seconds
            if hall.past.whole:  # The sea and the sky go back, too.
                then = max(seconds - Float32(hall.now - hall.past.since + hall.past.ago) / 1000, 0)
            stage.floor = hall.floor()
            stage.here = hall.room
            stage.columns = hall.columns
            stage.floors = hall.floors
            stage.housed = hall.housed
            stage.pointed = hall.pointed if hall.out or hall.doll.held else hall.room
            stage.model = hall.doll.pose.copy()
            stage.nested = hall.doll.rest.copy()
            stage.lights = hall.lights()
            stage.day = hall.day * hall.day * (3 - 2 * hall.day)
            stage.strands = hall.strands()
            stage.set(hall.shown(), hall.eye, then, hall.yaw * 0.6 + 0.1)
            hall.press_late(stage)
            if not stage.built and stage.sketch():
                if frames == 0:
                    # Soon, but not only squares.
                    while stage.sketch_step > 0 and Int(perf_counter_ns()) - now < 200_000_000:
                        _ = stage.sketch()
                    print("shakira: a sketch with a point for", stage.sketched, "after", (Int(perf_counter_ns()) - now) // 1_000_000, "ms")
                stage.set(hall.shown(), hall.eye, then, hall.yaw * 0.6 + 0.1)  # With the sketch's step.
            late("a picture's windows", now)
            stage.draw()
            late("a picture's words to the device", now)
            folders.show(hall)
            took.append(Int(perf_counter_ns()) - now)
            var all: List[Rect] = [Rect(0, 0, stage.width, stage.height)]
            if on_display.show(display, stage.device, stage.screen, stage.width, stage.height, all):
                frames += 1
                late("a picture", now)
                if drawn - before_drawn > 700_000_000 and hall.moving:
                    print("shakira:", (drawn - before_drawn) // 1_000_000, "ms between two pictures of something that moves, at", (now - began) // 1_000_000)
                before_drawn = drawn
                if pace.presented(display):
                    flew = now
                    in_turn = asked(manager, hall, stage, framed)
            elif shown > 0:
                covered = True
            # What a slow device spares, by what a frame takes here, not by a guess at the device: often until
            # it is known, then seldom.
            if stage.built and now - judged > (700_000_000 if len(timed) < 5 else 20_000_000_000) and hall.moving:
                judged = now
                if len(timed) == 5:
                    timed.clear()
                timed.append(measure(stage))
                if len(timed) == 1 and not exists(HOME + "/drawn"):
                    mark("/drawn")
                if len(timed) == 5:
                    var ms = timed[0]
                    for one in timed:
                        ms = min(ms, one)
                    print("shakira: a frame takes", ms, "ms on the device at", stage.width, "x", stage.height, "thrift", stage.thrift, "of", timed)
                    if (ms > 9 and stage.thrift < 2) or (ms < 1.5 and stage.thrift > 0):
                        stage.spare(stage.thrift + (1 if ms > 9 else -1))
                        timed.clear()
        elif not hall.moving:
            last = now
        var flying = pace.flying
        _ = pace.ready(display)
        if flying and not pace.flying:
            hall.takes = (hall.takes * 3 + min((Int(perf_counter_ns()) - flew) // 1_000_000, 500)) // 4
        if now - max(drawn, asked_of) > 5_000_000_000:
            # Nothing was drawn for long: where the device is lost, nothing else would tell, and this ends the program.
            stage.device.synchronize()
            asked_of = Int(perf_counter_ns())
        if framed and not pace.flying:
            in_turn = asked(manager, hall, stage, framed)
        if shape != cursor:
            display.set_cursor(shape)
            cursor = shape
        if now - tick > 2_000_000_000:
            if frames > 10:
                sort(took)
                print(
                    "shakira:", Float64(frames) * 1e9 / Float64(now - tick), "frames a second;", took[len(took) // 2] // 1000,
                    "us of the CPU a frame (median),", took[len(took) * 95 // 100] // 1000, "us (95th);", pictures.uploaded // 1024,
                    "KiB up from the CPU,", pictures.copied // 1024, "KiB copied on the device;", len(hall.windows), "windows",
                )
            covered = False  # Tried again, for a program that gave the screen back without a word.
            took.clear()
            pictures.uploaded = 0
            pictures.copied = 0
            frames = 0
            tick = now
