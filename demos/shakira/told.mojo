"""What other programs tell the room, in files under /tmp/shakira: what a window is, its shape, and commands."""

from std.ffi import external_call
from std.math import atan2, isfinite
from std.os import listdir
from std.os.path import exists

from hall import ROOMS, STILLS, Hall, Wish, title_of
from same import thing
from sheet import GRID_X, GRID_Y
from space import Turn, vec
from tina import CLOSE, CREATE, READ, WRITE, File, Record

comptime HOME = "/tmp/shakira"
comptime COMMAND = "/tmp/shakira/command"
comptime WINDOWS = "/tmp/shakira/window"
comptime DEEPEST: Float32 = 1200  # Pixels.


struct Folder(Movable):
    """A window's folder in the room, /tmp/shakira/window/ID, made by whoever has something to say of
    the window: `kind` and `shape`, which the room reads, and `eye`, which it writes (README.md)."""

    var id: UInt64
    var shape: Optional[File]
    var eye: Optional[File]
    var stands: Optional[File]
    var kind: String

    def __init__(out self, id: UInt64):
        self.id = id
        self.shape = None
        self.eye = None
        self.stands = None
        self.kind = String()

    def path(self, name: StringSlice) -> String:
        return String(WINDOWS, "/", self.id, "/", name)


struct Folders(Movable):
    var folders: List[Folder]
    var looked: Int  # ms
    var listed: String  # /tmp/shakira/windows, as it is.
    var places: Optional[File]  # /tmp/shakira/places, where somebody made it.

    def __init__(out self):
        self.folders = List[Folder]()
        self.looked = 0
        self.listed = String()
        self.places = None

    def look(mut self, mut hall: Hall) raises:
        """What the folders say: which there are and their kinds ten times a second, their shapes every time."""
        if hall.now - self.looked > 100:
            self.looked = hall.now
            self.list(hall)
        for n in range(len(self.folders)):
            var i = hall.find(self.folders[n].id)
            if i >= 0 and self.folders[n].shape:
                self.bend(hall, i, self.folders[n].shape.value().fd)
            if i >= 0 and self.folders[n].stands:
                self.stand(hall, i, self.folders[n].stands.value().fd)

    def list(mut self, mut hall: Hall) raises:
        var windows = String()
        for id in hall.order:
            if id < STILLS:
                windows += String(id, " ", hall.windows[hall.find(id)].title, "\n")
        if windows != self.listed:
            with open(HOME + "/windows", "w") as f:
                f.write(windows)
            self.listed = windows
        if not self.places and exists(HOME + "/places"):
            self.places = File.open(HOME + "/places", WRITE)
        var names = List[String]()
        try:
            for name in listdir(WINDOWS):
                names.append(String(name))
        except:
            pass
        for n in reversed(range(len(self.folders))):
            var i = hall.find(self.folders[n].id)
            if String(self.folders[n].id) in names and i >= 0:
                continue
            if i >= 0:  # The folder gone, the window is a flat sheet again.
                hall.sheets[i].shape.clear()
                hall.kind(i, "")
            _ = self.folders.pop(n)
        for name in names:
            var known = False
            for n in range(len(self.folders)):
                known = known or String(self.folders[n].id) == name
            if known:
                continue
            try:
                var id = UInt64(Int(name))
                if hall.find(id) >= 0:
                    hall.changed = True
                    self.folders.append(Folder(id))
                    self.folders[len(self.folders) - 1].eye = File.open(
                        self.folders[len(self.folders) - 1].path("eye"), WRITE | CREATE
                    )
            except:
                continue
        for n in range(len(self.folders)):
            ref folder = self.folders[n]
            var i = hall.find(folder.id)
            if exists(folder.path("stands")):
                if not folder.stands:
                    folder.stands = File.open(folder.path("stands"), READ)
            else:
                folder.stands = None
                hall.windows[i].tall = 0
            var kind = String()
            try:
                with open(folder.path("kind"), "r") as f:
                    kind = String(f.read().strip())
            except:
                pass
            if kind != folder.kind:
                folder.kind = kind
                hall.kind(i, kind)
            var there = exists(folder.path("shape"))
            if there and not folder.shape:
                folder.shape = File.open(folder.path("shape"), READ)
            elif not there and folder.shape:
                folder.shape = None
                hall.sheets[i].shape.clear()
                hall.changed = True

    def stand(self, mut hall: Hall, i: Int, fd: Int32):
        """Where a thing says it is: x, y, z and its height, metres."""
        var said = List[Float32](length=4, fill=0)
        if external_call["pread", Int](fd, said.unsafe_ptr(), 16, 0) != 16:
            return
        for number in said:
            if not isfinite(number) or abs(number) > 40:
                return
        ref w = hall.windows[i]
        if w.tall != said[3] or w.stands[0] != said[0] or w.stands[1] != said[1] or w.stands[2] != said[2]:
            w.stands = vec(said[0], said[1], said[2])
            w.tall = max(said[3], Float32(0))
            hall.changed = True

    def bend(self, mut hall: Hall, i: Int, fd: Int32):
        var shape = List[Float32](length=GRID_X * GRID_Y, fill=0)
        var size = GRID_X * GRID_Y * 4
        if external_call["pread", Int](fd, shape.unsafe_ptr(), size, 0) != size:
            return  # Half written: at the next look.
        var same = len(hall.sheets[i].shape) == len(shape)
        for at in range(len(shape)):
            shape[at] = shape[at].clamp(-DEEPEST, DEEPEST) if isfinite(shape[at]) else Float32(0)
            same = same and shape[at] == hall.sheets[i].shape[at]
        if not same:
            hall.sheets[i].shape = shape^
            hall.changed = True

    def show(self, hall: Hall) raises:
        """Each folder's `eye`, as the frame just drawn had it (README.md)."""
        for n in range(len(self.folders)):
            ref folder = self.folders[n]
            var i = hall.find(folder.id)
            if i < 0 or not folder.eye:
                continue
            ref s = hall.sheets[i]
            var back = s.turn.back()
            var eye = back.of_vec(hall.eye.at - s.at) * (1 / s.scale)
            var up = back.of_vec(vec(0, 1, 0))
            var face = s.turn.of_vec(vec(0, 0, 1))
            var metre = hall.metre()
            var lamp = back.of_vec(vec(0.45, 0.65, 0.6))
            var across = back.of_vec(hall.eye.turn.of_vec(vec(1, 0, 0)))
            var upward = back.of_vec(hall.eye.turn.of_vec(vec(0, 1, 0)))
            var behind = back.of_vec(hall.eye.turn.of_vec(vec(0, 0, 1)))
            var said: List[Float32] = [
                eye[0], eye[1], eye[2], Float32(s.width), up[0], up[1], up[2], Float32(s.height), lamp[0], lamp[1], lamp[2], hall.eye.depth,
                (hall.floor() - s.at[1]) / s.scale, s.scale, hall.metre() / s.scale, atan2(face[0], face[2]),
                across[0], across[1], across[2], Float32(hall.width), upward[0], upward[1], upward[2], Float32(hall.height),
                behind[0], behind[1], behind[2], hall.far(), Float32(0),
                s.at[0] / metre, (s.at[1] - hall.floor()) / metre, s.at[2] / metre,
            ]
            _ = folder.eye.value().write_at(Span(unsafe_ptr=said.unsafe_ptr().unsafe_bitcast[UInt8](), length=128), 0)
        self.say(hall)

    def say(self, hall: Hall) raises:
        """Where the eye and the windows are, in metres, for what sounds in the room."""
        if not self.places:
            return
        var metre = hall.metre()
        var floor = hall.floor()
        var ahead = hall.eye.turn.of_vec(vec(0, 0, -1))
        ref ear = hall.eye.at
        var said = String("ear ", ear[0] / metre, " ", (ear[1] - floor) / metre, " ", ear[2] / metre, " ", ahead[0], " ", ahead[1], " ", ahead[2], "\n")
        for i in range(len(hall.windows)):
            ref s = hall.sheets[i]
            var face = s.turn.of_vec(vec(0, 0, 1))
            var size = s.scale / metre
            said += String(
                "window ", hall.windows[i].id, " ", s.at[0] / metre, " ", (s.at[1] - floor) / metre, " ", s.at[2] / metre, " ",
                face[0], " ", face[1], " ", face[2], " ", Float32(s.width) * size, " ", Float32(s.height) * size, "\n",
            )
        _ = self.places.value().write_at(said.as_bytes(), 0)
        _ = external_call["ftruncate", Int32](self.places.value().fd, said.byte_length())


def told(mut hall: Hall) raises:
    """The commands a program left in /tmp/shakira/command, done; one that is not understood is said."""
    var text: String
    try:
        with open(COMMAND, "r") as f:
            text = f.read()
    except:
        return
    var path = String(COMMAND) + "\0"
    _ = external_call["unlink", Int32](path.unsafe_ptr())
    for line in text.splitlines():
        var words = line.split()
        if len(words) == 0:
            continue
        try:
            command(hall, String(line))
        except e:
            print("shakira: not done:", line, e)


def is_number(text: String) -> Bool:
    try:
        _ = Float64(text)
        return True
    except:
        return False


def built(mut hall: Hall, path: String):
    """The house as the file has it, a command a line."""
    try:
        with open(path, "r") as f:
            for line in f.read().splitlines():
                try:
                    if line.strip():
                        command(hall, String(line))
                except e:
                    print("shakira: not done:", line, e)
    except:
        print("shakira: no house in", path)


def command(mut hall: Hall, line: String) raises:
    var words = line.split()
    var word = String(words[0])
    if word == "tidy":
        hall.tidy(hall.room)
    elif word == "letters" and len(words) == 2:  # letters N, in hundredths
        hall.lettered(Int(words[1]))
    elif word == "house":
        hall.leave()
    elif word == "room" and len(words) == 2:  # room N, 1 the first
        hall.enter(Int(words[1]) - 1)
    elif word == "name" and len(words) > 2:  # name N TEXT
        hall.names[(Int(words[1]) - 1).clamp(0, ROOMS - 1)] = String(" ").join(words[2:])
        hall.renamed = True
    elif (word == "window" or word == "poster") and len(words) > 2:  # window ROOM COMMAND, poster: only once its picture is pressed, or window ROOM ANGLE RISE WIDTH HEIGHT HOW COMMAND (Hall.kept)
        var wish = Wish((Int(words[1]) - 1).clamp(0, ROOMS - 1), String(" ").join(words[2:]))
        if len(words) > 7 and is_number(String(words[2])):
            wish.given = True
            wish.angle = Float32(Float64(words[2]))
            wish.rise = Float32(Float64(words[3]))
            wish.wide = Float32(Float64(words[4]))
            wish.high = Float32(Float64(words[5]))
            wish.how = String(words[6])
            wish.command = String(" ").join(words[7:])
        wish.cable = hall.cables.given(wish.command)
        wish.titled = title_of(wish.command)
        wish.waits = True
        wish.poster = word == "poster"
        hall.wishing(wish^)
    elif word == "expect" and len(words) > 1:  # expect COMMAND: the next window is that command's, started by whoever says so
        var wish = Wish(hall.room, String(" ").join(words[1:]))
        wish.began = max(hall.now, 1)
        hall.wishes.insert(0, wish^)
    elif word == "run" and line.find(" | ") > 0:  # run [KEYS] NAME | COMMAND: asked for in the window that has the keys, which had read so many; started here, so that its window is known
        var said = line.split(" | ", 1)
        var had = String(words[1])
        hall.wants(
            Wish(hall.room, String(said[1])), String(said[0].removeprefix("run ").removeprefix(had + " " if is_number(had) else "")),
            Int(had) if is_number(had) else -1,
        )
    elif (word == "bring" or word == "shell") and len(words) == 2:  # one of amy's, or a shell that has it: the one that is open, else a new one
        hall.brings.append((word, String(words[1])))
    elif word == "shows" and len(words) > 2:  # shows COMMAND: the window with the keys shows now what the command would open
        var i = hall.find(hall.focused())
        if hall.focused() != 0 and thing(hall.windows[i].wish.command).startswith("file "):
            hall.windows[i].wish.command = String(line.removeprefix("shows "))
    elif word == "glass" and len(words) == 1:
        if not hall.glass:
            hall.glaze()
    elif word == "past":
        hall.remember()
    elif word == "evening" or word == "night":
        hall.to_day = 1 if word == "evening" else 0
        if hall.now == 0:  # The house begins in this light.
            hall.day = hall.to_day
        hall.moving = True
    elif word == "home":
        hall.home()
    elif word == "look":  # look YAW PITCH NEAR
        hall.to_yaw = Float32(Float64(words[1]))
        hall.to_pitch = Float32(Float64(words[2]))
        hall.to_near = Float32(Float64(words[3]))
        hall.moving = True
    else:
        var i = hall.find(UInt64(Int(words[1])))
        if i < 0:
            raise Error("no such window")
        if word == "front":
            hall.focus(hall.windows[i].id)
        elif word == "wall" and hall.windows[i].walled:
            pass  # The house was opened again with it there.
        elif word == "wall":
            hall.focus(hall.windows[i].id)
            hall.onto_wall()
        elif word == "large":
            hall.enlarge(i)
        elif word == "shelf":
            hall.shelve(hall.windows[i].id)
        elif word == "glass" or word == "paper":
            hall.kind(i, word)
        elif word == "close":
            hall.send(hall.windows[i].id, Record.of(CLOSE))
        elif word == "hang":  # hang ID X Y Z YAW PITCH, in screens' heights and radians
            var h = Float32(hall.height)
            hall.windows[i].placed = True
            hall.place(
                i, vec(Float32(Float64(words[2])) * h, Float32(Float64(words[3])) * h, Float32(Float64(words[4])) * h),
                Turn.of(Float32(Float64(words[5])), Float32(Float64(words[6]))),
            )
            hall.moving = True
        else:
            raise Error("no such command")
