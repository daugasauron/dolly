"""How the phone is held, from /dev/motion (motion@0): the screen is a hole into the room, and who
looks through it stays where they are while the phone turns. Without the module, a sensor or its
user's leave there is no file, and a finger turns the room alone."""

from std.ffi import external_call
from std.math import exp

from space import Turn, Vec, length, unit, vec
from tina import NONBLOCK, READ, File


struct Tilt(Movable):
    var file: Optional[File]
    var refused: Bool
    var held: Optional[Turn]  # The way it was held at first: straight ahead.
    var to_eye: Vec  # Toward the eye from the screen, in the screen's axes: (0, 0, 1) held as at first.
    var eye: Vec  # As shown, smoothed.
    var to_back: Vec  # Out of the screen, in the axes it had at first: where a camera in the phone looks from.
    var back: Vec

    def __init__(out self):
        self.file = None
        self.refused = False
        self.held = None
        self.to_eye = vec(0, 0, 1)
        self.eye = vec(0, 0, 1)
        self.to_back = vec(0, 0, 1)
        self.back = vec(0, 0, 1)

    def want(mut self, wanted: Bool):
        """Has the file open while the room is shown; the page asks its user when it first opens."""
        if wanted and not self.file and not self.refused:
            try:
                self.file = File.open("/dev/motion", READ | NONBLOCK)
            except:
                self.refused = True
            self.anew()
        elif not wanted and self.file:
            self.file = None
            self.level()

    def anew(mut self):
        """The way it is held next is straight ahead: at first, and after the screen has turned on its side."""
        self.held = None

    def level(mut self):
        self.held = None
        self.to_eye = vec(0, 0, 1)
        self.to_back = vec(0, 0, 1)

    def read(mut self):
        while self.file:
            var line = List[UInt8](length=64, fill=0)
            var count = external_call["read", Int](self.file.value().fd, line.unsafe_ptr(), 64)
            if count == 0:  # The user said no.
                self.file = None
                self.refused = True
                self.level()
            if count <= 0:
                return
            var numbers = List[Float32]()
            var number: Float32 = 0
            var sign: Float32 = 1
            for i in range(count):
                var c = Int(line[i])
                if c == ord("-"):
                    sign = -1
                elif ord("0") <= c <= ord("9"):
                    number = number * 10 + Float32(c - ord("0"))
                else:
                    numbers.append(number * sign / 1000)
                    number = 0
                    sign = 1
            if len(numbers) >= 4:
                self.take(Turn(numbers[0], numbers[1], numbers[2], numbers[3]).whole())

    def take(mut self, turn: Turn):
        """The screen as it is held now, to axes fixed in the world."""
        if not self.held:
            self.held = turn
        ref held = self.held.value()
        self.to_eye = turn.back().of_vec(held.of_vec(vec(0, 0, 1)))
        self.to_back = held.back().of_vec(turn.of_vec(vec(0, 0, 1)))
        # Who sits down or turns away holds it another way for long: in half a minute that is straight ahead.
        var near = held if held.x * turn.x + held.y * turn.y + held.z * turn.z + held.w * turn.w > 0 else Turn(
            -held.x, -held.y, -held.z, -held.w
        )
        var part: Float32 = 1.0 / 1800
        self.held = Turn(
            near.x + (turn.x - near.x) * part, near.y + (turn.y - near.y) * part, near.z + (turn.z - near.z) * part, near.w + (turn.w - near.w) * part
        ).whole()

    def step(mut self, dt: Float32) -> Bool:
        """A still hand's trembling is held back, a turn followed at once; whether it moves."""
        var way = self.to_eye - self.eye
        var far = length(way)
        if far + length(self.to_back - self.back) < 0.0006:
            return False
        var part = 1 - exp(-dt * (5 + 250 * far))
        self.eye = unit(self.eye + way * part)
        self.back = unit(self.back + (self.to_back - self.back) * part)
        return True
