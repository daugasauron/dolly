"""store: what amy can bring, in a window: programs with their pictures first, then command-line tools, languages and libraries.
A press on one says what it is, how much it fetches and what it brings; Get fetches it, and the same button opens it then.

  store [GROUP]

It asks amy through /etc/shakira/bring, which writes how far it is to /tmp/shakira/doing/PACKAGE and why it failed to
/tmp/shakira/failed/PACKAGE. What a package is for, its group and how it is used are the guide's (demos/enya/Dollyfile-amy-guide);
one that is not in it is a part of others, found by its name alone."""

from std.os.path import exists
from std.sys import argv

from aretha import Rect
from whitney import DrawList

from kit import ACCENT, BAD, GROUND, LINE, QUIET, RAISED, SIDE, TEXT, Kit, Program, cut, folded, lines_of, picture, run, says, shell

comptime LISTED = "/tmp/shakira/amy"
comptime APPS = "/usr/share/cher/apps"
comptime NAMES = "/usr/share/amy-categories/categories"
comptime ICONS = "/usr/share/amy-categories/icons/"
comptime GUIDE = "/usr/share/amy/guide"
comptime SIZES = "/etc/shakira/sizes"
comptime IMAGE = "/etc/dolly/image.manifest"
comptime DOING = "/tmp/shakira/doing/"
comptime FAILED = "/tmp/shakira/failed/"
comptime HERE = 0  # The groups' numbers: what is installed,
comptime ALL = 1  # and all of them.


struct Package(Copyable, Movable):
    var package: String  # What amy calls it.
    var name: String
    var about: String
    var other: String  # Words that find it.
    var use: String  # A line that runs as it stands.
    var group: Int
    var megabytes: Float64
    var unpacked: Float64  # The same, unpacked, with all that it needs: what amy counts.
    var opens: Bool  # It has a window; else a shell shows its commands.
    var whole: Bool  # It takes the whole screen.
    var here: Bool
    var own: Bool  # The house's: it stays.
    var order: Int  # Its place in its group.
    var icon: Int  # An image of the window's, -1 none, -2 not looked for.

    def __init__(out self, package: String, about: String):
        self.package = package
        self.name = package
        self.about = about
        self.other = String()
        self.use = String()
        self.group = -1
        self.megabytes = 0
        self.unpacked = 0
        self.opens = False
        self.whole = False
        self.here = False
        self.own = False
        self.order = 0
        self.icon = -2


struct Store(Program, Movable):
    var packages: List[Package]
    var groups: List[String]
    var group: Int
    var typed: String
    var found: List[Int]
    var chosen: Int  # Of the found, -1 none: the list alone.
    var open: String  # The package whose page is seen; empty: the list.
    var sure: String  # Asked once whether it is to go.
    var said: String  # amy's list as it was last read.
    var asked: Bool
    var word: List[Tuple[String, String]]  # What is being done, and how far it is.
    var icon_side: Int

    def __init__(out self, group: String):
        self.packages = List[Package]()
        self.groups = [String("Installed"), String("All")]
        self.group = ALL
        self.typed = String()
        self.found = List[Int]()
        self.chosen = -1
        self.open = String()
        self.sure = String()
        self.said = String()
        self.asked = False
        self.word = List[Tuple[String, String]]()
        self.icon_side = 0
        for line in lines_of(GUIDE):
            var name = group_of(line)
            if name and name not in self.groups:
                self.groups.append(name)
        for n in range(len(self.groups)):
            if self.groups[n] == group:
                self.group = n

    def at(self, package: String) -> Int:
        for n in range(len(self.packages)):
            if self.packages[n].package == package:
                return n
        return -1

    def read(mut self):
        """amy's list, and what the other files know of each."""
        var lines = lines_of(LISTED)
        var text = String("\n").join(lines)
        if text == self.said:
            return
        self.said = text
        var images = List[Tuple[String, Int]]()
        for p in self.packages:
            images.append((p.package, p.icon))
        self.packages.clear()
        for line in lines:
            var parts = line.split(" ", 1)
            if len(parts) < 2:
                continue
            var rest = String(parts[1].strip())
            var here = rest.startswith("installed")
            var about = String(rest.removeprefix("installed").removeprefix("-").strip())
            var name = String(parts[0])
            # "git, with diff ..." says its name twice.
            for before in [name + " ", name + ", "]:
                if about.lower().startswith(before) and about.byte_length() > before.byte_length():
                    var rest_of = String(about[byte = before.byte_length() :])
                    about = rest_of^
                    break
            var shorter = String(about.removesuffix("; needs X.").removesuffix(".").removesuffix(", a static library"))
            about = shorter^
            var first = String()
            for c in about.codepoint_slices():
                first += String(c).upper() if not first and " " in about and "-" not in about.split(" ")[0] else String(c)
            var p = Package(name, first)
            p.here = here
            self.packages.append(p^)
        for one in images:
            var n = self.at(one[0])
            if n >= 0:
                self.packages[n].icon = one[1]
        for line in lines_of(IMAGE):
            var n = self.at(String(line.removeprefix("/etc/dolly/files/")))
            if n >= 0:
                self.packages[n].own = True
        var words = String(" ").join(lines_of(SIZES)).split()
        for n in range(0, len(words) - 1, 2):
            var i = self.at(String(words[n]))
            if i >= 0:
                self.packages[i].megabytes = number(String(words[n + 1]))
        for line in lines_of(APPS):
            var parts = line.split("|")
            if len(parts) != 5:
                continue
            var i = self.at(String(parts[0]))
            if i >= 0:
                self.packages[i].opens = True
                self.packages[i].whole = parts[3].startswith("page")
                var sides = parts[2].split("/")
                self.packages[i].megabytes = max(self.packages[i].megabytes, number(String(sides[0])))
                self.packages[i].unpacked = number(String(sides[len(sides) - 1]))
        for line in lines_of(NAMES):
            var parts = line.split(" | ")
            var i = self.at(String(parts[0].strip()))
            if i >= 0 and len(parts) > 1:
                self.packages[i].name = String(parts[1].strip())
        var order = 0
        for line in lines_of(GUIDE):
            var parts = line.split("|", 5)
            var i = self.at(String(parts[0]))
            if len(parts) != 6 or i < 0:
                continue
            order += 1
            ref p = self.packages[i]
            p.order = order
            p.about = String(parts[2])
            p.other = String(parts[3])
            p.megabytes = max(p.megabytes, number(String(parts[4])))
            p.use = String(parts[5])
            var name = group_of(line)
            for n in range(len(self.groups)):
                if self.groups[n] == name:
                    p.group = n
        self.find()

    def find(mut self):
        """What the group holds, or what is typed names: by the groups' order, the ones with a picture first."""
        self.found.clear()
        var typed = self.typed.lower()
        var ranks = List[Int]()
        for n in range(len(self.packages)):
            ref p = self.packages[n]
            var rank = 0
            if typed:
                var name = p.name.lower()
                if name.startswith(typed) or p.package.startswith(typed):
                    rank = 3000
                elif name.find(typed) >= 0 or p.package.find(typed) >= 0:
                    rank = 2000
                elif String(" ", p.about.lower(), " ", p.other).find(" " + typed) >= 0:
                    rank = 1000
                else:
                    continue
                rank -= 500 if p.group < 0 else 0
            elif self.group == HERE:
                if not p.here or p.own:
                    continue
            elif self.group == ALL:
                if p.group < 0:
                    continue
            elif p.group != self.group:
                continue
            rank = rank * 100 + (20_000 if p.opens else 0) - (p.group if p.group >= 0 else 100) * 100 - p.order
            var at = len(ranks)
            while at > 0 and ranks[at - 1] < rank:
                at -= 1
            ranks.insert(at, rank)
            self.found.insert(at, n)
        self.chosen = min(self.chosen, len(self.found) - 1)

    def count(self, group: Int) -> Int:
        var many = 0
        for p in self.packages:
            many += 1 if (p.group == group or (group == ALL and p.group >= 0) or (group == HERE and p.here and not p.own)) else 0
        return many

    def telling(self, package: String) -> String:
        """What is being done with it; empty: nothing."""
        for one in self.word:
            if one[0] == package:
                return one[1]
        return String()

    def look(mut self, mut kit: Kit) raises:
        if not self.asked:
            self.asked = True
            shell("mkdir -p /tmp/shakira; /etc/shakira/bring list")
        var before = String(self.said.byte_length(), len(self.word))
        self.read()
        var word = List[Tuple[String, String]]()
        for p in self.packages:
            if exists(DOING + p.package):
                word.append((p.package, progress(p, lines_of(DOING + p.package))))
        var same = len(word) == len(self.word)
        for n in range(len(word) if same else 0):
            same = same and word[n][1] == self.word[n][1]
        self.word = word^
        if not same or before != String(self.said.byte_length(), len(self.word)):
            kit.dirty = True

    # What it does.

    def wheel(mut self, mut kit: Kit, by: Int, x: Int, y: Int) -> Bool:
        return False

    def say(mut self, mut kit: Kit, word: String) raises:
        var parts = List[String]()
        for part in word.split(" ", 1):
            parts.append(String(part))
        var rest = parts[1] if len(parts) > 1 else String()
        if parts[0] != "remove":
            self.sure = String()
        if parts[0] == "group":
            self.group = Int(number(rest))
            self.typed = String()
            self.open = String()
            self.chosen = -1
            kit.scrolled = 0
            self.find()
        elif parts[0] == "page":
            self.open = rest
            for n in range(len(self.found)):
                if self.packages[self.found[n]].package == rest:
                    self.chosen = n
        elif parts[0] == "back":
            self.open = String()
        elif parts[0] == "clear":
            self.typed = String()
            self.find()
        elif parts[0] == "get":
            shell(String("rm -f ", FAILED, rest, "; /etc/shakira/bring install ", rest))
            self.word.append((rest, String("is asked for")))
        elif parts[0] == "open":
            var n = self.at(rest)
            var asked = String("bring " if n >= 0 and self.packages[n].opens else "shell ", rest)
            if not says(asked):
                shell("/etc/shakira/bring " + asked)
        elif parts[0] == "remove":
            if self.sure == rest:
                self.sure = String()
                shell("/etc/shakira/bring remove " + rest)
                self.word.append((rest, String("is being removed")))
            else:
                self.sure = rest

    def key(mut self, mut kit: Kit, key: String, control: Bool) raises:
        if key == "ArrowDown" or (control and (key == "n" or key == "j")) or key == "ArrowUp" or (control and (key == "p" or key == "k")):
            var by = 1 if key == "ArrowDown" or key == "n" or key == "j" else -1
            self.chosen = (self.chosen + by).clamp(0, max(len(self.found) - 1, 0))
            if self.open and len(self.found) > 0:
                self.open = self.packages[self.found[self.chosen]].package
            kit.show(self.chosen * self.row(kit), self.row(kit))
        elif key == "Tab" or key == "PageDown" or key == "PageUp":
            var by = 1 if key != "PageUp" else -1
            self.say(kit, String("group ", (self.group + by + len(self.groups)) % len(self.groups)))
        elif key == "Escape":
            if self.open:
                self.open = String()
            elif self.typed:
                self.say(kit, "clear")
        elif key == "Enter":
            if self.open:
                var n = self.at(self.open)
                if n >= 0 and not self.telling(self.open):
                    self.say(kit, String("open " if self.packages[n].here else "get ", self.open))
            elif len(self.found) > 0:
                self.chosen = max(self.chosen, 0)
                self.open = self.packages[self.found[self.chosen]].package
        elif control and key == "x" and self.open:
            var n = self.at(self.open)
            if n >= 0 and self.packages[n].here and not self.packages[n].own:
                self.say(kit, "remove " + self.open)
        elif key == "Backspace" or (control and key == "u"):
            var kept = String()
            var many = 0 if control else self.typed.count_codepoints() - 1
            for c in self.typed.codepoint_slices():
                if many > 0:
                    kept += String(c)
                many -= 1
            self.typed = kept
            self.open = String()
            kit.scrolled = 0
            self.find()
        elif not control and key.count_codepoints() == 1:
            self.typed += key
            self.open = String()
            self.chosen = 0
            kit.scrolled = 0
            self.find()

    # What it looks like.

    def row(self, kit: Kit) -> Int:
        return kit.css(70)

    def draw(mut self, mut kit: Kit) raises:
        var list = DrawList()
        var width = kit.window.width()
        var height = kit.window.height()
        list.rect(Rect(0, 0, width, height), GROUND)
        var pad = kit.css(14)
        var top = kit.css(58)
        var side = 0
        var narrow = kit.narrow()
        if not narrow:
            for n in range(len(self.groups)):
                side = max(side, kit.wide(String(self.groups[n], self.count(n))) + 3 * pad + kit.css(4))
            side = min(side, width * 2 // 5)
            list.rect(Rect(0, top, side, height - top), SIDE)
            var y = top + kit.css(10)
            var high = min((height - y - kit.css(10)) // len(self.groups), kit.css(40))
            for n in range(len(self.groups)):
                var lit = n == self.group and not self.typed
                if lit:
                    list.rect(Rect(0, y, side, high), RAISED)
                    list.rect(Rect(0, y, kit.css(3), high), ACCENT)
                var over = kit.pointed == String("group ", n)
                var at = y + (high - kit.line) // 2
                var many = String(self.count(n))
                var room = side - 3 * pad - kit.css(4) - kit.wide(many)
                _ = kit.write(list, self.groups[n], pad + kit.css(4), at, ACCENT if lit else (TEXT if over else QUIET), room)
                _ = kit.write(list, many, side - pad - kit.wide(many), at, QUIET)
                kit.spot(Rect(0, y, side, high), String("group ", n))
                y += high
        else:
            top += self.chips(kit, list, top)
        var wide = width - side
        if self.open and self.at(self.open) >= 0:
            self.page(kit, list, self.at(self.open), Rect(side, top, wide, height - top))
        else:
            self.rows(kit, list, Rect(side, top, wide, height - top))
        self.top(kit, list, width)
        kit.present(list)

    def top(mut self, mut kit: Kit, mut list: DrawList, width: Int) raises:
        """The line to type in, over all."""
        var pad = kit.css(14)
        var high = kit.css(58)
        list.rect(Rect(0, 0, width, high), SIDE)
        list.rect(Rect(0, high - kit.css(1), width, kit.css(1)), LINE)
        var box = Rect(pad, kit.css(10), width - 2 * pad, kit.css(38))
        list.rect(box, GROUND)
        list.rect(Rect(box.x, box.y + box.height - kit.css(2), box.width, kit.css(2)), ACCENT)
        var y = box.y + (box.height - kit.line) // 2
        var x = box.x + kit.css(12)
        if self.typed:
            x = kit.write(list, self.typed, x, y, TEXT)
            list.rect(Rect(x + kit.css(1), box.y + kit.css(9), kit.css(8), box.height - kit.css(19)), ACCENT)
            var many = String(len(self.found), " found")
            var end = box.x + box.width - kit.css(12) - kit.wide("clear")
            _ = kit.write(list, "clear", end, y, ACCENT)
            kit.spot(Rect(end - kit.css(12), box.y, box.x + box.width - end + kit.css(12), box.height), "clear")
            _ = kit.write(list, many, end - kit.css(18) - kit.wide(many), y, QUIET)
        else:
            list.rect(Rect(x, box.y + kit.css(9), kit.css(8), box.height - kit.css(19)), ACCENT)
            _ = kit.write(list, "find a program, a tool, a library", x + kit.css(18), y, QUIET, box.width - kit.css(40))

    def chips(mut self, mut kit: Kit, mut list: DrawList, top: Int) raises -> Int:
        """The groups on a phone, in as many lines as they take."""
        var x = kit.css(14)
        var y = top + kit.css(10)
        var high = kit.css(36)
        for n in range(len(self.groups)):
            var wide = kit.button_wide(self.groups[n])
            if x + wide > kit.window.width() - kit.css(14):
                x = kit.css(14)
                y += high + kit.css(6)
            _ = kit.button(list, self.groups[n], x, y, high, String("group ", n), n == self.group and not self.typed)
            x += wide + kit.css(6)
        return y + high + kit.css(8) - top

    def icon(mut self, mut kit: Kit, mut list: DrawList, n: Int, x: Int, y: Int) raises:
        """The program's picture, or the first letter of its name on a square."""
        var side = kit.css(40)
        if side != self.icon_side:
            for ref p in self.packages:
                if p.icon >= 0:
                    kit.window.compositor.release_image(p.icon)
                p.icon = -2
            self.icon_side = side
        if self.packages[n].icon == -2:
            self.packages[n].icon = -1
            for end in [".png", ".svg"]:
                var path = String(ICONS, self.packages[n].package, end)
                if exists(path):
                    self.packages[n].icon = picture(kit, path, side, side, GROUND)
                    break
        if self.packages[n].icon >= 0:
            list.image(Rect(x, y, side, side), self.packages[n].icon)
            return
        list.rect(Rect(x, y, side, side), RAISED)
        var letter = String()
        for c in self.packages[n].name.codepoint_slices():
            letter = String(c)
            break
        _ = kit.head(list, letter, x + (side - kit.head_cell) // 2, y + (side - kit.heads.font.line_height()) // 2, QUIET)

    def does(self, n: Int) -> Tuple[String, String]:
        """The button of a package: what it says and the word for it; none while something is done with it."""
        ref p = self.packages[n]
        if self.telling(p.package):
            return (String(), String())
        if p.here:
            return (String("Open") if p.opens else String("Use"), "open " + p.package)
        return (String("Get"), "get " + p.package)

    def rows(mut self, mut kit: Kit, mut list: DrawList, area: Rect) raises:
        var row = self.row(kit)
        var pad = kit.css(14)
        kit.scrolls(area, len(self.found) * row + kit.css(8))
        list.clip(area)
        if len(self.found) == 0:
            var why = String("amy is reading its list")
            if len(self.packages) > 0:
                why = String("Nothing is called that.") if self.typed else String("Nothing yet: what you get is listed here, and can be removed here.")
            _ = kit.write(list, why, area.x + pad, area.y + pad, QUIET, area.width - 2 * pad)
        for n in range(max(kit.scrolled // row, 0), len(self.found)):
            var y = area.y + n * row - kit.scrolled
            if y >= area.y + area.height:
                break
            var i = self.found[n]
            var package = self.packages[i].package
            var says = "page " + package
            if n == self.chosen or (kit.pointed == says and not kit.fingers):
                list.rect(Rect(area.x, y, area.width, row), SIDE)
            if n == self.chosen:
                list.rect(Rect(area.x, y, kit.css(3), row), ACCENT)
            list.rect(Rect(area.x + pad, y + row - kit.css(1), area.width - 2 * pad, kit.css(1)), SIDE)
            var seen_top = max(y, area.y)
            kit.spot(Rect(area.x, seen_top, area.width, min(y + row, area.y + area.height) - seen_top), says)
            self.icon(kit, list, i, area.x + pad, y + kit.css(15))
            var left = area.x + pad + kit.css(54)
            var button = self.does(i)
            var button_wide = max(kit.button_wide("Open"), kit.button_wide(button[0]))
            var right = area.x + area.width - pad - button_wide
            var size = megabytes(self.packages[i])
            var size_wide = 0
            if not kit.narrow() and not self.packages[i].here:
                size_wide = kit.wide(size) + kit.css(14)
                _ = kit.write(list, size, right - size_wide, y + (row - kit.line) // 2, QUIET)
            var room = right - size_wide - kit.css(10) - left
            _ = kit.write(list, self.packages[i].name, left, y + kit.css(9), TEXT, room)
            var telling = self.telling(package)
            var about = self.packages[i].about if not (kit.narrow() and not self.packages[i].here) else String(size, "  ", self.packages[i].about)
            if exists(FAILED + package):
                telling = String("did not come; press for why")
            _ = kit.write(list, telling if telling else about, left, y + kit.css(36), ACCENT if telling else QUIET, room)
            if button[1]:
                var high = kit.css(TOUCH_ROW if kit.narrow() else 30)
                var button_y = y + (row - high) // 2
                if button_y >= area.y:
                    _ = kit.button(list, button[0], right + button_wide - kit.button_wide(button[0]), button_y, high, button[1], self.packages[i].here)
            else:
                self.meter(kit, list, telling, right, y + row // 2, button_wide)
        list.unclip()
        kit.bar(list)

    def meter(self, kit: Kit, mut list: DrawList, telling: String, x: Int, y: Int, wide: Int):
        """How much of a fetch has come, by amy's own bytes."""
        list.rect(Rect(x, y, wide, kit.css(4)), RAISED)
        list.rect(Rect(x, y, Int(Float64(wide) * part_of(telling)), kit.css(4)), ACCENT)

    def page(mut self, mut kit: Kit, mut list: DrawList, n: Int, area: Rect) raises:
        """One package: what it is, what it takes, and what can be done with it."""
        var package = self.packages[n].package
        var pad = kit.css(22)
        var x = area.x + pad
        var wide = area.width - 2 * pad
        var y = area.y + kit.css(14)
        kit.scrolls(area, 0)
        var high = kit.touched()
        _ = kit.button(list, "‹ list", x, y, high, "back")
        y += high + kit.css(20)
        self.icon(kit, list, n, x, y)
        _ = kit.head(list, self.packages[n].name, x + kit.css(56), y + kit.css(3), TEXT, wide - kit.css(56))
        y += kit.css(58)
        for line in folded(self.packages[n].about, wide // max(kit.cell, 1), 4):
            _ = kit.write(list, line, x, y, TEXT)
            y += kit.line
        y += kit.css(12)
        var facts = List[Tuple[String, String]]()
        facts.append((String("called"), package))
        if self.packages[n].megabytes > 0:
            facts.append((String("fetches"), megabytes(self.packages[n]) + (" (is here)" if self.packages[n].here else "")))
        if self.packages[n].opens:
            facts.append((String("opens"), String("over the whole screen; quit it, and the room is back") if self.packages[n].whole else String("in a window of its own")))
        elif self.packages[n].group >= 0:
            facts.append((String("used"), String("in a shell, which Use opens")))
        if self.packages[n].own:
            facts.append((String("stays"), String("it is a part of the house")))
        for fact in facts:
            _ = kit.write(list, fact[0], x, y, QUIET)
            for line in folded(fact[1], (wide - 9 * kit.cell) // max(kit.cell, 1), 2):
                _ = kit.write(list, line, x + 9 * kit.cell, y, TEXT)
                y += kit.line
        y += kit.css(18)
        var telling = self.telling(package)
        if telling:
            _ = kit.write(list, telling, x, y, ACCENT, wide)
            self.meter(kit, list, telling, x, y + kit.line + kit.css(8), min(wide, kit.css(420)))
            y += kit.line + kit.css(30)
        else:
            var button = self.does(n)
            var after = x + kit.button(list, button[0], x, y, high, button[1], True) + kit.css(8)
            if self.packages[n].here and not self.packages[n].own:
                _ = kit.button(list, "Remove it: sure?" if self.sure == package else "Remove", after, y, high, "remove " + package)
            y += high + kit.css(16)
        var why = lines_of(FAILED + package)
        if len(why) > 0 and not telling:
            for line in folded("It did not come: " + why[len(why) - 1], wide // max(kit.cell, 1), 5):
                _ = kit.write(list, line, x, y, BAD)
                y += kit.line
        if self.packages[n].use:
            var use = String(self.packages[n].use)
            _ = kit.write(list, "for example" if use.startswith("$") else "in C, with", x, y, QUIET)
            y += kit.line
            for line in folded(use, wide // max(kit.cell, 1), 4):
                _ = kit.write(list, line, x, y, ACCENT)
                y += kit.line
            y += kit.css(10)
        # The commands it brought.
        if self.packages[n].here:
            var tools = String()
            for line in lines_of("/etc/dolly/files/" + package):
                var at = line.find("/usr/bin/")
                if at >= 0:
                    tools += String("  " if tools else "", line[byte = at + 9 :])
            if tools:
                _ = kit.write(list, "commands", x, y, QUIET)
                y += kit.line
                for line in folded(tools, wide // max(kit.cell, 1), 6):
                    _ = kit.write(list, line, x, y, ACCENT)
                    y += kit.line


comptime TOUCH_ROW = 44


def group_of(line: String) -> String:
    """The guide's group as a list's name: `tool: Pack and check files` without its kind."""
    var parts = line.split("|", 5)
    if len(parts) != 6 or line.startswith("#"):
        return String()
    return String("Programs") if parts[1] == "app" else String(parts[1][byte = parts[1].find(": ") + 2 :])


def megabytes(p: Package) -> String:
    if p.megabytes <= 0:
        return String()
    if p.megabytes < 1:
        return "under 1 MB"
    return String(Int(p.megabytes + 0.5), " MB")


def number(text: String) -> Float64:
    try:
        return atof(text)
    except:
        return 0


def progress(p: Package, lines: List[String]) -> String:
    """What amy says, `amy: fetching NAME 3.1/9.0 MB` a package after the other, as the sum that the bar says too (told_by_amy of
    front.mojo): `9 of 13 MB`, of what is fetched."""
    var last = String("is asked for")
    var before: Float64 = 0
    var got: Float64 = 0
    var of: Float64 = 0
    var one = String()
    for raw in lines:
        for piece in raw.split("\r"):
            var line = String(piece.strip())
            if not line:
                continue
            last = line
            if line.startswith("amy: fetching ") and line.endswith(" MB"):
                var words = line.split(" ")
                var sides = words[len(words) - 2].split("/")
                if len(sides) == 2:
                    before += of if String(words[2]) != one else 0
                    one = String(words[2])
                    got = number(String(sides[0]))
                    of = number(String(sides[1]))
    var unpacked = max(before + of, p.unpacked)
    var total = p.megabytes if p.megabytes > 0 else unpacked
    if last.startswith("amy: ") and before + got > 0:
        return String(Int((before + got) / unpacked * total + 0.5), " of ", Int(total + 0.5), " MB")
    if last.startswith("amy: "):
        return String("being fetched: ", megabytes(p)) if p.megabytes > 0 else String("being fetched")
    return last


def part_of(telling: String) -> Float64:
    var words = telling.split(" ")
    return min(number(String(words[0])) / max(number(String(words[2])), 1), 1) if len(words) == 4 and words[1] == "of" else 0


def main() raises:
    var group = String(argv()[1]) if len(argv()) > 1 else String()
    var kit = Kit("amy: programs, tools, libraries", 860, 600)
    kit.window.command("fill 1")  # As large as it is shown: letters are drawn pixel for pixel.
    var store = Store(group)
    store.look(kit)
    run(store, kit)
