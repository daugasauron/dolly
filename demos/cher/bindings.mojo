"""cher's keys and settings, from one file read at start and on `reload`: ~/.config/cher/keys, and no
other.

A line binds keys to an action, `KEYS ACTION [ARGUMENT] # description`, its KEYS chords joined by
`+`: the browser's key name (`F1`, `;`, `a`, `Enter`, `ArrowLeft`), after C- (Control), A- (Alt) and
S- (Shift, for named keys alone). `leader CHORD` names the leader, written `leader` in KEYS after it.
`KEYS group NAME` makes a group: after it NAME stands for those keys (`leader+w group workspace`, then
`workspace+n next` is the leader, w, n); `KEYS group NAME stay` makes one that stays begun after its
actions, its panel up, until the leader, a key bound to nothing or a click ends it (`leader+c group
cher stay`: c, m, ArrowLeft, ArrowUp puts a window in the top left quarter). A key `A-B` of two
letters or digits is each of them, `A/B` either; the one typed is the action's argument when the line
gives none (`leader+1-9 workspace`, `leader+h/l/ArrowLeft/ArrowRight go`). The action `pass` gives the last
key to the window after all (`leader+leader pass`: the leader typed). While a sequence is begun the
keys that may follow are shown (`panel`), as Neovim's which-key, the back key last: it goes back a
step. Any key not bound there ends it. Every key bound to nothing goes to the focused window
unchanged.

Settings: `place TITLE WORKSPACE` opens the first window whose title starts with TITLE there; `start
WORKSPACE NAME COMMAND` runs the command when the workspace is first shown, whose window, its title
beginning with NAME, opens there; `popup
TITLE` shows such windows as popups (centred at their own size, unframed, on top: a launcher); `desktop
TITLE` makes such a window the desktop (full, under the others of its workspace: a home screen);
`back KEY` (b) names the back key; `panel left|right|top|bottom` (left) and `panel-text CSS-PIXELS` place
the keys panel and size its text; `bar top|bottom` places the bar; `windows full` opens each window as
the screen beside the bar, `windows framed` one that asks for the screen as a window where the
screen is wide, `windows tiled` has a wide screen's windows share it (tiles.mojo); `fingers off` leaves the page's fingers the pointer's (a tap a click), read at
cher's start: for a session whose programs take the page over cher, since touch@0's lease, unlike
the display's and the input's, does not pass to them. Lines beginning `bar-` are the bar's own (demos/cher/bar.c).
"""

from std.os import getenv

from tina import KEY, Record
from tina import TEXT as TEXT_RECORD

comptime SHIFT: UInt32 = 1
comptime CONTROL: UInt32 = 2
comptime ALT: UInt32 = 4


@fieldwise_init
struct Binding(Copyable, Movable):
    var keys: List[String]
    var action: String
    var argument: String
    var description: String


@fieldwise_init
struct Group(Copyable, Movable):
    var name: String
    var keys: List[String]
    var stays: Bool  # Begun after its actions, until ended.


def chord(record: Record) -> String:
    """A KEY record as a chord: its modifiers, then its key."""
    var key = String(record.key())
    if key == " ":
        key = "Space"
    var name = String()
    if record.modifiers & CONTROL:
        name += "C-"
    if record.modifiers & ALT:
        name += "A-"
    if record.modifiers & SHIFT and key.byte_length() > 1:
        name += "S-"
    return name + key


def alphanumeric(byte: UInt8) -> Bool:
    var c = Int(byte)
    return (c >= ord("0") and c <= ord("9")) or (c >= ord("a") and c <= ord("z")) or (c >= ord("A") and c <= ord("Z"))


def is_range(key: String) -> Bool:
    """`A-B`, two letters or digits: each key from A to B."""
    if key.byte_length() != 3:
        return False
    var bytes = key.as_bytes()
    return Int(bytes[1]) == ord("-") and alphanumeric(bytes[0]) and alphanumeric(bytes[2])


def alternatives(key: String) -> List[String]:
    """`A/B`'s keys, either of which is typed for it; a key alone (`/` among them) is itself."""
    var found = List[String]()
    for part in key.split("/"):
        if not part:
            return [key]
        found.append(String(part))
    return found^


def matches(key: String, typed: String) -> Bool:
    for alternative in alternatives(key):
        if alternative == typed:
            return True
        if is_range(alternative) and typed.byte_length() == 1:
            var c = typed.as_bytes()[0]
            if c >= alternative.as_bytes()[0] and c <= alternative.as_bytes()[2]:
                return True
    return False


def label(key: String) -> String:
    """A key as the panel shows it: its named keys as symbols, its alternatives joined by a slash, but arrows;
    `h j k l or arrows` for those four keys and the four arrows."""
    var letters = String()
    var arrows_of = 0
    for alternative in alternatives(key):
        if alternative.startswith("Arrow"):
            arrows_of += 1
        else:
            letters += (" " if letters else "") + alternative
    if arrows_of == 4:
        return letters + (" or arrows" if letters else "arrows")
    var shown = List[String]()
    for alternative in alternatives(key):
        if alternative == "ArrowLeft":
            shown.append("←")
        elif alternative == "ArrowRight":
            shown.append("→")
        elif alternative == "ArrowUp":
            shown.append("↑")
        elif alternative == "ArrowDown":
            shown.append("↓")
        elif alternative == "Tab":
            shown.append("⇥")
        elif alternative == "Enter":
            shown.append("⏎")
        elif alternative == "Space":
            shown.append("space")
        elif alternative == "Backspace":
            shown.append("⌫")
        else:
            shown.append(alternative)
    var text = String()
    for one in shown:
        var arrows = one in ["←", "→", "↑", "↓"] and (text.endswith("←") or text.endswith("→") or text.endswith("↑") or text.endswith("↓"))
        text += (String() if arrows or not text else String("/")) + one
    return text^


def config_path() -> String:
    return getenv("HOME") + "/.config/cher/keys"


struct Bindings(Movable):
    var leader: String
    var bindings: List[Binding]
    var groups: List[Group]
    var places: List[Tuple[String, Int]]  # A title's start, its workspace.
    var starts: List[Tuple[Int, String, String]]  # `start`: a workspace, a title's start, a command.
    var popups: List[String]  # `popup`: titles' starts.
    var back: String  # `back`: the key that goes back a step of a sequence.
    var panel_side: String  # `panel`: left, right, top or bottom.
    var panel_text: Int  # `panel-text`: its text's size in CSS pixels.
    var bar_bottom: Bool  # `bar bottom`.
    var open_full: Bool  # `windows full`.
    var open_framed: Bool  # `windows framed`.
    var open_tiled: Bool  # `windows tiled`.
    var desktops: List[String]  # `desktop`: titles' starts.
    var fingers: Bool  # Not `fingers off`: cher takes the page's fingers (touch@0).
    var typed: List[String]  # The chords of a sequence begun.
    var eaten: List[String]  # Codes of keys taken: their RELEASE and REPEAT are taken too.
    var text_eaten: Bool  # The TEXT a key taken typed is taken with it.

    def __init__(out self):
        self.leader = "C-;"
        self.bindings = List[Binding]()
        self.groups = List[Group]()
        self.places = List[Tuple[String, Int]]()
        self.starts = List[Tuple[Int, String, String]]()
        self.popups = List[String]()
        self.desktops = List[String]()
        self.back = "b"
        self.panel_side = "left"
        self.panel_text = 16
        self.bar_bottom = False
        self.open_full = False
        self.open_framed = False
        self.open_tiled = False
        self.fingers = True
        self.typed = List[String]()
        self.eaten = List[String]()
        self.text_eaten = False

    def load(mut self) raises:
        var text: String
        with open(config_path(), "r") as f:
            text = f.read()
        self.leader = "C-;"
        self.bindings.clear()
        self.groups.clear()
        self.places.clear()
        self.starts.clear()
        self.popups.clear()
        self.desktops.clear()
        self.back = "b"
        self.panel_side = "left"
        self.panel_text = 16
        self.bar_bottom = False
        self.open_full = False
        self.open_framed = False
        self.open_tiled = False
        self.fingers = True
        for raw in text.splitlines():
            try:
                self.read(String(raw))
            except e:
                print("cher: keys line left out:", raw, e)

    def read(mut self, raw: String) raises:
        """A line of the file."""
        var parts = raw.split(" #")
        var description = String(String(" #").join(parts[1:]).strip()) if len(parts) > 1 else String()
        var words = parts[0].split()
        if len(words) == 0:
            return
        var first = String(words[0])
        if first.startswith("#") or first.startswith("bar-"):
            return
        if first == "leader" and len(words) == 2:
            self.leader = String(words[1])
        elif first == "back" and len(words) == 2:
            self.back = String(words[1])
        elif first == "panel" and len(words) == 2:
            self.panel_side = String(words[1])
        elif first == "panel-text" and len(words) == 2:
            self.panel_text = max(8, Int(String(words[1])))
        elif first == "bar" and len(words) == 2:
            self.bar_bottom = words[1] == "bottom"
        elif first == "windows" and len(words) == 2:
            self.open_full = words[1] == "full"
            self.open_framed = words[1] == "framed"
            self.open_tiled = words[1] == "tiled"
        elif first == "fingers" and len(words) == 2:
            self.fingers = not (words[1] == "off")
        elif first == "popup" and len(words) == 2:
            self.popups.append(String(words[1]))
        elif first == "desktop" and len(words) == 2:
            self.desktops.append(String(words[1]))
        elif first == "place" and len(words) == 3:
            self.places.append((String(words[1]), Int(String(words[2]))))
        elif first == "start" and len(words) > 3:
            self.starts.append((Int(String(words[1])), String(words[2]), String(" ").join(words[3:])))
        elif len(words) >= 2:
            var chords = first.split("+")
            var keys = self.named(String(chords[0]))
            for i in range(1, len(chords)):
                keys.append(String(chords[i]))
            var argument = String(" ").join(words[2:]) if len(words) > 2 else String()
            if words[1] == "group":
                var stays = len(words) == 4 and words[3] == "stay"
                argument = String(words[2]) if len(words) > 2 else String()
                self.groups.append(Group(argument, keys.copy(), stays))
            self.bindings.append(Binding(keys^, String(words[1]), argument, description))

    def named(self, first: String) -> List[String]:
        """KEYS' first part: the leader, a group's keys, or a key."""
        if first == "leader":
            return [self.leader]
        for group in self.groups:
            if group.name == first:
                return group.keys.copy()
        return [first]

    def place(self, title: String) -> Int:
        """The workspace a window of that title opens on; 0: the one shown."""
        for place in self.places:
            if title.startswith(place[0]):
                return place[1]
        return 0

    def following(self) -> List[Binding]:
        """The bindings the keys typed so far begin."""
        var found = List[Binding]()
        for binding in self.bindings:
            if len(binding.keys) <= len(self.typed):
                continue
            var begins = True
            for i in range(len(self.typed)):
                if not matches(binding.keys[i], self.typed[i]):
                    begins = False
                    break
            if begins:
                found.append(binding.copy())
        return found^

    def panel(self) -> List[Tuple[String, String]]:
        """While a sequence is begun, a line for each key that may follow: the key as a symbol, and what
        it does, a group's marked +; the back key last."""
        var lines = List[Tuple[String, String]]()
        if not self.typed:
            return lines^
        var seen = List[String]()
        var depth = len(self.typed)
        for binding in self.following():
            var key = binding.keys[depth]
            if key in seen:
                continue
            seen.append(key)
            if binding.action == "group":
                lines.append((label(key), "+" + (binding.description if binding.description else binding.argument)))
            elif len(binding.keys) == depth + 1:
                lines.append((label(key), binding.description if binding.description else binding.action + " " + binding.argument))
            else:
                lines.append((label(key), String("+more")))
        lines.append((label(self.back), String("back")))
        return lines^

    def stays(self, keys: List[String]) -> Bool:
        """Whether the keys typed are a group's that stays begun after its actions."""
        for group in self.groups:
            if not group.stays or len(group.keys) != len(keys):
                continue
            var same = True
            for i in range(len(keys)):
                same = same and matches(group.keys[i], keys[i])
            if same:
                return True
        return False

    def end(mut self):
        """The sequence ended (a click): its panel goes."""
        self.typed.clear()

    def take(mut self, record: Record) -> Tuple[Bool, Optional[Binding]]:
        """Whether cher keeps the record from the focused window, and the binding it completes."""
        if record.type == TEXT_RECORD:
            var taken = self.text_eaten
            self.text_eaten = False
            return (taken, None)
        if record.type != KEY:
            return (False, None)
        var code = String(record.code())
        if record.action != 1:  # A RELEASE or REPEAT of a key taken is taken.
            for i in range(len(self.eaten)):
                if self.eaten[i] == code:
                    if record.action == 0:
                        _ = self.eaten.pop(i)
                    return (True, None)
            return (False, None)
        self.text_eaten = False
        var key = String(record.key())
        if key == "Control" or key == "Shift" or key == "Alt" or key == "Meta":
            return (False, None)
        var taken = self.typed_chord(chord(record))
        if taken[0]:
            _ = self.eat(code)
        return taken^

    def typed_chord(mut self, typed: String) -> Tuple[Bool, Optional[Binding]]:
        """A chord typed, a key's or a tile's: whether it is cher's (kept from the window), and the
        binding it completes."""
        self.typed.append(typed)
        var following = self.following()
        for binding in self.bindings:
            if binding.action == "group" or len(binding.keys) != len(self.typed):
                continue
            var whole = True
            for i in range(len(self.typed)):
                whole = whole and matches(binding.keys[i], self.typed[i])
            if not whole:
                continue
            var done = binding.copy()
            var last = done.keys[len(done.keys) - 1]
            if not done.argument and (is_range(last) or len(alternatives(last)) > 1):
                done.argument = self.typed[len(self.typed) - 1]
            _ = self.typed.pop()
            if done.action == "pass" or not self.stays(self.typed):
                self.typed.clear()
            if done.action == "pass":
                return (False, None)
            return (True, done^)
        if following:
            return (True, None)
        if len(self.typed) > 1 and self.typed[len(self.typed) - 1] == self.back:  # A step back.
            _ = self.typed.pop()
            _ = self.typed.pop()
            return (True, None)
        var begun = len(self.typed) > 1
        self.typed.clear()
        return (begun, None)  # Not bound after a sequence's start: it ends it.

    def tiles(self) -> List[Tuple[String, String, String]]:
        """The panel for fingers: a tile for each key that may follow, a range's each its own (1 to
        9), but for the keys that go and move by direction, each with the chord its tap types (an alternative's first), its label and what it does;
        the back key's last."""
        var found = List[Tuple[String, String, String]]()
        if not self.typed:
            return found^
        var seen = List[String]()
        var depth = len(self.typed)
        for binding in self.following():
            var key = binding.keys[depth]
            # What a finger does to the windows themselves, or has no use for.
            if key in seen or binding.action in ["go", "align", "grow", "float", "pass", "reload"] or binding.argument == "size":
                continue
            seen.append(key)
            var does: String
            if binding.action == "group":
                does = "+" + (binding.description if binding.description else binding.argument)
            elif len(binding.keys) != depth + 1:
                does = String("+more")
            else:
                does = binding.description if binding.description else binding.action + " " + binding.argument
            var first = alternatives(key)[0]
            if is_range(first) and len(binding.keys) == depth + 1 and not binding.argument:
                var bytes = first.as_bytes()
                for c in range(Int(bytes[0]), Int(bytes[2]) + 1):
                    var one = chr(c)
                    found.append((one, one, binding.action + " " + one))
            else:
                found.append((first, label(key), does))
        found.append((self.back, label(self.back), String("back")))
        return found^

    def eat(mut self, code: String) -> Bool:
        self.eaten.append(code)
        self.text_eaten = True
        return True
