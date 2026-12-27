"""The house as a model of itself in each of its rooms: how it stands on the floor there or is held before the eye,
and the way of the eye into it, which is the way into the house."""

from sheet import CUT, PLINTH, WALL, walls_of
from space import Turn, Vec, length, vec
from std.math import cos, exp, log, pi, sin


@fieldwise_init
struct Pose(Copyable, Movable):
    var at: Vec  # The middle of its foot, told from the room's middle.
    var small: Float32  # Its size to the house's; 0: there is none.
    var turned: Float32

    @staticmethod
    def none() -> Self:
        return Self(vec(0, 0, 0), 0, 0)


def _eased(t: Float32) -> Float32:
    return t * t * t * (t * (t * 6 - 15) + 10)


struct Doll(Movable):
    var held: Bool  # Before the eye, or it stands on the floor;
    var part: Float32  # and how far it is on its way there.
    var turn: Float32  # A hand has turned it so.
    var pose: Pose
    var rest: Pose
    var middle: Vec  # The middle of its foot in the house, told from the first room's middle.
    var into: Int  # The room the eye is on its way into through the model, -1 none,
    var gone: Float32  # how far,
    var inside: Bool  # and whether it is in the house itself by now.
    var way: Vec  # Where it began, told from the seat there, in the house's measure,
    var looked: Turn  # and how it looked.
    var goal: Turn

    def __init__(out self):
        self.held = False
        self.part = 0
        self.turn = 0
        self.pose = Pose.none()
        self.rest = Pose.none()
        self.middle = vec(0, 0, 0)
        self.into = -1
        self.gone = 0
        self.inside = False
        self.way = vec(0, 0, 0)
        self.looked = Turn.none()
        self.goal = Turn.none()

    def stand(mut self, width: Int, height: Int, columns: Int, floors: Int, floor: Float32, far: Float32, yaw: Float32):
        """Where it is now, in a room of the screen's WIDTH and HEIGHT, for an eye that looks along YAW from its seat."""
        var h = Float32(height)
        var walls = walls_of(width, height)
        var wide = Float32(columns) * (2 * walls.sides + WALL * h)
        var high = Float32(floors) * (walls.roof - floor + WALL * h) + PLINTH * h
        self.middle = vec(wide / 2 - walls.sides - WALL * h / 2, floor - PLINTH * h, (CUT * h + walls.front) / 2)
        var seat = vec(0, 0, far)
        var aside: Float32 = -0.5
        self.rest = Pose(seat + Turn.of(aside, 0).of_vec(vec(0, 0, -far * 1.25)), min(h * 0.42 / wide, h * 0.24 / high), aside + 0.35)
        self.rest.at[1] = floor
        var near: Float32 = 0.6
        var small = min(min(h * 1.3, Float32(width) * 0.90) / wide, h * 0.74 / high) * near
        var e = _eased(self.part)
        var before = seat + Turn.of(yaw, 0).of_vec(vec(0, 0, -far * near - (CUT * h - walls.front) / 2 * small))  # Its front there.
        before[1] = -high * small / 2 - h * 0.035
        self.pose = Pose(
            self.rest.at * (1 - e) + before * e, exp(log(self.rest.small) * (1 - e) + log(small) * e),
            self.rest.turned * (1 - e) + (yaw + (Float32(0.2) if width > height else Float32(0.04)) + self.turn) * e,
        )

    def step(mut self, dt: Float32) -> Bool:
        var to: Float32 = 1 if self.held else 0
        if self.part == to:
            return False
        self.part = min(self.part + dt / 0.45, to) if to > self.part else max(self.part - dt / 0.35, to)
        return True

    def of_house(self, at: Vec) -> Vec:
        """A point of the house, told from its first room's middle, in the model."""
        return self.pose.at + Turn.of(self.pose.turned, 0).of_vec(at - self.middle) * self.pose.small

    def in_house(self, at: Vec) -> Vec:
        """A point of the room in the house, as if the model were it."""
        return Turn.of(-self.pose.turned, 0).of_vec(at - self.pose.at) * (1 / self.pose.small) + self.middle

    def dive(mut self, room: Int, seat: Vec, eye: Vec, turn: Turn, yaw: Float32):
        """The eye on its way to the SEAT of the ROOM, told from the first room's middle."""
        self.into = room
        self.gone = 0
        self.inside = False
        self.way = self.in_house(eye) - seat
        self.looked = Turn.of(-self.pose.turned, 0) * turn
        self.goal = Turn.of(yaw, 0)

    def on_its_way(self, h: Float32) -> Tuple[Vec, Turn]:
        """The eye told from the seat it goes to, and how it looks: a way that halves what is left, again and again."""
        var e = _eased(self.gone)
        var steep = log(max(length(self.way) / (h * 0.5), Float32(2)))
        var left = (exp(-steep * e) - exp(-steep)) / (1 - exp(-steep))
        var by = self.looked.toward(self.goal)
        var angle = length(by)
        var turn = self.looked.copy()
        if angle > 1e-4:
            turn = (Turn.about(by * (1 / angle), angle * e) * self.looked).whole()
        return (self.way * left, turn)
