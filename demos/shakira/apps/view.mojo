"""view: looks at a file: a picture, a text, a PDF's pages. The files beside it are one press away.

  view FILE

Arrows or the buttons go to the next and the one before; + and - make it larger and smaller, 0 fits it again; e edits a text; o shows its
folder. A picture larger than the window follows the pointer; a wheel with Control held brings it nearer. PDF pages are drawn by
Poppler's pdftoppm, which /etc/shakira/have fetches the first time. A file that changes is read again."""

from std.ffi import external_call
from std.os import getenv, listdir, makedirs, stat
from std.os.path import exists, isdir, isfile
from std.sys import argv

from aretha import Rect
from whitney import DrawList

from kit import ACCENT, GROUND, LINE, QUIET, RAISED, SIDE, TEXT, Kit, Program, cut, lines_of, picture, picture_size, quoted, run, shell

comptime PICTURE = 0
comptime WORDS = 1
comptime PAGES = 2
comptime OTHER = 3
comptime PICTURES: List[String] = [".png", ".jpg", ".jpeg", ".gif", ".bmp", ".svg"]
comptime NOT_TEXT: List[String] = [
    ".zip", ".gz", ".xz", ".zst", ".tar", ".wasm", ".o", ".a", ".mp4", ".webm", ".mkv", ".mov", ".mp3", ".ogg", ".opus", ".wav", ".flac",
    ".xlsx", ".docx", ".pptx", ".ttf", ".otf", ".woff2", ".webp", ".blend",
]
comptime MOST_TEXT = 4_000_000  # Bytes of a text that are shown.
comptime SHEETS = "/tmp/view"  # Where a PDF's drawn pages lie.


def kind_of(path: String) -> Int:
    var name = path.lower()
    for end in materialize[PICTURES]():
        if name.endswith(end):
            return PICTURE
    if name.endswith(".pdf"):
        return PAGES
    for end in materialize[NOT_TEXT]():
        if name.endswith(end):
            return OTHER
    return WORDS


def folder_of(path: String) -> String:
    var at = path.rfind("/")
    return String(path[byte=:at]) if at > 0 else String("/")


def name_of(path: String) -> String:
    return String(path[byte = path.rfind("/") + 1 :])


def stamp(path: String) -> Int:
    try:
        var s = stat(path)
        return Int(s.st_size) * 31 + Int(s.st_mtimespec.tv_sec)
    except:
        return 0


struct Sheet(Copyable, Movable):
    """A page of a PDF."""

    var image: Int
    var asked: Int  # The width it was asked to be drawn at,
    var drawn: Int  # and the one it was.

    def __init__(out self):
        self.image = -1
        self.asked = 0
        self.drawn = 0


struct View(Program, Movable):
    var path: String
    var kind: Int
    var stamped: Int
    var why: String  # It cannot be shown.
    var image: Int
    var image_wide: Int
    var image_high: Int
    var size: Tuple[Int, Int]
    var zoom: Float64  # Over what fits; 1: it fits.
    var off_x: Float64  # The picture's middle from the window's.
    var off_y: Float64
    var lines: List[String]
    var letters: Int  # Folded at so many.
    var shown: List[Tuple[Int, String]]  # The folded lines, and the line's number where one begins.
    var pages: Int
    var shape: Float64  # A page's height over its width.
    var sheets: List[Sheet]
    var poppler: Bool  # It was asked for.
    var beside: List[String]

    def __init__(out self, path: String):
        self.path = path
        self.kind = OTHER
        self.stamped = 0
        self.why = String()
        self.image = -1
        self.image_wide = 0
        self.image_high = 0
        self.size = (0, 0)
        self.zoom = 1
        self.off_x = 0
        self.off_y = 0
        self.lines = List[String]()
        self.letters = 0
        self.shown = List[Tuple[Int, String]]()
        self.pages = 0
        self.shape = 1.414
        self.sheets = List[Sheet]()
        self.poppler = False
        self.beside = List[String]()

    def open(mut self, mut kit: Kit, path: String) raises:
        """Another file, or the same one again."""
        if path != self.path:
            self.zoom = 1
            self.off_x = 0
            self.off_y = 0
            kit.scrolled = 0
        self.path = path
        self.kind = kind_of(path)
        self.stamped = stamp(path)
        self.why = String()
        self.lines.clear()
        self.shown.clear()
        self.letters = 0
        self.pages = 0
        for s in self.sheets:
            if s.image >= 0:
                kit.window.compositor.release_image(s.image)
        self.sheets.clear()
        self.drop(kit)
        kit.window.command("title " + name_of(path))
        kit.dirty = True
        self.pour()
        if not isfile(path):
            self.kind = OTHER
            self.why = "There is no such file (any more)."
            return
        if self.kind == PICTURE:
            self.size = picture_size(path)
            if self.size[0] == 0:
                self.why = "This is not a picture that can be read."
                self.kind = OTHER
        elif self.kind == WORDS:
            self.read()
        elif self.kind == PAGES:
            self.count()
        else:
            self.why = "It is neither a picture, a text nor a PDF. Open leaves it to the program for its kind."

    def drop(mut self, mut kit: Kit):
        if self.image >= 0:
            kit.window.compositor.release_image(self.image)
        self.image = -1

    def read(mut self):
        try:
            var bytes: List[UInt8]
            with open(self.path, "r") as f:
                bytes = f.read_bytes(MOST_TEXT)
            for n in range(min(len(bytes), 4096)):
                if bytes[n] == 0:
                    self.kind = OTHER
                    self.why = "It is neither a picture, a text nor a PDF. Open leaves it to the program for its kind."
                    return
            var text = String(from_utf8_lossy=Span(bytes))
            for line in text.split("\n"):
                self.lines.append(String(line).replace("\t", "    ").replace("\r", ""))
            if len(self.lines) > 1 and not self.lines[len(self.lines) - 1]:
                _ = self.lines.pop()
        except:
            self.kind = OTHER
            self.why = "It cannot be read."

    def pour(self):
        """What is looked at can be pulled into another program (cable.h)."""
        try:
            var number = Int(getenv("CABLE", "0"))
            var name = self.path + "\0"
            if number != 0:
                external_call["box_pours", NoneType](Int32(number), name.unsafe_ptr())
        except:
            pass

    def count(mut self):
        """A PDF's pages, once Poppler is here."""
        if not exists("/usr/bin/pdfinfo"):
            if not self.poppler:
                self.poppler = True
                shell("/etc/shakira/have poppler")
            return
        var command = String("mkdir -p ", SHEETS, "; pdfinfo ", quoted(self.path), " > ", SHEETS, "/info 2>&1\0")
        _ = external_call["system", Int32](command.unsafe_ptr())
        for line in lines_of(SHEETS + "/info"):
            var words = line.split()
            try:
                if line.startswith("Pages:"):
                    self.pages = Int(words[1])
                elif line.startswith("Page size:"):
                    self.shape = atof(words[4]) / max(atof(words[2]), 1)
            except:
                pass
        if self.pages == 0:
            self.kind = OTHER
            self.why = "This PDF cannot be read."
        self.sheets.clear()
        for _ in range(self.pages):
            self.sheets.append(Sheet())

    def list_beside(mut self):
        """The folder's files that can be looked at, by name."""
        self.beside.clear()
        try:
            for name in listdir(folder_of(self.path)):
                var path = (folder_of(self.path) + "/" if folder_of(self.path) != "/" else String("/")) + name
                if name.startswith(".") or isdir(path) or (kind_of(path) == OTHER and path != self.path):
                    continue
                var at = len(self.beside)
                while at > 0 and path.lower() < self.beside[at - 1].lower():
                    at -= 1
                self.beside.insert(at, path)
        except:
            pass

    def place(self) -> Int:
        for n in range(len(self.beside)):
            if self.beside[n] == self.path:
                return n
        return -1

    def look(mut self, mut kit: Kit) raises:
        self.list_beside()
        if self.kind == PAGES and self.pages == 0:
            self.count()
            kit.dirty = True
        for n in range(len(self.sheets)):
            if self.sheets[n].asked != self.sheets[n].drawn and exists(sheet_path(n, self.sheets[n].asked) + ".done"):
                var wide = self.sheets[n].asked
                var path = sheet_path(n, wide) + ".png"
                var size = picture_size(path)
                self.sheets[n].drawn = wide
                if size[0] > 0:
                    if self.sheets[n].image >= 0:
                        kit.window.compositor.release_image(self.sheets[n].image)
                    self.sheets[n].image = picture(kit, path, size[0], size[1], 0xFFFFFFFF)
                kit.dirty = True
        if stamp(self.path) != self.stamped:
            self.open(kit, String(self.path))

    # What it does.

    def go(mut self, mut kit: Kit, by: Int) raises:
        var at = self.place()
        if at >= 0 and len(self.beside) > 1:
            self.open(kit, String(self.beside[(at + by + len(self.beside)) % len(self.beside)]))

    def nearer(mut self, by: Float64):
        var before = self.zoom
        self.zoom = (self.zoom * by).clamp(1.0 if self.kind != PICTURE else 0.2, 12.0)
        if abs(self.zoom - 1) < 0.02:
            self.zoom = 1
        self.off_x *= self.zoom / before
        self.off_y *= self.zoom / before

    def wheel(mut self, mut kit: Kit, by: Int, x: Int, y: Int) -> Bool:
        self.nearer(0.9 if by > 0 else 1.1)
        return True

    def say(mut self, mut kit: Kit, word: String) raises:
        if word == "next" or word == "before":
            self.go(kit, 1 if word == "next" else -1)
        elif word == "larger" or word == "smaller":
            if self.kind == WORDS:
                self.letters = 0
            self.nearer(1.25 if word == "larger" else 0.8)
        elif word == "fit":
            self.zoom = 1
            self.off_x = 0
            self.off_y = 0
        elif word == "edit":
            var line = String("await The editor\0")  # What is typed from here on is meant for it.
            external_call["house_told", NoneType](line.unsafe_ptr())
            shell("/etc/shakira/edit " + quoted(self.path))
        elif word == "open":
            shell("/etc/shakira/open " + quoted(self.path))
        elif word == "folder":
            shell("adele " + quoted(folder_of(self.path)))
        elif word == "save":
            shell("download " + quoted(self.path))

    def key(mut self, mut kit: Kit, key: String, control: Bool) raises:
        if key == "ArrowRight" or key == "n" or key == "l":
            self.go(kit, 1)
        elif key == "ArrowLeft" or key == "p" or key == "h":
            self.go(kit, -1)
        elif key == "ArrowDown" or key == "j":
            kit.show(min(kit.scrolled + 3 * kit.line, kit.most), kit.view.height)
        elif key == "ArrowUp" or key == "k":
            kit.show(max(kit.scrolled - 3 * kit.line, 0), kit.view.height)
        elif key == "PageDown" or key == " ":
            kit.show(min(kit.scrolled + kit.view.height - kit.line, kit.most), kit.view.height)
        elif key == "PageUp":
            kit.show(max(kit.scrolled - kit.view.height + kit.line, 0), kit.view.height)
        elif key == "Home" or key == "g":
            kit.show(0, kit.view.height)
        elif key == "End" or key == "G":
            kit.show(kit.most, kit.view.height)
        elif key == "+" or key == "=":
            self.say(kit, "larger")
        elif key == "-":
            self.say(kit, "smaller")
        elif key == "0":
            self.say(kit, "fit")
        elif key == "e" and self.kind == WORDS:
            self.say(kit, "edit")
        elif key == "o":
            self.say(kit, "folder")
        elif key == "q":
            kit.running = False

    # What it looks like.

    def draw(mut self, mut kit: Kit) raises:
        var list = DrawList()
        var width = kit.window.width()
        var height = kit.window.height()
        var high = kit.touched() + kit.css(14)
        var area = Rect(0, high, width, height - high)
        list.rect(Rect(0, 0, width, height), GROUND)
        list.clip(area)
        if self.kind == PICTURE:
            self.draw_picture(kit, list, area)
        elif self.kind == WORDS:
            self.draw_words(kit, list, area)
        elif self.kind == PAGES and self.pages > 0:
            self.draw_pages(kit, list, area)
        else:
            kit.scrolls(area, 0)
            var said = self.why
            if self.kind == PAGES:
                var told = lines_of("/tmp/shakira/doing/poppler")
                said = "The program that draws PDF pages is being fetched, 16 MB. " + (told[len(told) - 1] if len(told) > 0 else String())
            _ = kit.write(list, said, kit.css(22), area.y + kit.css(22), QUIET, width - kit.css(44))
            if self.kind == OTHER:
                _ = kit.button(list, "Open", kit.css(22), area.y + kit.css(60), kit.touched(), "open", True)
        list.unclip()
        kit.bar(list)
        self.top(kit, list, width, high)
        kit.present(list)

    def top(mut self, mut kit: Kit, mut list: DrawList, width: Int, high: Int) raises:
        list.rect(Rect(0, 0, width, high), SIDE)
        list.rect(Rect(0, high - kit.css(1), width, kit.css(1)), LINE)
        var y = kit.css(7)
        var each = kit.touched()
        var gap = kit.css(6)
        var x = kit.css(10)
        if len(self.beside) > 1:
            x += kit.button(list, "‹", x, y, each, "before") + gap
            x += kit.button(list, "›", x, y, each, "next") + gap
        var right = width - kit.css(10)
        var ends = List[Tuple[String, String]]()
        if self.kind == WORDS:
            ends.append((String("Edit"), String("edit")))
        if not kit.narrow():
            ends.append((String("Folder"), String("folder")))
        if self.kind == PICTURE or self.kind == PAGES:
            ends.append((String("+"), String("larger")))
            ends.append((String("−"), String("smaller")))
            if self.zoom != 1:
                ends.append((String("Fit"), String("fit")))
        for end in ends:
            right -= kit.button_wide(end[0])
            _ = kit.button(list, end[0], right, y, each, end[1], end[1] == "edit")
            right -= gap
        x += kit.css(8)
        var text = y + (each - kit.line) // 2
        var more = String()
        if self.kind == PAGES and self.pages > 0:
            more = String("  page ", self.page_at(kit) + 1, " of ", self.pages)
        elif self.kind == PICTURE:
            more = String("  ", self.size[0], " x ", self.size[1])
        elif self.kind == WORDS:
            more = String("  ", len(self.lines), " lines")
        if len(self.beside) > 1 and not kit.narrow():
            more += String(", file ", self.place() + 1, " of ", len(self.beside))
        var end = kit.write(list, name_of(self.path), x, text, TEXT, right - x)
        if right - end > kit.wide(more):
            _ = kit.write(list, more, end, text, QUIET)

    def draw_picture(mut self, mut kit: Kit, mut list: DrawList, area: Rect) raises:
        var pad = kit.css(12)
        var most_wide = Float64(max(area.width - 2 * pad, 1))
        var most_high = Float64(max(area.height - 2 * pad, 1))
        var by = min(min(most_wide / Float64(self.size[0]), most_high / Float64(self.size[1])), max(Float64(kit.scale) / 1000, 1) * 4) * self.zoom
        var wide = max(Int(Float64(self.size[0]) * by), 1)
        var high = max(Int(Float64(self.size[1]) * by), 1)
        kit.scrolls(area, 0)
        if kit.dragging:
            self.off_x += Float64(kit.panned[0])
            self.off_y += Float64(kit.panned[1])
            kit.panned = (0, 0)
        var free_x = max(Float64(wide) - most_wide, 0) / 2
        var free_y = max(Float64(high) - most_high, 0) / 2
        self.off_x = self.off_x.clamp(-free_x, free_x)
        self.off_y = self.off_y.clamp(-free_y, free_y)
        # Read at the size it has here, but at no more than its own or 4096: past that the window's drawing enlarges it.
        var read_wide = min(min(wide, max(self.size[0], area.width)), 4096)
        var read_high = max(read_wide * self.size[1] // self.size[0], 1)
        if self.image < 0 or read_wide != self.image_wide:
            self.drop(kit)
            self.image = picture(kit, self.path, read_wide, read_high, 0xFF2A2A2A)
            self.image_wide = read_wide
            self.image_high = read_high
        if self.image >= 0:
            list.image(Rect(area.x + (area.width - wide) // 2 + Int(self.off_x), area.y + (area.height - high) // 2 + Int(self.off_y), wide, high), self.image)

    def draw_words(mut self, mut kit: Kit, mut list: DrawList, area: Rect) raises:
        var pad = kit.css(14)
        var numbers = 0 if kit.narrow() else (String(len(self.lines)).byte_length() + 2) * kit.cell
        var letters = max((area.width - 2 * pad - numbers) // max(kit.cell, 1), 8)
        if letters != self.letters:
            self.letters = letters
            self.shown.clear()
            for n in range(len(self.lines)):
                var part = String()
                var many = 0
                var number = n + 1
                for c in self.lines[n].codepoint_slices():
                    part += String(c)
                    many += 1
                    if many == letters:
                        self.shown.append((number, part))
                        part = String()
                        many = 0
                        number = 0
                if part or number > 0:
                    self.shown.append((number, part))
        kit.scrolls(area, len(self.shown) * kit.line + 2 * pad)
        for n in range(max((kit.scrolled - pad) // kit.line, 0), len(self.shown)):
            var y = area.y + pad + n * kit.line - kit.scrolled
            if y >= area.y + area.height:
                break
            if self.shown[n][0] > 0 and numbers > 0:
                var number = String(self.shown[n][0])
                _ = kit.write(list, number, area.x + pad + numbers - 2 * kit.cell - kit.wide(number), y, 0xFF6A6660)
            _ = kit.write(list, self.shown[n][1], area.x + pad + numbers, y, TEXT)
        if len(self.lines) == 0:
            _ = kit.write(list, "This file is empty.", area.x + pad, area.y + pad, QUIET)

    def page_high(self, kit: Kit) -> Int:
        return Int(Float64(self.page_wide(kit)) * self.shape) + kit.css(14)

    def page_wide(self, kit: Kit) -> Int:
        return max(Int(Float64(min(kit.window.width() - 2 * kit.css(14), kit.css(860))) * self.zoom), 64)

    def page_at(self, kit: Kit) -> Int:
        return ((kit.scrolled + kit.view.height // 3) // self.page_high(kit)).clamp(0, self.pages - 1)

    def draw_pages(mut self, mut kit: Kit, mut list: DrawList, area: Rect) raises:
        var wide = self.page_wide(kit)
        var each = self.page_high(kit)
        kit.scrolls(area, self.pages * each + kit.css(14))
        var free = max(Float64(wide - area.width + 2 * kit.css(14)), 0) / 2
        if kit.dragging:
            self.off_x += Float64(kit.panned[0])
            kit.panned = (0, 0)
        self.off_x = self.off_x.clamp(-free, free)
        var x = area.x + (area.width - wide) // 2 + Int(self.off_x)
        var first = kit.scrolled // each
        for n in range(max(first - 1, 0), min(first + area.height // each + 3, self.pages)):
            var y = area.y + kit.css(14) + n * each - kit.scrolled
            list.rect(Rect(x, y, wide, each - kit.css(14)), 0xFFF4F4F4)
            if self.sheets[n].image >= 0:
                list.image(Rect(x, y, wide, each - kit.css(14)), self.sheets[n].image)
            else:
                _ = kit.write(list, String("page ", n + 1), x + kit.css(20), y + kit.css(20), 0xFF9A9A9A)
            if self.sheets[n].asked != wide and self.sheets[n].asked == self.sheets[n].drawn:
                self.sheets[n].asked = wide
                var to = sheet_path(n, wide)
                shell(String("rm -f ", to, ".done; pdftoppm -png -singlefile -f ", n + 1, " -l ", n + 1, " -scale-to-x ", wide, " -scale-to-y -1 ", quoted(self.path), " ", to, "; touch ", to, ".done"))


def sheet_path(n: Int, wide: Int) -> String:
    """By the process, for two windows may show two files."""
    return String(SHEETS, "/", external_call["getpid", Int32](), "-", n + 1, "-", wide)


def main() raises:
    if len(argv()) < 2:
        print("usage: view FILE")
        return
    var path = String(argv()[1])
    if not path.startswith("/"):
        var buffer = List[UInt8](length=4096, fill=0)
        _ = external_call["getcwd", Int](buffer.unsafe_ptr(), 4096)
        path = String(unsafe_from_utf8_ptr=buffer.unsafe_ptr()) + "/" + path
    makedirs(SHEETS, exist_ok=True)
    var kit = Kit(name_of(path), 860, 640)
    kit.window.command("fill 1")  # As large as it is shown: letters are drawn pixel for pixel.
    var view = View(String())
    view.open(kit, path)
    view.list_beside()
    run(view, kit)
