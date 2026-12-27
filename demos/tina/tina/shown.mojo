"""A device's buffer of pixels shown, on the display or in a window, whichever the device is: where
its buffers are shared (an accelerator's in Dolly) the buffer itself goes, presented or as the
window's surface; else (the CPU's) its damaged rows are copied.
"""

from .device import Buffer, Device
from .leases import Display
from .pixels import Rect, merged
from .windows import Window


struct OnDisplay(Movable):
    """What of a screen, a device's buffer, the display has not shown yet."""

    var pending: List[Rect]  # Drawn, not yet shown.
    var previous: List[Rect]  # What the frame before showed anew: the display's other buffer lacks it.

    def __init__(out self):
        self.pending = List[Rect]()
        self.previous = List[Rect]()

    def behind(self) -> Bool:
        """Whether the screen has changes the display has not shown."""
        return len(self.pending) != 0

    def show(
        mut self, mut display: Display, device: Device, screen: Buffer, width: Int, height: Int, damage: List[Rect]
    ) raises -> Bool:
        """The screen, rows of `width` pixels, shown, not waiting for the page: presented whole, or
        where it changed in a display's frame (the damage since the frame before and that frame's,
        as the display's two buffers take turns). False when the display has no frame."""
        if device.shares():
            device.present(screen, width, height)
            return True
        self.pending.extend(damage.copy())
        var resized = UInt32(width) != display.surface.width or UInt32(height) != display.surface.height
        var frame = display.frame(width, height)
        if frame.pixels == 0:
            return False
        if resized:
            # New buffers at another size: all of the screen in each.
            self.previous = [Rect(0, 0, width, height)]
        var region = self.pending.copy()
        region.extend(self.previous.copy())
        var pixels = Pointer[UInt32, MutUntrackedOrigin](unsafe_from_address=frame.pixels)
        var stride = Int(frame.stride) // 4
        for rect in merged(region):
            var left = max(rect.x, 0)
            var top = max(rect.y, 0)
            var right = min(rect.x + rect.width, width)
            var bottom = min(rect.y + rect.height, height)
            device.read_rect(screen, width, left, top, right - left, bottom - top, pixels.unsafe_offset(top * stride + left), stride)
        display.present(frame)
        self.previous = self.pending^
        self.pending = List[Rect]()
        return True


struct InWindow(Movable):
    """What of a screen, a device's buffer, the window's manager was given."""

    var given: List[Buffer]  # The window's surface, and until the frame after its first the one
    # before, which the manager may still be importing.
    var rows: List[UInt32]  # Damaged rows on their way to the frame file.

    def __init__(out self):
        self.given = List[Buffer]()
        self.rows = List[UInt32]()

    def resize(mut self, mut window: Window, device: Device, width: Int, height: Int) raises:
        """The window at another size. A surface's is said with the first frame at it (`show`), so
        that the manager has no size without its picture: it shows the one before until then."""
        if device.shares():
            window.width = width
            window.height = height
        else:
            window.resize(width, height)

    def show(mut self, mut window: Window, device: Device, screen: Buffer, shown: List[Rect]) raises:
        """A screen of the window's size, a device's buffer, shown as the window's pixels over the
        rows `shown` covers: the buffer is the window's surface, which the manager imports, or the
        rows go into its frame file."""
        var width = window.width
        if device.shares():
            # Its handle sends the frame's work to the device's queue, not waiting for it: the manager's
            # present of the damage comes after it there, and the next frame's work after that present
            # (it waits for FRAME).
            var handle = device.surface_handle(screen)
            if not self.given or device.surface_handle(self.given[len(self.given) - 1]) != handle:
                window.command(String("size ", width, " ", window.height, "\nsurface ", handle))
                self.given.append(screen)
                if len(self.given) > 2:
                    _ = self.given.pop(0)
            elif len(self.given) > 1:
                _ = self.given.pop(0)
            for rect in merged(shown):
                var top = max(rect.y, 0)
                var count = min(rect.y + rect.height, window.height) - top
                if count > 0:
                    window.damage(0, top, width, count)
            return
        for rect in merged(shown):
            var top = max(rect.y, 0)
            var count = min(rect.y + rect.height, window.height) - top
            if count <= 0:
                continue
            self.rows.resize(count * width, 0)
            device.read_rect(screen, width, 0, top, width, count, self.rows.unsafe_ptr(), width)
            window.write_rows(top, count, Span(self.rows))
            window.damage(0, top, width, count)
