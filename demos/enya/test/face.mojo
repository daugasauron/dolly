"""What enya finds and how it looks, natively, over a folder that stands for an image's files:

  face ROOT WIDTH HEIGHT SCALE OUT QUERY...

checks what amy's lines mean, prints what each QUERY finds, and appends enya's picture for each (RGBA)
to OUT. A QUERY "NAME!" has NAME chosen as being fetched, "NAME?" failed, "NAME+" waiting while another is fetched."""

from std.sys import argv
from std.testing import assert_equal, assert_true

from aretha import Compositor, Rect
from enya import Face
from finder import Doing, Finder, matched, read_doing, typing_errors
from tina.device import Device
from whitney import Atlas, Font


def check() raises:
    var doing = read_doing("galculator", False, "amy: fetching galculator from http://x/\ramy: fetching galculator from http://x/: 2.0/23.4 MB\ramy: fetching galculator from http://x/: 23.4/23.4 MB\namy: fetching gtk-runtime from http://x/: 0.3/0.8 MB")
    assert_equal(doing.says, "being fetched")
    assert_equal(Int(doing.fetched * 10 + 0.5), 237)
    assert_equal(Int(doing.total * 10 + 0.5), 242)
    assert_equal(read_doing("x", True, "amy: x: Connection refused\n").says, "x: Connection refused")
    var whole = String("amy: fetching gtk from http://x/\ramy: fetching gtk from http://x/: 0.8/0.8 MB\n")
    assert_equal(read_doing("x", False, whole).says, "unpacking")
    assert_equal(read_doing("x", False, whole + "dollyfile: INSTALL gtk\namy: fetching pango from http://x/").says, "being fetched")
    assert_equal(read_doing("x", False, whole + "starting\n").says, "starting")
    var part = String("amy: fetching gtk from http://x/: 0.3/0.8 MB")
    assert_true(read_doing("x", False, part).stoppable())
    assert_equal(read_doing("x", False, part + "\nstopping\n\ramy: fetching gtk from http://x/: 0.4/0.8 MB").says, "stopping")
    var cut = read_doing("x", True, "amy: http://x/amy-index.txt: I/O error\n")
    assert_equal(cut.says, "No answer from the network.")
    assert_equal(cut.raw, "http://x/amy-index.txt: I/O error")
    # A second package that fails: amy says what it did install after that.
    var first = String("dollyfile: /X installs /K first\ndollyfile: INSTALL /X (57 paths)\namy: fetching y from http://x/\n")
    var done = String("amy: x installed: 8 files, 3380164 bytes, commands: x; amy files x lists them\namy: it sets environment variables, which new sessions have\n")
    assert_equal(read_doing("x", True, first + "amy: y: Permission denied\namy: y: not installed\n" + done).says, "y: Permission denied")
    assert_equal(read_doing("x", True, first + "amy: y: I/O error\namy: y: not installed\n" + done).says, "No answer from the network.")
    assert_equal(read_doing("x", True, first + "amy: y: not installed\n" + done).says, "y: not installed")
    assert_equal(typing_errors("evnice", "evince"), 1)
    assert_equal(typing_errors("calculater", "calculator"), 1)
    assert_equal(typing_errors("mosepa", "mousepad"), 1)
    assert_equal(typing_errors("tetris", "terminal"), 3)
    assert_equal(len(matched("Files", "fls")), 3)
    assert_equal(len(matched("Files", "fx")), 0)


def main() raises:
    check()
    var words = argv()
    var width = Int(String(words[2]))
    var height = Int(String(words[3]))
    var compositor = Compositor(width, height, Device(cpu=True))
    var scale = Int(String(words[4]))
    var face = Face(Atlas(Font(String(words[1]) + "/usr/share/fonts/IosevkaTerm-SemiBold.ttf", 16), compositor), compositor, width, height)
    face.resize(compositor, width, height, scale)
    var finder = Finder(String(words[1]))
    finder.find()
    finder.selected = len(finder.found) - 1  # The last one chosen: it is whole, above the foot, and what is over it scrolled away.
    face.follow(finder)
    assert_equal(face.row_at(finder, face.head() + face.view() - 1), len(finder.found) - 1 if len(finder.found) >= face.rows() else -1)
    face.scroll_to(finder, face.row // 2)
    assert_equal(face.row_at(finder, face.head()), 0)
    assert_equal(face.row_at(finder, face.head() - 1), -1)
    if len(finder.found) > face.rows() + 1:
        assert_equal(face.row_at(finder, face.head() + face.row // 2 + 1), 1)
    var pixels = List[UInt32](length=width * height, fill=0)
    with open(String(words[5]), "w") as out:
        for n in range(6, len(words)):
            var query = String(words[n])
            var busy = List[Doing]()
            finder.query = String(query.removesuffix("!").removesuffix("?").removesuffix("+"))
            finder.find()
            if query.startswith("@"):  # A shelf, its number.
                finder.turn(Int(String(query.removeprefix("@"))))
                for _ in range(3):
                    finder.move(finder.selected + 1)
            if query.endswith("!"):
                busy.append(Doing(finder.entries[finder.found[0].entry].package, False, String("being fetched"), 8.4, 9))
            if query.endswith("?"):
                busy.append(Doing(finder.entries[finder.found[0].entry].package, True, String("No answer from the network."), 0, 0))
                busy[0].raw = String("http://127.0.0.1/amy-index.txt: I/O error")
            if query.endswith("+"):
                busy.append(Doing(finder.entries[finder.found[0].entry].package, False, String("asking"), 0, 0))
                busy.append(Doing(String("evince"), False, String("being fetched"), 3, 9))
            print("==", query, len(finder.found), "near" if finder.near else "", "line" if finder.line else "")
            for at in range(min(len(finder.found), 8)):
                ref entry = finder.entries[finder.found[at].entry]
                print("  ", entry.name, "|", entry.kind, "|", finder.found[at].score, "|", entry.command, "|", entry.install)
            face.scroll_to(finder, face.row // 2 if not query else 0)
            var list = face.draw(finder, busy, False, compositor)
            compositor.draw(list.draws, [Rect(0, 0, width, height)])
            compositor.read(Rect(0, 0, width, height), pixels.unsafe_ptr(), width)
            out.write_bytes(bytes_of(pixels))


def bytes_of(pixels: List[UInt32]) -> List[UInt8]:
    var bytes = List[UInt8](capacity=len(pixels) * 4)
    for pixel in pixels:
        for shift in range(0, 32, 8):
            bytes.append(UInt8((pixel >> UInt32(shift)) & 0xFF))
    return bytes^
