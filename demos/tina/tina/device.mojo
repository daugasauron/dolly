"""Where kernels run and their buffers live: one source of kernels for every device.

A kernel is the work of `width` pixels or elements at a point, `def k[width: Int](x: Int, y: Int,
...)`, written once (`tina.pixels`); a `Device` runs it over `columns` by `rows` points (`submit`):
- an accelerator (a GPU, or any device with a Mojo `DeviceContext` that launches kernels): one
  thread a point, width 1;
- the CPU: a SIMD loop along each row, `CPU_WIDTH` lanes a call at most, a narrower call at a row's
  end. A call's points lie inside an aligned group of `lanes` (a power of two; a tile's row).
A kernel's arguments are what a device takes (`Words` into the device's buffers, fixed-width
numbers): one to eight of them. The device also keeps the buffers, takes words up from the program
and down to it, and shows a buffer where the page can (`present`, surfaces); nothing above tina asks
which device it is.
"""

from std.algorithm import vectorize
from std.os import getenv
from std.builtin.device_passable import DevicePassable
from std.ffi import external_call
from std.math import ceildiv
from std.memory import unsafe_memcpy, unsafe_memmove
from std.sys import simd_width_of
from max.gpu import global_idx
from max.gpu.host import DeviceBuffer, DeviceContext

comptime CPU_WIDTH = simd_width_of[DType.uint32]() * 4
"""The CPU's lanes a call at most: four of its vectors, unrolled."""
comptime BLOCK = 16
"""A launch's threads a side: 16 by 16, 256 a block, WebGPU's limit."""

comptime Buffer = DeviceBuffer[DType.uint32]
"""A device's buffer of 32-bit words."""
comptime Words = Pointer[UInt32, MutUntrackedOrigin]
"""A kernel's argument: a buffer's words, written."""
comptime ReadWords = Pointer[UInt32, ImmUntrackedOrigin]
"""A kernel's argument: a buffer's words, read only."""


def words(buffer: Buffer) -> Words:
    """The buffer as a kernel writes it (or the program, a buffer of the CPU's)."""
    # SAFETY: a device's buffer is written through its pointer by the device's work, which the
    # device orders; its holder keeps it while that work runs.
    return Words(unsafe_from_address=Int(buffer.unsafe_ptr()))


def read_words(buffer: Buffer) -> ReadWords:
    """The buffer as a kernel reads it."""
    return ReadWords(unsafe_from_address=Int(buffer.unsafe_ptr()))


def chosen_cpu() -> Bool:
    """~/.config/tina/device says `cpu`."""
    try:
        with open(getenv("HOME") + "/.config/tina/device", "r") as f:
            return f.read().strip() == "cpu"
    except:
        return False


struct Device(Copyable, Movable):
    """A device: an accelerator where the program has one (`Device()`), else, or asked for, the CPU
    (`Device(cpu=True)`). A copy is the same device."""

    var ctx: DeviceContext
    var host: Bool  # Its buffers are the program's own memory: the CPU's.
    var scratch: Optional[Buffer]  # Rows on their way to another place of a buffer (`move`).

    def __init__(out self, cpu: Bool = False) raises:
        """The accelerator where there is one, else the CPU; the CPU where asked, or where
        ~/.config/tina/device says `cpu` (every program of that home on the CPU's SIMD: the GPU's
        and the CPU's frames compared)."""
        # Asked first: a context made where there is no accelerator may crash rather than raise.
        var accelerator = not cpu and not chosen_cpu() and DeviceContext.number_of_devices() > 0
        self.ctx = DeviceContext() if accelerator else DeviceContext(api="cpu")
        self.host = not accelerator
        self.scratch = None

    def name(self) -> String:
        """Its API's name: `cpu`, or the accelerator's (`webgpu` in Dolly)."""
        return String(self.ctx.api())

    def buffer(self, words: Int) raises -> Buffer:
        """A new buffer of the words, each 0."""
        var buffer = self.ctx.enqueue_create_buffer[DType.uint32](max(words, 1))
        buffer.enqueue_fill(0)
        if self.host:
            self.ctx.synchronize()  # Filled, maybe on another thread, before the program writes it.
        return buffer^

    def write(self, buffer: Buffer, at: Int, source: ImmPointer[UInt32, _], count: Int) raises:
        """`count` words from the program into the buffer from `at`; the source is read before the
        call returns."""
        if count <= 0:
            return
        if self.host:
            unsafe_memcpy(dest=words(buffer).unsafe_offset(at), src=source, count=count)
            return
        self.ctx.enqueue_copy(buffer.create_sub_buffer[DType.uint32](at, count), source)

    def write_file(self, buffer: Buffer, at: Int, fd: Int32, offset: Int, count: Int) raises:
        """`count` words of a file from byte `offset` into the buffer from `at`: on the CPU read
        straight into it."""
        if count <= 0:
            return
        if self.host:
            _ = external_call["pread", Int](fd, words(buffer).unsafe_offset(at), count * 4, offset)
            return
        var read = List[UInt32](length=count, fill=0)
        _ = external_call["pread", Int](fd, read.unsafe_ptr(), count * 4, offset)
        self.write(buffer, at, read.unsafe_ptr().as_imm(), count)

    def fill(self, buffer: Buffer, at: Int, count: Int, value: UInt32) raises:
        if count <= 0:
            return
        if self.host:
            var to = words(buffer).unsafe_offset(at)
            for i in range(count):
                to.unsafe_offset(i)[] = value
            return
        buffer.create_sub_buffer[DType.uint32](at, count).enqueue_fill(value)

    def copy(self, target: Buffer, at: Int, source: Buffer, start: Int, count: Int) raises:
        """`count` words of one buffer from `start` into another from `at`."""
        if count <= 0:
            return
        if self.host:
            unsafe_memcpy(dest=words(target).unsafe_offset(at), src=read_words(source).unsafe_offset(start), count=count)
            return
        self.ctx.enqueue_copy(target.create_sub_buffer[DType.uint32](at, count), source.create_sub_buffer[DType.uint32](start, count))

    def move(mut self, buffer: Buffer, start: Int, at: Int, count: Int) raises:
        """`count` words of the buffer from `start` to `at`, the two places overlapping or not (rows
        scrolled): on an accelerator through a scratch buffer, which copies no buffer onto itself."""
        if count <= 0 or start == at:
            return
        if self.host:
            unsafe_memmove(dest=words(buffer).unsafe_offset(at), src=read_words(buffer).unsafe_offset(start), count=count)
            return
        if not self.scratch or len(self.scratch.value()) < count:
            self.scratch = self.ctx.enqueue_create_buffer[DType.uint32](count)
        var through = self.scratch.value().create_sub_buffer[DType.uint32](0, count)
        self.ctx.enqueue_copy(through, buffer.create_sub_buffer[DType.uint32](start, count))
        self.ctx.enqueue_copy(buffer.create_sub_buffer[DType.uint32](at, count), through)

    def read(self, buffer: Buffer, at: Int, target: MutPointer[UInt32, _], count: Int) raises:
        """`count` words of the buffer from `at` down to the program, the device's work done first."""
        if count <= 0:
            return
        if self.host:
            unsafe_memcpy(dest=target, src=read_words(buffer).unsafe_offset(at), count=count)
            return
        self.ctx.enqueue_copy(target, buffer.create_sub_buffer[DType.uint32](at, count))
        self.ctx.synchronize()

    def read_rect(
        self, buffer: Buffer, stride: Int, x: Int, y: Int, width: Int, height: Int, target: MutPointer[UInt32, _],
        target_stride: Int,
    ) raises:
        """A rectangle of a buffer of rows `stride` words apart down to the program, `target` its top
        left, rows `target_stride` apart."""
        if width <= 0 or height <= 0:
            return
        if self.host:
            for row in range(height):
                unsafe_memcpy(
                    dest=target.unsafe_offset(row * target_stride),
                    src=read_words(buffer).unsafe_offset((y + row) * stride + x),
                    count=width,
                )
            return
        var rows = List[UInt32](length=height * stride, fill=0)
        self.read(buffer, y * stride, rows.unsafe_ptr(), height * stride)
        for row in range(height):
            unsafe_memcpy(dest=target.unsafe_offset(row * target_stride), src=rows.unsafe_ptr().unsafe_offset(row * stride + x), count=width)

    def synchronize(self) raises:
        """Until the device's work is done."""
        self.ctx.synchronize()

    def shares(self) -> Bool:
        """Whether its buffers can be another program's and the page's (Dolly's gpu@0: surfaces and
        presents); the CPU's are its own memory."""
        return not self.host

    def surface_handle(self, buffer: Buffer) raises -> UInt64:
        """The buffer's handle for another program, which imports it (`import_surface`); the
        buffer's work so far goes to the device's queue, not waited for."""
        return self.ctx.surface_handle(buffer)

    def import_surface(self, handle: UInt64, count: Int) raises -> Buffer:
        """Another program's buffer of `count` words, by its handle, held while the result is."""
        return self.ctx.import_surface[DType.uint32](handle, count)

    def present(self, buffer: Buffer, width: Int, height: Int) raises:
        """The buffer, rows of `width` RGBA pixels, shown on the page once its work is done; the work
        goes now."""
        self.ctx.enqueue_present(buffer, width, height)


    def submit[A: DevicePassable & ImplicitlyCopyable, //, kernel: def[width: Int](Int, Int, A) thin -> None, lanes: Int = CPU_WIDTH](
        self, columns: Int, rows: Int, a: A
    ) raises:
        """Runs `kernel` at every point of `columns` by `rows`."""
        if columns <= 0 or rows <= 0:
            return
        if self.host:
            for y in range(rows):

                def step[width: Int](x: Int) {imm y, imm a}:
                    kernel[width](x, y, a)

                vectorize[min(lanes, CPU_WIDTH)](columns, step)
            return
        comptime launched = _grid1[A, kernel=kernel]
        self.ctx.enqueue_function[launched](
            Int32(columns), Int32(rows), a, grid_dim=(ceildiv(columns, BLOCK), ceildiv(rows, BLOCK)), block_dim=(BLOCK, BLOCK)
        )

    def submit[A: DevicePassable & ImplicitlyCopyable, B: DevicePassable & ImplicitlyCopyable, //, kernel: def[width: Int](Int, Int, A, B) thin -> None, lanes: Int = CPU_WIDTH](
        self, columns: Int, rows: Int, a: A, b: B
    ) raises:
        """Runs `kernel` at every point of `columns` by `rows`."""
        if columns <= 0 or rows <= 0:
            return
        if self.host:
            for y in range(rows):

                def step[width: Int](x: Int) {imm y, imm a, imm b}:
                    kernel[width](x, y, a, b)

                vectorize[min(lanes, CPU_WIDTH)](columns, step)
            return
        comptime launched = _grid2[A, B, kernel=kernel]
        self.ctx.enqueue_function[launched](
            Int32(columns), Int32(rows), a, b, grid_dim=(ceildiv(columns, BLOCK), ceildiv(rows, BLOCK)), block_dim=(BLOCK, BLOCK)
        )

    def submit[A: DevicePassable & ImplicitlyCopyable, B: DevicePassable & ImplicitlyCopyable, C: DevicePassable & ImplicitlyCopyable, //, kernel: def[width: Int](Int, Int, A, B, C) thin -> None, lanes: Int = CPU_WIDTH](
        self, columns: Int, rows: Int, a: A, b: B, c: C
    ) raises:
        """Runs `kernel` at every point of `columns` by `rows`."""
        if columns <= 0 or rows <= 0:
            return
        if self.host:
            for y in range(rows):

                def step[width: Int](x: Int) {imm y, imm a, imm b, imm c}:
                    kernel[width](x, y, a, b, c)

                vectorize[min(lanes, CPU_WIDTH)](columns, step)
            return
        comptime launched = _grid3[A, B, C, kernel=kernel]
        self.ctx.enqueue_function[launched](
            Int32(columns), Int32(rows), a, b, c, grid_dim=(ceildiv(columns, BLOCK), ceildiv(rows, BLOCK)), block_dim=(BLOCK, BLOCK)
        )

    def submit[A: DevicePassable & ImplicitlyCopyable, B: DevicePassable & ImplicitlyCopyable, C: DevicePassable & ImplicitlyCopyable, D: DevicePassable & ImplicitlyCopyable, //, kernel: def[width: Int](Int, Int, A, B, C, D) thin -> None, lanes: Int = CPU_WIDTH](
        self, columns: Int, rows: Int, a: A, b: B, c: C, d: D
    ) raises:
        """Runs `kernel` at every point of `columns` by `rows`."""
        if columns <= 0 or rows <= 0:
            return
        if self.host:
            for y in range(rows):

                def step[width: Int](x: Int) {imm y, imm a, imm b, imm c, imm d}:
                    kernel[width](x, y, a, b, c, d)

                vectorize[min(lanes, CPU_WIDTH)](columns, step)
            return
        comptime launched = _grid4[A, B, C, D, kernel=kernel]
        self.ctx.enqueue_function[launched](
            Int32(columns), Int32(rows), a, b, c, d, grid_dim=(ceildiv(columns, BLOCK), ceildiv(rows, BLOCK)), block_dim=(BLOCK, BLOCK)
        )

    def submit[A: DevicePassable & ImplicitlyCopyable, B: DevicePassable & ImplicitlyCopyable, C: DevicePassable & ImplicitlyCopyable, D: DevicePassable & ImplicitlyCopyable, E: DevicePassable & ImplicitlyCopyable, //, kernel: def[width: Int](Int, Int, A, B, C, D, E) thin -> None, lanes: Int = CPU_WIDTH](
        self, columns: Int, rows: Int, a: A, b: B, c: C, d: D, e: E
    ) raises:
        """Runs `kernel` at every point of `columns` by `rows`."""
        if columns <= 0 or rows <= 0:
            return
        if self.host:
            for y in range(rows):

                def step[width: Int](x: Int) {imm y, imm a, imm b, imm c, imm d, imm e}:
                    kernel[width](x, y, a, b, c, d, e)

                vectorize[min(lanes, CPU_WIDTH)](columns, step)
            return
        comptime launched = _grid5[A, B, C, D, E, kernel=kernel]
        self.ctx.enqueue_function[launched](
            Int32(columns), Int32(rows), a, b, c, d, e, grid_dim=(ceildiv(columns, BLOCK), ceildiv(rows, BLOCK)), block_dim=(BLOCK, BLOCK)
        )

    def submit[A: DevicePassable & ImplicitlyCopyable, B: DevicePassable & ImplicitlyCopyable, C: DevicePassable & ImplicitlyCopyable, D: DevicePassable & ImplicitlyCopyable, E: DevicePassable & ImplicitlyCopyable, F: DevicePassable & ImplicitlyCopyable, //, kernel: def[width: Int](Int, Int, A, B, C, D, E, F) thin -> None, lanes: Int = CPU_WIDTH](
        self, columns: Int, rows: Int, a: A, b: B, c: C, d: D, e: E, f: F
    ) raises:
        """Runs `kernel` at every point of `columns` by `rows`."""
        if columns <= 0 or rows <= 0:
            return
        if self.host:
            for y in range(rows):

                def step[width: Int](x: Int) {imm y, imm a, imm b, imm c, imm d, imm e, imm f}:
                    kernel[width](x, y, a, b, c, d, e, f)

                vectorize[min(lanes, CPU_WIDTH)](columns, step)
            return
        comptime launched = _grid6[A, B, C, D, E, F, kernel=kernel]
        self.ctx.enqueue_function[launched](
            Int32(columns), Int32(rows), a, b, c, d, e, f, grid_dim=(ceildiv(columns, BLOCK), ceildiv(rows, BLOCK)), block_dim=(BLOCK, BLOCK)
        )

    def submit[A: DevicePassable & ImplicitlyCopyable, B: DevicePassable & ImplicitlyCopyable, C: DevicePassable & ImplicitlyCopyable, D: DevicePassable & ImplicitlyCopyable, E: DevicePassable & ImplicitlyCopyable, F: DevicePassable & ImplicitlyCopyable, G: DevicePassable & ImplicitlyCopyable, //, kernel: def[width: Int](Int, Int, A, B, C, D, E, F, G) thin -> None, lanes: Int = CPU_WIDTH](
        self, columns: Int, rows: Int, a: A, b: B, c: C, d: D, e: E, f: F, g: G
    ) raises:
        """Runs `kernel` at every point of `columns` by `rows`."""
        if columns <= 0 or rows <= 0:
            return
        if self.host:
            for y in range(rows):

                def step[width: Int](x: Int) {imm y, imm a, imm b, imm c, imm d, imm e, imm f, imm g}:
                    kernel[width](x, y, a, b, c, d, e, f, g)

                vectorize[min(lanes, CPU_WIDTH)](columns, step)
            return
        comptime launched = _grid7[A, B, C, D, E, F, G, kernel=kernel]
        self.ctx.enqueue_function[launched](
            Int32(columns), Int32(rows), a, b, c, d, e, f, g, grid_dim=(ceildiv(columns, BLOCK), ceildiv(rows, BLOCK)), block_dim=(BLOCK, BLOCK)
        )

    def submit[A: DevicePassable & ImplicitlyCopyable, B: DevicePassable & ImplicitlyCopyable, C: DevicePassable & ImplicitlyCopyable, D: DevicePassable & ImplicitlyCopyable, E: DevicePassable & ImplicitlyCopyable, F: DevicePassable & ImplicitlyCopyable, G: DevicePassable & ImplicitlyCopyable, H: DevicePassable & ImplicitlyCopyable, //, kernel: def[width: Int](Int, Int, A, B, C, D, E, F, G, H) thin -> None, lanes: Int = CPU_WIDTH](
        self, columns: Int, rows: Int, a: A, b: B, c: C, d: D, e: E, f: F, g: G, h: H
    ) raises:
        """Runs `kernel` at every point of `columns` by `rows`."""
        if columns <= 0 or rows <= 0:
            return
        if self.host:
            for y in range(rows):

                def step[width: Int](x: Int) {imm y, imm a, imm b, imm c, imm d, imm e, imm f, imm g, imm h}:
                    kernel[width](x, y, a, b, c, d, e, f, g, h)

                vectorize[min(lanes, CPU_WIDTH)](columns, step)
            return
        comptime launched = _grid8[A, B, C, D, E, F, G, H, kernel=kernel]
        self.ctx.enqueue_function[launched](
            Int32(columns), Int32(rows), a, b, c, d, e, f, g, h, grid_dim=(ceildiv(columns, BLOCK), ceildiv(rows, BLOCK)), block_dim=(BLOCK, BLOCK)
        )

def _grid1[A: DevicePassable & ImplicitlyCopyable, kernel: def[width: Int](Int, Int, A) thin -> None](columns: Int32, rows: Int32, a: A):
    var x = global_idx.x
    var y = global_idx.y
    if x < Int(columns) and y < Int(rows):
        kernel[1](x, y, a)

def _grid2[A: DevicePassable & ImplicitlyCopyable, B: DevicePassable & ImplicitlyCopyable, kernel: def[width: Int](Int, Int, A, B) thin -> None](columns: Int32, rows: Int32, a: A, b: B):
    var x = global_idx.x
    var y = global_idx.y
    if x < Int(columns) and y < Int(rows):
        kernel[1](x, y, a, b)

def _grid3[A: DevicePassable & ImplicitlyCopyable, B: DevicePassable & ImplicitlyCopyable, C: DevicePassable & ImplicitlyCopyable, kernel: def[width: Int](Int, Int, A, B, C) thin -> None](columns: Int32, rows: Int32, a: A, b: B, c: C):
    var x = global_idx.x
    var y = global_idx.y
    if x < Int(columns) and y < Int(rows):
        kernel[1](x, y, a, b, c)

def _grid4[A: DevicePassable & ImplicitlyCopyable, B: DevicePassable & ImplicitlyCopyable, C: DevicePassable & ImplicitlyCopyable, D: DevicePassable & ImplicitlyCopyable, kernel: def[width: Int](Int, Int, A, B, C, D) thin -> None](columns: Int32, rows: Int32, a: A, b: B, c: C, d: D):
    var x = global_idx.x
    var y = global_idx.y
    if x < Int(columns) and y < Int(rows):
        kernel[1](x, y, a, b, c, d)

def _grid5[A: DevicePassable & ImplicitlyCopyable, B: DevicePassable & ImplicitlyCopyable, C: DevicePassable & ImplicitlyCopyable, D: DevicePassable & ImplicitlyCopyable, E: DevicePassable & ImplicitlyCopyable, kernel: def[width: Int](Int, Int, A, B, C, D, E) thin -> None](columns: Int32, rows: Int32, a: A, b: B, c: C, d: D, e: E):
    var x = global_idx.x
    var y = global_idx.y
    if x < Int(columns) and y < Int(rows):
        kernel[1](x, y, a, b, c, d, e)

def _grid6[A: DevicePassable & ImplicitlyCopyable, B: DevicePassable & ImplicitlyCopyable, C: DevicePassable & ImplicitlyCopyable, D: DevicePassable & ImplicitlyCopyable, E: DevicePassable & ImplicitlyCopyable, F: DevicePassable & ImplicitlyCopyable, kernel: def[width: Int](Int, Int, A, B, C, D, E, F) thin -> None](columns: Int32, rows: Int32, a: A, b: B, c: C, d: D, e: E, f: F):
    var x = global_idx.x
    var y = global_idx.y
    if x < Int(columns) and y < Int(rows):
        kernel[1](x, y, a, b, c, d, e, f)

def _grid7[A: DevicePassable & ImplicitlyCopyable, B: DevicePassable & ImplicitlyCopyable, C: DevicePassable & ImplicitlyCopyable, D: DevicePassable & ImplicitlyCopyable, E: DevicePassable & ImplicitlyCopyable, F: DevicePassable & ImplicitlyCopyable, G: DevicePassable & ImplicitlyCopyable, kernel: def[width: Int](Int, Int, A, B, C, D, E, F, G) thin -> None](columns: Int32, rows: Int32, a: A, b: B, c: C, d: D, e: E, f: F, g: G):
    var x = global_idx.x
    var y = global_idx.y
    if x < Int(columns) and y < Int(rows):
        kernel[1](x, y, a, b, c, d, e, f, g)

def _grid8[A: DevicePassable & ImplicitlyCopyable, B: DevicePassable & ImplicitlyCopyable, C: DevicePassable & ImplicitlyCopyable, D: DevicePassable & ImplicitlyCopyable, E: DevicePassable & ImplicitlyCopyable, F: DevicePassable & ImplicitlyCopyable, G: DevicePassable & ImplicitlyCopyable, H: DevicePassable & ImplicitlyCopyable, kernel: def[width: Int](Int, Int, A, B, C, D, E, F, G, H) thin -> None](columns: Int32, rows: Int32, a: A, b: B, c: C, d: D, e: E, f: F, g: G, h: H):
    var x = global_idx.x
    var y = global_idx.y
    if x < Int(columns) and y < Int(rows):
        kernel[1](x, y, a, b, c, d, e, f, g, h)
