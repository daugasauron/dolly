"""The window's pointer and wheel, as the kernel's terminal takes them (programs/ghostty/display.c):
to a program that asked for the mouse, its reports, through libghostty-vt's mouse encoder;
otherwise, and with Shift held, the primary button selects (Alt for a rectangle), and the selection
is copied to /dev/clip when it is let go; the wheel scrolls the screen's history by pixels, or is the
program's wheel buttons where it asked for the mouse. A finger's drag (its contact, or any on a phone's
screen) is the wheel, the text following it, running out after it
lifts, and nothing along a row; one begun by holding still for half a
second (or by the page's secondary button) selects."""

from std.ffi import external_call
from std.time import perf_counter_ns

from tina import MOVE, PRESS, RELEASE, Record, write_clip
from whitney.scroll import Scroller

from ghostty import Terminal

comptime _SHIFT: UInt32 = 1  # A record's modifiers.
comptime _ALT: UInt32 = 4
comptime HOLD_NS = 500_000_000  # A finger still for so long selects.
# libghostty-vt's mouse (mouse/event.h, mouse/encoder.h) and selection (selection.h, formatter.h).
comptime _ACTION_PRESS: Int32 = 0
comptime _ACTION_RELEASE: Int32 = 1
comptime _ACTION_MOTION: Int32 = 2
comptime _LEFT: Int32 = 1
comptime _RIGHT: Int32 = 2
comptime _MIDDLE: Int32 = 3
comptime _WHEEL_UP: Int32 = 4
comptime _WHEEL_DOWN: Int32 = 5
comptime _ENCODER_SIZE: Int32 = 3
comptime _ENCODER_PRESSED: Int32 = 4
comptime _MOUSE_TRACKING: Int32 = 11
comptime _OPT_SELECTION: Int32 = 22
comptime _FORMAT_UNWRAP: Int32 = 2
comptime _FORMAT_SELECTION: Int32 = 4
comptime _GESTURE_PRESS: Int32 = 0
comptime _GESTURE_RELEASE: Int32 = 1
comptime _GESTURE_DRAG: Int32 = 2
comptime _EVENT_REF: Int32 = 1
comptime _EVENT_POSITION: Int32 = 2
comptime _EVENT_RECTANGLE: Int32 = 8
comptime _EVENT_GEOMETRY: Int32 = 9


struct Geometry(Copyable, Movable, TrivialRegisterPassable):
    """The window and its cells, in pixels."""

    var width: Int
    var height: Int
    var cell_width: Int
    var cell_height: Int
    var columns: Int
    var rows: Int
    var phone: Bool  # A phone's screen: the pointer is a finger.
    var scale: Int  # The screen's, in thousandths.
    var offset: Int  # Pixels of the first row above the window.

    def __init__(out self, width: Int, height: Int, cell_width: Int, cell_height: Int, columns: Int, rows: Int, phone: Bool = False, scale: Int = 1000, offset: Int = 0):
        self.width = width
        self.height = height
        self.cell_width = cell_width
        self.cell_height = cell_height
        self.columns = columns
        self.rows = rows
        self.phone = phone
        self.scale = scale
        self.offset = offset


def _put[T: TrivialRegisterPassable](mut bytes: List[UInt8], at: Int, value: T):
    """A value into a C struct's bytes at its offset."""
    bytes.unsafe_ptr().unsafe_offset(at).unsafe_bitcast[T]()[] = value


struct Mouse(Movable):
    """The pointer's and wheel's state for a terminal, which outlives it."""

    var terminal: Int  # The GhosttyTerminal its selection gesture tracks.
    var encoder: Int  # GhosttyMouseEncoder.
    var event: Int  # GhosttyMouseEvent.
    var gesture: Int  # GhosttySelectionGesture, and its press, drag and release events.
    var pressed: Int
    var dragged: Int
    var released: Int
    var formatter: Int  # GhosttyFormatter: the selection's text.
    var held: Int32  # The button held, libghostty-vt's number; 0 for none.
    var reported: Bool  # The held button's events are the program's.
    var finger: Optional[Record]  # A phone's finger down: its press, a tap's or a scroll's.
    var finger_moved: Bool
    var finger_down: Int  # When it came (perf_counter_ns).
    var selection: List[UInt8]  # GhosttySelection, the last drag's: two GhosttyGridRef and a bool.
    var selecting: Bool
    var view: Scroller  # How far the history, or the program, is to scroll,
    var wheel: Int  # the pixels of a row the program was not told yet,
    var modifiers: UInt32  # and what was held with the wheel.
    var reported_at: Int  # The cell the last motion was reported in, column + row * 65536.
    var x: Float32
    var y: Float32

    def __init__(out self, terminal: Terminal) raises:
        var handles = List[Int](length=7, fill=0)
        var at = handles.unsafe_ptr()
        if (
            external_call["ghostty_mouse_encoder_new", Int32](0, at) != 0
            or external_call["ghostty_mouse_event_new", Int32](0, at.unsafe_offset(1)) != 0
            or external_call["ghostty_selection_gesture_new", Int32](0, at.unsafe_offset(2)) != 0
            or external_call["ghostty_selection_gesture_event_new", Int32](0, at.unsafe_offset(3), _GESTURE_PRESS) != 0
            or external_call["ghostty_selection_gesture_event_new", Int32](0, at.unsafe_offset(4), _GESTURE_DRAG) != 0
            or external_call["ghostty_selection_gesture_event_new", Int32](0, at.unsafe_offset(5), _GESTURE_RELEASE) != 0
            or external_call["ghostty_formatter_terminal_new", Int32](0, at.unsafe_offset(6), terminal.handle) != 0
        ):
            raise Error("terminal: libghostty-vt's mouse and selection")
        self.terminal = terminal.handle
        self.encoder = handles[0]
        self.event = handles[1]
        self.gesture = handles[2]
        self.pressed = handles[3]
        self.dragged = handles[4]
        self.released = handles[5]
        self.formatter = handles[6]
        var unwrap = True
        _ = external_call["ghostty_formatter_set", Int32](self.formatter, _FORMAT_UNWRAP, Pointer(to=unwrap).unsafe_bitcast[UInt8]())
        self.held = 0
        self.reported = False
        self.finger = None
        self.finger_moved = False
        self.finger_down = 0
        self.selection = List[UInt8](length=40, fill=0)
        self.selecting = False
        self.view = Scroller()
        self.wheel = 0
        self.modifiers = 0
        self.reported_at = -1
        self.x = 0
        self.y = 0

    def __deinit__(deinit self):
        external_call["ghostty_formatter_free", NoneType](self.formatter)
        for event in [self.pressed, self.dragged, self.released]:
            external_call["ghostty_selection_gesture_event_free", NoneType](event)
        external_call["ghostty_selection_gesture_free", NoneType](self.gesture, self.terminal)
        external_call["ghostty_mouse_event_free", NoneType](self.event)
        external_call["ghostty_mouse_encoder_free", NoneType](self.encoder)

    def tracking(self, terminal: Terminal) -> Bool:
        """Whether the program asked for the mouse."""
        var tracking = False
        _ = external_call["ghostty_terminal_get", Int32](terminal.handle, _MOUSE_TRACKING, Pointer(to=tracking))
        return tracking

    def report(mut self, terminal: Terminal, action: Int32, button: Int32, modifiers: UInt32, at: Geometry) -> List[UInt8]:
        """A press, release or motion where the pointer is, as the program's mode encodes it; none
        for a motion within the cell last reported, or what its mode leaves out."""
        var cell = Int(self.x) // at.cell_width + Int(self.y) // at.cell_height * 65536
        if action == _ACTION_MOTION and cell == self.reported_at:
            return List[UInt8]()
        var size = List[UInt8](length=40, fill=0)  # GhosttyMouseEncoderSize: its size, then 8 words.
        _put(size, 0, 40)
        _put(size, 8, UInt32(at.width))
        _put(size, 12, UInt32(at.height))
        _put(size, 16, UInt32(at.cell_width))
        _put(size, 20, UInt32(at.cell_height))
        var pressed = self.held != 0 or action == _ACTION_PRESS
        _ = external_call["ghostty_mouse_encoder_set_from_terminal", Int32](self.encoder, terminal.handle)
        _ = external_call["ghostty_mouse_encoder_set", Int32](self.encoder, _ENCODER_SIZE, size.unsafe_ptr())
        _ = external_call["ghostty_mouse_encoder_set", Int32](self.encoder, _ENCODER_PRESSED, Pointer(to=pressed).unsafe_bitcast[UInt8]())
        _ = external_call["ghostty_mouse_event_set_action", Int32](self.event, action)
        if button == 0:
            _ = external_call["ghostty_mouse_event_clear_button", Int32](self.event)
        else:
            _ = external_call["ghostty_mouse_event_set_button", Int32](self.event, button)
        _ = external_call["ghostty_mouse_event_set_mods", Int32](self.event, UInt16(modifiers & 0x3F))
        external_call["terminal_mouse_position", NoneType](self.event, self.x, self.y)
        var bytes = List[UInt8](length=64, fill=0)
        var length = 0
        if external_call["ghostty_mouse_encoder_encode", Int32](self.encoder, self.event, bytes.unsafe_ptr(), 64, Pointer(to=length)) != 0:
            length = 0
        bytes.resize(length, 0)
        if length > 0:
            self.reported_at = cell
        return bytes^

    def pointer(mut self, mut terminal: Terminal, record: Record, at: Geometry) raises -> List[UInt8]:
        """A POINTER record: the bytes for the program, if any; the selection changed in the
        terminal where it is the terminal's."""
        if (at.phone or record.a > 0) and record.action == PRESS and record.flags >> 8 == 2:  # Held still first: it selects.
            var press = record.copy()
            press.flags &= 0xFF
            press.modifiers |= _SHIFT
            return self.button(terminal, press, at)
        if (at.phone or record.a > 0) and record.action == PRESS:
            self.finger = record.copy()
            self.finger_moved = self.view.moving()  # It stops what runs, and is no tap then.
            self.finger_down = Int(perf_counter_ns())
            self.view.press(Int(record.y), self.finger_down)
            return List[UInt8]()
        if not self.finger:
            return self.button(terminal, record, at)
        var from_ = self.finger.value().copy()
        var far = max(abs(Int(record.x) - Int(from_.x)), abs(Int(record.y) - Int(from_.y)))
        # Moved on from its place only after the hold (the browser tells a finger's first move once it is some 15 CSS pixels away).
        # One already three rows away has been moving: a busy page's moves come late.
        if record.action == MOVE and not self.finger_moved and far < 3 * at.cell_height and Int(perf_counter_ns()) - self.finger_down > HOLD_NS:
            var press = self.finger.take()
            press.modifiers |= _SHIFT
            var bytes = self.button(terminal, press, at)
            bytes += self.button(terminal, record, at)
            return bytes^
        if record.action == RELEASE:
            var press = self.finger.take()
            if self.finger_moved:
                self.view.lift(at.scale, Int(perf_counter_ns()))
                return List[UInt8]()
            # A tap: a click for the program, or what a click is to the selection.
            var bytes = self.button(terminal, press, at)
            bytes += self.button(terminal, record, at)
            return bytes^
        # A finger at rest trembles: the drag begins half a cell from where it came down, along a row too, where nothing scrolls.
        self.finger_moved = self.finger_moved or far >= at.cell_height // 2
        if self.finger_moved:
            self.x = Float32(max(Int(record.x), 0))
            self.y = Float32(max(Int(record.y), 0))
            self.modifiers = 0
            self.view.drag(Int(record.y), Int(perf_counter_ns()))
        return List[UInt8]()

    def button(mut self, mut terminal: Terminal, record: Record, at: Geometry) raises -> List[UInt8]:
        """The mouse's press, move or release."""
        self.x = Float32(max(Int(record.x), 0))
        self.y = Float32(max(Int(record.y), 0))
        var shifted = record.modifiers & _SHIFT != 0
        var column = min(Int(self.x) // at.cell_width, at.columns - 1)
        var row = min((Int(self.y) + at.offset) // at.cell_height, at.rows - (0 if at.offset != 0 else 1))
        if record.action == PRESS:
            self.view.stop()
            var number = record.flags >> 8  # As a browser numbers them: primary, middle, secondary.
            self.held = _MIDDLE if number == 1 else (_RIGHT if number == 2 else _LEFT)
            self.reported = not shifted and self.tracking(terminal)
            if self.reported:
                self._unselect(terminal)
                return self.report(terminal, _ACTION_PRESS, self.held, record.modifiers, at)
            if self.held != _LEFT:  # Only the primary button selects.
                self.held = 0
                return List[UInt8]()
        elif record.action == RELEASE:
            var released = self.held
            var reported = self.reported
            self.held = 0
            self.reported = False
            if reported:
                return self.report(terminal, _ACTION_RELEASE, released, record.modifiers, at)
            if released == 0:
                return List[UInt8]()
        elif record.action == MOVE:
            if self.reported or self.held == 0:
                if self.reported or (not shifted and self.tracking(terminal)):
                    return self.report(terminal, _ACTION_MOTION, self.held, record.modifiers, at)
                return List[UInt8]()
        else:
            return List[UInt8]()
        self._select(terminal, record, column, row, at)
        return List[UInt8]()

    def _unselect(mut self, mut terminal: Terminal):
        terminal.fresh = True
        external_call["ghostty_selection_gesture_reset", NoneType](self.gesture, terminal.handle)
        _ = external_call["ghostty_terminal_set", Int32](terminal.handle, _OPT_SELECTION, 0)
        self.selecting = False

    def _select(mut self, mut terminal: Terminal, record: Record, column: Int, row: Int, at: Geometry) raises:
        """The primary button's press, drag or release, through libghostty-vt's selection gesture;
        the selection's text to /dev/clip at the release."""
        var cell = List[UInt8](length=16, fill=0)  # GhosttyGridRef: a node, x and y.
        if external_call["terminal_grid_ref", Int32](terminal.handle, UInt16(column), UInt32(row), cell.unsafe_ptr()) != 0:
            return
        var position = List[Float64](length=2, fill=0)  # GhosttySurfacePosition.
        position[0] = Float64(self.x)
        position[1] = Float64(self.y) + Float64(at.offset)
        terminal.fresh = True
        var event = self.pressed if record.action == PRESS else (self.released if record.action == RELEASE else self.dragged)
        if record.action == PRESS:
            _ = external_call["ghostty_terminal_set", Int32](terminal.handle, _OPT_SELECTION, 0)
            self.selecting = False  # Or a click would copy the last selection again.
        _ = external_call["ghostty_selection_gesture_event_set", Int32](event, _EVENT_REF, cell.unsafe_ptr())
        if record.action != RELEASE:
            _ = external_call["ghostty_selection_gesture_event_set", Int32](event, _EVENT_POSITION, position.unsafe_ptr().unsafe_bitcast[UInt8]())
        if record.action == MOVE:
            var rectangle = record.modifiers & _ALT != 0
            var geometry: List[UInt32] = [UInt32(at.columns), UInt32(at.cell_width), 0, UInt32(at.height)]
            _ = external_call["ghostty_selection_gesture_event_set", Int32](event, _EVENT_RECTANGLE, Pointer(to=rectangle).unsafe_bitcast[UInt8]())
            _ = external_call["ghostty_selection_gesture_event_set", Int32](event, _EVENT_GEOMETRY, geometry.unsafe_ptr().unsafe_bitcast[UInt8]())
            if external_call["ghostty_selection_gesture_event", Int32](self.gesture, terminal.handle, event, Int(self.selection.unsafe_ptr())) == 0:
                _ = external_call["ghostty_terminal_set", Int32](terminal.handle, _OPT_SELECTION, Int(self.selection.unsafe_ptr()))
                self.selecting = True
        else:
            _ = external_call["ghostty_selection_gesture_event", Int32](self.gesture, terminal.handle, event, 0)
            if record.action == RELEASE and self.selecting:
                self._copy()

    def _copy(mut self):
        """The selection's text to /dev/clip, which the page offers to the browser's clipboard; where
        it cannot be written, the copy is lost and nothing else."""
        if external_call["ghostty_formatter_set", Int32](self.formatter, _FORMAT_SELECTION, self.selection.unsafe_ptr()) != 0:
            return
        var length = 0
        _ = external_call["ghostty_formatter_format_buf", Int32](self.formatter, 0, 0, Pointer(to=length))
        if length == 0:
            return
        var text = List[UInt8](length=length, fill=0)
        var written = 0
        if external_call["ghostty_formatter_format_buf", Int32](self.formatter, Int(text.unsafe_ptr()), length, Pointer(to=written)) == 0:
            try:
                write_clip(StringSlice(unsafe_from_utf8=Span(text)[:written]))
            except:
                pass
        _ = text^  # Its address went as an integer.

    def scroll(mut self, record: Record, at: Geometry):
        """A SCROLL record."""
        self.modifiers = record.modifiers
        self.view.wheel(Int(record.y), record.action, at.cell_height, at.rows * at.cell_height, at.scale, Int(perf_counter_ns()))

    def advance(mut self, mut terminal: Terminal, at: Geometry) -> List[UInt8]:
        """What there is to scroll for the next frame: the history's, or the program's wheel buttons,
        a row's worth each, at most a page, where it asked for the mouse."""
        var out = List[UInt8]()
        var pixels = self.view.step(Int(perf_counter_ns()))
        if pixels == 0:
            return out^
        if not self.tracking(terminal):
            if not terminal.scroll(pixels, at.cell_height):
                self.view.stop()
            return out^
        self.wheel += pixels
        var rows = abs(self.wheel) // at.cell_height
        var button = _WHEEL_UP if self.wheel < 0 else _WHEEL_DOWN
        self.wheel -= rows * at.cell_height * (-1 if self.wheel < 0 else 1)
        for _ in range(min(rows, at.rows)):
            out += self.report(terminal, _ACTION_PRESS, button, self.modifiers, at)
        return out^
