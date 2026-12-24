"""shakira: a window manager whose windows hang in a room. Each is a sheet of paper or glass in space:
thrown, caught, turned, walked around, bent by its own flight, its program running in it all the while
and answering the pointer or the finger where the bent sheet shows it.

It draws with one kernel a pixel (room.mojo) on tina's device. A window drawn into a buffer of the
graphics card is copied to the room's pixels there; one drawn into its frame file goes up as its
damaged rows. shakira COMMAND starts COMMAND as its child. It runs until SIGTERM ends it."""

from std.ffi import external_call
from std.math import sqrt
from std.os import makedirs, remove
from std.os.path import exists
from std.sys import argv
from std.time import perf_counter_ns

from hall import ARC, CARDS, FLAT, ROOMS, ROW, Hall
from held import Leases
from keepsake import png
from pace import Pace
from sheet import OBJECT
from space import Turn, length, vec
from stage import Eye, Sheet, Stage
from told import HOME, WINDOWS, Folders, told
from tina import (
    CAPTURE, CAPTURED, CLOSE, DAMAGE, FRAME, GONE, KEY, MOTION, POINTER, POLL_IN, PRESS, PRIMARY, READ, RELEASE, REPEAT, RESIZE, SCROLL,
    Change, File, Manager, PollFd, Record, Told, poll,
)
from tina import TEXT as TEXT_RECORD
from tina.device import Buffer
from tina.leases import BUTTON, CANCEL, DOWN, UP, Display, Fingers, Touch
from tina.pixels import Rect
from tina.shown import OnDisplay

comptime ALT: UInt32 = 4
comptime PROGRAMS = "/etc/shakira/programs"  # What a room may open, a line each: its name, a space, the command.
comptime TYPING = 1_200_000_000  # Nanoseconds after a key in which somebody still types.
comptime PAPER_INK: UInt32 = 0xFFD7E3E8
comptime YELLOW: UInt32 = 0xFF5CD4F2
comptime GREY: UInt32 = 0xFF8E9094
comptime STRIP_GROUND: UInt32 = 0xFF1F1F1F


def write_text(mut pixels: List[UInt32], width: Int, height: Int, x: Int, y: Int, size: Float32, text: String, ink: UInt32):
    var c = text + "\0"
    _ = external_call["text_draw", NoneType](
        pixels.unsafe_ptr(), UInt32(width), UInt32(height), Int32(x), Int32(y), size, c.unsafe_ptr(), ink
    )


def text_width(size: Float32, text: String) -> Int:
    var c = text + "\0"
    return Int(external_call["text_width", Int32](size, c.unsafe_ptr()))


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
        if top >= bottom or s.place < 0:
            return False
        var at = -1
        for n in range(len(self.ids)):
            if self.ids[n] == w.id:
                at = n
        if at < 0:
            self.files.append(File.open(manager.file(w.id, "frame"), READ))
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
    """The window's strip: its title, and the mark that closes it."""
    ref s = hall.sheets[i]
    var pixels = List[UInt32](length=s.width * s.strip, fill=STRIP_GROUND)
    var size = Float32(s.strip) * 0.58
    var ink = YELLOW if s.lit else GREY
    var y = Int(Float32(s.strip) * 0.18)
    write_text(pixels, s.width, s.strip, s.strip // 3, y, size, hall.windows[i].title, ink)
    var close = String("x")
    write_text(pixels, s.width, s.strip, s.width - s.strip // 3 - text_width(size, close), y, size, close, ink)
    stage.device.write(stage.pixels, s.place + s.mark, pixels.unsafe_ptr(), len(pixels))


struct Leader(Movable):
    """The keys after the leader, `: one at a time, and what the page's buttons do."""

    var begun: Bool

    def __init__(out self):
        self.begun = False

    def take(mut self, record: Record, mut hall: Hall) -> Bool:
        """Whether the record was the room's."""
        if record.type == TEXT_RECORD:
            return self.begun or record.text() == "`"
        if record.type != KEY:
            return False
        var key = String(record.key())
        if hall.menu:  # A program's number, or any other key: no more.
            if record.action == PRESS:
                self.act(key, hall)
            return True
        if not self.begun:
            if key == "`" and record.modifiers & (ALT | 2) == 0:
                self.begun = record.action == PRESS or self.begun
                return True
            return False
        if record.action != PRESS:
            return True
        if key == "Shift" or key == "Control" or key == "Alt":
            return True
        self.begun = False
        self.act(key, hall)
        return True

    def act(mut self, key: String, mut hall: Hall):
        if hall.menu:
            hall.menu = False
            if key.byte_length() == 1 and "1" <= key <= "9" and ord(key) - ord("1") < len(hall.programs):
                ref program = hall.programs[ord(key) - ord("1")]
                hall.awaited = program[0]
                hall.awaited_since = hall.now
                var command = program[1] + " > /dev/null 2>&1 &\0"
                _ = external_call["system", Int32](command.unsafe_ptr())
            return
        if key == "v":
            if hall.out:
                hall.enter(hall.pointed if hall.pointed >= 0 else hall.room)
            else:
                hall.leave()
            return
        if hall.out and key.byte_length() == 1 and "1" <= key <= "4":
            hall.enter(ord(key) - ord("1"))
            return
        if key == "," or key == "." or key == "<" or key == ">":
            hall.beside(-1 if key == "," or key == "<" else 1, key == "<" or key == ">")
            return
        if hall.out and key != "o" and key != "t" and key != "g" and key != "p":
            hall.enter(hall.room)  # The rest is done in a room.
            if key == "h":
                return
        if key == "e":
            hall.menu = len(hall.programs) > 0
        elif key == "h" and hall.layout == FLAT:
            hall.tip()
        elif key == "a":
            hall.lay(ARC)
        elif key == "s":
            hall.lay(CARDS)
        elif key == " " or key == "f":
            hall.tip()
        elif key == "g":
            hall.glaze()
        elif key == "p":
            hall.remember()
        elif key == "r":
            hall.lay(ROW)
        elif key.byte_length() == 1 and "1" <= key <= "9":
            hall.front(ord(key) - ord("0"))
        elif key == "h":
            hall.straight()
        elif key == "b":
            hall.turn_round()
        elif key == "B":
            hall.put_behind(hall.focused())
        elif key == "d":
            hall.shelve(hall.focused())
        elif key == "o":
            hall.to_day = 1 - hall.to_day
            hall.moving = True
        elif key == "w":
            hall.onto_wall()
        elif key == "W":
            hall.fetch()
        elif key == "x":
            hall.go_out()
        elif key == "l":
            hall.onto_pile()
        elif key == "Tab" or key == "n":
            hall.next()
        elif key == "q" and hall.focused() != 0:
            hall.send(hall.focused(), Record.of(CLOSE))
        elif key == "ArrowLeft":
            hall.before = 0
            hall.to_yaw += 0.6
        elif key == "ArrowRight":
            hall.before = 0
            hall.to_yaw -= 0.6
        elif key == "ArrowUp":
            hall.dolly(0.75)
        elif key == "ArrowDown":
            hall.dolly(1.33)
        elif key == "i":
            if hall.past.open != 0:
                hall.keeps = True
                return
            var command = String("picture &\0")  # The browser asks for a file.
            _ = external_call["system", Int32](command.unsafe_ptr())
        elif key == "t":
            var command = String("terminal &\0")
            _ = external_call["system", Int32](command.unsafe_ptr())
        elif key == "`":
            var typed = Record.of(KEY, PRESS)
            typed.data[0] = UInt8(ord("`"))
            typed.key_length = 1
            if hall.focused() != 0:
                hall.send(hall.focused(), typed^)


comptime PICTURES = "/workspace/pictures"
comptime LETTERS: Float32 = 0.0267  # Of the screen's height: what is written at its foot, 24 pixels of 900.
comptime FIRST_WINDOWS = 3  # Those of the room before the house's eye: with them the room's kernel is asked for.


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
    browser keeps what it compiled while this one lives; it ends once the window manager has drawn with it. The page stands
    still while the card's compiler works, so the kernel for a slow device is made only once the device is known to be one."""
    var stage = Stage(16, 16)
    stage.set(List[Sheet](), Eye(vec(0, 0, 100), Turn.none(), 0, 0, 100, 0, 1), 0, 0)
    for step in range(2):
        stage.spare(step)
        stage.draw()
        stage.device.synchronize()
        mark("/built" if step == 0 else "/built-coarse")
        if not waits_for("/judged" if step == 0 else "/drawn", 6000) or (step == 0 and not exists(HOME + "/slow")):
            return


def icon(mut pixels: List[UInt32], width: Int, strokes: List[Float32], left: Int, top: Int, side: Int):
    """A program's small picture: lines from point to point on a square of 24, a negative number between two strokes."""
    var unit = Float32(side) / 24
    for y in range(side):
        for x in range(side):
            var near: Float32 = 1e9
            var n = 0
            while n + 3 < len(strokes):
                if strokes[n] < 0:
                    n += 1
                    continue
                if strokes[n + 2] < 0:
                    n += 3
                    continue
                var ax = (Float32(x) + 0.5) / unit - strokes[n]
                var ay = (Float32(y) + 0.5) / unit - strokes[n + 1]
                var bx = strokes[n + 2] - strokes[n]
                var by = strokes[n + 3] - strokes[n + 1]
                var part = ((ax * bx + ay * by) / max(bx * bx + by * by, Float32(0.001))).clamp(0, 1)
                near = min(near, (ax - bx * part) * (ax - bx * part) + (ay - by * part) * (ay - by * part))
                n += 2
            var ink = ((Float32(1.1) - sqrt(near)) * unit + 0.5).clamp(0, 1)
            if ink > 0:
                var at = (top + y) * width + left + x
                var mixed = UInt32(0xFF000000)
                for shift in range(0, 24, 8):
                    var under = Float32((pixels[at] >> UInt32(shift)) & 0xFF)
                    mixed |= UInt32(under + (Float32((YELLOW >> UInt32(shift)) & 0xFF) - under) * ink) << UInt32(shift)
                pixels[at] = mixed


def bar(mut stage: Stage, hall: Hall) raises:
    """The buttons for fingers, and over them what fingers do."""
    var line = String("the programs start") if len(hall.windows) == 0 else String("drag the empty desktop: into the room")
    var lead = String()
    if hall.menu:
        lead = "open in this room"
        line = "press one" if hall.fingers else "press one, or its number"
    elif hall.awaited:
        lead = hall.awaited + " is starting"
        line = String()
    elif hall.out and hall.past.whole:
        lead = ago(hall)
        line = "drag left or right      a press: now"
    elif hall.out:
        lead = "press a room to go in"
        line = "drag: up, down     hold a window: carry it" if hall.above > 0 else "drag a window to another room"
        if hall.offered > 0:
            lead = "past: the whole house goes back in time"
            line = String()
    elif hall.past.open != 0:
        lead = "this window, " + ago(hall)
        line = "drag left or right     a press: close" if hall.past.count() > 0 else "nothing else yet     a press: close"
    elif hall.layout != FLAT:
        line = "one finger beside a window: look round" if hall.tall() else "beside a window: one finger looks round, two go nearer        a title: carry it, or throw it at a wall"
    var row = hall.row_high()
    var head = hall.head()
    var width = stage.width
    var high = head + hall.rows() * row
    var pixels = List[UInt32](length=width * high, fill=0xFF000000)
    var small = Float32(hall.css(15)) if hall.fingers else Float32(stage.height) * LETTERS
    if hall.fingers and hall.tall() and lead and line:
        write_text(pixels, width, high, (width - text_width(small, lead)) // 2, hall.css(1), small, lead, YELLOW)
        write_text(pixels, width, high, (width - text_width(small, line)) // 2, hall.css(21), small, line, PAPER_INK)
    else:
        var after = text_width(small, lead) + (Int(small * 1.5) if lead and line else 0)
        var from_ = (width - after - text_width(small, line)) // 2
        var top = (head - Int(small * 1.25)) // 2
        write_text(pixels, width, high, from_, top, small, lead, YELLOW)
        write_text(pixels, width, high, from_ + after, top, small, line, PAPER_INK)
    var each = hall.across_bar()
    var size = Float32(hall.css(16)) if hall.fingers else Float32(stage.height) * LETTERS
    var gap = hall.css(2)
    var buttons = hall.buttons()
    var words = List[String]()
    var widest = 0
    for button in buttons:
        words.append(String(button[1], " ", button[0]) if hall.menu and not hall.fingers else button[0])
        widest = max(widest, text_width(size, words[len(words) - 1]) + (Int(size * 2) if hall.menu else 0))
    size *= min(Float32(1), Float32(width // each - 6 * gap) / Float32(widest))
    for n in range(len(buttons)):
        var left = n % each * width // each + gap
        var right = (n % each + 1) * width // each - gap
        var top = head + n // each * row + gap
        var low = top + row - 2 * gap
        var lit = hall.glow() >= 0 and buttons[n][1] == "p"
        for y in range(top, low):
            var rim = y - top < gap // 2 or low - y <= gap // 2
            for x in range(left, right):
                pixels[y * width + x] = YELLOW if rim or x - left < gap // 2 or right - x <= gap // 2 else (shine(hall.glow()) if lit else 0xFF2E2E2E)
        var side = Int(size * 1.5)
        var drawn = -1
        for k in range(len(hall.icons)):
            drawn = k if hall.menu and hall.icons[k][0] == buttons[n][0] else drawn
        var x = (left + right - text_width(size, words[n]) - (side + Int(size * 0.5) if drawn >= 0 else 0)) // 2
        if drawn >= 0:
            icon(pixels, width, hall.icons[drawn][1], x, top + (row - 2 * gap - side) // 2, side)
            x += side + Int(size * 0.5)
        write_text(pixels, width, high, x, top + (row - 2 * gap - Int(size * 1.25)) // 2, size, words[n], 0xFF1A1A1A if lit else PAPER_INK)
    stage.write(pixels^, width, high)


def shine(glow: Int) -> UInt32:
    """The accent, from half to all of its light."""
    var part = UInt32(60 + max(glow, 0) * 40 // 6)  # Of a hundred.
    var sum = UInt32(0xFF000000)
    for shift in range(0, 24, 8):
        sum |= (((YELLOW >> UInt32(shift)) & 0xFF) * part // 100) << UInt32(shift)
    return sum


def ago(hall: Hall) -> String:
    var s = (hall.past.ago if hall.past.whole else hall.past.when(hall.now)) // 1000
    if s == 0:
        return String("now")
    return String(s // 60, " min ", s % 60, " s ago") if s >= 60 else String(s, " s ago")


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
    var command = String("picture ", path, " &\0")
    _ = external_call["system", Int32](command.unsafe_ptr())


def note(mut stage: Stage, hall: Hall, asked: Bool) raises:
    """The keys, written under the room: a few of them, or all once the leader is pressed."""
    var lines: List[String]
    var lead = String()  # What to do first, brighter.
    if hall.fingers or hall.menu:
        bar(stage, hall)
        return
    if hall.tall():
        lines = []
    elif asked:
        lines = [
            "v  the house", ", .  the next room", "< >  and the window with you", "Space  into the room, or flat", "h  straight before you",
            "1 to 9  that window", "Tab  the next", "arrows  turn, nearer, farther", "w  onto a wall", "l  onto the floor", "x  onto the terrace",
            "d  to the shelf", "B  behind you", "b  turn round", "g  glass", "s  cards", "a  about you", "o  evening or night",
            "i  a picture of yours", "p  its past", "e  open a program", "q  close",
        ]
    elif len(hall.windows) == 0:
        lines = ["The programs start: a shell, a block world, a page in a browser"]
    elif hall.out and hall.past.whole:
        lead = "the house, " + ago(hall)
        lines = ["drag left or right: through its past", "a press: now again"]
    elif hall.out:
        lead = "press a room to go in"
        lines = ["drag a window into another room", "` v  in or out", "`  all keys"]
        if hall.offered > 0:
            lead = "press here: the whole house goes back in time"
            lines = ["` p"]
    elif hall.awaited:
        lead = hall.awaited + " is starting"
        lines = ["it opens before you"]
    elif hall.layout == FLAT:
        lines = ["` Space  into the room", "`  all keys"]
    elif hall.past.open != 0:
        lead = "this window, " + ago(hall)
        lines = ["drag left or right: through its past", "` i  hang this picture on the wall", "a press closes it"]
        if hall.past.count() == 0:
            lines = ["it has shown nothing else yet", "a press closes it"]
    else:
        lead = "press here: out to the house"
        lines = ["` e  open a program", "` h  straight before you", "drag beside a window: look round", "drag a title: carry it", "`  all keys"]
    var size = Float32(stage.height) * (LETTERS * 0.84 if asked else LETTERS)
    var pieces = lines.copy()
    if lead:
        pieces.insert(0, lead)
    var gap = Int(size * 1.6)
    var pad = Int(size * 0.8)
    var most = stage.width - 2 * pad
    # Where each piece stands: its row, and how far in; a row's length.
    var places = List[Tuple[Int, Int]]()
    var rows = List[Int]()
    for piece in pieces:
        var own = text_width(size, piece)
        if len(rows) == 0 or rows[len(rows) - 1] + gap + own > most:
            rows.append(-gap)
        var row = len(rows) - 1
        places.append((row, rows[row] + gap))
        rows[row] += gap + own
    var wide = 0
    for row in rows:
        wide = max(wide, row)
    if wide > most:
        rows.clear()
        pieces.clear()
        wide = 0
    var high = Int(size * 1.5)
    var full = high * len(rows)
    var pixels = List[UInt32](length=(wide + 2 * pad) * full, fill=0xFF000000)
    for n in range(len(pieces)):
        var row = places[n][0]
        var ink = PAPER_INK
        if lead and n == 0:
            ink = shine(hall.glow()) if hall.glow() >= 0 else YELLOW
        write_text(pixels, wide + 2 * pad, full, pad + (wide - rows[row]) // 2 + places[n][1], row * high + high // 8, size, pieces[n], ink)
    stage.write(pixels^, wide + 2 * pad, full)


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


comptime REST = 1000  # ms between the pictures of a window in a room nobody looks into,
comptime SMALL = 30  # and of one that is seen, but not the one before the eye.


def asked(mut manager: Manager, mut hall: Hall, mut framed: List[UInt64]) raises:
    """The windows whose pictures are on their way asked for the next; one that nobody sees rests first."""
    var later = List[UInt64]()
    for id in framed:
        var i = hall.find(id)
        var rest = 0
        if i >= 0 and (hall.out or hall.windows[i].id != hall.focused()):
            rest = SMALL if hall.shows(i) else REST
        if i >= 0 and hall.now - hall.windows[i].fed < rest:
            later.append(id)
            continue
        if i >= 0:
            hall.windows[i].fed = hall.now
        _ = manager.send(id, Record.of(FRAME))
    framed = later^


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
    var began = Int(perf_counter_ns())
    var last = began
    var tick = began  # The second's.
    var typed = -TYPING  # When a key last came.
    var asked_of = 0  # When the device was asked whether it is still there.
    var drawn = 0  # When the room was last drawn, and whether a window behind the front one has something new since.
    var waiting = False
    var kept = 0  # ms, when the past was last looked after.
    var frames = 0
    var took = List[Int]()
    var judged = 0  # When the device was last timed.
    var timed = List[Float64]()  # What a frame took, since the room was last drawn otherwise.
    var buttoned = False
    var glowed = -1  # How bright that was.
    var noted = -1  # What the line at the lower edge was written for.
    var cursor = String("default")
    makedirs(WINDOWS, exist_ok=True)
    with open(HOME + "/pid", "w") as f:
        f.write(String(external_call["getpid", Int32]()), "\n")
    stage.built = False
    hall.begin()
    told(hall)  # What was said before it ran.
    try:
        with open(PROGRAMS, "r") as f:
            for line in f.read().splitlines():
                var said = line.split(" ", 1)
                if len(said) == 2 and len(hall.programs) < 9:
                    hall.programs.append((String(said[0]), String(said[1])))
    except:
        pass  # None here: the leader's `t` still opens a terminal.
    try:
        with open("/etc/shakira/icons", "r") as f:
            for line in f.read().splitlines():
                var said = line.split()
                var strokes = List[Float32]()
                for n in range(1, len(said)):
                    strokes.append(-1 if said[n] == "/" else Float32(atof(said[n])))
                if len(said) > 1:
                    hall.icons.append((String(said[0]), strokes^))
    except:
        pass
    for name in ["/shown", "/built", "/built-coarse", "/slow", "/judged", "/drawn", "/fingers"]:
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
        hall.tilt.want(hall.layout != FLAT)
        if hall.tilt.file:
            ready.append(PollFd(hall.tilt.file.value().fd, POLL_IN, 0))
        var busy = hall.moving or hall.changed or (not stage.built and stage.sketch_step > 0)
        _ = poll(Span(ready), 1 if pace.flying else (0 if busy else max(pace.timeout(), -1) if pace.timeout() > 0 else (4 if framed else 8 if folders.folders or waiting else 100)))
        if ready[2].revents & POLL_IN:
            break
        hall.now = Int(perf_counter_ns()) // 1_000_000
        if ready[3].revents & POLL_IN:
            tell_me.taken()
            told(hall)
        folders.look(hall)
        if hall.keeps:
            hall.keeps = False
            keep(stage, hall)
        if hall.tilt.file:
            var before = hall.tilt.to_eye
            hall.tilt.read()
            if length(hall.tilt.to_eye - before) > 0.0006:
                hall.moving = True
        if hall.fingers and not buttoned:
            buttoned = True
            hall.arrange()
            mark("/fingers")
            if fingers:
                # The page's own bar, for its Paste and Keyboard; the room's buttons are the room's (`bar`).
                fingers.value().buttons(["programs"])
        if fingers and ready[4].revents & POLL_IN:
            touches.clear()
            _ = fingers.value().read(touches)
            hall.fingers = hall.fingers or len(touches) > 0
            for touch in touches:
                if touch.phase == BUTTON:
                    leader.act("e", hall)
                    continue
                var x = Float32(Int(touch.x))
                var y = Float32(Int(touch.y))
                var over = touch.phase == UP or touch.phase == CANCEL
                var record = Record.of(POINTER, PRESS if touch.phase == DOWN else (RELEASE if over else UInt32(2)))
                record.flags = PRIMARY
                record.a = touch.id + 1
                record.b = touch.pressure
                var contact = Int(touch.id) + 1
                if touch.phase == DOWN:
                    var key = hall.pressed(contact, x, y)
                    if key:
                        leader.act(key, hall)
                        continue
                    hall.down(stage, contact, x, y, record^, False)
                elif over:
                    hall.up(stage, contact, x, y, record^)
                else:
                    hall.drag(stage, contact, x, y, record^)
        if ready[1].revents & POLL_IN:
            records.clear()
            _ = leases.input.read(records)
            for record in records:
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
                if leader.take(record, hall):
                    continue
                if record.type == KEY or record.type == TEXT_RECORD:
                    typed = Int(perf_counter_ns())
                    if hall.focused() != 0:
                        hall.send(hall.focused(), record.copy())
                elif record.type == POINTER:
                    var x = Float32(Int(record.x))
                    var y = Float32(Int(record.y))
                    if record.action == PRESS:
                        var key = hall.pressed(0, x, y)
                        if key:
                            leader.act(key, hall)
                            continue
                        hall.down(stage, 0, x, y, record.copy(), record.modifiers & ALT != 0)
                    elif record.action == RELEASE:
                        hall.up(stage, 0, x, y, record.copy())
                    else:
                        hall.drag(stage, 0, x, y, record.copy())
                elif record.type == SCROLL:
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
                hall.open(change)
            else:
                hall.state(i, change)
        if shown == 0 and frames > 0 and not pace.flying:
            shown = Int(perf_counter_ns())
            print("shakira: the first picture after", (shown - began) // 1_000_000, "ms")
            mark("/shown")
        if not compiling and shown > 0 and (len(hall.windows) >= FIRST_WINDOWS or Int(perf_counter_ns()) - shown > 2_500_000_000):
            # The page shows nothing new while the card's compiler works, so there is something to look at before.
            compiling = True
            var compiler = String("shakira --compile &\0")
            _ = external_call["system", Int32](compiler.unsafe_ptr())
        if not stage.built and Int(perf_counter_ns()) - asked_for > 100_000_000:
            asked_for = Int(perf_counter_ns())
            if exists(HOME + "/built") or asked_for - began > 120_000_000_000:
                stage.built = True
                hall.changed = True
                print("shakira: the room is built after", (asked_for - began) // 1_000_000, "ms")
        for due in hall.due:
            starting = hall.now if due > 0 else starting
        hall.still = not stage.built or hall.now - starting < 3000
        if hall.awaited and hall.now - hall.awaited_since > 20_000:
            hall.awaited = String()
        if hall.now - kept > 500:  # What came too soon after a window's last moment is its next, though nothing follows.
            kept = hall.now
            for i in range(len(hall.windows)):
                if hall.windows[i].news and hall.sheets[i].place >= 0:
                    hall.windows[i].news = not hall.past.keep(stage, hall.windows[i].id, hall.sheets[i], hall.now, hall.still)
        # The pointer held for the front window while it asks.
        var front = hall.find(hall.focused())
        var wants = hall.focused() if front >= 0 and hall.windows[front].cursor == CAPTURED else UInt64(0)
        if wants != hall.capture:
            try:
                leases.input.relative(wants != 0)
                hall.capture = wants
            except e:
                print("shakira: the pointer not held:", e)
        if not stage.built and stage.sketch_step > 0 and stage.sketch():
            hall.changed = True
        manager.deliver(hall.outbox)
        var noting = (4 if leader.begun else 0) + (2 if hall.layout == FLAT else 0) + (1 if len(hall.windows) == 0 else 0) + (8 if stage.built else 0) + (16 if hall.fingers else 0) + (32 if hall.to_day > 0.5 else 0) + (64 if hall.hanging() != 0 else 0) + stage.height * 128 + stage.width * 8388608 + (((hall.past.ago // 1000 + 1) if hall.past.whole else ((hall.past.when(hall.now) // 1000 + 1) * 2 + (1 if hall.past.count() > 0 else 0) if hall.past.open != 0 else 0)) * 16 + (8 if hall.awaited else 0) + (4 if hall.menu else 0) + (2 if hall.above > 0 else 0) + (1 if hall.out else 0)) * (1 << 40)
        if stage.built:
            hall.offer(began // 1_000_000)
        if noting != noted or hall.glow() != glowed:
            noted = noting
            glowed = hall.glow()
            note(stage, hall, leader.begun)
            hall.changed = True
        var now = Int(perf_counter_ns())
        # A letter waits for each picture before it. So while someone types, the windows behind have no picture of their own
        # more often than four times a second, and one picture is on its way, not the two that keep a slow page busy.
        if waiting and (now - drawn > 250_000_000 or now - typed > TYPING):
            hall.changed = True
        if (hall.moving or hall.changed) and (not pace.flying or not (pace.owes() or now - typed < TYPING)):
            waiting = False
            drawn = now
            var dt = Float32(min(now - last, 50_000_000)) / 1e9
            last = now
            for i in range(len(hall.windows)):
                if hall.sheets[i].stale or (hall.sheets[i].place < 0 and hall.windows[i].opened):
                    stage.room_for(hall.sheets[i])
                    hall.windows[i].relabel = True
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
            var seconds = Float32(Float64(now - began) / 1e9)
            if hall.past.whole:  # The sea and the sky go back, too.
                seconds = max(seconds - Float32(hall.now - hall.past.since + hall.past.ago) / 1000, 0)
            stage.floor = hall.floor()
            stage.here = hall.room
            stage.columns = hall.columns
            stage.floors = hall.floors
            stage.housed = hall.housed
            stage.pointed = hall.pointed if hall.out else hall.room
            stage.day = hall.day * hall.day * (3 - 2 * hall.day)
            stage.set(hall.shown(), hall.eye, seconds, hall.yaw * 0.6 + 0.1)
            if not stage.built and stage.sketch():
                if frames == 0:
                    # Soon, but not only squares.
                    while stage.sketch_step > 0 and Int(perf_counter_ns()) - now < 200_000_000:
                        _ = stage.sketch()
                    print("shakira: a sketch with a point for", stage.sketched, "after", (Int(perf_counter_ns()) - now) // 1_000_000, "ms")
                stage.set(hall.shown(), hall.eye, seconds, hall.yaw * 0.6 + 0.1)  # With the sketch's step.
            stage.draw()
            folders.show(hall)
            took.append(Int(perf_counter_ns()) - now)
            var all: List[Rect] = [Rect(0, 0, stage.width, stage.height)]
            if on_display.show(display, stage.device, stage.screen, stage.width, stage.height, all):
                frames += 1
                if pace.presented(display):
                    asked(manager, hall, framed)
            # What a slow device spares, by what a frame takes here, not by a guess at the device: often until
            # it is known, then seldom.
            if stage.built and now - judged > (700_000_000 if len(timed) < 5 else 20_000_000_000) and hall.moving and hall.layout != FLAT:
                judged = now
                if len(timed) == 5:
                    timed.clear()
                timed.append(measure(stage))
                if len(timed) == 1 and stage.thrift > 0 and not exists(HOME + "/drawn"):
                    mark("/drawn")
                if len(timed) == 5:
                    var ms = timed[0]
                    for one in timed:
                        ms = min(ms, one)
                    print("shakira: a frame takes", ms, "ms on the device at", stage.width, "x", stage.height, "thrift", stage.thrift, "of", timed)
                    if not exists(HOME + "/judged"):
                        if ms > 9:
                            mark("/slow")
                        mark("/judged")
                    if ms > 9 and not exists(HOME + "/built-coarse"):
                        timed.clear()  # Looked at again soon: it is being compiled.
                    elif (ms > 9 and stage.thrift < 2) or (ms < 1.5 and stage.thrift > 0):
                        stage.spare(stage.thrift + (1 if ms > 9 else -1))
                        timed.clear()
        elif not hall.moving:
            last = now
        _ = pace.ready(display)
        if now - max(drawn, asked_of) > 5_000_000_000:
            # Nothing was drawn for long: where the device is lost, nothing else would tell, and this ends the program.
            stage.device.synchronize()
            asked_of = Int(perf_counter_ns())
        if framed and not pace.flying:
            asked(manager, hall, framed)
        var shape = String("default")
        if hall.capture != 0:
            shape = "hidden"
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
            took.clear()
            pictures.uploaded = 0
            pictures.copied = 0
            frames = 0
            tick = now
