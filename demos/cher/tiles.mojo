"""cher's tiles: each workspace's screen shared among its windows by splits, as Neovim's are. A window
that opens takes half of the one it opens beside, along that one's longer side; one that goes leaves
its place to its neighbour. Numbers and rectangles alone: who the windows are is the desk's."""

from aretha import Rect

comptime WHOLE = 65536  # A split's shares are of this many.
comptime LEAST = WHOLE // 10  # No share is less.


@fieldwise_init
struct Node(Copyable, Movable):
    """A window's tile, or a split between two nodes."""

    var id: UInt64  # The window; 0: a split.
    var workspace: Int  # 0: the node is free.
    var parent: Int  # -1: the workspace's first.
    var first: Int  # The left or upper one of a split,
    var second: Int  # and the right or lower one.
    var across: Bool  # They stand side by side.
    var share: Int  # The first's, of WHOLE.


@fieldwise_init
struct Tile(Copyable, Movable):
    var id: UInt64
    var frame: Rect


def sides(where: String) -> Tuple[Bool, Bool]:
    """Whether a side is across the screen (left, right), and whether it is the first of two."""
    return (where == "left" or where == "right", where == "left" or where == "top")


struct Tiles(Movable):
    var nodes: List[Node]

    def __init__(out self):
        self.nodes = List[Node]()

    def find(self, id: UInt64) -> Int:
        for i in range(len(self.nodes)):
            if self.nodes[i].id == id and self.nodes[i].workspace != 0 and id != 0:
                return i
        return -1

    def holds(self, id: UInt64) -> Bool:
        return self.find(id) >= 0

    def root(self, workspace: Int) -> Int:
        for i in range(len(self.nodes)):
            if self.nodes[i].workspace == workspace and self.nodes[i].parent < 0:
                return i
        return -1

    def _take(mut self, var node: Node) -> Int:
        """The node in a free place."""
        for i in range(len(self.nodes)):
            if self.nodes[i].workspace == 0:
                self.nodes[i] = node^
                return i
        self.nodes.append(node^)
        return len(self.nodes) - 1

    def _split(mut self, at: Int, id: UInt64, across: Bool, first: Bool):
        """The node's place shared with a window's, which is the first of the two or the second."""
        var workspace = self.nodes[at].workspace
        var parent = self.nodes[at].parent
        var leaf = self._take(Node(id, workspace, -1, -1, -1, False, 0))
        var split = self._take(Node(0, workspace, parent, leaf if first else at, at if first else leaf, across, WHOLE // 2))
        self.nodes[leaf].parent = split
        self.nodes[at].parent = split
        if parent >= 0:
            if self.nodes[parent].first == at:
                self.nodes[parent].first = split
            else:
                self.nodes[parent].second = split

    def add(mut self, id: UInt64, workspace: Int, beside: UInt64, across: Bool, first: Bool = False):
        """A window's tile: half of the one it opens beside, or of the workspace where that has none."""
        if self.holds(id):
            return
        var at = self.find(beside)
        if at < 0 or self.nodes[at].workspace != workspace:
            at = self.root(workspace)
        if at < 0:
            _ = self._take(Node(id, workspace, -1, -1, -1, False, 0))
        else:
            self._split(at, id, across, first)

    def to_side(mut self, id: UInt64, workspace: Int, where: String):
        """The window along the whole of one side of the screen, as Neovim's Control-W with H, J, K and L."""
        self.remove(id)
        var side = sides(where)
        var at = self.root(workspace)
        if at < 0:
            self.add(id, workspace, 0, True)
        else:
            self._split(at, id, side[0], side[1])

    def remove(mut self, id: UInt64):
        """The window's tile gone, its neighbour in the place of both."""
        var at = self.find(id)
        if at < 0:
            return
        var split = self.nodes[at].parent
        self.nodes[at].workspace = 0
        if split < 0:
            return
        var other = self.nodes[split].second if self.nodes[split].first == at else self.nodes[split].first
        var parent = self.nodes[split].parent
        self.nodes[other].parent = parent
        if parent >= 0:
            if self.nodes[parent].first == split:
                self.nodes[parent].first = other
            else:
                self.nodes[parent].second = other
        self.nodes[split].workspace = 0

    def swap(mut self, one: UInt64, other: UInt64):
        var a = self.find(one)
        var b = self.find(other)
        if a >= 0 and b >= 0:
            self.nodes[a].id = other
            self.nodes[b].id = one

    def frames(self, workspace: Int, area: Rect) -> List[Tile]:
        """Each window's part of the area."""
        var found = List[Tile]()
        var at = self.root(workspace)
        if at >= 0:
            self._frames(at, area, found)
        return found^

    def _frames(self, at: Int, area: Rect, mut found: List[Tile]):
        ref node = self.nodes[at]
        if node.id != 0:
            found.append(Tile(node.id, area))
            return
        var halves = self._halves(at, area)
        self._frames(node.first, halves[0], found)
        self._frames(node.second, halves[1], found)

    def _halves(self, split: Int, area: Rect) -> Tuple[Rect, Rect]:
        """The area of a split's first and of its second."""
        ref node = self.nodes[split]
        if node.across:
            var width = (area.width * node.share + WHOLE // 2) // WHOLE
            return (Rect(area.x, area.y, width, area.height), Rect(area.x + width, area.y, area.width - width, area.height))
        var height = (area.height * node.share + WHOLE // 2) // WHOLE
        return (Rect(area.x, area.y, area.width, height), Rect(area.x, area.y + height, area.width, area.height - height))

    def _area(self, at: Int, area: Rect) -> Rect:
        """The node's part of its workspace's area."""
        var split = self.nodes[at].parent
        if split < 0:
            return area
        var halves = self._halves(split, self._area(split, area))
        return halves[0] if self.nodes[split].first == at else halves[1]

    def make_room(mut self, id: UInt64, across: Bool, pixels: Int, least: Int, area: Rect) -> Bool:
        """The window's tile at least so many pixels wide, or high, where that leaves its neighbour the
        least; whether it is."""
        var at = self.find(id)
        if at < 0:
            return False
        var now = self._area(at, area)
        if (now.width if across else now.height) >= pixels:
            return True
        while self.nodes[at].parent >= 0:
            var split = self.nodes[at].parent
            if self.nodes[split].across == across:
                var both = self._area(split, area)
                var whole = both.width if across else both.height
                if whole - pixels >= least:
                    var share = (pixels * WHOLE + whole - 1) // whole
                    self.nodes[split].share = share if self.nodes[split].first == at else WHOLE - share
                    return True
            at = split
        return False

    def alone(mut self, id: UInt64, width: Int, height: Int, area: Rect) -> Bool:
        """The window that halved this one's tile sent to halve the largest other, where this one's is
        then at least so large; whether it is."""
        var at = self.find(id)
        if at < 0 or self.nodes[at].parent < 0:
            return False
        var before = self.nodes.copy()
        var workspace = self.nodes[at].workspace
        var split = self.nodes[at].parent
        var other = self.nodes[self.nodes[split].second if self.nodes[split].first == at else self.nodes[split].first].id
        if other != 0:
            self.remove(other)
            var largest = Tile(0, Rect(0, 0, 0, 0))
            for tile in self.frames(workspace, area):
                if tile.id == id:
                    if tile.frame.width < width or tile.frame.height < height:
                        largest = Tile(0, Rect(0, 0, 0, 0))
                        break
                elif tile.frame.width * tile.frame.height > largest.frame.width * largest.frame.height:
                    largest = tile.copy()
            if largest.id != 0:
                self.add(other, workspace, largest.id, largest.frame.width >= largest.frame.height)
                for tile in self.frames(workspace, area):
                    if tile.id == id and tile.frame.width >= width and tile.frame.height >= height:
                        return True
        self.nodes = before^
        return False

    def grow(mut self, id: UInt64, across: Bool, by: Int):
        """The window's part of the nearest split that way larger by `by` of WHOLE, or smaller."""
        var at = self.find(id)
        while at >= 0 and self.nodes[at].parent >= 0:
            var split = self.nodes[at].parent
            if self.nodes[split].across == across:
                var more = by if self.nodes[split].first == at else -by
                self.nodes[split].share = (self.nodes[split].share + more).clamp(LEAST, WHOLE - LEAST)
                return
            at = split

    def learn(mut self, workspace: Int, frames: List[Tile]):
        """The shares as the windows' frames are now: their edges were moved by hand."""
        var at = self.root(workspace)
        if at >= 0:
            _ = self._learn(at, frames)

    def _learn(mut self, at: Int, frames: List[Tile]) -> Tuple[Int, Int]:
        """The node's width and height, its splits' shares set."""
        if self.nodes[at].id != 0:
            for tile in frames:
                if tile.id == self.nodes[at].id:
                    return (tile.frame.width, tile.frame.height)
            return (0, 0)
        var one = self._learn(self.nodes[at].first, frames)
        var other = self._learn(self.nodes[at].second, frames)
        var across = self.nodes[at].across
        var first = one[0] if across else one[1]
        var second = other[0] if across else other[1]
        if first + second > 0:
            self.nodes[at].share = (first * WHOLE // (first + second)).clamp(LEAST, WHOLE - LEAST)
        return (one[0] + other[0], max(one[1], other[1])) if across else (max(one[0], other[0]), one[1] + other[1])


def neighbour(frames: List[Tile], id: UInt64, where: String) -> UInt64:
    """The window next to this one on that side, the one that shares most of the edge; 0: none."""
    var from_ = Rect(0, 0, 0, 0)
    for tile in frames:
        if tile.id == id:
            from_ = tile.frame
    var side = sides(where)
    var found: UInt64 = 0
    var most = 0
    for tile in frames:
        var f = tile.frame
        var touches: Bool
        var shared: Int
        if side[0]:
            touches = f.x + f.width == from_.x if side[1] else f.x == from_.x + from_.width
            shared = min(f.y + f.height, from_.y + from_.height) - max(f.y, from_.y)
        else:
            touches = f.y + f.height == from_.y if side[1] else f.y == from_.y + from_.height
            shared = min(f.x + f.width, from_.x + from_.width) - max(f.x, from_.x)
        if tile.id != id and touches and shared > most:
            most = shared
            found = tile.id
    return found
