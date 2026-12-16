"""cher's keys, from one file read at start and on `reload`: ~/.config/cher/keys, else /etc/cher/keys.

A line binds keys to an action, `KEYS ACTION [ARGUMENT] # description`, its KEYS chords joined by
`+` (`leader+w+1`): the browser's key name (`F1`, `;`, `a`, `Enter`), after C- (Control), A- (Alt)
and S- (Shift, for named keys alone). `leader CHORD` names the leader; `KEYS group NAME` names the
keys that begin with KEYS; `place TITLE WORKSPACE` opens windows whose title starts with TITLE there;
`layout full` makes every window fill the screen below the bar (`float`, the default, frames them).
The action `pass` gives the last key to the window after all (`leader+leader pass`: the leader typed). After the start of a longer sequence the keys that may
follow are shown (`panel`), as Neovim's which-key: any key not bound there ends it. Every key bound
to nothing goes to the focused window unchanged.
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


def config_path() -> String:
    var home = getenv("HOME")
    if home:
        var own = home + "/.config/cher/keys"
        try:
            with open(own, "r") as f:
                _ = f.read()
            return own
        except:
            pass
    return "/etc/cher/keys"


struct Bindings(Movable):
    var leader: String
    var bindings: List[Binding]
    var places: List[Tuple[String, Int]]  # A title's start, its workspace.
    var full: Bool  # `layout full`.
    var typed: List[String]  # The chords of a sequence begun.
    var eaten: List[String]  # Codes of keys taken: their RELEASE and REPEAT are taken too.
    var text_eaten: Bool  # The TEXT a key taken typed is taken with it.

    def __init__(out self):
        self.leader = "C-;"
        self.bindings = List[Binding]()
        self.places = List[Tuple[String, Int]]()
        self.full = False
        self.typed = List[String]()
        self.eaten = List[String]()
        self.text_eaten = False

    def load(mut self) raises:
        var text: String
        with open(config_path(), "r") as f:
            text = f.read()
        self.leader = "C-;"
        self.bindings.clear()
        self.places.clear()
        self.full = False
        for raw in text.splitlines():
            var parts = raw.split(" #")
            var description = String(String(" #").join(parts[1:]).strip()) if len(parts) > 1 else String()
            var words = parts[0].split()
            if len(words) == 0 or String(words[0]).startswith("#"):
                continue
            if words[0] == "leader" and len(words) == 2:
                self.leader = String(words[1])
            elif words[0] == "layout" and len(words) == 2:
                self.full = words[1] == "full"
            elif words[0] == "place" and len(words) == 3:
                self.places.append((String(words[1]), Int(String(words[2]))))
            elif len(words) >= 2:
                var keys = List[String]()
                for key in words[0].split("+"):
                    keys.append(self.leader if key == "leader" else String(key))
                var argument = String(" ").join(words[2:]) if len(words) > 2 else String()
                self.bindings.append(Binding(keys^, String(words[1]), argument, description))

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
                if binding.keys[i] != self.typed[i]:
                    begins = False
                    break
            if begins:
                found.append(binding.copy())
        return found^

    def panel(self) -> List[String]:
        """While a sequence is begun, a line for each key that may follow: the key and what it does, a
        group's marked +."""
        var lines = List[String]()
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
                lines.append(key + "  +" + binding.argument)
            elif len(binding.keys) == depth + 1:
                var what = binding.description if binding.description else binding.action + " " + binding.argument
                lines.append(key + "  " + what)
            else:
                lines.append(key + "  +more")
        return lines^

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
        self.typed.append(chord(record))
        var following = self.following()
        for binding in self.bindings:
            if binding.keys == self.typed and binding.action != "group":
                self.typed.clear()
                if binding.action == "pass":
                    return (False, None)
                return (self.eat(code), binding.copy())
        if following:
            return (self.eat(code), None)
        var begun = len(self.typed) > 1
        self.typed.clear()
        if begun:  # Not bound after a sequence's start: it ends it.
            return (self.eat(code), None)
        return (False, None)

    def eat(mut self, code: String) -> Bool:
        self.eaten.append(code)
        self.text_eaten = True
        return True
