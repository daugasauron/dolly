"""What happened: the tapes of a command's programs read as programs, files, pipes and bytes, and the time it is shown in."""

from std.collections import Dict
from std.memory import bitcast

comptime EXIT = 5
comptime READ = 16
comptime WRITE = 17
comptime CLOSE = 18
comptime SEEK = 19
comptime DUP = 22
comptime PIPE = 23
comptime READ_DIRECTORY = 24
comptime PREAD = 25
comptime PWRITE = 29
comptime OPEN = 32
comptime STAT = 33
comptime REMOVE = 35
comptime RENAME = 36
comptime LINK = 37
comptime WHERE = 40
comptime GO = 41
comptime TERMINAL = 50
comptime SLEEP = 53
comptime POLL = 54
comptime EXEC = 61
comptime STARTED = 0x100 | EXEC  # EXEC with an empty request: a new program reads the signal state it was started with.
comptime SPAWN = 64
comptime WAIT = 65
comptime HTTP = 80  # The door: ask, listen, leave off, send a body.
comptime BEGUN = 0x40000000
comptime PICTURE = 0x20000001
comptime START = 0x20000002
comptime ASK = 0x20000003
comptime OWN = 0x20000004
comptime UNSEEN = 1 << 40  # Set on a call while it is told: it is not shown. The next telling decides anew.

comptime FILE = 0  # What a descriptor stands for.
comptime READS = 1  # A pipe's end that is read.
comptime WRITES = 2
comptime SCREEN = 3
comptime ELSE = 4
comptime LOAD = 5  # A carry only: a program's own file into its memory.
comptime NET = 6
comptime SIGNAL = 7  # A carry only: a signal to a program.

comptime CELLS = 4096


@fieldwise_init
struct Call(Copyable, Movable):
    var body: Int  # The tape while they are gathered.
    var operation: Int
    var from_: Int  # Nanoseconds.
    var to: Int  # 0 while it goes on.
    var result: Int
    var at: Int  # Its bytes: the request's, then the answer's.
    var request: Int
    var answer: Int
    var asked: Int  # The request's whole size.

    def later(mut self, much: Int):
        self.from_ += much
        if self.to:
            self.to += much


@fieldwise_init
struct Picture(Copyable, Movable):
    var time: Int
    var size: Int
    var at: Int
    var piece: Int  # How many bytes a cell is.
    var data: Int  # How many cells are its data, and how many its stack.
    var stack: Int
    var used: Int


@fieldwise_init
struct Thing(Copyable, Movable):
    var kind: Int
    var name: String
    var number: Int  # A pipe's.


struct Body(Copyable, Movable):
    var pid: Int
    var parent: Int
    var name: String
    var path: String
    var line: String
    var from_: Int
    var to: Int  # 0 while it lives.
    var status: Int
    var signal: Int
    var told: Bool  # It tapes its calls.
    var began: Int  # When its first call came, 0 before.
    var stack: Int  # Where its stack begins and ends.
    var stack_end: Int
    var pictures: List[Picture]
    var last: List[UInt8]  # Its memory as last seen before this command.
    var last_picture: Picture
    var holds: Dict[Int, Int]
    var slot: Int
    var own: Int
    var own_before: Int  # What its taping took by the end of the last command.
    var calls: Int
    var left_out: Int
    var folder: String  # Where it works.

    def __init__(out self, pid: Int, parent: Int, path: String, from_: Int):
        self.pid = pid
        self.parent = parent
        self.path = path
        self.name = base(path)
        self.line = String()
        self.from_ = from_
        self.to = 0
        self.status = 0
        self.signal = 0
        self.told = False
        self.began = 0
        self.stack = 0
        self.stack_end = 0
        self.pictures = List[Picture]()
        self.last = List[UInt8]()
        self.last_picture = Picture(0, 0, 0, 1, 0, 0, 0)
        self.holds = Dict[Int, Int]()
        self.slot = -1
        self.own = 0
        self.own_before = 0
        self.calls = 0
        self.left_out = 0
        self.folder = "/workspace"


@fieldwise_init
struct Carry(Copyable, Movable):
    """Bytes brought from one place to another by a call."""

    var kind: Int
    var body: Int
    var thing: Int
    var inward: Bool  # Into the program.
    var from_: Int
    var to: Int
    var at: Int
    var kept: Int
    var size: Int
    var call: Int


@fieldwise_init
struct Rest(Copyable, Movable):
    """A program that waits: from when to when, and for what."""

    var body: Int
    var from_: Int
    var to: Int
    var operation: Int
    var thing: Int


struct Pipe(Copyable, Movable):
    var writer: Int
    var reader: Int
    var from_: Int
    var text: List[UInt8]
    var wrote: List[Tuple[Int, Int]]  # When, and how much by then.
    var took: List[Tuple[Int, Int]]
    var size: Int
    var out: Int

    def __init__(out self, from_: Int):
        self.writer = -1
        self.reader = -1
        self.from_ = from_
        self.text = List[UInt8]()
        self.wrote = List[Tuple[Int, Int]]()
        self.took = List[Tuple[Int, Int]]()
        self.size = 0
        self.out = 0


def joined(folder: String, path: String) -> String:
    """A path from the root, without . and .. in it."""
    var whole = path if path.startswith("/") else String(folder, "/", path)
    var parts = List[String]()
    for part in whole.split("/"):
        if part == "..":
            if parts:
                _ = parts.pop()
        elif part and String(part) != ".":
            parts.append(String(part))
    var out = String()
    for part in parts:
        out += String("/", part)
    return out if out else String("/")


def base(path: String) -> String:
    var bytes = path.as_bytes()
    var from_ = 0
    for i in range(len(bytes)):
        if bytes[i] == 47 and i + 1 < len(bytes):
            from_ = i + 1
    return String(from_utf8_lossy=bytes[from_:])


def word(bytes: List[UInt8], at: Int) -> Int:
    return Int(bytes[at]) | Int(bytes[at + 1]) << 8 | Int(bytes[at + 2]) << 16 | Int(bytes[at + 3]) << 24


def long_word(bytes: List[UInt8], at: Int) -> Int:
    return word(bytes, at) | word(bytes, at + 4) << 32


struct Story(Movable):
    var held: List[List[UInt8]]  # What of each tape is not yet a whole record.
    var pids: List[Int]
    var behind: List[Int]  # How far each tape's clock is, in nanoseconds: every program reads one of its own.
    var bytes: List[UInt8]
    var calls: List[Call]
    var asked: List[Tuple[Int, Int, String]]  # Programs to be taped before they start: the tape, its count, the path.
    var before: List[Body]  # What lived already as the command began, and what they held.
    var things_before: List[Thing]
    var things: List[Thing]
    var bodies: List[Body]
    var carries: List[Carry]
    var rests: List[Rest]
    var pipes: List[Pipe]
    var net: Int  # The last thing asked of the door, -1 for none, and when the door said no.
    var refused: Int
    var refusal: Int  # Why, as errno.
    var shell: Int  # The pid of the shell in the terminal, 0 where a tape is played.
    var prompt: Int  # When the shell asked for its next line, 0 for not yet.
    var made: List[Tuple[Int, String, Int]]  # Files written: when, which, how many bytes by then.
    var from_: Int
    var to: Int
    var knots: List[Tuple[Int, Float64]]  # Real nanoseconds, and shown seconds.
    var changed: Bool
    var slots: Int

    def __init__(out self):
        self.held = List[List[UInt8]]()
        self.pids = List[Int]()
        self.behind = List[Int]()
        self.bytes = List[UInt8]()
        self.calls = List[Call]()
        self.asked = List[Tuple[Int, Int, String]]()
        self.before = List[Body]()
        self.things_before = List[Thing]()
        self.things = List[Thing]()
        self.bodies = List[Body]()
        self.carries = List[Carry]()
        self.rests = List[Rest]()
        self.pipes = List[Pipe]()
        self.net = -1
        self.refused = 0
        self.shell = 0
        self.prompt = 0
        self.refusal = 0
        self.made = List[Tuple[Int, String, Int]]()
        self.from_ = 0
        self.to = 0
        self.knots = List[Tuple[Int, Float64]]()
        self.changed = False
        self.slots = 1

    # Reading

    def add(mut self, tape: Int, pid: Int, piece: Span[UInt8, _]):
        while len(self.held) <= tape:
            self.held.append(List[UInt8]())
            self.pids.append(0)
            self.behind.append(0)
        self.pids[tape] = pid
        var bytes = self.held[tape].copy()
        for byte in piece:
            bytes.append(byte)
        var at = 0
        while at + 48 <= len(bytes):
            var size = word(bytes, at + 4)
            if size < 48 or at + size > len(bytes):
                break
            var call = Call(
                tape, word(bytes, at), long_word(bytes, at + 8), long_word(bytes, at + 16), long_word(bytes, at + 24), len(self.bytes),
                word(bytes, at + 36), word(bytes, at + 40), word(bytes, at + 32),
            )
            if call.operation & ~BEGUN == EXEC and call.request == 0:
                call.operation ^= STARTED ^ EXEC
            for i in range(at + 48, at + 48 + call.request + call.answer):
                self.bytes.append(bytes[i])
            if call.operation == ASK:
                self.asked.append((tape, call.result, String(from_utf8_lossy=Span(self.bytes)[call.at : call.at + call.request])))
            if call.from_ > 0:
                call.later(self.behind[tape])
                self.calls.append(call^)
            at += size
        self.held[tape] = List[UInt8](Span(bytes)[at:])
        self.changed = True

    # Telling

    def command(mut self, now: Int) raises:
        """A new command begins: what lives goes on, the rest is forgotten."""
        self.before.clear()
        self.things_before = self.things.copy()
        for ref body in self.bodies:
            if body.to == 0 and not self.left(body):
                var kept = body.copy()
                if kept.pictures:
                    var last = kept.pictures[len(kept.pictures) - 1].copy()
                    kept.last = List[UInt8](Span(self.bytes)[last.at : last.at + 2 * CELLS])
                    kept.last_picture = last^
                kept.pictures.clear()
                kept.own_before += kept.own
                kept.own = 0
                kept.calls = 0
                kept.left_out = 0
                self.before.append(kept^)
        self.calls.clear()
        self.bytes.clear()
        self.from_ = now
        self.to = now
        self.changed = True
        self.tell()

    def done(self) -> List[Int]:
        """The tapes of programs that have ended."""
        var out = List[Int]()
        for tape in range(len(self.pids)):
            for ref body in self.bodies:
                if body.pid == self.pids[tape] and (body.to or self.left(body)):
                    out.append(tape)
                    break
        return out^

    def left(self, body: Body) -> Bool:
        """Whether it is a shell another has followed."""
        return self.shell != 0 and body.parent == 0 and body.name == "slop" and body.pid != self.shell

    def of(self, pid: Int) -> Int:
        for i in range(len(self.bodies) - 1, -1, -1):
            if self.bodies[i].pid == pid and self.bodies[i].to == 0:
                return i
        for i in range(len(self.bodies) - 1, -1, -1):
            if self.bodies[i].pid == pid:
                return i
        return -1

    def held_by(self, body: Int, descriptor: Int) -> Int:
        return self.bodies[body].holds.get(descriptor, -1)

    def text(self, at: Int, size: Int) -> String:
        return String(from_utf8_lossy=Span(self.bytes)[at : at + size])

    def new_thing(mut self, kind: Int, name: String, number: Int = 0) -> Int:
        self.things.append(Thing(kind, name, number))
        return len(self.things) - 1

    def body_of(mut self, call: Call) raises -> Int:
        """The program of a call; one that nobody told of is taken up where it is met."""
        var pid = self.pids[call.body]
        var i = self.of(pid)
        if i < 0:
            var body = Body(pid, 0, "?" if self.bodies and pid != self.shell else "/bin/slop", call.from_)
            var screen = self.new_thing(SCREEN, "terminal")
            for k in range(3):
                body.holds[k] = screen
            i = len(self.bodies)
            self.bodies.append(body^)
        return i

    def one_time(mut self) -> Bool:
        """Puts the clock right of a program that seems to have called before it was started; whether there was one."""
        var first = List[Int](length=len(self.pids), fill=0)
        for ref call in self.calls:
            if first[call.body] == 0 or call.from_ < first[call.body]:
                first[call.body] = call.from_
        var changed = False
        for n in range(len(self.calls)):
            if self.calls[n].operation & ~UNSEEN != SPAWN or self.calls[n].result < 8:
                continue
            var pid = word(self.bytes, self.calls[n].at + self.calls[n].request)
            var started = self.calls[n].from_
            for tape in range(len(self.pids)):
                if self.pids[tape] == pid and first[tape] and first[tape] <= started:
                    var much = started + 1_000 - first[tape]
                    self.behind[tape] += much
                    first[tape] += much
                    for ref call in self.calls:
                        if call.body == tape:
                            call.later(much)
                    changed = True
        return changed

    def tell(mut self) raises:
        """All of it anew from the calls: who lived, held what, brought what where and waited for what."""
        self.changed = False
        self.bodies = self.before.copy()
        self.things = self.things_before.copy()
        self.carries.clear()
        self.rests.clear()
        self.pipes.clear()
        self.made.clear()
        self.net = -1
        self.refused = 0
        self.prompt = 0
        self.refusal = 0
        for ref thing in self.things:
            if thing.kind == READS or thing.kind == WRITES:
                while len(self.pipes) <= thing.number:
                    self.pipes.append(Pipe(self.from_))
        while self.one_time():
            pass
        def earlier(a: Call, b: Call) {} -> Bool:
            return a.from_ < b.from_
        sort[stable=True](self.calls, earlier)  # A browser's clock gives several calls one time: a program's stay in their order.
        if self.from_ == 0 and self.calls:
            self.from_ = self.calls[0].from_
        var open_calls = Dict[Int, Int]()  # A tape's call that is said to have begun.
        self.to = self.from_
        for ref call in self.calls:
            call.operation &= ~UNSEEN
        for n in range(len(self.calls)):
            var call = self.calls[n].copy()
            var i = self.body_of(call)
            if self.bodies[i].parent == 0 and self.bodies[i].name == "slop" and self.prompted(i, n, call):
                self.calls[n].operation |= UNSEEN
                continue
            self.to = max(self.to, max(call.from_, call.to))
            self.bodies[i].told = True
            if call.operation == START:
                self.bodies[i].began = call.from_
                self.bodies[i].stack = long_word(self.bytes, call.at)
                self.bodies[i].stack_end = long_word(self.bytes, call.at + 8)
                continue
            if call.operation == PICTURE:
                var piece = max(long_word(self.bytes, call.at), 1)
                var data = long_word(self.bytes, call.at + 8)
                var low = long_word(self.bytes, call.at + 16)
                var high = long_word(self.bytes, call.at + 24)
                var stack = self.bodies[i].stack_end - low
                self.bodies[i].pictures.append(Picture(call.from_, call.result, call.at + 32, piece, (data + piece - 1) // piece, (stack + piece - 1) // piece, data + high - low))
                continue
            if call.operation == OWN:
                self.bodies[i].own = max(self.bodies[i].own, call.result - self.bodies[i].own_before)
                self.bodies[i].left_out = max(self.bodies[i].left_out, call.asked)
                continue
            if call.operation == ASK:
                continue
            if call.operation & BEGUN:
                # Its own record follows when it is over; until then it lasts.
                var whole = False
                for k in range(n + 1, min(n + 40, len(self.calls))):
                    ref other = self.calls[k]
                    if other.body == call.body and other.operation & 0x20000000 == 0:
                        whole = other.operation == call.operation & ~BEGUN and other.from_ - call.from_ < 100_000_000
                        break
                call.operation &= ~BEGUN
                if whole and call.operation != EXIT:
                    self.calls[n].operation |= UNSEEN
                    continue
            else:
                self.bodies[i].calls += 1
            self.happen(n, i, call)
        self.stand()
        self.time()

    def prompted(mut self, i: Int, n: Int, call: Call) -> Bool:
        """Whether the shell has asked for its next line by then, and got no key at once: what follows is the next command's."""
        if self.prompt:
            return True
        if call.operation & ~BEGUN != TERMINAL or call.request < 4 or word(self.bytes, call.at) != 1 or call.from_ <= self.from_:
            return False
        if call.operation & BEGUN:
            for k in range(n + 1, len(self.calls)):
                if self.calls[k].body == call.body and self.calls[k].operation == TERMINAL:
                    return False  # It got its key: that call's own record says when.
        elif call.to - call.from_ < 20_000_000:
            return False
        self.prompt = call.from_
        self.to = max(self.to, call.from_)
        self.rests.append(Rest(i, call.from_, 0, TERMINAL, -1))
        return True

    def placed(self, i: Int, descriptor: Int, path: String) raises -> String:
        """What a program calls a path, from the root: it may count from a folder it holds open."""
        if descriptor in self.bodies[i].holds:
            ref thing = self.things[self.bodies[i].holds[descriptor]]
            if thing.kind == FILE:
                return joined(thing.name, path)
        return joined(self.bodies[i].folder, path)

    def size_by_now(self, path: String) -> Int:
        for k in range(len(self.made) - 1, -1, -1):
            if self.made[k][1] == path:
                return self.made[k][2]
        return 0

    def struck(mut self, n: Int, i: Int, when: Int):
        """A signal ended the program: it came just before."""
        if self.bodies[i].signal:
            self.carries.append(Carry(SIGNAL, i, -1, True, when - 300_000, when, 0, 0, self.bodies[i].signal, n))

    def happen(mut self, n: Int, i: Int, call: Call) raises:
        var at = call.at
        var answer = call.at + call.request
        var end = call.to if call.to else 0
        var op = call.operation
        if op == EXIT:
            self.bodies[i].to = call.from_
            self.bodies[i].status = word(self.bytes, at) if call.request >= 8 else 0
            self.bodies[i].signal = word(self.bytes, at + 4) if call.request >= 8 else 0
            self.struck(n, i, call.from_)
        elif op == EXEC and call.request >= 48:
            var size = word(self.bytes, at + 24)
            if call.to == 0 and call.request >= 48 + size:
                self.bodies[i].path = self.text(at + 48, size)
                self.bodies[i].name = base(self.bodies[i].path)
                self.carries.append(Carry(LOAD, i, self.new_thing(FILE, self.text(at + 48, size)), True, call.from_, 0, 0, 0, 0, n))
        elif op == SPAWN and call.request >= 72:
            if call.to == 0:
                return
            var path = self.text(at + 72, min(word(self.bytes, at + 28), call.request - 72))
            if call.result < 8:
                return
            var pid = word(self.bytes, answer)
            var child = Body(pid, self.bodies[i].pid, path, call.from_)
            # A child may have called before its parent was back.
            var known = self.of(pid)
            if known >= 0 and self.bodies[known].path == "?":
                return
            var inherits = word(self.bytes, at + 20)
            for item in self.bodies[i].holds.items():
                if inherits == 2 or (inherits == 1 and item.key < 3):
                    child.holds[item.key] = item.value
            var from_ = at + 72 + word(self.bytes, at + 28)
            var arguments = long_word(self.bytes, at + 32)
            var line = String()
            for k in range(from_, min(from_ + arguments, at + call.request)):
                line += " " if self.bytes[k] == 0 else chr(Int(self.bytes[k])) if self.bytes[k] < 128 else "?"
            child.line = String(line.strip())
            from_ += arguments + long_word(self.bytes, at + 40)
            var folder = word(self.bytes, at + 12)
            child.folder = self.text(from_, folder) if folder > 0 and from_ + folder <= at + call.request else self.bodies[i].folder
            from_ += folder
            for k in range(word(self.bytes, at + 16)):
                if from_ + 8 * k + 8 > at + call.request:
                    break
                var source = word(self.bytes, from_ + 8 * k)
                var target = word(self.bytes, from_ + 8 * k + 4)
                var held = self.held_by(i, source) if source != 0xFFFFFFFF else -1
                if held >= 0:
                    child.holds[target] = held
                elif target in child.holds:
                    _ = child.holds.pop(target)
            for item in child.holds.items():
                ref thing = self.things[item.value]
                if thing.kind == WRITES and item.key == 1:
                    self.pipes[thing.number].writer = len(self.bodies)
                elif thing.kind == READS and item.key == 0:
                    self.pipes[thing.number].reader = len(self.bodies)
            var began = end
            for k in range(n, len(self.calls)):
                if self.calls[k].operation == START and self.pids[self.calls[k].body] == pid:
                    began = self.calls[k].from_
                    break
            self.carries.append(Carry(LOAD, len(self.bodies), self.new_thing(FILE, path), True, call.from_, began, 0, 0, 0, n))
            self.bodies.append(child^)
        elif op == OPEN and call.result >= 8:
            var flags = word(self.bytes, at + 4)
            var path = self.placed(i, word(self.bytes, at), self.text(at + 16, min(word(self.bytes, at + 12), call.request - 16)))
            var kind = FILE
            if path.startswith("/dev/tty") or path == "/dev/console":
                kind = SCREEN
            elif path.startswith("/dev/") or path.startswith("/proc/"):
                kind = ELSE
            var thing = self.new_thing(kind, path)
            self.bodies[i].holds[word(self.bytes, answer)] = thing
            if flags & 2 and kind == FILE and flags & (4 | 16) and not path.endswith("/.slop_history"):
                self.made.append((call.to, path, 0))
        elif op == WHERE and call.result > 0 and call.answer >= call.result and self.bytes[answer] == 47:
            var where = self.text(answer, call.result - (1 if self.bytes[answer + call.result - 1] == 0 else 0))
            self.bodies[i].folder = where^
        elif op == GO and call.result >= 0 and call.request > 16:
            var where = self.placed(i, word(self.bytes, at), self.text(at + 16, min(word(self.bytes, at + 12), call.request - 16)))
            self.bodies[i].folder = where^
        elif op == REMOVE and call.result >= 0 and call.request > 16:
            self.made.append((call.to, self.placed(i, word(self.bytes, at), self.text(at + 16, min(word(self.bytes, at + 12), call.request - 16))), -1))
        elif (op == RENAME or op == LINK) and call.result >= 0 and call.request > 16:
            var long = word(self.bytes, at + 8)
            var old = self.placed(i, word(self.bytes, at), self.text(at + 16, min(long, call.request - 16)))
            var new = self.placed(i, word(self.bytes, at + 4), self.text(at + 16 + long, min(word(self.bytes, at + 12), max(call.request - 16 - long, 0))))
            self.made.append((call.to, new, max(self.size_by_now(old), 0)))
            if op == RENAME:
                self.made.append((call.to, old, -1))
        elif op == PIPE and call.result >= 8:
            self.pipes.append(Pipe(call.from_))
            var reads = self.new_thing(READS, "pipe", len(self.pipes) - 1)
            var writes = self.new_thing(WRITES, "pipe", len(self.pipes) - 1)
            self.bodies[i].holds[word(self.bytes, answer)] = reads
            self.bodies[i].holds[word(self.bytes, answer + 4)] = writes
        elif op == DUP and call.result >= 4:
            var held = self.held_by(i, word(self.bytes, at))
            if held >= 0:
                self.bodies[i].holds[word(self.bytes, answer)] = held
        elif op == CLOSE and call.request >= 4:
            var descriptor = word(self.bytes, at)
            if descriptor in self.bodies[i].holds:
                _ = self.bodies[i].holds.pop(descriptor)
        elif op == READ or op == PREAD or op == READ_DIRECTORY:
            var thing = self.held_by(i, word(self.bytes, at)) if call.request >= 4 else -1
            if call.to == 0 or call.to - call.from_ > 200_000:
                self.rests.append(Rest(i, call.from_, end, op, thing))
            if call.result > 0 and thing >= 0:
                self.carry(n, i, thing, True, call, answer, call.answer, call.result)
        elif op == WRITE or op == PWRITE:
            var thing = self.held_by(i, word(self.bytes, at)) if call.request >= 4 else -1
            if call.to == 0 or call.to - call.from_ > 200_000:
                self.rests.append(Rest(i, call.from_, end, op, thing))
            if call.result >= 8 and thing >= 0 and call.answer >= 8:
                var head = 16 if op == WRITE else 24
                self.carry(n, i, thing, False, call, at + head, max(call.request - head, 0), long_word(self.bytes, answer))
        elif op == WAIT and call.result >= 12:
            var ended = self.of(word(self.bytes, answer))
            if ended >= 0 and self.bodies[ended].to == 0:  # One that did not tape its own end.
                self.bodies[ended].to = call.to
                self.bodies[ended].status = word(self.bytes, answer + 4)
                self.bodies[ended].signal = word(self.bytes, answer + 8)
                self.struck(n, ended, call.to)
            if call.to - call.from_ > 100_000:
                self.rests.append(Rest(i, call.from_, end, op, -1))
        elif op == WAIT or op == POLL or op == SLEEP or op == TERMINAL:
            if (call.to == 0 or call.to - call.from_ > 100_000) and (op != TERMINAL or word(self.bytes, at) == 1):
                self.rests.append(Rest(i, call.from_, end, op, -1))
        elif op == HTTP or op == HTTP + 3:
            if op == HTTP and call.result < 0:
                self.refused = call.to
                self.refusal = -call.result
            if self.net < 0:
                self.net = self.new_thing(NET, "")
            var head = 24 if op == HTTP else 16
            if op == HTTP and call.request > 24:
                var method = word(self.bytes, at + 4)
                var url = word(self.bytes, at + 8)
                var asked = String(from_utf8_lossy=Span(self.bytes)[at + 24 : at + 24 + min(method, call.request - 24)])
                asked += " " + String(from_utf8_lossy=Span(self.bytes)[at + min(24 + method, call.request) : at + min(24 + method + url, call.request)])
                self.net = self.new_thing(NET, asked)
            if call.request > head:
                self.carry(n, i, self.net, False, call, at + head, call.request - head, call.asked - head)
        elif op == HTTP + 1 and call.result >= 32 and call.answer >= 32 and self.net >= 0:
            if word(self.bytes, answer + 12):
                self.refused = call.to
                self.refusal = word(self.bytes, answer + 12)
            if call.result > 32:
                self.carry(n, i, self.net, True, call, answer + 32, call.answer - 32, call.result - 32)

    def carry(mut self, n: Int, i: Int, thing: Int, inward: Bool, call: Call, at: Int, kept: Int, size: Int):
        var kind = self.things[thing].kind
        var number = self.things[thing].number
        if kind == FILE and self.things[thing].name.endswith("/.slop_history"):
            return  # The shell notes the command itself: no part of what it did.
        # A read that waited brings its bytes at its end.
        var from_ = max(call.from_, call.to - 200_000) if inward else call.from_
        var last = len(self.carries) - 1
        while last >= 0 and self.carries[last].body != i:
            last -= 1
        if last >= 0 and kind != SCREEN:
            ref one = self.carries[last]
            if one.thing == thing and one.inward == inward and from_ - one.to < 3_000_000:
                one.to = call.to
                one.size += size
                from_ = -1
        if from_ >= 0:
            self.carries.append(Carry(kind, i, thing, inward, from_, call.to, at, kept, size, n))
        if kind == WRITES:
            ref pipe = self.pipes[number]
            pipe.writer = i
            for k in range(kept):
                pipe.text.append(self.bytes[at + k])
            pipe.size += size
            pipe.wrote.append((call.to, pipe.size))
        elif kind == READS:
            ref pipe = self.pipes[number]
            pipe.reader = i
            pipe.out += size
            pipe.took.append((call.to, pipe.out))
        elif kind == FILE and not inward:
            var by_then = size + max(self.size_by_now(self.things[thing].name), 0)
            self.made.append((call.to, self.things[thing].name, by_then))

    def stand(mut self):
        """Each program a place in the round, from the left, free again when it has ended and another needs it."""
        self.slots = 1
        for i in range(len(self.bodies)):
            if self.bodies[i].slot >= 0:
                self.slots = max(self.slots, self.bodies[i].slot + 1)
                continue
            if self.bodies[i].name == "slop" and self.bodies[i].parent == 0:
                self.bodies[i].slot = -2  # The shell has its own place.
                continue
            if self.bodies[i].slot == -2:
                continue
            var slot = 0
            while True:
                var free = True
                for k in range(len(self.bodies)):
                    if k != i and self.bodies[k].slot == slot and (self.bodies[k].to == 0 or self.bodies[k].to + 200_000 > self.bodies[i].from_):
                        free = False
                if free:
                    break
                slot += 1
            self.bodies[i].slot = slot
            self.slots = max(self.slots, slot + 1)

    # The time it is shown in

    def time(mut self):
        """Real time stretched: what an eye must follow gets long enough, a quiet stretch is cut short, the order stays."""
        var needs = List[Tuple[Int, Int, Float64]]()
        for ref one in self.carries:
            var long = 1.1 if one.kind == LOAD else (0.9 if one.kind == SCREEN or one.kind == SIGNAL else ((0.3 if one.inward and one.size > 4096 else 1.5) if one.kind == FILE else (2.4 if one.kind == READS else 0.7)))
            var end = one.to if one.to else one.from_ + 500_000
            needs.append((one.from_, max(end, one.from_ + 2_000), long))
        for ref body in self.bodies:
            if body.to:
                needs.append((body.to, body.to + 40_000, 0.7))
        var before = List[Int](length=len(self.pids), fill=-1)  # Each tape's call before: the same again goes by quickly.
        for ref call in self.calls:
            if call.operation < 0x20000000:
                needs.append((call.from_, max(call.to, call.from_ + 1_000), 0.05 if before[call.body] != call.operation else 0.015))
                before[call.body] = call.operation
        def earlier(a: Tuple[Int, Int, Float64], b: Tuple[Int, Int, Float64]) {} -> Bool:
            return a[0] < b[0]
        sort(needs, earlier)
        var total = 0.0
        for one in needs:
            total += one[2]
        var pace = min(1.0, 20 / max(total, 0.001)) if total > 20 else 1.0
        var ends = List[Int]()
        for one in needs:
            ends.append(one[0])
            ends.append(one[1])
        ends.append(self.from_)
        ends.append(self.to)
        sort(ends)
        self.knots.clear()
        var shown = 0.0
        var next = 0
        var active = List[Int]()
        var last = self.from_
        self.knots.append((last, 0.0))
        for end in ends:
            if end <= last:
                while next < len(needs) and needs[next][0] <= last:
                    active.append(next)
                    next += 1
                continue
            var density = 0.0
            var k = 0
            while k < len(active):
                var need = needs[active[k]]
                if need[1] <= last:
                    _ = active.pop(k)
                    continue
                density = max(density, need[2] / Float64(need[1] - need[0]))
                k += 1
            var real = Float64(end - last)
            # What nothing is needed for: a thousandth of its speed, and never more than a second and a bit.
            var quiet = min(real * 1e-9 * 400, min(0.25 + real * 1e-9, 2.5))
            shown += max(density * real, quiet) * pace
            self.knots.append((end, shown))
            last = end
            while next < len(needs) and needs[next][0] <= last:
                active.append(next)
                next += 1

    def lasts(self) -> Float64:
        return self.knots[len(self.knots) - 1][1] if self.knots else 0

    def shown_at(self, time: Int) -> Float64:
        """When a real moment is shown."""
        var low = 0
        var high = len(self.knots) - 1
        if high < 1 or time <= self.knots[0][0]:
            return 0
        if time >= self.knots[high][0]:
            return self.knots[high][1]
        while high - low > 1:
            var middle = (low + high) // 2
            if self.knots[middle][0] <= time:
                low = middle
            else:
                high = middle
        var a = self.knots[low]
        var b = self.knots[high]
        return a[1] + (b[1] - a[1]) * Float64(time - a[0]) / Float64(max(b[0] - a[0], 1))

    def real_at(self, shown: Float64) -> Int:
        var low = 0
        var high = len(self.knots) - 1
        if high < 1 or shown <= 0:
            return self.from_
        if shown >= self.knots[high][1]:
            return self.knots[high][0]
        while high - low > 1:
            var middle = (low + high) // 2
            if self.knots[middle][1] <= shown:
                low = middle
            else:
                high = middle
        var a = self.knots[low]
        var b = self.knots[high]
        return a[0] + Int(Float64(b[0] - a[0]) * (shown - a[1]) / max(b[1] - a[1], 1e-9))
