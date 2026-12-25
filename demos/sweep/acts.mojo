"""Others at work in the city: a file of lines followed as it grows, `[@SECONDS] WHO r|w|s PATH [SIZE [LINE]]`: WHO read or wrote
the file at PATH, SIZE bytes since, about LINE; `s` says a size alone, `n` a file that is not there yet and how large it
will be, before all else. `# TITLE` is what is shown above, `# since EPOCH` the time of day at 0. With @SECONDS the line
waits for its time, a recording. Or the files that changed in a folder's last days, by nobody's record but the files' own.

All that was done is kept with what it replaced, so the city can be taken to any moment, back as well as on."""

from std.ffi import external_call
from std.math import exp, sqrt
from std.os.path import exists

from space import Vec, vec
from stage import Beam, Stage, Trail
from tina import CLOSE_ON_EXEC, READ, File
from tina.device import ReadWords

comptime TRAIL: Float32 = 16  # Seconds a trail is seen for, in a record shown faster; an agent thinks between two files, and live
comptime LIVE_TRAIL: Float32 = 90  # it is this long.
comptime TOGETHER: Float64 = 1200  # So near in time, two at one file have met.
comptime HOPS = 7  # The most of one's ways between files that are seen.
comptime GAP: Float64 = 900  # Of a stretch of days in which nothing changed, the seconds that are shown.
comptime LANES = 10
comptime RISE: Float32 = 1.6  # Seconds in which a written file's house comes up, and for how long its name stands on it.
comptime NAMED: Float32 = 4
comptime MANY = 30  # So many files that two read say nothing: compilers and their headers.
comptime MOST_STEPS = 9  # Of the files opened for an answer, those that are numbered.


@fieldwise_init
struct Act(Copyable, ImplicitlyCopyable, Movable, TrivialRegisterPassable):
    """One thing done, and what it replaced."""

    var at: Float32  # In shown seconds.
    var clock: Float64  # In the record's.
    var who: Int
    var path: Int
    var wrote: Bool
    var size: Int  # The file's since, -1 not said.
    var line: Int  # 0: not said.
    var had_at: UInt32
    var had_count: UInt32
    var had_size: UInt32


@fieldwise_init
struct Rising(Copyable, ImplicitlyCopyable, Movable, TrivialRegisterPassable):
    """A file that grew as it was written: its house comes up slowly."""

    var path: Int
    var was: Int
    var size: Int
    var at: Float32


@fieldwise_init
struct Said(Copyable, Movable):
    """What one at work said, and of which file."""

    var at: Float32
    var who: Int
    var path: Int
    var text: String


struct Worker(Copyable, Movable):
    """One at work: its column of light stands on the file it is at, and flies to the next."""

    var name: String
    var at: Vec
    var to: Vec
    var last: Int  # Its last act, -1 none yet.

    def __init__(out self, name: String):
        self.name = name
        self.at = vec(0, 0, 0)
        self.to = self.at
        self.last = -1


@fieldwise_init
struct Meeting(Copyable, ImplicitlyCopyable, Movable, TrivialRegisterPassable):
    """Two who were at one file."""

    var path: Int
    var a: Int
    var b: Int
    var wrote: Int  # How many of them wrote it: the first where it was one.
    var clock: Float64


@fieldwise_init
struct Touched(Copyable, ImplicitlyCopyable, Movable, TrivialRegisterPassable):
    """tree.h's tree_touched."""

    var seconds: Float64
    var file: Int32
    var spare: Int32


def hue(i: Int, of: Int) -> Vec:
    """A colour of its own for each, all as bright."""
    var at = Float32(i) / Float32(max(of, 1)) * 6
    var part = vec(0, 0, 0)
    comptime for c in range(3):
        var from_here = abs((at + Float32(c) * 4 + 0) % 6 - 3)
        part[c] = 0.22 + 0.78 * (from_here - 1).clamp(0, 1)
    return part * (1.25 / (0.3 * part.x + 0.59 * part.y + 0.11 * part.z)) * 0.6


def last_part(path: String) -> String:
    var parts = path.split("/")
    return String(parts[len(parts) - 1])


def named(at: Pointer[UInt8, ImmUntrackedOrigin]) -> String:
    """A C string's copy."""
    var length = 0
    while at.unsafe_offset(length)[] != 0:
        length += 1
    return String(StringSlice(unsafe_from_utf8=Span(unsafe_ptr=at, length=length)))


def clock_text(epoch: Float64, form: String) -> String:
    var room = List[UInt8](length=64, fill=0)
    var c = form + "\0"
    var length = Int(external_call["tree_clock", Int32](epoch, c.unsafe_ptr(), room.unsafe_ptr(), Int32(64)))
    return String(from_utf8_lossy=Span(room)[:length])


struct Acts(Movable):
    var file: Optional[File]
    var rest: String  # The beginning of a line whose end has not come.
    var acts: List[Act]  # All that is known, in time's order; the first DONE of them are done in the city.
    var done: Int
    var paths: List[String]
    var files: List[Int]  # Each path's file in the city, -1 none.
    var places: List[Vec]
    var numbers: Dict[String, Int]
    var workers: List[Worker]
    var speed: Float32  # A recording's seconds in one.
    var now: Float32  # Seconds since the start, as shown.
    var head: Float32  # The latest moment there is.
    var recorded: Bool
    var by_files: Bool  # Known from the files' own times alone: each one's last change.
    var paused: Bool
    var trail: Float32
    var said: List[Said]
    var rising: List[Rising]
    var walker: Int  # Who answers a question, -1 none; its way is drawn whole from the act WALKED on.
    var walked: Int
    var looked: Float32
    var watches: Bool  # By asking the files themselves (tree_watch).
    var only: Int  # One at work who is looked at: the others' light is low. -1 none.
    var since: Float64  # The time of day at 0, seconds since 1970; 0 not said.
    var reads: Int
    var writes: Int
    var title: String
    var root: String

    def __init__(out self, path: String, speed: Float32, root: String) raises:
        self.root = root
        self.file = None
        self.rest = String()
        self.acts = List[Act]()
        self.done = 0
        self.paths = List[String]()
        self.files = List[Int]()
        self.places = List[Vec]()
        self.numbers = Dict[String, Int]()
        self.workers = List[Worker]()
        self.speed = speed
        self.now = 0.001
        self.head = 0.001
        self.recorded = False
        self.by_files = False
        self.paused = False
        self.only = -1
        self.trail = LIVE_TRAIL
        self.said = List[Said]()
        self.rising = List[Rising]()
        self.walker = -1
        self.walked = 0
        self.watches = False
        self.looked = 0
        self.since = 0
        self.reads = 0
        self.writes = 0
        self.title = String("at work")
        if path:
            self.file = File.open(path, READ | CLOSE_ON_EXEC)
            _ = self._fill()
            self.in_order()
            if self.recorded:
                self.trail = TRAIL

    def watch(mut self):
        """Instead of a record: whatever changes from now on, a lane for each folder at the top."""
        self.watches = True
        self.by_files = True
        self.title = String("What changes here")
        self.since = Float64(Int(external_call["time", Int](Int(0))))
        external_call["tree_watch", NoneType]()

    def _look(mut self) raises:
        if self.head - self.looked < 0.5:
            return  # New files lay the city out anew: many at once.
        self.looked = self.head
        var room = List[UInt8](length=4096, fill=0)
        var size: UInt32 = 0
        while external_call["tree_watched", Int32](room.unsafe_ptr(), Int32(4096), Pointer(to=size)) != 0:
            var length = 0
            while room[length] != 0:
                length += 1
            var path = String(from_utf8_lossy=Span(room)[:length])
            var slash = path.find("/")
            self.acts.append(Act(self.head, Float64(self.head), self._who(String(path[byte=0:slash]) if slash > 0 else String("here")), self._number(path), True, Int(size), 0, 0, 0, 0))

    def changed_lately(mut self, days: Float32) raises:
        """Instead of a record: which files changed in the last DAYS, a lane for each folder at the top. The city is laid out."""
        var touched = List[Touched](length=200_000, fill=Touched(0, 0, 0))
        var count = Int(external_call["tree_lately", Int32](Float64(days) * 86400, touched.unsafe_ptr(), Int32(len(touched))))
        self.title = String("What changed here in ", Int(days), " days")
        self.recorded = True
        self.by_files = True
        self.trail = TRAIL
        if count == 0:
            return
        var shown: Float64 = 0
        var before: Float64 = touched[0].seconds
        var length: Float64 = 0
        for i in range(count):
            length += min(touched[i].seconds - before, GAP)
            before = touched[i].seconds
        before = touched[0].seconds
        self.since = before
        self.speed = max(Float32(length / 60), Float32(1))
        for i in range(count):
            shown += min(touched[i].seconds - before, GAP)
            before = touched[i].seconds
            var path = named(external_call["tree_path", Pointer[UInt8, ImmUntrackedOrigin]](touched[i].file))
            var slash = path.find("/")
            var who = String(path[byte=0:slash]) if slash > 0 else String("here")
            self.acts.append(Act(Float32(shown / Float64(self.speed)) + 0.001, before - self.since, self._who(who), self._number(path), True, -1, 0, 0, 0, 0))
        self.head = Float32(shown / Float64(self.speed)) + 3
        self.now = self.head
        self.locate()

    def in_order(mut self) raises:
        """The lanes by name; before anything is done."""
        var names = List[String]()
        for worker in self.workers:
            names.append(worker.name)
        sort(names)
        var to = List[Int]()
        for worker in self.workers:
            to.append(names.index(worker.name))
        for i in range(len(self.acts)):
            if self.acts[i].who >= 0:
                self.acts[i].who = to[self.acts[i].who]
        for i in range(len(names)):
            self.workers[i].name = names[i]

    def _who(mut self, name: String) -> Int:
        for i in range(len(self.workers)):
            if self.workers[i].name == name:
                return i
        self.workers.append(Worker(name))
        return len(self.workers) - 1

    def _number(mut self, path: String) raises -> Int:
        if path in self.numbers:
            return self.numbers[path]
        self.numbers[path] = len(self.paths)
        self.paths.append(path)
        self.files.append(-2)  # Not looked for.
        self.places.append(vec(0, 0, 0))
        return len(self.paths) - 1

    def _fill(mut self) raises -> Bool:
        """The file's new lines; whether there were any."""
        if self.watches:
            self._look()
        if not self.file:
            return False
        var room = List[UInt8](length=65536, fill=0)
        var came = False
        while True:
            var length = self.file.value().read(Span(room))
            if length <= 0:
                return came
            came = True
            var text = self.rest + String(from_utf8_lossy=Span(room)[:length])
            var lines = text.split("\n")
            for i in range(len(lines) - 1):
                self._line(String(lines[i]))
            self.rest = String(lines[len(lines) - 1])

    def _line(mut self, line: String) raises:
        if line.startswith("# since "):
            self.since = Float64(String(line.removeprefix("# since ").strip()))
            return
        if line.startswith("#"):
            self.title = String(line.removeprefix("#").strip())
            return
        var words = List[String]()
        for word in line.split():
            words.append(String(word))
        var at = self.head
        if words and words[0].startswith("@"):
            at = max(Float32(Float64(String(words[0].removeprefix("@")))) / self.speed, Float32(0.001))
            _ = words.pop(0)
            self.recorded = True
        if len(words) < 3:
            return
        var size = -1
        var about = 0
        try:
            if len(words) > 3:
                size = Int(words[3])
            if len(words) > 4:
                about = Int(words[4])
        except:
            pass  # Not numbers.
        if words[1] == "q":
            self.walker = self._who(words[0])  # It takes up a question.
            self.walked = len(self.acts)
            return
        if words[1] == "t":
            var text = String()
            for i in range(3, len(words)):
                text += (" " if text else "") + words[i]
            self.said.append(Said(at, self._who(words[0]), self._number(words[2]), text))
            return
        if words[1] == "n":
            var c = words[2] + "\0"
            external_call["tree_expect", NoneType](c.unsafe_ptr(), UInt32(max(size, 0)))
            return
        var who = -1 if words[1] == "s" else self._who(words[0])
        self.head = max(self.head, at + Float32(3 if self.recorded else 0))
        self.acts.append(Act(at, Float64(at) * Float64(self.speed), who, self._number(words[2]), words[1] == "w", size, about, 0, 0, 0))

    def locate(mut self):
        """Each path's file, once the city is laid out or laid out again."""
        for i in range(len(self.paths)):
            var c = self.paths[i] + "\0"
            self.files[i] = Int(external_call["tree_find", Int32](c.unsafe_ptr()))

    def place(self, path: Int) -> Vec:
        var words = List[Int32](length=3, fill=0)
        if self.files[path] < 0:
            return vec(0, 0, 0)
        external_call["tree_place", NoneType](Int32(self.files[path]), words.unsafe_ptr())
        return vec(Float32(Int(words[0])), Float32(Int(words[2])), Float32(Int(words[1])))

    def _do(mut self, i: Int, mut stage: Stage) raises:
        var act = self.acts[i]
        if self.files[act.path] == -2 or (self.files[act.path] < 0 and act.wrote and not self.recorded and exists(self.root + "/" + self.paths[act.path])):
            var c = self.paths[act.path] + "\0"
            self.files[act.path] = Int(external_call["tree_find", Int32](c.unsafe_ptr()))
            if self.files[act.path] < 0 and exists(self.root + "/" + self.paths[act.path]):
                stage.renew()
                self.locate()
        var file = self.files[act.path]
        if file < 0:
            return
        var states = external_call["tree_states", ReadWords]()
        act.had_at = states.unsafe_offset(file * 2)[]
        act.had_count = states.unsafe_offset(file * 2 + 1)[]
        act.had_size = external_call["tree_size", UInt32](Int32(file))
        self.acts[i] = act
        if act.size > Int(act.had_size) and act.wrote and not self.recorded:
            self.rising.append(Rising(act.path, Int(act.had_size), act.size, self.now))
        elif act.size >= 0:
            external_call["tree_grow", NoneType](Int32(file), UInt32(act.size))
        if act.who < 0:
            return
        external_call["tree_act", NoneType](Int32(file), act.at, Int32(1 if act.wrote else 0))
        self._count(act, 1)

    def _undo(mut self, i: Int):
        var act = self.acts[i]
        var file = self.files[act.path]
        if file < 0:
            return
        if act.size >= 0:
            var i = 0
            while i < len(self.rising):
                if self.rising[i].path == act.path:
                    _ = self.rising.pop(i)
                else:
                    i += 1
            external_call["tree_grow", NoneType](Int32(file), act.had_size)
        if act.who >= 0:
            external_call["tree_put", NoneType](Int32(file), act.had_at, act.had_count)
            self._count(act, -1)

    def _count(mut self, act: Act, by: Int):
        if act.wrote:
            self.writes += by
        else:
            self.reads += by

    def go(mut self, moment: Float32, mut stage: Stage) raises:
        """The city as it was at a moment."""
        self.now = moment.clamp(0.001, self.head)
        var before = self.done
        while self.done > 0 and self.acts[self.done - 1].at > self.now:
            self.done -= 1
            self._undo(self.done)
        while self.done < len(self.acts) and self.acts[self.done].at <= self.now:
            self._do(self.done, stage)
            self.done += 1
        if self.done == before:
            return
        for i in range(len(self.workers)):
            self.workers[i].last = -1
        var missing = len(self.workers)
        var i = self.done - 1
        while i >= 0 and missing > 0:
            var act = self.acts[i]
            if act.who >= 0 and self.files[act.path] >= 0 and self.workers[act.who].last < 0:
                self.workers[act.who].last = i
                var place = self.place(act.path)
                if self.workers[act.who].at.x == 0 and self.workers[act.who].at.z == 0:
                    self.workers[act.who].at = place
                self.workers[act.who].to = place
                missing -= 1
            i -= 1

    def again(mut self, mut stage: Stage) raises:
        """All done anew: something else was lit in the city meanwhile."""
        var moment = self.now
        while self.done > 0:
            self.done -= 1
            self._undo(self.done)
        external_call["tree_forget", NoneType]()
        self.go(moment, stage)

    def wait(mut self, dt: Float32) raises:
        """A moment in which something else is shown."""
        _ = self._fill()
        if not self.recorded:
            self.head += dt

    def step(mut self, dt: Float32, mut stage: Stage) raises -> Bool:
        """A moment on: what was done since is lit, those who did it fly there. False once nothing moves."""
        _ = self._fill()
        if not self.recorded:
            var live = self.now >= self.head - 0.001 and not self.paused
            self.head += dt
            if live:
                self.now = self.head
        self.go(self.now if self.paused else self.now + dt, stage)
        var lately = 0
        while lately < min(self.done, 400) and self.now - self.acts[self.done - 1 - lately].at < 3:
            lately += 1
        stage.calm += (1 / (1 + Float32(max(lately - 3, 0)) * 0.10) - stage.calm) * (1 - exp(-dt * 4))
        stage.beams.clear()
        var part = 1 - exp(-dt * 7)
        var moves = False
        for i in range(len(self.workers)):
            ref worker = self.workers[i]
            if worker.last < 0:
                continue
            var way = worker.to - worker.at
            moves = moves or sqrt(way.x * way.x + way.z * way.z) > 0.5
            worker.at += way * part
            var act = self.acts[worker.last]
            var idle = self.now - act.at
            stage.beams.append(Beam(worker.at, Float32(stage.side) * 0.10 + 9 * Float32(i % 4), self.colour(i), (0.25 + 0.95 * exp(-idle * 0.35)) * Float32(1.0 if self.only < 0 or self.only == i else (0.45 if self.walker >= 0 else 0.15)),
                String() if (self.only >= 0 and self.only != i) or idle > self.trail * 1.5 else String(worker.name, "  ", "" if self.by_files else "writes " if act.wrote else "reads ", last_part(self.paths[act.path])), i))
        self._trail(stage)
        self._rise(stage)
        if self.walker >= 0:
            self._walk(stage)
        return moves or len(self.rising) > 0 or (not self.paused and (self.now < self.head - 0.001 or (not self.recorded and self.done > 0 and self.now - self.acts[self.done - 1].at < self.trail)))

    def colour(self, who: Int) -> Vec:
        return hue(who, max(len(self.workers), 6))

    def _rise(mut self, mut stage: Stage):
        var i = 0
        while i < len(self.rising):
            var one = self.rising[i]
            var part = ((self.now - one.at) / RISE).clamp(0, 1)
            var file = self.files[one.path]
            if file >= 0:
                external_call["tree_grow", NoneType](Int32(file), UInt32(one.was + Int(Float32(one.size - one.was) * part * part * (3 - 2 * part))))
            if self.now - one.at > NAMED or file < 0:
                _ = self.rising.pop(i)
                continue
            # The last few carry their names; of a flood of them none does.
            if len(self.rising) <= 8 and i >= len(self.rising) - 3 and self.walker < 0:
                stage.beams.append(Beam(self.place(one.path), Float32(stage.side) * 0.03, vec(1.0, 0.72, 0.22), 0.5 * (1 - part), last_part(self.paths[one.path]), -1))
            i += 1

    def _walk(self, mut stage: Stage):
        """The files opened for an answer stay lit, numbered in their order; what was said stands at the file it was said of."""
        stage.trails.clear()
        stage.marks.clear()
        stage.mark_ink = self.colour(self.walker)
        var walker = self.workers[self.walker].copy()
        var signs = List[Beam]()
        var before = -1
        for i in range(self.walked, self.done):
            var act = self.acts[i]
            var file = self.files[act.path]
            if act.who != self.walker or file < 0:
                continue
            if before >= 0 and before != act.path:
                stage.trails.append(Trail(self.place(before), self.place(act.path) if i != walker.last else walker.at, stage.mark_ink, 0.7))
            before = act.path
            if file in stage.marks or len(stage.marks) == MOST_STEPS:
                continue
            stage.marks.append(file)
            signs.append(Beam(self.place(act.path), Float32(stage.side) * 0.05, stage.mark_ink, 0.45, String(len(stage.marks), "  ", last_part(self.paths[act.path])), -1))
        var says = -1
        for i in range(len(self.said)):
            if self.said[i].who == self.walker and self.said[i].at <= self.now and (self.walked >= len(self.acts) or self.said[i].at >= self.acts[self.walked].at):
                says = i
        # Its words are at the file they are about, above that one's number; the others at work are light without names.
        var kept = List[Beam]()
        for beam in stage.beams:
            if beam.who == self.walker and says < 0:
                kept.append(beam.copy())
            elif beam.who >= 0 and beam.who != self.walker:
                kept.append(Beam(beam.at, beam.tall, beam.colour, beam.strength, String(), beam.who))
        if says >= 0 and self.files[self.said[says].path] >= 0:
            kept.insert(0, Beam(self.place(self.said[says].path), Float32(stage.side) * 0.11, stage.mark_ink, 1.0, String(walker.name, ": ", self.said[says].text), self.walker))
        for sign in signs:
            kept.append(sign.copy())
        stage.beams = kept^

    def _trail(self, mut stage: Stage):
        """Each one's ways between the files it was at, fading; and where two of them were at one file, a white column."""
        stage.trails.clear()
        var later = List[Vec](length=len(self.workers), fill=vec(0, 0, 0))
        var paths = List[Int](length=len(self.workers), fill=-1)
        var hops = List[Int](length=len(self.workers), fill=0)
        var seen_path = List[Int]()
        var seen_who = List[Int]()
        var met = List[Int]()
        for w in range(len(self.workers)):
            later[w] = self.workers[w].at
        var i = self.done - 1
        while i >= 0 and self.now - self.acts[i].at < self.trail:
            var act = self.acts[i]
            i -= 1
            if act.who < 0 or self.files[act.path] < 0:
                continue
            var age = self.now - act.at
            var first = True
            for k in range(len(seen_path)):
                if seen_path[k] == act.path:
                    first = False
                    if seen_who[k] != act.who and act.path not in met and (self.only < 0 or self.only == act.who or self.only == seen_who[k]):
                        met.append(act.path)
                        if len(met) <= 4:
                            stage.beams.append(Beam(self.place(act.path), Float32(stage.side) * 0.055, vec(0.85, 0.85, 0.85), 0.9 * exp(-age / self.trail),
                                String(self.workers[seen_who[k]].name, " and ", self.workers[act.who].name, " at ", last_part(self.paths[act.path])), -1))
                    break
            if first:
                seen_path.append(act.path)
                seen_who.append(act.who)
            if paths[act.who] == act.path or hops[act.who] >= HOPS:
                continue
            var here = self.place(act.path)
            if paths[act.who] >= 0:
                stage.trails.append(Trail(here, later[act.who], self.colour(act.who), exp(-age * 4.0 / self.trail) * (1 - Float32(hops[act.who]) / HOPS) * Float32(1.0 if self.only < 0 or self.only == act.who else 0.08)))
                hops[act.who] += 1
                later[act.who] = here
            else:
                later[act.who] = self.workers[act.who].at
            paths[act.who] = act.path

    def clock(self, moment: Float32) -> Float64:
        """The record's seconds at a moment: the last act's before it, and what went by since."""
        if self.done > 0 and self.acts[self.done - 1].at <= moment:
            var act = self.acts[self.done - 1]
            if self.recorded and self.done == len(self.acts):
                return act.clock
            var after = act.clock + Float64((moment - act.at) * self.speed)
            return min(after, self.acts[self.done].clock) if self.done < len(self.acts) else after
        return Float64(moment * self.speed)

    def when(self, clock: Float64) -> String:
        if self.since > 0:
            return clock_text(self.since + clock, "%a %H:%M")
        return String(Int(clock) // 3600, " h ", Int(clock) // 60 % 60, " min")

    def about(self, file: Int, most: Int) -> String:
        """Who was at a file until now, the latest first, a line each."""
        var out = String()
        var told = List[Int]()
        var i = self.done - 1
        while i >= 0 and len(told) < most:
            var act = self.acts[i]
            if act.who >= 0 and self.files[act.path] == file and act.who not in told:
                told.append(act.who)
                var reads = 0
                var writes = 0
                for k in range(i + 1):
                    if self.acts[k].who == act.who and self.acts[k].path == act.path:
                        if self.acts[k].wrote:
                            writes += 1
                        else:
                            reads += 1
                if out:
                    out += "\n"
                out += self.workers[act.who].name + "  "
                if self.root and reads + writes > 1:
                    if reads > 0:
                        out += String("read ", reads, "x, ")
                    if writes > 0:
                        out += String("wrote ", writes, "x, ")
                    out += "last "
                out += String("changed " if self.by_files else "wrote " if act.wrote else "read ", self.when(act.clock))
                if act.line > 0:
                    out += String(", line ", act.line)
            i -= 1
        return out^

    def meetings(self, most: Int) raises -> List[Meeting]:
        """Who were at one file soon after one another, until now: first where both wrote it, then where one did; the latest first."""
        var out = List[Meeting]()
        if self.by_files:
            return out^
        var many = len(self.workers)
        var read = List[Float64](length=len(self.paths) * many, fill=-1e9)
        var wrote = List[Float64](length=len(self.paths) * many, fill=-1e9)
        for i in range(self.done):
            var act = self.acts[i]
            if act.who >= 0:
                (wrote if act.wrote else read)[act.path * many + act.who] = act.clock
        var both_read = 0
        for path in range(len(self.paths)):
            var best = Meeting(path, 0, 0, -1, -1e9)
            for a in range(many):
                var a_wrote = wrote[path * many + a]
                var a_was = max(a_wrote, read[path * many + a])
                if a_was < 0:
                    continue
                for b in range(many):
                    var b_wrote = wrote[path * many + b]
                    var b_was = max(b_wrote, read[path * many + b])
                    if a == b or b_was < 0:
                        continue
                    var one = Meeting(path, a, b, 0, max(a_was, b_was))
                    if a_wrote >= 0 and b_wrote >= 0 and abs(a_wrote - b_wrote) < TOGETHER:
                        one.wrote = 2
                        one.clock = max(a_wrote, b_wrote)
                    elif a_wrote >= 0 and abs(a_wrote - b_was) < TOGETHER:
                        one.wrote = 1
                        one.clock = max(a_wrote, b_was)
                    elif abs(a_was - b_was) >= TOGETHER:
                        continue
                    if one.wrote > best.wrote or (one.wrote == best.wrote and one.clock > best.clock):
                        best = one
            if best.wrote < 0:
                continue
            if best.wrote == 0:
                both_read += 1
            var at = len(out)
            while at > 0 and (out[at - 1].wrote < best.wrote or (out[at - 1].wrote == best.wrote and out[at - 1].clock < best.clock)):
                at -= 1
            if at < most:
                out.insert(at, best)
                if len(out) > most:
                    _ = out.pop()
        while both_read > MANY and out and out[len(out) - 1].wrote == 0:
            _ = out.pop()
        return out^

    def told(self, m: Meeting, short: Bool) -> String:
        var parts = self.paths[m.path].split("/")
        var name = String(parts[len(parts) - 1])
        if len(parts) > 1 and not short:
            name = String(parts[len(parts) - 2], "/", name)
        var a = self.workers[m.a].name
        var b = self.workers[m.b].name
        var full = self.when(m.clock)
        var when = full
        if short and self.since > 0:
            when = String(full.split(" ")[1])
        return String(when, "  ", a, " and ", b, " both wrote  " if m.wrote == 2 else (String(", ", a, " wrote  ") if m.wrote == 1 else String(" both read  ")), name)

    def line_of(self, file: Int) -> Int:
        """The line somebody was last at in a file, 0 not known."""
        var i = self.done - 1
        while i >= 0:
            if self.files[self.acts[i].path] == file and self.acts[i].line > 0:
                return self.acts[i].line
            i -= 1
        return 0
