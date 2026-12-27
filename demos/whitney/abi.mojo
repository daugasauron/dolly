"""whitney's C ABI (whitney.h): a window and its frames for programs in C, as whitney's own are.

A window is a handle (the address of its state, which C does not read). A frame is the draws made
since the last present: fills, images, triangles and text, each inside the clip given; `present`
draws them over its damage and shows them. Records are /dev/win's, 128 bytes each.
"""

from std.collections import Dict
from std.memory import OwnedPointer

from aretha import BGRA_PREMULTIPLIED, RGBA, Rect, Triangle, Vertex
from tina import CLOSE_ON_EXEC, READ, File, Record, write_clip
from whitney import Atlas, DrawList, Window, default_atlas

comptime _NONE = Rect(-(1 << 29), -(1 << 29), 1 << 30, 1 << 30)  # A clip that holds any screen.


struct Handle(Movable):
    var window: Window
    var list: DrawList  # The frame so far.
    var atlas: Optional[Atlas]  # whitney's font, made at the first text.
    var pending: List[Record]  # Read from the window, not yet given to C.
    var surfaces: Dict[Int, UInt64]  # Another program's buffer, by the image it is.

    def __init__(out self, var window: Window):
        self.window = window^
        self.list = DrawList()
        self.atlas = None
        self.pending = List[Record]()
        self.surfaces = Dict[Int, UInt64]()


def _handle(address: Int) -> Pointer[Handle, MutUntrackedOrigin]:
    # SAFETY: `address` is one `whitney_open` gave, not yet closed (whitney.h's contract).
    return Pointer[Handle, MutUntrackedOrigin](unsafe_from_address=address)


def _clip(x: Int32, y: Int32, width: Int32, height: Int32) -> Rect:
    return _NONE if width < 0 else Rect(Int(x), Int(y), Int(width), Int(height))


@export("whitney_open")
def whitney_open(title: ImmPointer[UInt8, ImmUntrackedOrigin], width: Int32, height: Int32) abi("C") -> Int:
    try:
        var owned = OwnedPointer(Handle(Window(String(unsafe_from_utf8_ptr=title), Int(width), Int(height))))
        return Int(owned^.unsafe_take_allocation().unsafe_leak())
    except:
        return 0


@export("whitney_close")
def whitney_close(window: Int) abi("C"):
    _ = OwnedPointer[Handle](unsafe_from_raw_pointer=_handle(window))


@export("whitney_fd")
def whitney_fd(window: Int) abi("C") -> Int32:
    return _handle(window)[].window.descriptor()


@export("whitney_width")
def whitney_width(window: Int) abi("C") -> Int32:
    return Int32(_handle(window)[].window.width())


@export("whitney_height")
def whitney_height(window: Int) abi("C") -> Int32:
    return Int32(_handle(window)[].window.height())


@export("whitney_read")
def whitney_read(window: Int, records: MutPointer[Record, MutUntrackedOrigin], capacity: Int32) abi("C") -> Int32:
    return _read(window, records, capacity, contacts=False)


@export("whitney_read_contacts")
def whitney_read_contacts(window: Int, records: MutPointer[Record, MutUntrackedOrigin], capacity: Int32) abi("C") -> Int32:
    return _read(window, records, capacity, contacts=True)


def _read(window: Int, records: MutPointer[Record, MutUntrackedOrigin], capacity: Int32, contacts: Bool) -> Int32:
    ref h = _handle(window)[]
    try:
        if len(h.pending) == 0:
            _ = h.window.read_contacts(h.pending) if contacts else h.window.read(h.pending)
    except:
        return -1
    var count = min(Int(capacity), len(h.pending))
    for at in range(count):
        records.unsafe_offset(at).unsafe_write(h.pending[at].copy())
    var rest = List[Record]()
    for at in range(count, len(h.pending)):
        rest.append(h.pending[at].copy())
    h.pending = rest^
    return Int32(count)


@export("whitney_resize")
def whitney_resize(window: Int, width: Int32, height: Int32) abi("C") -> Int32:
    try:
        _handle(window)[].window.resize(Int(width), Int(height))
        return 0
    except:
        return -1


@export("whitney_clip_read")
def whitney_clip_read(text: MutPointer[UInt8, MutUntrackedOrigin], capacity: Int) abi("C") -> Int:
    try:
        var file = File.open("/dev/clip", READ | CLOSE_ON_EXEC)
        var length = 0
        while length < capacity:
            var got = file.read(Span(unsafe_ptr=text.unsafe_offset(length), length=capacity - length))
            if got == 0:
                break
            length += got
        return length
    except:
        return -1  # errno as the failed call left it.


@export("whitney_clip_write")
def whitney_clip_write(text: ImmPointer[UInt8, ImmUntrackedOrigin], length: Int) abi("C") -> Int32:
    try:
        write_clip(StringSlice(unsafe_from_utf8=Span(unsafe_ptr=text, length=length)))
        return 0
    except:
        return -1


@export("whitney_command")
def whitney_command(window: Int, line: ImmPointer[UInt8, ImmUntrackedOrigin]) abi("C") -> Int32:
    try:
        _handle(window)[].window.command(String(unsafe_from_utf8_ptr=line))
        return 0
    except:
        return -1


@export("whitney_image")
def whitney_image(window: Int, width: Int32, height: Int32) abi("C") -> Int32:
    try:
        return Int32(_handle(window)[].window.compositor.image(Int(width), Int(height)))
    except:
        return -1


@export("whitney_image_format")
def whitney_image_format(window: Int, width: Int32, height: Int32, format: Int32) abi("C") -> Int32:
    if format != Int32(RGBA) and format != Int32(BGRA_PREMULTIPLIED):
        return -1
    try:
        return Int32(_handle(window)[].window.compositor.image(Int(width), Int(height), Int(format)))
    except:
        return -1


def _live_image(handle: Handle, image: Int) -> Bool:
    ref sizes = handle.window.compositor.image_sizes
    return 0 <= image < len(sizes) and sizes[image][0] != 0


@export("whitney_image_resize")
def whitney_image_resize(
    window: Int, image: Int32, width: Int32, height: Int32
) abi("C") -> Int32:
    ref h = _handle(window)[]
    if width <= 0 or height <= 0 or not _live_image(h, Int(image)):
        return -1
    try:
        h.window.compositor.resize_image(Int(image), Int(width), Int(height))
        h.surfaces[Int(image)] = 0
        return 0
    except:
        return -1


@export("whitney_image_release")
def whitney_image_release(window: Int, image: Int32) abi("C") -> Int32:
    ref h = _handle(window)[]
    if not _live_image(h, Int(image)):
        return -1
    h.window.compositor.release_image(Int(image))
    h.surfaces[Int(image)] = 0
    return 0


@export("whitney_image_rows")
def whitney_image_rows(window: Int, image: Int32, top: Int32, rows: Int32, pixels: ImmPointer[UInt32, ImmUntrackedOrigin]) abi("C") -> Int32:
    ref h = _handle(window)[]
    if not _live_image(h, Int(image)):
        return -1
    try:
        h.window.compositor.write_rows(Int(image), Int(top), Int(rows), pixels)
        return 0
    except:
        return -1


@export("whitney_image_surface")
def whitney_image_surface(window: Int, image: Int32, surface: UInt64) abi("C") -> Int32:
    ref h = _handle(window)[]
    if not _live_image(h, Int(image)):
        return -1
    try:
        if h.surfaces.get(Int(image), 0) == surface:
            h.window.compositor.rows_changed(Int(image), 0, h.window.compositor.image_sizes[Int(image)][1])
        else:
            h.window.compositor.surface(Int(image), surface)
            h.surfaces[Int(image)] = surface
        return 0
    except:
        return -1


@export("whitney_fill")
def whitney_fill(window: Int, x: Int32, y: Int32, width: Int32, height: Int32, colour: UInt32) abi("C"):
    _handle(window)[].list.rect(Rect(Int(x), Int(y), Int(width), Int(height)), colour)


@export("whitney_blit")
def whitney_blit(window: Int, x: Int32, y: Int32, width: Int32, height: Int32, image: Int32, alpha: Int32) abi("C"):
    _handle(window)[].list.image(Rect(Int(x), Int(y), Int(width), Int(height)), Int(image), alpha != 0)


@export("whitney_triangles")
def whitney_triangles(
    window: Int,
    vertices: ImmPointer[Vertex, ImmUntrackedOrigin],
    indices: ImmPointer[UInt32, ImmUntrackedOrigin],
    count: Int32,
    texture: Int32,
    clip_x: Int32,
    clip_y: Int32,
    clip_width: Int32,
    clip_height: Int32,
) abi("C"):
    ref list = _handle(window)[].list
    list.clip(_clip(clip_x, clip_y, clip_width, clip_height))
    for at in range(0, Int(count) - 2, 3):
        var a = vertices.unsafe_offset(Int(indices.unsafe_offset(at)[]))[]
        var b = vertices.unsafe_offset(Int(indices.unsafe_offset(at + 1)[]))[]
        var c = vertices.unsafe_offset(Int(indices.unsafe_offset(at + 2)[]))[]
        list.triangle(Triangle.of(a, b, c), Int(texture))
    list.unclip()


@export("whitney_text")
def whitney_text(window: Int, x: Int32, baseline: Int32, text: ImmPointer[UInt8, ImmUntrackedOrigin], colour: UInt32, pixels: Int32) abi("C") -> Int32:
    ref h = _handle(window)[]
    try:
        if not h.atlas:
            h.atlas = default_atlas(h.window.compositor, Int(pixels))
        elif h.atlas.value().font.pixels != Int(pixels):
            h.atlas.value().size(Int(pixels))
        return Int32(h.list.text(h.atlas.value(), h.window.compositor, String(unsafe_from_utf8_ptr=text), Int(x), Int(baseline), colour))
    except:
        return -1


@export("whitney_present")
def whitney_present(window: Int, x: Int32, y: Int32, width: Int32, height: Int32) abi("C") -> Int32:
    ref h = _handle(window)[]
    var damage: List[Rect] = [Rect(Int(x), Int(y), Int(width), Int(height))]
    var shown: Int32 = 0
    try:
        h.window.present(h.list.draws, damage, h.list.triangles)
    except:
        shown = -1
    h.list = DrawList()
    return shown
