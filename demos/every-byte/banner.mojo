"""The running banner: what it says, and its letters where they lie in its memory (glass.wasm writes that out, and takes in what is put there)."""

from std.ffi import external_call
from std.os import getenv, makedirs
from std.os.path import exists

from tina import CREATE, READ_WRITE, TRUNCATE, File

comptime HOME = "/tmp/glass"
comptime LETTERS = 5


struct Banner(Movable):
    var out: Int32
    var mem: File
    var beat: File
    var hand: File
    var sent: Int  # Bytes of `hand` written.
    var at: Int  # Where its letters lie, 0: not known yet.
    var letters: List[UInt8]
    var asked: List[Int]  # What a hand has put there, -1: nothing since.
    var line: String
    var told: Int  # When it last wrote a line, in ms.
    var put_at: Int  # When a hand's letter went into its memory, 0: it has answered; and how long its answer took.
    var answered: Int

    def __init__(out self) raises:
        makedirs(HOME, exist_ok=True)
        self.mem = File.open(HOME + "/mem", READ_WRITE | CREATE | TRUNCATE)
        self.beat = File.open(HOME + "/beat", READ_WRITE | CREATE | TRUNCATE)
        self.hand = File.open(HOME + "/hand", READ_WRITE | CREATE | TRUNCATE)
        _ = File.open(HOME + "/who", READ_WRITE | CREATE | TRUNCATE)
        self.sent = 0
        self.at = 0
        self.letters = List[UInt8](length=LETTERS, fill=32)
        self.asked = List[Int](length=LETTERS, fill=-1)
        self.line = String()
        self.told = 0
        self.put_at = 0
        self.answered = 0
        var path = getenv("EVERY_BYTE_BANNER") if getenv("EVERY_BYTE_BANNER") else "/usr/bin/banner"
        self.out = external_call["banner_start", Int32](path.as_c_string_span().unsafe_ptr())

    def look(mut self, now: Int) raises -> Bool:
        """Its memory and its lines as they are now; whether it wrote one."""
        if not self.at and exists("/tmp/banner"):
            with open("/tmp/banner", "r") as file:
                var words = file.read().split(" ")
                if len(words) == 2:
                    self.at = Int(words[0])
        if self.at:
            var here = List[UInt8](length=LETTERS, fill=0)
            if self.mem.read_at(Span(here), self.at) == LETTERS:
                for i in range(LETTERS):
                    if self.asked[i] < 0 or Int(here[i]) == self.asked[i]:
                        self.asked[i] = -1
                        self.letters[i] = here[i]
        var said = List[UInt8](length=4096, fill=0)
        var got = external_call["banner_said", Int](self.out, said.unsafe_ptr(), len(said)) if self.out >= 0 else 0
        if got <= 1:
            return False
        var end = got - 1
        while end > 0 and said[end] != 10:
            end -= 1
        var from_ = end
        while from_ > 0 and said[from_ - 1] != 10:
            from_ -= 1
        self.line = String(from_utf8_lossy=Span(said)[from_:end])
        self.told = now
        if self.put_at and String(from_utf8_lossy=Span(self.letters)) in self.line:
            self.answered = now - self.put_at
            self.put_at = 0
        return True

    def put(mut self, letter: Int, value: Int, now: Int) raises:
        """A byte into its memory; it is there before its next look."""
        if not self.at:
            return
        self.letters[letter] = UInt8(value)
        self.asked[letter] = value
        if not self.put_at:
            self.put_at = now
        var bytes = List[UInt8](length=24, fill=0)
        bytes.unsafe_ptr().unsafe_bitcast[UInt64]()[] = UInt64(self.at + letter)
        bytes.unsafe_ptr().unsafe_bitcast[UInt64]().unsafe_offset(1)[] = 1
        bytes[16] = UInt8(value)
        self.sent += self.hand.write_at(Span(bytes), self.sent)
