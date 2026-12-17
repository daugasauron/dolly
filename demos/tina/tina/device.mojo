"""Where a kernel runs: one source of kernels for every device, chosen by the context that runs them.

A kernel is the work of `width` pixels or elements at a point, `def k[width: Int](x: Int, y: Int,
...)`, written once; `submit` runs it over `columns` by `rows` points on the context's device:
- a context that launches kernels (a GPU, or any accelerator with a Mojo `DeviceContext`): one
  thread a point, width 1;
- the CPU's context (`DeviceContext(api="cpu")`): a SIMD loop along each row, `CPU_WIDTH` lanes
  (a row's lanes are its neighbours in memory; a narrower call finishes a row).
A kernel's arguments are what a device takes (pointers into the context's buffers, numbers): one
to eight of them. A program makes its context once (`default_context`) and passes it down; above
tina nothing asks which device it is.
"""

from std.algorithm import vectorize
from std.builtin.device_passable import DevicePassable
from std.math import ceildiv
from std.sys import simd_width_of
from max.gpu import global_idx
from max.gpu.host import DeviceContext

comptime CPU_WIDTH = simd_width_of[DType.uint32]() * 4
"""The CPU's lanes a call: four of its vectors, unrolled."""
comptime BLOCK = 16
"""A launch's threads a side: 16 by 16, 256 a block, WebGPU's limit."""


def default_context() raises -> DeviceContext:
    """The GPU's context where there is one, else the CPU's."""
    if DeviceContext.number_of_devices() > 0:
        return DeviceContext()
    return DeviceContext(api="cpu")


def on_cpu(ctx: DeviceContext) -> Bool:
    """Whether the context runs its kernels on the CPU."""
    return ctx.api() == "cpu"


def _grid1[A: DevicePassable & ImplicitlyCopyable, kernel: def[width: Int](Int, Int, A) thin -> None](columns: Int32, rows: Int32, a: A):
    var x = global_idx.x
    var y = global_idx.y
    if x < Int(columns) and y < Int(rows):
        kernel[1](x, y, a)


def submit[A: DevicePassable & ImplicitlyCopyable, //, kernel: def[width: Int](Int, Int, A) thin -> None](
    ctx: DeviceContext, columns: Int, rows: Int, a: A
) raises:
    """Runs `kernel` at every point of `columns` by `rows` on the context's device."""
    if columns <= 0 or rows <= 0:
        return
    if on_cpu(ctx):
        for y in range(rows):

            def step[width: Int](x: Int) {imm y, imm a}:
                kernel[width](x, y, a)

            vectorize[CPU_WIDTH](columns, step)
        return
    comptime launched = _grid1[A, kernel=kernel]
    ctx.enqueue_function[launched](
        Int32(columns), Int32(rows), a, grid_dim=(ceildiv(columns, BLOCK), ceildiv(rows, BLOCK)), block_dim=(BLOCK, BLOCK)
    )

def _grid2[A: DevicePassable & ImplicitlyCopyable, B: DevicePassable & ImplicitlyCopyable, kernel: def[width: Int](Int, Int, A, B) thin -> None](columns: Int32, rows: Int32, a: A, b: B):
    var x = global_idx.x
    var y = global_idx.y
    if x < Int(columns) and y < Int(rows):
        kernel[1](x, y, a, b)


def submit[A: DevicePassable & ImplicitlyCopyable, B: DevicePassable & ImplicitlyCopyable, //, kernel: def[width: Int](Int, Int, A, B) thin -> None](
    ctx: DeviceContext, columns: Int, rows: Int, a: A, b: B
) raises:
    """Runs `kernel` at every point of `columns` by `rows` on the context's device."""
    if columns <= 0 or rows <= 0:
        return
    if on_cpu(ctx):
        for y in range(rows):

            def step[width: Int](x: Int) {imm y, imm a, imm b}:
                kernel[width](x, y, a, b)

            vectorize[CPU_WIDTH](columns, step)
        return
    comptime launched = _grid2[A, B, kernel=kernel]
    ctx.enqueue_function[launched](
        Int32(columns), Int32(rows), a, b, grid_dim=(ceildiv(columns, BLOCK), ceildiv(rows, BLOCK)), block_dim=(BLOCK, BLOCK)
    )

def _grid3[A: DevicePassable & ImplicitlyCopyable, B: DevicePassable & ImplicitlyCopyable, C: DevicePassable & ImplicitlyCopyable, kernel: def[width: Int](Int, Int, A, B, C) thin -> None](columns: Int32, rows: Int32, a: A, b: B, c: C):
    var x = global_idx.x
    var y = global_idx.y
    if x < Int(columns) and y < Int(rows):
        kernel[1](x, y, a, b, c)


def submit[A: DevicePassable & ImplicitlyCopyable, B: DevicePassable & ImplicitlyCopyable, C: DevicePassable & ImplicitlyCopyable, //, kernel: def[width: Int](Int, Int, A, B, C) thin -> None](
    ctx: DeviceContext, columns: Int, rows: Int, a: A, b: B, c: C
) raises:
    """Runs `kernel` at every point of `columns` by `rows` on the context's device."""
    if columns <= 0 or rows <= 0:
        return
    if on_cpu(ctx):
        for y in range(rows):

            def step[width: Int](x: Int) {imm y, imm a, imm b, imm c}:
                kernel[width](x, y, a, b, c)

            vectorize[CPU_WIDTH](columns, step)
        return
    comptime launched = _grid3[A, B, C, kernel=kernel]
    ctx.enqueue_function[launched](
        Int32(columns), Int32(rows), a, b, c, grid_dim=(ceildiv(columns, BLOCK), ceildiv(rows, BLOCK)), block_dim=(BLOCK, BLOCK)
    )

def _grid4[A: DevicePassable & ImplicitlyCopyable, B: DevicePassable & ImplicitlyCopyable, C: DevicePassable & ImplicitlyCopyable, D: DevicePassable & ImplicitlyCopyable, kernel: def[width: Int](Int, Int, A, B, C, D) thin -> None](columns: Int32, rows: Int32, a: A, b: B, c: C, d: D):
    var x = global_idx.x
    var y = global_idx.y
    if x < Int(columns) and y < Int(rows):
        kernel[1](x, y, a, b, c, d)


def submit[A: DevicePassable & ImplicitlyCopyable, B: DevicePassable & ImplicitlyCopyable, C: DevicePassable & ImplicitlyCopyable, D: DevicePassable & ImplicitlyCopyable, //, kernel: def[width: Int](Int, Int, A, B, C, D) thin -> None](
    ctx: DeviceContext, columns: Int, rows: Int, a: A, b: B, c: C, d: D
) raises:
    """Runs `kernel` at every point of `columns` by `rows` on the context's device."""
    if columns <= 0 or rows <= 0:
        return
    if on_cpu(ctx):
        for y in range(rows):

            def step[width: Int](x: Int) {imm y, imm a, imm b, imm c, imm d}:
                kernel[width](x, y, a, b, c, d)

            vectorize[CPU_WIDTH](columns, step)
        return
    comptime launched = _grid4[A, B, C, D, kernel=kernel]
    ctx.enqueue_function[launched](
        Int32(columns), Int32(rows), a, b, c, d, grid_dim=(ceildiv(columns, BLOCK), ceildiv(rows, BLOCK)), block_dim=(BLOCK, BLOCK)
    )

def _grid5[A: DevicePassable & ImplicitlyCopyable, B: DevicePassable & ImplicitlyCopyable, C: DevicePassable & ImplicitlyCopyable, D: DevicePassable & ImplicitlyCopyable, E: DevicePassable & ImplicitlyCopyable, kernel: def[width: Int](Int, Int, A, B, C, D, E) thin -> None](columns: Int32, rows: Int32, a: A, b: B, c: C, d: D, e: E):
    var x = global_idx.x
    var y = global_idx.y
    if x < Int(columns) and y < Int(rows):
        kernel[1](x, y, a, b, c, d, e)


def submit[A: DevicePassable & ImplicitlyCopyable, B: DevicePassable & ImplicitlyCopyable, C: DevicePassable & ImplicitlyCopyable, D: DevicePassable & ImplicitlyCopyable, E: DevicePassable & ImplicitlyCopyable, //, kernel: def[width: Int](Int, Int, A, B, C, D, E) thin -> None](
    ctx: DeviceContext, columns: Int, rows: Int, a: A, b: B, c: C, d: D, e: E
) raises:
    """Runs `kernel` at every point of `columns` by `rows` on the context's device."""
    if columns <= 0 or rows <= 0:
        return
    if on_cpu(ctx):
        for y in range(rows):

            def step[width: Int](x: Int) {imm y, imm a, imm b, imm c, imm d, imm e}:
                kernel[width](x, y, a, b, c, d, e)

            vectorize[CPU_WIDTH](columns, step)
        return
    comptime launched = _grid5[A, B, C, D, E, kernel=kernel]
    ctx.enqueue_function[launched](
        Int32(columns), Int32(rows), a, b, c, d, e, grid_dim=(ceildiv(columns, BLOCK), ceildiv(rows, BLOCK)), block_dim=(BLOCK, BLOCK)
    )

def _grid6[A: DevicePassable & ImplicitlyCopyable, B: DevicePassable & ImplicitlyCopyable, C: DevicePassable & ImplicitlyCopyable, D: DevicePassable & ImplicitlyCopyable, E: DevicePassable & ImplicitlyCopyable, F: DevicePassable & ImplicitlyCopyable, kernel: def[width: Int](Int, Int, A, B, C, D, E, F) thin -> None](columns: Int32, rows: Int32, a: A, b: B, c: C, d: D, e: E, f: F):
    var x = global_idx.x
    var y = global_idx.y
    if x < Int(columns) and y < Int(rows):
        kernel[1](x, y, a, b, c, d, e, f)


def submit[A: DevicePassable & ImplicitlyCopyable, B: DevicePassable & ImplicitlyCopyable, C: DevicePassable & ImplicitlyCopyable, D: DevicePassable & ImplicitlyCopyable, E: DevicePassable & ImplicitlyCopyable, F: DevicePassable & ImplicitlyCopyable, //, kernel: def[width: Int](Int, Int, A, B, C, D, E, F) thin -> None](
    ctx: DeviceContext, columns: Int, rows: Int, a: A, b: B, c: C, d: D, e: E, f: F
) raises:
    """Runs `kernel` at every point of `columns` by `rows` on the context's device."""
    if columns <= 0 or rows <= 0:
        return
    if on_cpu(ctx):
        for y in range(rows):

            def step[width: Int](x: Int) {imm y, imm a, imm b, imm c, imm d, imm e, imm f}:
                kernel[width](x, y, a, b, c, d, e, f)

            vectorize[CPU_WIDTH](columns, step)
        return
    comptime launched = _grid6[A, B, C, D, E, F, kernel=kernel]
    ctx.enqueue_function[launched](
        Int32(columns), Int32(rows), a, b, c, d, e, f, grid_dim=(ceildiv(columns, BLOCK), ceildiv(rows, BLOCK)), block_dim=(BLOCK, BLOCK)
    )

def _grid7[A: DevicePassable & ImplicitlyCopyable, B: DevicePassable & ImplicitlyCopyable, C: DevicePassable & ImplicitlyCopyable, D: DevicePassable & ImplicitlyCopyable, E: DevicePassable & ImplicitlyCopyable, F: DevicePassable & ImplicitlyCopyable, G: DevicePassable & ImplicitlyCopyable, kernel: def[width: Int](Int, Int, A, B, C, D, E, F, G) thin -> None](columns: Int32, rows: Int32, a: A, b: B, c: C, d: D, e: E, f: F, g: G):
    var x = global_idx.x
    var y = global_idx.y
    if x < Int(columns) and y < Int(rows):
        kernel[1](x, y, a, b, c, d, e, f, g)


def submit[A: DevicePassable & ImplicitlyCopyable, B: DevicePassable & ImplicitlyCopyable, C: DevicePassable & ImplicitlyCopyable, D: DevicePassable & ImplicitlyCopyable, E: DevicePassable & ImplicitlyCopyable, F: DevicePassable & ImplicitlyCopyable, G: DevicePassable & ImplicitlyCopyable, //, kernel: def[width: Int](Int, Int, A, B, C, D, E, F, G) thin -> None](
    ctx: DeviceContext, columns: Int, rows: Int, a: A, b: B, c: C, d: D, e: E, f: F, g: G
) raises:
    """Runs `kernel` at every point of `columns` by `rows` on the context's device."""
    if columns <= 0 or rows <= 0:
        return
    if on_cpu(ctx):
        for y in range(rows):

            def step[width: Int](x: Int) {imm y, imm a, imm b, imm c, imm d, imm e, imm f, imm g}:
                kernel[width](x, y, a, b, c, d, e, f, g)

            vectorize[CPU_WIDTH](columns, step)
        return
    comptime launched = _grid7[A, B, C, D, E, F, G, kernel=kernel]
    ctx.enqueue_function[launched](
        Int32(columns), Int32(rows), a, b, c, d, e, f, g, grid_dim=(ceildiv(columns, BLOCK), ceildiv(rows, BLOCK)), block_dim=(BLOCK, BLOCK)
    )

def _grid8[A: DevicePassable & ImplicitlyCopyable, B: DevicePassable & ImplicitlyCopyable, C: DevicePassable & ImplicitlyCopyable, D: DevicePassable & ImplicitlyCopyable, E: DevicePassable & ImplicitlyCopyable, F: DevicePassable & ImplicitlyCopyable, G: DevicePassable & ImplicitlyCopyable, H: DevicePassable & ImplicitlyCopyable, kernel: def[width: Int](Int, Int, A, B, C, D, E, F, G, H) thin -> None](columns: Int32, rows: Int32, a: A, b: B, c: C, d: D, e: E, f: F, g: G, h: H):
    var x = global_idx.x
    var y = global_idx.y
    if x < Int(columns) and y < Int(rows):
        kernel[1](x, y, a, b, c, d, e, f, g, h)


def submit[A: DevicePassable & ImplicitlyCopyable, B: DevicePassable & ImplicitlyCopyable, C: DevicePassable & ImplicitlyCopyable, D: DevicePassable & ImplicitlyCopyable, E: DevicePassable & ImplicitlyCopyable, F: DevicePassable & ImplicitlyCopyable, G: DevicePassable & ImplicitlyCopyable, H: DevicePassable & ImplicitlyCopyable, //, kernel: def[width: Int](Int, Int, A, B, C, D, E, F, G, H) thin -> None](
    ctx: DeviceContext, columns: Int, rows: Int, a: A, b: B, c: C, d: D, e: E, f: F, g: G, h: H
) raises:
    """Runs `kernel` at every point of `columns` by `rows` on the context's device."""
    if columns <= 0 or rows <= 0:
        return
    if on_cpu(ctx):
        for y in range(rows):

            def step[width: Int](x: Int) {imm y, imm a, imm b, imm c, imm d, imm e, imm f, imm g, imm h}:
                kernel[width](x, y, a, b, c, d, e, f, g, h)

            vectorize[CPU_WIDTH](columns, step)
        return
    comptime launched = _grid8[A, B, C, D, E, F, G, H, kernel=kernel]
    ctx.enqueue_function[launched](
        Int32(columns), Int32(rows), a, b, c, d, e, f, g, h, grid_dim=(ceildiv(columns, BLOCK), ceildiv(rows, BLOCK)), block_dim=(BLOCK, BLOCK)
    )
