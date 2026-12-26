"""What lies on the screen itself, before the rooms: the bar at the lower edge, a line of hints, a menu or the leader's keys, and
the finder of programs (finder.mojo). Each is a board of pixels drawn by the processor when what it says changes, and a list of
spots: a press on one says a word (`act` in shakira.mojo), the same that a key says."""

from std.ffi import external_call
from std.os import listdir, remove

from board import CLEAR, DARK, GREY, GROUND, INK, LETTERS, LINE, RAISED, YELLOW, Board, Spot, short, strokes_of, text_width
from hall import MODEL, PLUG, CARRY, ROOMS, STILLS, Hall
from finder import Finder
from stage import Stage

comptime DOING = "/tmp/shakira/doing"
comptime SAID = "/tmp/shakira/said."  # What the line says of a package, for a window that waits for it.
comptime BAR = 0
comptime HINT = 1
comptime MENU = 2
comptime FINDER = 3
comptime TELLS = 5000  # ms that the word at the pointer stands there, once it has rested so long:
comptime RESTS = 500

@fieldwise_init
struct Item(Copyable, Movable):
    """A menu's line: what it says, the word it stands for, and the leader's key for the same."""

    var text: String
    var says: String
    var key: String


struct Front(Movable):
    var icons: List[Tuple[String, List[Float32]]]
    var spots: List[List[Spot]]  # Each layer's, told from its corner,
    var corners: List[Tuple[Int, Int, Int, Int]]  # which is here, with its size; no width: it isn't shown.
    var drawn: List[String]  # What each was drawn for.
    var hover: Tuple[Int, Int]  # The layer and the spot under the mouse, -1 none.
    var menu: List[Item]
    var menu_x: Int
    var menu_y: Int
    var chosen: Int  # The menu's line the arrows are at, -1 none.
    var finder: Finder
    var since: Int  # ms, when a room was first gone into: the hints are for somebody new.
    var doing: List[String]  # What is being fetched, and how far it is (`look`).
    var looked: Int
    var over_window: Int  # What the pointer is over, 1 a window, 0 the room, -1 anything else, and since when, ms.
    var over_since: Int
    var told_at: List[Int]  # When it was first said of the room, and of a window, what the wheel does there; 0 not yet.
    var told_where: Tuple[Int, Int]

    def __init__(out self):
        self.icons = List[Tuple[String, List[Float32]]]()
        self.spots = List[List[Spot]]()
        self.corners = List[Tuple[Int, Int, Int, Int]]()
        self.drawn = List[String]()
        for _ in range(4):
            self.spots.append(List[Spot]())
            self.corners.append((0, 0, 0, 0))
            self.drawn.append(String())
        self.hover = (-1, -1)
        self.menu = List[Item]()
        self.menu_x = 0
        self.menu_y = 0
        self.chosen = -1
        self.finder = Finder()
        self.since = 0
        self.doing = List[String]()
        self.looked = 0
        self.over_window = -1
        self.over_since = 0
        self.told_at = [0, 0]
        self.told_where = (0, 0)
        var own: List[String] = [
            "programs 3 3 9 3 9 9 3 9 3 3 / 15 3 21 3 21 9 15 9 15 3 / 3 15 9 15 9 21 3 21 3 15 / 15 15 21 15 21 21 15 21 15 15",
            "house 2 12 12 3 22 12 / 5 10 5 21 19 21 19 10 / 10 21 10 15 14 15 14 21",
            "night 20 14 17.5 18.5 13 20.5 8 20 4.5 16.5 3.5 11.5 5.5 7 10 4 9 8 10 12 13.5 14.5 17 15 20 14",
            "evening 12 7 15.5 8.5 17 12 15.5 15.5 12 17 8.5 15.5 7 12 8.5 8.5 12 7 / 12 1 12 3 / 12 21 12 23 / 1 12 3 12 / 21 12 23 12 / 4 4 5.5 5.5 / 18.5 18.5 20 20 / 4 20 5.5 18.5 / 18.5 5.5 20 4",
            "more 4 7 20 7 / 4 12 20 12 / 4 17 20 17",
            "next 5 5 13 12 5 19 / 12 5 20 12 12 19",
        ]
        for line in own:
            self.icon_line(line)

    def icon_line(mut self, line: String):
        var words = List[String]()
        for word in line.split():
            words.append(String(word))
        if len(words) > 1:
            var name = words.pop(0)
            self.icons.append((name, strokes_of(words)))

    def read_icons(mut self, path: String):
        try:
            with open(path, "r") as f:
                for line in f.read().splitlines():
                    self.icon_line(String(line))
        except:
            pass

    def icon(self, name: String) -> List[Float32]:
        for one in self.icons:
            if one[0] == name:
                return one[1].copy()
        return List[Float32]()

    def letters(self, stage: Stage, hall: Hall) -> Float32:
        return Float32(hall.css(15)) if hall.fingers else max(Float32(stage.height) * LETTERS, Float32(hall.css(14)))

    def high(self, stage: Stage, hall: Hall) -> Int:
        """The bar's height."""
        return hall.css(48) if hall.fingers else max(stage.height // 19, hall.css(36))

    def at(self, x: Float32, y: Float32) -> Tuple[Int, Int]:
        """The layer there, -1 none, and its spot, -1 none."""
        for layer in reversed(range(4)):
            var c = self.corners[layer]
            var dx = Int(x) - c[0]
            var dy = Int(y) - c[1]
            if layer == HINT or dx < 0 or dy < 0 or dx >= c[2] or dy >= c[3]:
                continue
            for n in range(len(self.spots[layer])):
                ref s = self.spots[layer][n]
                if s.x <= dx < s.x + s.width and s.y <= dy < s.y + s.height:
                    return (layer, n)
            return (layer, -1)
        return (-1, -1)

    def says(self, there: Tuple[Int, Int]) -> String:
        """The word of the spot there (`at`)."""
        return self.spots[there[0]][there[1]].says

    def open_menu(mut self, var items: List[Item], x: Int, y: Int):
        self.menu = items^
        self.menu_x = x
        self.menu_y = y
        self.chosen = -1

    def look(mut self, now: Int, hall: Hall) -> Bool:
        """What /etc/shakira/bring does: a file each, whose last line is what it says now. Whether it was looked for."""
        if now - self.looked < 300:
            return False
        self.looked = now
        self.doing.clear()
        try:
            for name in listdir(DOING):
                var here = False
                for w in hall.windows:
                    here = here or (w.opened and w.wish.command.endswith(" bring " + name))
                if here:
                    remove(String(DOING, "/", name))
                    continue
                with open(String(DOING, "/", name), "r") as f:
                    self.doing.append(told_by_amy(self.finder.called(String("bring ", name)), String(name), self.finder.megabytes(String(name)), f.read()))
                with open(String(SAID, name), "w") as f:
                    f.write(self.doing[len(self.doing) - 1])
        except:
            pass
        return True

    def menu_key(mut self, key: String) -> String:
        """The menu by the keys: the word of the line chosen, or one to close it."""
        if key == "ArrowDown" or key == "ArrowUp" or key == "j" or key == "k":
            var by = 1 if key == "ArrowDown" or key == "j" else -1
            self.chosen = (self.chosen + by) % len(self.menu) if self.chosen >= 0 else (0 if by > 0 else len(self.menu) - 1)
            return String()
        if key == "Enter" and self.chosen >= 0:
            return self.menu[self.chosen].says
        for item in self.menu:
            if item.key and item.key == key:
                return item.says
        return "shut"

    def shut(mut self):
        self.menu.clear()
        self.finder.open = False

    def shown(mut self, mut stage: Stage, layer: Int, var board: Board, x: Int, y: Int) raises:
        self.corners[layer] = (x, y, board.width, board.height)
        stage.lay(layer, board, x, y)

    def hide(mut self, mut stage: Stage, layer: Int) -> Bool:
        if self.corners[layer][2] == 0:
            return False
        self.corners[layer] = (0, 0, 0, 0)
        self.spots[layer].clear()
        self.drawn[layer] = String()
        stage.layers[layer].height = 0
        return True

    def update(mut self, mut stage: Stage, mut hall: Hall, begun: Bool) raises -> Bool:
        """The boards whose words have changed drawn again; whether any was."""
        var any = False
        if self.finder.open:
            if self.finder.update(stage, hall, self.icons, FINDER, self.hover[1] if self.hover[0] == FINDER else -1):
                self.corners[FINDER] = self.finder.corner
                self.spots[FINDER] = self.finder.spots.copy()
                any = True
        else:
            self.finder.drawn = String()
            any = self.hide(stage, FINDER)
        if self.menu:
            any = self.draw_menu(stage, hall) or any
        elif begun:
            any = self.draw_keys(stage, hall) or any
        else:
            any = self.hide(stage, MENU) or any
        any = self.draw_hint(stage, hall) or any
        return self.draw_bar(stage, hall) or any

    def draw_bar(mut self, mut stage: Stage, mut hall: Hall) raises -> Bool:
        var high = self.high(stage, hall)
        hall.bar_high = high
        var over = self.hover[1] if self.hover[0] == BAR else -1
        var clock = time_of_day()
        var key = String(stage.width, " ", high, " ", over, " ", clock, " ", hall.room, " ", hall.out, hall.doll.held, " ", hall.to_day > 0.5, " ", hall.fingers, " ", hall.focused(), " ", self.finder.open)
        var carried = False
        for hand in hall.hands:
            carried = carried or hand.does == CARRY
        key += " " + String(carried)
        for w in hall.windows:
            key += String("|", w.id, w.room, w.title, w.shelved, w.opened)
        for name in hall.names:
            key += "|" + name
        if key == self.drawn[BAR]:
            return False
        self.drawn[BAR] = key
        var board = Board(stage.width, high, GROUND)
        var size = self.letters(stage, hall)
        var side = Int(size * 1.35)
        var pad = high // 3
        var line = max(hall.css(1), 1)
        board.fill(0, 0, stage.width, line, LINE)
        var spots = List[Spot]()
        var x = 0

        def button(mut board: Board, mut spots: List[Spot], x: Int, icon: List[Float32], text: String, says: String, lit: Bool, wide: Int, ink: UInt32) {imm} -> Int:
            var own = (side if icon else 0) + (text_width(size, text) if text else 0) + (pad // 2 if icon and text else 0)
            var w = wide if wide > 0 else own + 2 * pad
            var hovered = len(spots) == over
            if hovered or lit:
                board.fill(x, line, w, high - line, RAISED)
            if lit:
                board.fill(x, high - 3 * line, w, 3 * line, YELLOW)
            var at = x + (w - own) // 2
            if icon:
                board.icon(icon, at, (high - side) // 2, side, YELLOW if ink == INK else ink)
                at += side + pad // 2
            if text:
                _ = board.text(at, (high - Int(size * 1.25)) // 2, size, text, ink)
            spots.append(Spot(x, 0, w, high, says))
            return x + w

        var phone = hall.tall() and hall.fingers
        var each = stage.width // 10 if phone else 0
        x = button(board, spots, x, self.icon("programs"), String() if phone else String("Programs"), "programs", self.finder.open, each, INK)
        x = button(board, spots, x, self.icon("house"), String() if phone else String("House"), "house", hall.out or hall.doll.held, each, INK)
        for room in range(ROOMS):
            var text = String(room + 1) if phone else String(room + 1, " ", hall.names[room])
            x = button(board, spots, x, List[Float32](), text, String("room ", room + 1), not hall.out and hall.room == room, each, INK)
        if phone:
            x = button(board, spots, x, self.icon("next"), String(), "next", False, each, INK)
            x = button(board, spots, x, self.icon("more"), String(), "menu", len(self.menu) > 0, stage.width - x, INK)
            self.spots[BAR] = spots^
            self.shown(stage, BAR, board^, 0, stage.height - high)
            return True
        var right = 0
        var ends: List[Tuple[String, String]] = [(clock, String("menu")), (String("more"), String("menu")), (String("evening") if hall.to_day < 0.5 else String("night"), String("day"))]
        for n in range(3):
            right += (text_width(size, clock) if n == 0 else side) + 2 * pad
        board.fill(x + pad, high // 4, line, high // 2, LINE)
        x += 2 * pad
        var many = 0
        for w in hall.windows:
            many += 1 if w.id < STILLS and w.room == hall.room and w.opened and not hall.out and not w.framed and w.tall == 0 else 0
        var wide = min((stage.width - right - x) // max(many, 1), stage.width // 8)
        var named = wide - 2 * pad >= text_width(size, "mmmm")
        if not named and many > 1:  # No room for their names: a phone on its side.
            _ = button(board, spots, x, self.icon("next"), String(), "next", False, 0, INK)
        for w in hall.windows:
            if not named or w.id >= STILLS or w.room != hall.room or not w.opened or hall.out or w.framed or w.tall > 0:
                continue
            var name = short(size, w.title, wide - 2 * pad)
            x = button(board, spots, x, List[Float32](), name, String("window ", w.id), w.id == hall.focused(), wide, INK if not w.shelved else GREY)
        x = stage.width - right
        for n in reversed(range(3)):
            x = button(board, spots, x, List[Float32]() if n == 0 else self.icon(ends[n][0]), clock if n == 0 else String(), ends[n][1], False, 0, INK)
        self.spots[BAR] = spots^
        self.shown(stage, BAR, board^, 0, stage.height - high)
        return True

    def hints(mut self, hall: Hall) -> List[String]:
        """What is said over the bar: first what is, then what one may do."""
        var waits = String("what you type waits for it")
        if len(self.doing) > 0:
            var said = self.doing.copy()
            if hall.catches:
                said.append(waits)
            return said^
        if self.finder.open:
            return []
        if hall.missed:
            return [hall.missed]
        if hall.awaited:
            return [hall.awaited + " is starting", waits] if hall.catches else [hall.awaited + " is starting"]
        if hall.capture != 0:
            return ["it has the pointer", "Escape gives it back", "`  all keys"]
        if len(hall.windows) == 0:
            return ["the programs start"]
        for hand in hall.hands:
            if hand.does == CARRY:
                return ["let go", "on a room in the bar: it goes there", "at the upper edge: as large as the screen"]
            if hand.does == PLUG:
                return ["let go beside the windows: what comes out goes into a new one", "in a window with a ring: into that one"]
        if hall.cables.hovered[0] != 0:
            return ["pull: what comes out here goes into another program"] if hall.cables.hovered[1] else ["what comes in here; pull it out"]
        if hall.doll.held:
            for hand in hall.hands:
                if hand.does == MODEL and hand.id != 0:
                    return ["let go in a room", "beside the house: it comes out to you"]
            if hall.fingers:
                return ["the house you sit in", "press a room: into it", "drag a window: room to room, or out to you"]
            return ["the house you sit in", "click a room: into it", "drag a window: from room to room, or out to you", "scroll: out of the house"]
        if hall.out and hall.past.whole:
            return ["the house, " + ago(hall), "drag left or right: through its past", "a press: now again"]
        if hall.out:
            if hall.fingers and hall.above > 0:
                return ["press a room to go in", "hold a window: carry it"]
            return ["click a room to go in" if not hall.fingers else "press a room to go in", "or scroll: nearer" if not hall.fingers else "drag a window into another room"]
        if hall.past.open != 0:
            if hall.past.count() == 0:
                return ["this window has shown nothing else yet", "a press closes this"]
            return ["this window, " + ago(hall), "drag left or right: through its past", "a press closes it"]
        # How one moves comes first, each until it has been done, and only then the cable.
        var moves = List[String]()
        if not hall.did_scroll:
            moves.append("scroll over a window: what is in it" if not hall.fingers else "one finger in a window: what is in it")
        if not hall.did_wheel:
            moves.append("scroll beside a window: nearer, farther" if not hall.fingers else "two fingers: nearer, farther")
        if not hall.did_look:
            moves.append("drag beside a window: look round" if not hall.fingers else "one finger beside it: look round")
        if len(moves) > 0:
            return moves^
        if self.since == 0:
            self.since = hall.now
        if hall.now - self.since > 150_000:
            return []
        if not hall.cables.did_plug:
            for rope in hall.cables.ropes:
                if hall.cables.loose(rope):
                    return ["pull the cable out of a window, and let go beside it" if not hall.fingers else "pull at the cable, let go below"]
        return [] if hall.fingers else ["`  all keys"]

    def word(mut self, hall: Hall) -> String:
        """What the wheel does where the pointer rests, or two fingers there: once over a window and once beside them, at the pointer itself."""
        var over = -1
        if not hall.out and hall.gone_out == 0 and hall.trip == 0 and not hall.doll.held and hall.past.open == 0 and len(self.menu) == 0 and not self.finder.open:
            if len(hall.hands) == 0 and self.hover[0] < 0 and not hall.awaited and not hall.missed and hall.capture == 0 and hall.pointer_y > 0:
                over = 1 if hall.over[0] != 0 and not hall.wheel_goes() else 0
        if over != self.over_window:
            self.over_window = over
            self.over_since = hall.now
        if over < 0:
            return String()
        if self.told_at[over] == 0 and hall.now - self.over_since > RESTS and not (hall.did_scroll if over == 1 else hall.did_wheel):
            self.told_at[over] = hall.now
            self.told_where = (Int(hall.pointer_x), Int(hall.pointer_y))
        if self.told_at[over] == 0 or hall.now - self.told_at[over] > TELLS:
            return String()
        if hall.fingers:
            return "one finger: this window's own. Two: nearer, farther" if over == 1 else "drag: look round. Two fingers: nearer, farther"
        return "scroll: moves what is in this window" if over == 1 else "scroll here, beside the windows: nearer, farther"

    def draw_hint(mut self, mut stage: Stage, hall: Hall) raises -> Bool:
        var word = self.word(hall)
        var lines = [word] if word else self.hints(hall)
        if len(lines) == 0:
            return self.hide(stage, HINT)
        var key = String(stage.width, " ", stage.height, " ", hall.fingers, " ", hall.bar_high)
        for line in lines:
            key += "|" + line
        if key == self.drawn[HINT]:
            return False
        self.drawn[HINT] = key
        var size = self.letters(stage, hall)
        var gap = Int(size * 1.6)
        var pad = Int(size * 0.8)
        var most = stage.width - 2 * pad
        var places = List[Tuple[Int, Int]]()  # Each one's row, and how far in; a row's length.
        var rows = List[Int]()
        for line in lines:
            var own = text_width(size, line)
            if len(rows) == 0 or rows[len(rows) - 1] + gap + own > most:
                rows.append(-gap)
            places.append((len(rows) - 1, rows[len(rows) - 1] + gap))
            rows[len(rows) - 1] += gap + own
        var wide = 0
        for row in rows:
            wide = max(wide, row)
        var high = Int(size * 1.5)
        var board = Board(min(wide + 2 * pad, stage.width), high * len(rows), GROUND if len(self.doing) > 0 else CLEAR)
        for n in range(len(lines)):
            var row = places[n][0]
            if len(self.doing) > 0:  # How much of it is here, under its words.
                var line = max(high // 8, 2)
                var x = pad + (wide - rows[row]) // 2 + places[n][1]
                var own = text_width(size, lines[n])
                board.fill(x, (row + 1) * high - line, own, line, LINE)
                board.fill(x, (row + 1) * high - line, Int(Float32(own) * part_of(lines[n])), line, YELLOW)
            _ = board.text(pad + (wide - rows[row]) // 2 + places[n][1], row * high + high // 8, size, lines[n], YELLOW if n == 0 else INK)
        var w = board.width
        var h = board.height
        var x = (stage.width - w) // 2
        var y = stage.height - hall.bar_high - h - hall.css(8)
        if word:
            x = (self.told_where[0] + hall.css(16)).clamp(0, stage.width - w)
            var under = self.told_where[1] + hall.css(22)
            y = under if under < y and not hall.fingers else max(self.told_where[1] - h - hall.css(48), 0)
        self.shown(stage, HINT, board^, x, y)
        return True

    def draw_menu(mut self, mut stage: Stage, hall: Hall) raises -> Bool:
        var over = self.hover[1] if self.hover[0] == MENU else self.chosen
        var key = String("menu ", stage.width, " ", stage.height, " ", self.menu_x, " ", self.menu_y, " ", over)
        for item in self.menu:
            key += "|" + item.text
        if key == self.drawn[MENU]:
            return False
        self.drawn[MENU] = key
        var size = self.letters(stage, hall)
        var row = hall.css(46) if hall.fingers else Int(size * 1.75)
        var pad = Int(size * 0.8)
        var wide = 0
        for item in self.menu:
            wide = max(wide, text_width(size, item.text) + (text_width(size, item.key) + 2 * pad if item.key and not hall.fingers else 0))
        var line = max(hall.css(1), 1)
        var board = Board(min(wide + 2 * pad, stage.width), row * len(self.menu) + 2 * line, GROUND)
        var spots = List[Spot]()
        for n in range(len(self.menu)):
            ref item = self.menu[n]
            var y = line + n * row
            if not item.says:
                _ = board.text(pad, y + (row - Int(size * 1.25)) // 2, size, item.text, GREY)
                spots.append(Spot(0, y, board.width, row, String()))
                continue
            if n == over:
                board.fill(0, y, board.width, row, YELLOW)
            _ = board.text(pad, y + (row - Int(size * 1.25)) // 2, size, item.text, DARK if n == over else INK)
            if item.key and not hall.fingers:
                _ = board.text(board.width - pad - text_width(size, item.key), y + (row - Int(size * 1.25)) // 2, size, item.key, DARK if n == over else YELLOW)
            spots.append(Spot(0, y, board.width, row, item.says))
        board.frame(0, 0, board.width, board.height, YELLOW, line)
        self.spots[MENU] = spots^
        var x = self.menu_x.clamp(0, max(stage.width - board.width, 0))
        var y = self.menu_y.clamp(0, max(stage.height - hall.bar_high - board.height, 0))
        self.shown(stage, MENU, board^, x, y)
        return True

    def draw_keys(mut self, mut stage: Stage, hall: Hall) raises -> Bool:
        """The leader's keys, over the bar as long as it waits for one."""
        var key = String("keys ", stage.width, " ", stage.height, " ", hall.out)
        if key == self.drawn[MENU]:
            return False
        self.drawn[MENU] = key
        var all = leader_keys()
        var size = self.letters(stage, hall)
        var row = Int(size * 1.5)
        var pad = Int(size * 0.8)
        var columns = 4 if stage.width > stage.height else 1
        var rows = (len(all) + columns - 1) // columns
        var wide = (stage.width - 2 * pad) // columns
        var board = Board(stage.width, rows * row + 2 * pad, GROUND)
        board.fill(0, 0, board.width, max(hall.css(2), 1), YELLOW)
        for n in range(len(all)):
            var x = pad + n // rows * wide
            var y = pad + n % rows * row
            _ = board.text(x, y, size, all[n].key, YELLOW)
            _ = board.text(x + text_width(size, "mmmmmm"), y, size, short(size, all[n].text, wide - text_width(size, "mmmmmmm")), INK)
        self.spots[MENU].clear()
        var h = board.height
        self.shown(stage, MENU, board^, 0, stage.height - hall.bar_high - h)
        return True


def leader_keys() -> List[Item]:
    """What the leader ` takes, in the order in which it is shown."""
    return [
        Item("programs, files, all", "programs", "Space"), Item("a terminal", "terminal", "t"), Item("files", "files", "o"),
        Item("the web", "web", "w"), Item("a picture of yours", "picture", "i"), Item("the house, live and small", "house", "v"),
        Item("a room", "", "1-6"), Item("the next room", "", ", ."), Item("with this window", "", "< >"),
        Item("the window beside", "", "hjkl"), Item("the window before", "next", "Tab"), Item("straight before you", "straight", "c"),
        Item("large, or as it was", "large", "f"), Item("put away", "away", "d"), Item("close", "close", "q"),
        Item("another one like it", "another", "a"), Item("tidy the room", "tidy", "r"), Item("onto a wall", "wall", "u"), Item("onto the terrace", "terrace", "x"), Item("its past", "past", "p"),
        Item("into another program", "pipe", "|"),
        Item("glass or paper", "glass", "g"), Item("evening or night", "day", "e"), Item("larger letters", "larger", "+"),
        Item("smaller letters", "smaller", "-"), Item("types `", "", "'"),
    ]


def told_by_amy(called: String, package: String, listed: Tuple[Float64, Float64], text: String) -> String:
    """What amy says of a fetch as one sum, `Galculator, 9 of 13 MB`, of all that the package brings: LISTED,
    the megabytes fetched and the same unpacked, which are what amy counts. A last line of another kind (what failed, what starts) as it is."""
    var name = called if called else package
    var before: Float64 = 0
    var got: Float64 = 0
    var of: Float64 = 0
    var one = String()
    var last = String()
    for raw in text.replace("\r", "\n").splitlines():
        var line = String(raw.strip())
        if not line:
            continue
        last = line
        if not line.startswith("amy: fetching ") or not line.endswith(" MB"):
            continue
        var words = line.split(" ")
        var sides = words[len(words) - 2].split("/")
        if len(sides) != 2:
            continue
        try:
            var now = atof(sides[0])
            var all = atof(sides[1])
            before += of if String(words[2]) != one else 0
            one = String(words[2])
            got = now
            of = all
        except:
            continue
    if last and not last.startswith("amy: ") and not last.startswith("dollyfile: "):
        return last
    var unpacked = max(before + of, listed[1])
    var total = listed[0] if listed[0] > 0 else unpacked
    if before + got == 0 and total > 0:  # amy says nothing while it downloads: no number that stands still.
        return String(name, " is fetched: ", Int(total + 0.5), " MB")
    if unpacked > 0 and before + got >= unpacked * 0.99:  # All of it is here; now its files are written.
        return String(name, ", installing")
    return String(name, ", ", Int((before + got) / unpacked * total + 0.5), " of ", Int(total + 0.5), " MB") if total > 0 else String(name, " is asked for")


def part_of(said: String) -> Float32:
    """How much of a fetch has come, from what is said of it: `Galculator, 9 of 13 MB`."""
    if said.endswith(", installing"):
        return 1
    var words = said.split(" ")
    for n in range(1, len(words) - 2):
        if words[n] == "of" and words[n + 2] == "MB":
            try:
                return Float32(atof(words[n - 1]) / max(atof(words[n + 1]), 1)).clamp(0, 1)
            except:
                continue
    return 0


def ago(hall: Hall) -> String:
    var s = (hall.past.ago if hall.past.whole else hall.past.when(hall.now)) // 1000
    if s == 0:
        return String("now")
    return String(s // 60, " min ", s % 60, " s ago") if s >= 60 else String(s, " s ago")


def time_of_day() -> String:
    var now = external_call["time", Int](Int(0))
    var parts = List[Int32](length=32, fill=0)
    _ = external_call["localtime_r", Int](Pointer(to=now), parts.unsafe_ptr())
    var hours = Int(parts[2])
    var minutes = Int(parts[1])
    return String("0" if hours < 10 else "", hours, ":", "0" if minutes < 10 else "", minutes)
