"""tina.device: one kernel run on the accelerator (where there is one) and the CPU over a grid of 70
by 5 (a row's end is a narrower SIMD call on the CPU), the results equal; a kernel of eight
arguments; a buffer's words moved over themselves. Natively: `mojo run -I . test/device.mojo` from
demos/tina."""

from std.testing import assert_equal

from tina.device import Device, read_words, words

comptime COLUMNS = 70
comptime ROWS = 5


def scaled[width: Int](x: Int, y: Int, source: Pointer[UInt32, ImmUntrackedOrigin], target: Pointer[UInt32, MutUntrackedOrigin],
    stride: Int32, factor: UInt32):
    var at = y * Int(stride) + x
    target.unsafe_offset(at).unsafe_store[width=width](source.unsafe_offset(at).unsafe_load[width=width]() * factor + UInt32(y))


def eight[width: Int](x: Int, y: Int, target: Pointer[UInt32, MutUntrackedOrigin], a: UInt32, b: UInt32, c: UInt32, d: UInt32,
    e: UInt32, f: UInt32, g: UInt32):
    target.unsafe_offset(y * COLUMNS + x).unsafe_store[width=width](SIMD[DType.uint32, width](a + b + c + d + e + f + g))


def run(mut device: Device) raises -> List[UInt32]:
    var counted = List[UInt32](length=COLUMNS * ROWS, fill=0)
    for i in range(COLUMNS * ROWS):
        counted[i] = UInt32(i)
    var source = device.buffer(COLUMNS * ROWS)
    var target = device.buffer(COLUMNS * ROWS)
    device.write(source, 0, counted.unsafe_ptr().as_imm(), COLUMNS * ROWS)
    device.submit[scaled](COLUMNS, ROWS, read_words(source), words(target), Int32(COLUMNS), UInt32(3))
    var result = List[UInt32](length=COLUMNS * ROWS, fill=0)
    device.read(target, 0, result.unsafe_ptr(), COLUMNS * ROWS)
    # The first two rows over the next two, then down to the program.
    device.move(target, 0, COLUMNS, 2 * COLUMNS)
    var moved = List[UInt32](length=COLUMNS * ROWS, fill=0)
    device.read(target, 0, moved.unsafe_ptr(), COLUMNS * ROWS)
    for i in range(2 * COLUMNS):
        assert_equal(moved[COLUMNS + i], result[i])
    # The kernel read it through a pointer: kept until the device's work is done.
    _ = source^
    return result^


def main() raises:
    var cpu_device = Device(cpu=True)
    var cpu = run(cpu_device)
    for y in range(ROWS):
        for x in range(COLUMNS):
            assert_equal(cpu[y * COLUMNS + x], UInt32(y * COLUMNS + x) * 3 + UInt32(y))
    var device = Device()
    if device.shares():
        var accelerated = run(device)
        for i in range(COLUMNS * ROWS):
            assert_equal(accelerated[i], cpu[i])
    var target = cpu_device.buffer(COLUMNS * ROWS)
    cpu_device.submit[eight](COLUMNS, ROWS, words(target), UInt32(1), UInt32(2), UInt32(3), UInt32(4), UInt32(5), UInt32(6), UInt32(7))
    var last = List[UInt32](length=1, fill=0)
    cpu_device.read(target, COLUMNS * ROWS - 1, last.unsafe_ptr(), 1)
    assert_equal(last[0], UInt32(28))
    print("device: checks passed on", device.name(), "and the CPU")
