"""The files around a manager's desk, for the managers in Mojo: the display's lease and frames,
/dev/win's files, the windows' events files, and the end by SIGTERM."""

from std.ffi import external_call
from std.memory import Pointer
from std.sys import size_of

from aretha import Compositor, Rect, merged

from win import Event, Sent, fields

comptime O_RDONLY: Int32 = 0
comptime O_WRONLY: Int32 = 1
comptime O_NONBLOCK: Int32 = 0o4000
comptime O_CLOEXEC: Int32 = 0o2000000
comptime POLLIN: Int16 = 1
comptime SIGTERM: Int32 = 15
comptime SIGPIPE: Int32 = 13


@fieldwise_init
struct Surface(Copyable, Movable):
    """The display lease's surface, as dolly_display_surface."""

    var generation: UInt64
    var width: UInt32
    var height: UInt32
    var stride: UInt32
    var pixel_format: UInt32


@fieldwise_init
struct Frame(Copyable, Movable):
    """A frame to draw, as dolly_display_frame: its pixels' address and capacity, its buffer, its size."""

    var pixels: Int
    var capacity: UInt64
    var buffer_index: UInt32
    var width: UInt32
    var height: UInt32
    var stride: UInt32
    var pixel_format: UInt32


@fieldwise_init
struct PollFd(Copyable, Movable):
    var fd: Int32
    var events: Int16
    var revents: Int16


def open_file(path: String, flags: Int32) -> Int32:
    var c = path + "\0"  # A C string.
    # open is variadic: Wasm passes its further arguments by a pointer, none here (no file made).
    return external_call["open", Int32](c.unsafe_ptr(), flags, Int(0))


def _ended(signal: Int32) abi("C"):
    external_call["_exit", NoneType](Int32(0))


def _ignored(signal: Int32) abi("C"):
    """A window gone takes no events: its broken pipe is no end of the manager."""
    return


def on_signals():
    """SIGTERM ends the manager; SIGPIPE does not."""
    _ = external_call["signal", Int](SIGPIPE, _ignored)
    _ = external_call["signal", Int](SIGTERM, _ended)


struct Files(Movable):
    """The events file of each window a manager has written to."""

    var ids: List[UInt64]
    var fds: List[Int32]

    def __init__(out self):
        self.ids = List[UInt64]()
        self.fds = List[Int32]()

    def events(mut self, id: UInt64) -> Int32:
        for i in range(len(self.ids)):
            if self.ids[i] == id:
                return self.fds[i]
        var fd = open_file(String("/dev/win/", id, "/events"), O_WRONLY | O_NONBLOCK | O_CLOEXEC)
        self.ids.append(id)
        self.fds.append(fd)
        return fd

    def forget(mut self, id: UInt64):
        for i in range(len(self.ids)):
            if self.ids[i] == id:
                _ = external_call["close", Int32](self.fds[i])
                _ = self.ids.pop(i)
                _ = self.fds.pop(i)
                return

    def deliver(mut self, mut outbox: List[Sent]):
        """Each event to its window; a full or broken pipe drops it."""
        for sent in outbox:
            var fd = self.events(sent.id)
            if fd >= 0:
                _ = external_call["write", Int](fd, Pointer(to=sent.event), size_of[Event]())
        outbox.clear()


struct Display(Movable):
    """The display's lease: its surface, its frames, each of the screen where it changed."""

    var surface: Surface
    var pending: List[Rect]  # Drawn on the screen, not yet shown.
    var previous: List[Rect]  # What the frame before showed anew: the display's other buffer lacks it.
    var sequence: UInt32  # The page's last frame seen.

    def __init__(out self) raises:
        self.surface = Surface(0, 0, 0, 0, 0)
        self.pending = List[Rect]()
        self.previous = List[Rect]()
        self.sequence = 0
        if external_call["dolly_display_acquire", Int32](Pointer(to=self.surface)) != 0:
            raise Error("the display's lease")

    def behind(self) -> Bool:
        """Whether the screen has changes the display has not shown."""
        return len(self.pending) != 0

    def show(mut self, mut compositor: Compositor, damage: List[Rect]) raises -> Bool:
        """The screen shown, returning once the page has shown it: on the GPU's path its present; on
        the CPU's, where it changed, in a display's frame (the damage since the frame before and that
        frame's, as the display's two buffers take turns). False when the display has no frame."""
        if compositor.on_gpu():
            compositor.present()
            return True
        self.pending.extend(damage.copy())
        var frame = self.frame(compositor.width, compositor.height)
        if frame.pixels == 0:
            return False
        var region = self.pending.copy()
        region.extend(self.previous.copy())
        var pixels = Pointer[UInt32, MutUntrackedOrigin](unsafe_from_address=frame.pixels)
        for rect in merged(region):
            compositor.read(rect, pixels, Int(frame.stride) // 4)
        self.present(frame)
        self.wait()
        self.previous = self.pending^
        self.pending = List[Rect]()
        return True

    def frame(mut self, width: Int, height: Int) -> Frame:
        """The next frame, at the screen's size; its pixels 0 if there is none."""
        var generation = self.surface.generation
        if UInt32(width) != self.surface.width or UInt32(height) != self.surface.height:
            _ = external_call["dolly_display_set_size", Int32](generation, UInt32(width), UInt32(height), Pointer(to=self.surface))
            self.previous = [Rect(0, 0, width, height)]  # New buffers: all of the screen in each.
        var frame = Frame(0, 0, 0, 0, 0, 0, 0)
        if external_call["dolly_display_begin_frame", Int32](generation, Pointer(to=frame)) != 0:
            frame.pixels = 0
        return frame^

    def present(self, frame: Frame):
        _ = external_call["dolly_display_present", Int32](self.surface.generation, frame.buffer_index)

    def wait(mut self):
        """Until the page has shown a frame after the last one seen (100 ms at most): a frame a
        display frame, as a program on the display is paced."""
        _ = external_call["dolly_display_wait_frame", Int32](self.surface.generation, Pointer(to=self.sequence), Float64(100))


def wait(manager: Int32, records: Int32, also: Int32, dirty: Bool) -> Tuple[Bool, Bool]:
    """Until the wm stream or a record source is readable (at once while the desk is dirty): which
    of the two sources are."""
    var ready = [PollFd(manager, POLLIN, 0), PollFd(records, POLLIN, 0), PollFd(also, POLLIN, 0)]
    _ = external_call["poll", Int32](ready.unsafe_ptr(), Int(3 if also >= 0 else 2), Int32(0 if dirty else -1))
    return (Bool(ready[1].revents & POLLIN), Bool(ready[2].revents & POLLIN))


def report(name: StaticString, took: List[Int], drawn: List[Int]):
    """How long frames took, with the wait for the page's frame and their drawing alone, in
    microseconds: the median and the 95th percentile."""
    var frames = took.copy()
    var draws = drawn.copy()
    sort(frames)
    sort(draws)
    print(
        name + ":", len(frames), "frames, composing took", frames[len(frames) // 2] // 1000, "us (median),",
        frames[len(frames) * 95 // 100] // 1000, "us (95th percentile); drawing", draws[len(draws) // 2] // 1000,
        "us (median),", draws[len(draws) * 95 // 100] // 1000, "us (95th percentile)",
    )
