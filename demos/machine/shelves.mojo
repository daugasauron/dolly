"""The files as books: where each stands on the round shelves, and how wide it is."""

from std.collections import Dict
from std.ffi import external_call
from std.math import cos, sin, sqrt
from std.memory import bitcast

import room as g

comptime BAY = Float64(g.BAY_FROM) - Float64(g.TURN) / 2 + 0.006  # The bay's ends along a shelf.
comptime BAY_END = Float64(g.BAY_TO) - Float64(g.TURN) / 2 - 0.006
comptime KINDS: List[String] = ["program", "text", "library", "header", "page of help", "picture or font", "file", "new file"]


@fieldwise_init
struct Book(Copyable, Movable):
    var path: String
    var size: Int
    var kind: Int
    var shelf: Int
    var from_: Float64  # Its angles.
    var to: Float64
    var tall: Int  # 0 to 255.
    var seen: Bool  # Whether it stands there yet.


def hashed(text: String) -> Int:
    var h = 2166136261
    for byte in text.as_bytes():
        h = ((h ^ Int(byte)) * 16777619) & 0xFFFFFFFF
    return h


def folder_of(path: String) -> String:
    var bytes = path.as_bytes()
    var end = len(bytes) - 1
    while end > 0 and bytes[end] != 47:
        end -= 1
    return String(from_utf8_lossy=bytes[: max(end, 1)])


def own(path: String) -> Bool:
    return path.startswith("/workspace/") or path.startswith("/home/")


def group(path: String) -> String:
    """The part of the tree a sign names: /bin, /usr/include."""
    var parts = path.split("/")
    if len(parts) > 3 and parts[1] == "usr":
        return String("/usr/", parts[2])
    return String("/", parts[1]) if len(parts) > 2 else String()


@fieldwise_init
struct Sign(Copyable, Movable):
    var text: String
    var angle: Float64
    var z: Float64


def listed() -> String:
    var length = 0
    var text = external_call["machine_files", Pointer[UInt8, ImmUntrackedOrigin]](Pointer(to=length))
    return String(from_utf8_lossy=Span(unsafe_ptr=text, length=length))


struct Shelves(Movable):
    var books: List[Book]
    var known: Dict[String, Int]
    var per: Float64  # How wide a book of one byte would be, as an angle: widths go with the square root of a size.
    var least: Float64
    var ends: List[Float64]  # How far each shelf is filled.
    var packed: List[UInt32]
    var changed: Bool
    var bay: List[Float64]  # How far the bay's shelves are filled.
    var signs: List[Sign]
    var bytes: Int

    def __init__(out self) raises:
        self.books = List[Book]()
        self.known = Dict[String, Int]()
        self.per = 0
        self.least = 0.0022
        self.ends = List[Float64](length=g.SHELVES, fill=0)
        self.packed = List[UInt32]()
        self.changed = True
        self.bay = List[Float64]()
        self.signs = List[Sign]()
        self.bytes = 0
        for line in listed().split("\n"):
            var parts = line.split(" ", 2)
            if len(parts) == 3:
                var path = String(parts[2])
                self.known[path] = len(self.books)
                self.books.append(Book(path, Int(String(parts[0])), Int(String(parts[1])), 0, 0, 0, 0, True))
        self.lay()

    def lay(mut self) raises:
        """The shelves filled from the lowest, a folder beside the next, with room left at each shelf's end, behind one, for what will be written."""
        var room = (Float64(g.TURN) - 0.8) * Float64(g.SHELVES) * 0.93
        var low = 0.0
        var high = 0.01
        for _ in range(40):
            self.per = (low + high) / 2
            var total = 0.0
            for ref book in self.books:
                total += self.wide(book.size)
            if total > room:
                high = self.per
            else:
                low = self.per
        self.per = low
        var share = 0.0
        for ref book in self.books:
            share += self.wide(book.size)
        share /= Float64(g.SHELVES)
        var shelf = 0
        var used = 0.25
        var filled = 0.0
        var last = String()
        self.bytes = 0
        self.bay = List[Float64](length=g.SHELVES, fill=BAY)
        var placed = List[Bool](length=len(self.books), fill=False)
        for i in range(len(self.books)):
            ref book = self.books[i]
            if own(book.path):
                placed[i] = self.in_bay(i, max(self.wide(book.size), 0.007), g.BAY_LOW, g.BAY_HIGH - 1)
        # Every shelf begins behind one and is filled to both sides: its middle is what one sees.
        for i in range(len(self.books)):
            ref book = self.books[i]
            self.bytes += book.size
            if placed[i]:
                continue
            var wide = self.wide(book.size)
            if filled + wide > share * 1.02 and shelf < g.SHELVES - 1:
                shelf += 1
                used = 0.25
                filled = 0
            var folder = folder_of(book.path)
            if folder != last and filled > 0:
                used += 0.004
            last = folder
            used = self.free(shelf, used, wide)
            filled += wide
            book.shelf = shelf
            book.from_ = used
            book.to = used + wide
            used += wide
            self.ends[shelf] = used
            var h = hashed(folder)
            book.tall = (hashed(book.path) % 90) + (h % 166)
        self.pack()
        self.name()

    def in_bay(mut self, i: Int, wide: Float64, low: Int, high: Int) -> Bool:
        """A place in the bay, on the first of these shelves with room for it."""
        for shelf in range(low, high + 1):
            if self.bay[shelf] + wide < BAY_END:
                ref book = self.books[i]
                book.shelf = shelf
                book.from_ = self.bay[shelf]
                book.to = book.from_ + wide
                book.tall = 90 + hashed(book.path) % 166
                self.bay[shelf] = book.to + 0.002
                return True
        return False

    def name(mut self) raises:
        """A sign for each part of the tree, where one can read it: right of the pillar."""
        self.signs = [Sign("/workspace and /home", Float64(g.BAY_FROM + g.BAY_TO) / 2 - Float64(g.TURN), Float64(g.LOWEST) + Float64(g.PITCH) * Float64(g.BAY_HIGH + 1) + 0.1)]
        var best = Dict[String, Tuple[Float64, Int]]()
        for i in range(len(self.books)):
            if own(self.books[i].path):
                continue
            var part = group(self.books[i].path)
            var off = abs(self.angle((self.books[i].from_ + self.books[i].to) / 2) - 0.33)
            if part and off < 0.17 and (part not in best or off < best[part][0]):
                best[part] = (off, i)
        for item in best.items():
            var i = item.value[1]
            self.signs.append(Sign(item.key, self.angle((self.books[i].from_ + self.books[i].to) / 2), Float64(g.LOWEST) + Float64(g.PITCH) * Float64(self.books[i].shelf) + 0.1))

    def wide(self, size: Int) -> Float64:
        return min(max(sqrt(Float64(size)) * self.per, self.least), 0.16)

    def free(self, shelf: Int, along: Float64, wide: Float64) -> Float64:
        """The next place a book fits: not before the door, and not where the angles begin anew."""
        var half = Float64(g.TURN) / 2
        if along < half and along + wide > half:
            return half
        var door = half + Float64(g.DOOR_AT)
        var room = Float64(g.DOOR_HALF) + 0.02
        if shelf <= 5 and along + wide > door - room and along < door + room:
            return door + room
        if shelf >= g.BAY_LOW and shelf <= g.BAY_HIGH and along + wide > BAY - 0.012 and along < BAY_END + 0.012:
            return BAY_END + 0.012
        return along

    def angle(self, along: Float64) -> Float64:
        """A place along a shelf as an angle: they begin and end behind one."""
        var half = Float64(g.TURN) / 2
        return along - half if along >= half else along + half

    def pack(mut self) raises:
        """What the kernel reads: for each part of each shelf its first book, then the books by their angles."""
        var order = List[List[Int]](length=g.SHELVES, fill=List[Int]())
        for i in range(len(self.books)):
            if self.books[i].seen:
                order[self.books[i].shelf].append(i)
        self.packed = List[UInt32](length=g.SHELVES * g.BUCKETS, fill=0)
        var turn = Float64(g.TURN)
        var at = 0
        for shelf in range(g.SHELVES):
            var pieces = List[Tuple[Float64, Float64, Int]]()
            var late = List[Tuple[Float64, Float64, Int]]()
            for i in order[shelf]:
                var from_ = self.angle(self.books[i].from_)
                var to = from_ + self.books[i].to - self.books[i].from_
                if self.books[i].from_ >= turn / 2:
                    pieces.append((from_, to, i))
                else:
                    late.append((from_, min(to, turn), i))
            for one in late:
                pieces.append(one)
            def before(a: Tuple[Float64, Float64, Int], b: Tuple[Float64, Float64, Int]) {} -> Bool:
                return a[0] < b[0]
            sort(pieces, before)
            var bucket = 0
            for one in pieces:
                while bucket < g.BUCKETS and Float64(bucket) / Float64(g.BUCKETS) * turn < one[1]:
                    self.packed[shelf * g.BUCKETS + bucket] = UInt32(at)
                    bucket += 1
                self.packed.append(bitcast[DType.uint32](Float32(one[0])))
                self.packed.append(bitcast[DType.uint32](Float32(one[1])))
                ref book = self.books[one[2]]
                self.packed.append(UInt32(book.kind) | UInt32(book.tall) << 8 | UInt32(hashed(folder_of(book.path)) >> 8 & 255) << 16)
                at += 1
            while bucket < g.BUCKETS:
                self.packed[shelf * g.BUCKETS + bucket] = UInt32(at)
                bucket += 1
            # One that begins past every angle ends the shelf.
            self.packed.append(bitcast[DType.uint32](Float32(100)))
            self.packed.append(bitcast[DType.uint32](Float32(100)))
            self.packed.append(0)
            at += 1
        self.changed = True

    def within(self, folder: String) -> List[Int]:
        """The books of a folder itself."""
        var out = List[Int]()
        for i in range(len(self.books)):
            if folder_of(self.books[i].path) == folder:
                out.append(i)
        return out^

    def find(self, path: String) -> Int:
        return self.known.get(path, -1)

    def write(mut self, path: String, size: Int) raises -> Int:
        """A file that was written: a new book in the bay, or the one there is."""
        var i = self.find(path)
        if i < 0:
            i = len(self.books)
            self.known[path] = i
            var wide = 0.010 if path.startswith("/tmp/") else min(max(self.wide(size), 0.032), 0.07)
            self.books.append(Book(path, size, 7, 0, 0, 0, 0, True))
            if not self.in_bay(i, wide, g.BAY_HIGH, g.BAY_HIGH) and not self.in_bay(i, min(wide, 0.02), g.BAY_LOW, g.BAY_HIGH):
                # The bay is full: at the end of the emptiest shelf at eye's height.
                var best = 5
                for shelf in range(5, 9):
                    if self.ends[shelf] < self.ends[best]:
                        best = shelf
                self.books[i].shelf = best
                self.books[i].from_ = self.ends[best] + 0.004
                self.books[i].to = self.books[i].from_ + wide
                self.books[i].tall = 255
                self.ends[best] += wide + 0.004
        else:
            ref book = self.books[i]
            book.size = size
        self.pack()
        return i

    def standing(self, i: Int) -> Tuple[Float64, Float64, Float64]:
        """The middle of a book's back, in the room."""
        ref book = self.books[i]
        var a = self.angle((book.from_ + book.to) / 2)
        var z = Float64(g.LOWEST) + Float64(g.PITCH) * (Float64(book.shelf) + 0.45)
        return (sin(a) * Float64(g.WALL), cos(a) * Float64(g.WALL), z)
