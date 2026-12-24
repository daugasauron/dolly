"""A directory as a file browser shows it, and picking: the core of adele (demos/adele), cher's file
browser and picker.

A `Directory` lists a folder's entries, folders first and then by name, case aside; the hidden ones
(a name beginning with `.`) are left out unless shown, and a query narrows them to the names holding
it. `pick` is how a program asks for files: it runs `adele pick`, which shows the browser and prints
the chosen paths, one a line, and reads them (none: cancelled), as zenity's file selection is used.
"""

from std.ffi import external_call
from std.os import listdir
from std.os.path import getsize, isdir


@fieldwise_init
struct Entry(Copyable, Movable):
    var name: String
    var folder: Bool
    var size: Int  # In bytes; 0 for a folder.


def before(a: Entry, b: Entry) -> Bool:
    """Folders first, then by name, case aside."""
    if a.folder != b.folder:
        return a.folder
    return a.name.lower() < b.name.lower()


def joined(folder: String, name: String) -> String:
    return folder + name if folder.endswith("/") else folder + "/" + name


struct Directory(Movable):
    var path: String
    var names: List[String]  # As the folder listed them.
    var entries: List[Entry]  # All of them, in order.
    var shown: List[Int]  # Those shown: their places in `entries`.
    var hidden: Bool  # Names beginning with `.` shown.
    var query: String  # Shown: the names holding it (case aside); all where empty.

    def __init__(out self, path: String, hidden: Bool = False) raises:
        self.path = path
        self.names = List[String]()
        self.entries = List[Entry]()
        self.shown = List[Int]()
        self.hidden = hidden
        self.query = String()
        self.load()

    def load(mut self) raises:
        """The folder's entries read again, sorted, narrowed."""
        self.entries.clear()
        self.names = listdir(self.path)
        for name in self.names:
            var path = joined(self.path, name)
            var folder = isdir(path)
            var size = 0
            if not folder:
                try:
                    size = getsize(path)
                except:
                    pass  # Gone since it was listed, or not a file's: no size.
            var entry = Entry(name, folder, size)
            var at = len(self.entries)
            while at > 0 and before(entry, self.entries[at - 1]):
                at -= 1
            self.entries.insert(at, entry^)
        self.narrow()

    def stale(self) -> Bool:
        """Whether a name has come or gone since it was read, or the folder itself has gone."""
        try:
            return listdir(self.path) != self.names
        except:
            return True

    def narrow(mut self):
        """`shown` again from `hidden` and `query`."""
        self.shown.clear()
        var query = self.query.lower()
        for i in range(len(self.entries)):
            ref entry = self.entries[i]
            if not self.hidden and entry.name.startswith("."):
                continue
            if query and query not in entry.name.lower():
                continue
            self.shown.append(i)

    def entry(self, shown: Int) -> Entry:
        return self.entries[self.shown[shown]].copy()

    def child(self, shown: Int) -> String:
        """The path of a shown entry."""
        return joined(self.path, self.entry(shown).name)

    def parent(self) -> String:
        """The folder holding this one; `/` for `/`."""
        var parts = self.path.rstrip("/").split("/")  # "/a/b": "", "a", "b".
        if len(parts) <= 2:
            return "/"
        return String("/").join(parts[0 : len(parts) - 1])


def pick(start: String, multiple: Bool = False, folders: Bool = False) raises -> List[String]:
    """Files the user picks in adele, starting in `start`: their paths (several where `multiple`,
    folders where `folders`); none where cancelled."""
    var command = String("adele pick")
    if multiple:
        command += " --multiple"
    if folders:
        command += " --folders"
    var output = String("/tmp/adele-picked-", external_call["getpid", Int32]())
    command += " '" + start.replace("'", "'\\''") + "' > " + output + "\0"
    _ = external_call["system", Int32](command.unsafe_ptr())
    var text = String()
    try:
        with open(output, "r") as f:
            text = f.read()
    except:
        pass  # Nothing picked.
    var path = output + "\0"
    _ = external_call["unlink", Int32](path.unsafe_ptr())
    var paths = List[String]()
    for line in text.splitlines():
        if line:
            paths.append(String(line))
    return paths^
