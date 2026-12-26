"""Every file's lot on the plate, and the map of their lights: a light is the mean of the bytes it stands for."""

from std.collections import Dict
from std.ffi import external_call
from std.math import sqrt

from tina import CLOSE_ON_EXEC, READ, File
from tina.device import Buffer, Device

import plate as p


struct Lot(Copyable, Movable):
    var path: String
    var size: Int
    var kind: Int  # 0 a program, 1 text, 2 a library, 3 a header, 4 help, 5 a picture or a font, 6 anything else.
    var weight: Float64
    var mixed: Int
    var x: Int
    var z: Int
    var wide: Int
    var deep: Int

    def __init__(out self, var path: String, size: Int, kind: Int):
        self.path = path^
        self.size = size
        self.kind = kind
        self.weight = weight_of(size)
        self.mixed = 7
        for byte in self.path.as_bytes():
            self.mixed = (self.mixed * 131 + Int(byte)) % 1000003
        self.x = 0
        self.z = 0
        self.wide = 0
        self.deep = 0


def weight_of(size: Int) -> Float64:
    """A large file is drawn smaller than it is, or the compiler would hide all others."""
    return Float64(size + 1500) ** 0.42


@fieldwise_init
struct Street(Copyable, Movable):
    """The files of a folder, side by side."""

    var name: String
    var lots: List[Int]
    var x: Int
    var z: Int
    var wide: Int
    var deep: Int


def street_of(path: String) -> String:
    for name in ["/bin/", "/usr/bin/", "/usr/libexec/"]:
        if path.startswith(name):
            return "/bin"
    for name in ["/usr/include/", "/usr/lib/", "/usr/share/", "/etc/"]:
        if path.startswith(name):
            return String(name[byte = 0 : name.byte_length() - 1])
    return "/workspace"


def hue(kind: Int) -> Tuple[Float64, Float64, Float64]:
    if kind == 0:
        return (1.0, 0.62, 0.20)
    if kind == 1 or kind == 3:
        return (0.16, 0.50, 0.86)
    if kind == 5:
        return (0.55, 0.42, 0.95)
    return (0.34, 0.44, 0.66)


def packed(red: Float64, green: Float64, blue: Float64) -> UInt32:
    def one(x: Float64) -> UInt32:
        return UInt32(Int(sqrt(min(max(x, 0.0), 1.0)) * 255 + 0.5))
    return one(red) | one(green) << 8 | one(blue) << 16


struct Lots(Movable):
    var device: Device
    var lots: List[Lot]
    var streets: List[Street]
    var of: Dict[String, Int]
    var map: Buffer
    var levels: List[List[UInt32]]
    var next: Int  # The lot whose bytes are read next.
    var order: List[Int]
    var held: Int  # Bytes of all files.
    var room: List[UInt8]

    def __init__(out self, device: Device, listed: String) raises:
        self.device = device.copy()
        self.lots = List[Lot]()
        self.streets = List[Street]()
        self.of = Dict[String, Int]()
        self.levels = List[List[UInt32]]()
        self.next = 0
        self.order = List[Int]()
        self.held = 0
        self.room = List[UInt8](length=1 << 20, fill=0)
        var total = 0
        for level in range(p.LEVELS):
            var side = p.SIDE >> level
            self.levels.append(List[UInt32](length=side * side, fill=0))
            total += side * side
        self.map = device.buffer(total)
        for name in ["/bin", "/workspace", "/usr/include", "/usr/lib", "/usr/share", "/etc"]:
            self.streets.append(Street(String(name), List[Int](), 0, 0, 0, 0))
        for line in listed.split("\n"):
            var words = line.split(" ")
            if len(words) < 3:
                continue
            var whole = String(line)
            var path = String(whole[byte = words[0].byte_length() + words[1].byte_length() + 2 : whole.byte_length()])
            self._add(Lot(path^, Int(words[0]), Int(words[1])))
        self._lay()

    def _add(mut self, var lot: Lot) raises:
        var street = street_of(lot.path)
        self.of[lot.path] = len(self.lots)
        self.held += lot.size
        for ref one in self.streets:
            if one.name == street:
                one.lots.append(len(self.lots))
        self.lots.append(lot^)

    def find(self, path: String) -> Int:
        var found = self.of.get(path, -1)
        if found < 0 and path.startswith("/bin/"):
            found = self.of.get("/usr" + path, -1)
        return found

    def street(self, folder: String) -> Int:
        for i in range(len(self.streets)):
            if folder == self.streets[i].name or folder.startswith(self.streets[i].name + "/"):
                return i
        return -1

    # Where they lie

    def _lay(mut self) raises:
        """Programs in front, what is one's own beside them, behind them what they read."""
        var weight = List[Float64]()
        for ref street in self.streets:
            var sum = 0.0
            for i in street.lots:
                sum += self.lots[i].weight
            weight.append(sum)
        var all = 0.0
        for one in weight:
            all += one
        var gap = 6
        var side = p.SIDE - 2 * gap
        var front = Int(min(max((weight[0] * 1.5 + weight[1]) / max(all, 1.0), 0.36), 0.5) * Float64(side))
        var own = side * 22 // 100
        self._street(0, gap, p.SIDE - gap - front, side - own - gap, front)
        self._street(1, p.SIDE - gap - own, p.SIDE - gap - front, own, front)
        var back = side - front - gap
        var x = gap
        var behind = max(weight[2] + weight[3] + weight[4] + weight[5], 1.0)
        var last = 2
        for i in range(2, 6):
            last = i if self.streets[i].lots else last
        for i in range(2, 6):
            if not self.streets[i].lots:
                continue
            var wide = p.SIDE - gap - x if i == last else max(Int(Float64(side - 3 * gap) * weight[i] / behind), 60)
            self._street(i, x, gap, wide, back)
            x += wide + gap

    def _street(mut self, which: Int, x: Int, z: Int, wide: Int, deep: Int) raises:
        self.streets[which].x = x
        self.streets[which].z = z
        self.streets[which].wide = wide
        self.streets[which].deep = deep
        var order = self.streets[which].lots.copy()
        # Large and small mixed, so that what runs stands all over the street; the same each time.
        def before(a: Int, b: Int) {imm self} -> Bool:
            return self.lots[a].mixed < self.lots[b].mixed
        sort(order, before)
        self._split(order, 0, len(order), x, z, wide, deep)
        for i in order:
            self.order.append(i)

    def _split(mut self, order: List[Int], first: Int, last: Int, x: Int, z: Int, wide: Int, deep: Int):
        """Two halves of about the same weight, side by side the longer way, until each is one file."""
        if last <= first or wide < 1 or deep < 1:
            return
        if last - first == 1:
            ref lot = self.lots[order[first]]
            lot.x = x
            lot.z = z
            lot.wide = wide
            lot.deep = deep
            return
        var sum = 0.0
        for i in range(first, last):
            sum += self.lots[order[i]].weight
        var half = 0.0
        var middle = first
        while middle < last - 1 and (middle == first or half + self.lots[order[middle]].weight / 2 < sum / 2):
            half += self.lots[order[middle]].weight
            middle += 1
        if wide >= deep:
            var part = min(max(Int(Float64(wide) * half / sum + 0.5), 1), max(wide - 1, 1))
            self._split(order, first, middle, x, z, part, deep)
            self._split(order, middle, last, x + part, z, wide - part, deep)
        else:
            var part = min(max(Int(Float64(deep) * half / sum + 0.5), 1), max(deep - 1, 1))
            self._split(order, first, middle, x, z, wide, part)
            self._split(order, middle, last, x, z + part, wide, deep - part)

    def write(mut self, path: String, size: Int) raises -> Bool:
        """A file of one's own as it is now: a new one gets a lot, and the others there make room."""
        if street_of(path) != "/workspace" or path.startswith("/tmp/dolly-") or path.startswith("/dev/"):
            return False
        var i = self.of.get(path, -1)
        if i >= 0 and self.lots[i].size == size:
            return False
        if i < 0:
            self._add(Lot(path, size, 0 if path.endswith(".out") else 1))
        else:
            self.held += size - self.lots[i].size
            self.lots[i].size = size
            self.lots[i].weight = weight_of(size)
        ref street = self.streets[1]
        var x = street.x
        var z = street.z
        var wide = street.wide
        var deep = street.deep
        for row in range(z, z + deep):
            for column in range(x, x + wide):
                self.levels[0][row * p.SIDE + column] = 0
        var before = self.order.copy()
        self._street(1, x, z, wide, deep)
        self.order = before^
        var all = self.streets[1].lots.copy()
        for one in all:
            self.light(one)
        self.send()
        return True

    # Their lights

    def pending(self) -> Bool:
        return self.next < len(self.order)

    def read(mut self) raises:
        """The next lot's bytes into the map."""
        self.light(self.order[self.next])
        self.next += 1
        if self.next == len(self.order):
            self.send()

    def light(mut self, which: Int) raises:
        ref lot = self.lots[which]
        if lot.wide < 1 or lot.deep < 1:
            return
        var ink = hue(lot.kind)
        var rim = 1 if lot.wide > 5 and lot.deep > 5 else 0
        var across = max(lot.wide - 1 - 2 * rim, 1)
        var cells = across * max(lot.deep - 1 - 2 * rim, 1)
        var sums = List[Int](length=cells, fill=0)
        var counts = List[Int](length=cells, fill=0)
        try:
            var file = File.open(lot.path, READ | CLOSE_ON_EXEC)
            var at = 0
            while at < lot.size:
                var got = file.read_at(Span(self.room), at)
                if got <= 0:
                    break
                var i = 0
                while i < got:  # As far as this light reaches.
                    var cell = min((at + i) * cells // lot.size, cells - 1)
                    var end = min(max(((cell + 1) * lot.size + cells - 1) // cells - at, i + 1), got)
                    var sum = 0
                    var bytes = self.room.unsafe_ptr()
                    counts[cell] += end - i
                    while i + 32 <= end:
                        sum += Int(bytes.unsafe_offset(i).unsafe_load[width=32]().cast[.uint32]().reduce_add())
                        i += 32
                    while i < end:
                        sum += Int(bytes.unsafe_offset(i)[])
                        i += 1
                    sums[cell] += sum
                at += got
        except:
            pass
        for row in range(lot.deep - (1 if lot.deep > 1 else 0)):
            for column in range(lot.wide - (1 if lot.wide > 1 else 0)):
                var level: Float64
                if rim and (row == 0 or column == 0 or row == lot.deep - 2 or column == lot.wide - 2):
                    level = 0.13
                else:
                    var cell = min((row - rim) * across + column - rim, cells - 1)
                    var mean = Float64(sums[cell]) / Float64(max(counts[cell], 1)) / 255
                    level = 0.014 + 0.55 * max(mean - 0.12, 0) * max(mean - 0.12, 0) * 2
                self.levels[0][(lot.z + row) * p.SIDE + lot.x + column] = packed(ink[0] * level, ink[1] * level, ink[2] * level)

    def send(mut self) raises:
        """The map with its coarser levels, to the device."""
        var from_ = 0
        for level in range(p.LEVELS):
            var side = p.SIDE >> level
            if level:
                ref fine = self.levels[level - 1]
                var out = List[UInt32](length=side * side, fill=0)
                for z in range(side):
                    for x in range(side):
                        var red = 0.0
                        var green = 0.0
                        var blue = 0.0
                        for k in range(4):
                            var word = fine[(2 * z + (k >> 1)) * side * 2 + 2 * x + (k & 1)]
                            var r = Float64(Int(word & 255)) / 255
                            var g = Float64(Int(word >> 8 & 255)) / 255
                            var b = Float64(Int(word >> 16 & 255)) / 255
                            red += r * r / 4
                            green += g * g / 4
                            blue += b * b / 4
                        out[z * side + x] = packed(red, green, blue)
                self.levels[level] = out^
            self.device.write(self.map, from_, self.levels[level].unsafe_ptr().as_imm(), side * side)
            from_ += side * side
