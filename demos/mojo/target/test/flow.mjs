// A Mojo program of random control flow: functions of nested ifs, loops, breaks, continues and returns over
// integers, each run by the host and as a kernel, whose WGSL has to take every thread the same way. The seed is
// fixed, so every run compiles the same text.
export function flowProgram(count = 6, seed = 20261225) {
  const next = () => (seed = Math.imul(seed ^ (seed >>> 15), 0x2c1b3c6d) + 0x9e3779b9 | 0) >>> 8;
  const below = n => next() % n;
  const functions = Array.from({ length: count }, (_, f) => {
    const lines = [], say = (depth, text) => lines.push("    ".repeat(depth) + text);
    const condition = () => `(x >> ${below(13)}) & ${[1, 3, 5][below(3)]} == ${below(2)}`;
    const mix = depth => say(depth, `x = (x ^ (x >> ${3 + below(12)})) * ${2 * below(1 << 20) + 1} + ${below(1000)}`);
    function block(depth, loops) {
      mix(depth);
      for (let n = 1 + below(2); n; n--) {
        const kind = below(8);
        if (depth < 5 && kind < 4) {
          say(depth, `if ${condition()}:`); block(depth + 1, loops);
          if (kind < 2) { say(depth, "else:"); block(depth + 1, loops); }
        } else if (depth < 4 && kind < 6) {
          say(depth, `while fuel > 0 and ${condition()}:`); say(depth + 1, "fuel -= 1"); block(depth + 1, loops + 1);
        } else if (loops && kind === 6) {
          say(depth, `if ${condition()}:`); mix(depth + 1); say(depth + 1, ["break", "continue"][below(2)]);
        } else {
          say(depth, `if ${condition()}:`); say(depth + 1, `return x + ${below(1000)}`);
        }
        mix(depth);
      }
    }
    block(1, 0);
    return `def flow${f}(start: UInt32) -> UInt32:\n    var x = start\n    var fuel = 200\n${lines.join("\n")}\n    return x\n`;
  });
  return `from std.atomic import Atomic
from max.gpu import global_idx, thread_idx
from max.gpu.host import DeviceContext
from max.gpu.memory import AddressSpace
from max.gpu.sync import barrier
from std.memory import stack_allocation

comptime N = 256
comptime BLOCK = 32


${functions.join("\n\n")}

def flow[which: Int](x: UInt32) -> UInt32:
    comptime match which:
${functions.map((_, f) => `        case ${f}:\n            return flow${f}(x)\n`).join("")}        case _:
            return 0


def start(i: Int) -> UInt32:
    return UInt32(i) * 2654435769 + 12345


def kernel[which: Int](result: Pointer[UInt32, MutUntrackedOrigin]):
    var i = global_idx.x
    result[unsafe_offset=i] = flow[which](start(i))


def rounds(i: Int) -> Int:
    """How often a thread waits: not all alike, and some never."""
    return i * 7 % 6


def meet(result: Pointer[UInt32, MutUntrackedOrigin], sum: Pointer[UInt32, MutUntrackedOrigin]):
    """Barriers in a loop and in one of its branches, that threads leave at different times. Before each a thread
    leaves a number for its neighbour, which reads it after."""
    var slots = stack_allocation[BLOCK, UInt32, address_space=AddressSpace.SHARED]()
    var i = thread_idx.x
    slots[unsafe_offset=i] = UInt32(i)
    barrier()
    var x = UInt32(global_idx.x)
    var turn = 0
    while turn < rounds(i):
        x = x * 3 + slots[unsafe_offset=(i + 1) % BLOCK]
        if (i + turn) % 2 == 0:
            x += 1
            barrier()
        else:
            _ = Atomic[UInt32].fetch_add(sum, UInt32(i + turn))
            barrier()
            x ^= 5
        slots[unsafe_offset=i] = UInt32(i * 100 + turn)
        barrier()
        turn += 1
    result[unsafe_offset=global_idx.x] = x


def main() raises:
    var ctx = DeviceContext()
    var result = ctx.enqueue_create_buffer[DType.uint32](N)
    var sum = ctx.enqueue_create_buffer[DType.uint32](1)
    var host = List[UInt32](length=N, fill=0)
    var wrong = 0
    comptime for which in range(${count}):
        ctx.enqueue_function[kernel[which]](result, grid_dim=N // BLOCK, block_dim=BLOCK)
        ctx.enqueue_copy(host.unsafe_ptr(), result)
        ctx.synchronize()
        for i in range(N):
            if host[i] != flow[which](start(i)):
                wrong += 1

    sum.enqueue_fill(0)
    ctx.enqueue_function[meet](result, sum, grid_dim=N // BLOCK, block_dim=BLOCK)
    ctx.enqueue_copy(host.unsafe_ptr(), result)
    var total = List[UInt32](length=1, fill=0)
    ctx.enqueue_copy(total.unsafe_ptr(), sum)
    ctx.synchronize()
    var unmet = 0
    var expected = UInt32(0)
    for g in range(N):
        var i = g % BLOCK
        var neighbour = (i + 1) % BLOCK
        var x = UInt32(g)
        for turn in range(rounds(i)):
            var left = neighbour if turn == 0 or rounds(neighbour) == 0 else (
                neighbour * 100 + min(turn, rounds(neighbour)) - 1
            )
            x = x * 3 + UInt32(left)
            if (i + turn) % 2 == 0:
                x += 1
            else:
                x ^= 5
                expected += UInt32(i + turn)
        if host[g] != x:
            unmet += 1
    print("MOJO-FLOW wrong:", wrong, unmet, total[0] == expected)
`;
}
