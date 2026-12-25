"""The kernels of the deep hedger's fit: the law's worth of every contract, backward from its last
day; the futures drawn from it; every book hedged through them with the chain's own contracts at
their quotes of the day; and what each learns from the bills.

One iteration, a submit a kernel (`fit.Fit.step`):
- `worth_day` from the last day to the first: a contract's mean payoff, by the logarithm of
  strike over stock and the state of volatility, on a grid. No quote and no cost in it.
- `quote_today`: today's bids and asks, worth and toll, against the market's.
- `seed_back`, `back_day`, `gather_law`: how the quotes' misses change with the law.
- `draw_paths`, `look`: futures, and each day's worth, slope and tolls of each contract on them.
- `roll`: books opened on any day and held to their contract's end; `count_books`: each
  contract's bills and what they were off by; `roll_back`: how the hedger's loss changes with its numbers.
- `teach`: the toll, what a book still pays from a day on, learns the bills just paid.
- `total`, `adam`: sums and steps.

Every buffer is of 32-bit words read as floats; a whole number there is below 2^24.
"""

from std.collections.array import Array
from std.math import exp, floor, log, sqrt, tanh

from tina.device import Buffer

comptime Floats = Pointer[Float32, MutUntrackedOrigin]


def floats(buffer: Buffer) -> Floats:
    """A device's buffer as its kernels read and write it."""
    # SAFETY: a device's buffer is written through its pointer by the device's work, in order.
    return Floats(unsafe_from_address=Int(buffer.unsafe_ptr()))


comptime ATOMS = 49  # The moves a day can make, before its scale.
comptime SCALES = 13  # The grid's states of volatility, -1.5 to 1.5 as logarithms.
comptime SCALE_STEP = Float32(0.25)
comptime SCALE_END = Float32(1.5)
comptime LEVELS = 161  # The grid's logarithms of strike over stock, -0.8 to 0.8.
comptime LEVEL_STEP = Float32(0.01)
comptime EDGE = 5  # Beyond these a contract is its last day's value, or nothing.
comptime GRID = SCALES * LEVELS
comptime NEAR = 8  # The contracts a book may trade: its own and the seven most like it.
comptime ROW = 64  # A submit's columns where its points are one long row.

# The numbers a kernel reads, `S`.
comptime PATHS = 0
comptime DAYS = 1
comptime SPANS = 2  # The expiries: between two of them the law of a day is one.
comptime CHAIN = 3
comptime BOOKS = 4
comptime SEED = 5
comptime COST = 6
comptime TAIL = 7  # The share of a book's worst outcomes whose mean is its price: one less the confidence level.
comptime KEEP = 8
comptime SWING = 9
comptime LEAN = 10
comptime FIRST = 11  # 1 in the first iteration.
comptime SHOWN = 12  # The one book to roll from today, contract * 2 + (1 when bought), or -1.
comptime ENDS = 32  # Each expiry's day.
comptime SPAN_OF = 64  # Each day's span.
comptime UNITS = 160  # Each span's usual move.
comptime MASS = 192  # Each span's cumulative weights.
comptime MOVES = MASS + 16 * ATOMS
comptime LIKE = 1152  # Each contract's NEAR.
comptime CONTRACTS = LIKE + 256 * NEAR
comptime CONTRACT = 8  # STRIKE, END, SPAN, CALL (1 or -1), BID, ASK, UNIT, 1 when the fit does not see its quotes
comptime NUMBERS = CONTRACTS + 256 * CONTRACT

comptime TABLE = 16  # A span's day at a scale by an atom: first scale, 4 weights, first level, 4 weights, their 4 slopes, weight times growth, growth.
comptime LOOK = 5  # Worth, slope, closeness to the money, toll of the short side, of the long.
comptime QUOTE = 8  # worth, toll short, toll long, ask, bid, slope of the loss, loss
comptime OUT = 4  # What the hedge was off by, its bill, whose book, day opened.
comptime GROUP = 4  # Mean square off (kept over iterations), books, mean bill, mean square off now.

# A buffer holds the futures and, from SEEN on, what `look` saw on them; another what each book came
# to and, from GROUPS on, what each contract's did.
comptime SEEN = 65 * 256 * 2
comptime GROUPS = 4096 * OUT

comptime WIDEST = 24  # The toll's net.
comptime WIDE = 16  # The hedger's.
comptime INPUTS = 16
comptime TOLL_INPUTS = 7
comptime STOCK_INPUTS = 9


def net_size(inputs: Int, width: Int) -> Int:
    return inputs * width + width + width * width + width + 2 * width + 2


comptime TOLL_SIZE = net_size(TOLL_INPUTS, WIDEST)
comptime TOLLS = 2 * TOLL_SIZE  # The toll's net and, behind it, the level's.
comptime OPTION_SIZE = net_size(INPUTS, WIDE)
comptime STOCK_SIZE = net_size(STOCK_INPUTS, WIDE)
comptime HEDGE_SIZE = OPTION_SIZE + STOCK_SIZE


@fieldwise_init
struct Two(TrivialRegisterPassable):
    var a: Float32
    var b: Float32


# A power of two each, and an index into them cut to it: so a browser's card needs no check of its
# own at each, and reads them a third faster.
comptime Inputs = Array[Float32, 16]
comptime Layer = Array[Float32, 32]
comptime Narrow = Array[Float32, WIDE]


@always_inline
def forward[room: Int, //, inputs: Int, width: Int](p: Floats, base: Int, v: Inputs, mut first: Array[Float32, room], mut second: Array[Float32, room]) -> Two:
    """A net of two hidden layers."""
    var at = base
    for i in range(width):
        var z = p[unsafe_offset=at + width * inputs + i]
        for j in range(inputs):
            z += p[unsafe_offset=at + i * inputs + j] * v[j & 15]
        first[i & (room - 1)] = max(z, 0)
    at += width * inputs + width
    for i in range(width):
        var z = p[unsafe_offset=at + width * width + i]
        for j in range(width):
            z += p[unsafe_offset=at + i * width + j] * first[j & (room - 1)]
        second[i & (room - 1)] = max(z, 0)
    at += width * width + width
    var a = p[unsafe_offset=at + 2 * width]
    var b = p[unsafe_offset=at + 2 * width + 1]
    for j in range(width):
        a += p[unsafe_offset=at + j] * second[j & (room - 1)]
        b += p[unsafe_offset=at + width + j] * second[j & (room - 1)]
    return Two(a, b)


@always_inline
def backward[room: Int, //, inputs: Int, width: Int](
    p: Floats, base: Int, v: Inputs, first: Array[Float32, room], mut second: Array[Float32, room], by: Two,
    rows: Floats, books: Int, book: Int, mut back: Inputs, often: Float32,
):
    """`forward`'s slopes for a slope `by` of its two numbers: by its inputs into `back`; and,
    `often` times, added to the book's words of `rows`, a parameter a row."""
    var deep = base + width * inputs + width
    var last = deep + width * width + width
    if often > 0:
        var at = last * books + book
        for j in range(width):
            rows[unsafe_offset=at + j * books] += often * by.a * second[j & (room - 1)]
            rows[unsafe_offset=at + (width + j) * books] += often * by.b * second[j & (room - 1)]
        rows[unsafe_offset=at + 2 * width * books] += often * by.a
        rows[unsafe_offset=at + (2 * width + 1) * books] += often * by.b
    # The second layer's slopes take its values' place.
    for i in range(width):
        var on = Float32(1) if second[i & (room - 1)] > 0 else Float32(0)
        second[i & (room - 1)] = on * (by.a * p[unsafe_offset=last + i] + by.b * p[unsafe_offset=last + width + i])
    for i in range(width):
        var d = often * second[i & (room - 1)]
        if d != 0:
            var row = (deep + i * width) * books + book
            for j in range(width):
                rows[unsafe_offset=row + j * books] += d * first[j & (room - 1)]
            rows[unsafe_offset=(deep + width * width + i) * books + book] += d
    for j in range(inputs):
        back[j & 15] = 0
    for i in range(width):
        if first[i & (room - 1)] > 0:
            var d = Float32(0)
            for k in range(width):
                d += second[k & (room - 1)] * p[unsafe_offset=deep + k * width + i]
            for j in range(inputs):
                back[j & 15] += d * p[unsafe_offset=base + i * inputs + j]
            if often > 0:
                var row = (base + i * inputs) * books + book
                for j in range(inputs):
                    rows[unsafe_offset=row + j * books] += often * d * v[j & 15]
                rows[unsafe_offset=(base + width * inputs + i) * books + book] += often * d


@always_inline
def cubic(f: Float32, q: Int) -> Float32:
    """The weight of point q - 1 for a place f of the way from point 0 to 1."""
    if q == 0:
        return -f * (f - 1) * (f - 2) / 6
    if q == 1:
        return (f + 1) * (f - 1) * (f - 2) / 2
    if q == 2:
        return -(f + 1) * f * (f - 2) / 2
    return (f + 1) * f * (f - 1) / 6


@always_inline
def number(s: Floats, at: Int) -> Int:
    return Int(Int32(s[unsafe_offset=at]))


@always_inline
def held(v: Int, low: Int, high: Int) -> Int:
    return max(low, min(high, v))


@always_inline
def uniform(a: Int, b: Int, seed: Int) -> Float32:
    """A number of [0, 1) for a point of a grid."""
    var h = UInt32(a) * 0x9E3779B1 ^ UInt32(b) * 0x85EBCA77 ^ UInt32(seed) * 0xC2B2AE3D
    h ^= h >> 16
    h *= 0x7FEB352D
    h ^= h >> 15
    h *= 0x846CA68B
    h ^= h >> 16
    return Float32(h >> 8) * (1.0 / 16777216.0)


# --- the law's worth


def worth_day[width: Int](x: Int, y: Int, f: Floats, table: Floats, s: Floats, day: Int32):
    """Day `day`'s worth of expiry y's call at the grid's point x, from the next day's."""
    var t = Int(day)
    var spans = number(s, SPANS)
    var state = x // LEVELS
    var level = x % LEVELS
    var here = (Float32(level) - Float32(LEVELS // 2)) * LEVEL_STEP
    var out = (t * spans + y) * GRID + x
    if t >= number(s, ENDS + y) or level < EDGE:
        f[unsafe_offset=out] = max(1 - exp(here), 0)
        return
    if level > LEVELS - 1 - EDGE:
        f[unsafe_offset=out] = 0
        return
    var next = ((t + 1) * spans + y) * GRID
    var row = (number(s, SPAN_OF + t) * SCALES + state) * ATOMS * TABLE
    var v = Float32(0)
    for k in range(ATOMS):
        var r = row + k * TABLE
        var from_scale = number(table, r)
        var from_level = level + number(table, r + 5)
        var here_too = Float32(0)
        for i in range(4):
            var line = next + held(from_scale + i, 0, SCALES - 1) * LEVELS
            var part = Float32(0)
            for j in range(4):
                part += table[unsafe_offset=r + 6 + j] * f[unsafe_offset=line + held(from_level + j, 0, LEVELS - 1)]
            here_too += table[unsafe_offset=r + 1 + i] * part
        v += table[unsafe_offset=r + 14] * here_too
    f[unsafe_offset=out] = v


@always_inline
def worth_at(f: Floats, line: Int, ratio: Float32, state: Float32) -> Float32:
    """A call's worth over the stock from the grid of its day and expiry at `line`, at the
    logarithm of strike over stock and a scale."""
    if ratio < -0.75:
        return 1 - exp(ratio)
    if ratio > 0.75:
        return 0
    var p = ratio / LEVEL_STEP + Float32(LEVELS // 2)
    var a = floor(p)
    var q = max(Float32(0), min(Float32(SCALES) - 1.001, (state + SCALE_END) / SCALE_STEP))
    var b = floor(q)
    var v = Float32(0)
    for i in range(4):
        var row = line + held(Int(Int32(b)) + i - 1, 0, SCALES - 1) * LEVELS + Int(Int32(a)) - 1
        var part = Float32(0)
        for j in range(4):
            part += cubic(p - a, j) * f[unsafe_offset=row + j]
        v += cubic(q - b, i) * part
    return v


@always_inline
def closeness(tau: Float32, stock_over: Float32) -> Float32:
    return max(Float32(-4), min(Float32(4), stock_over / (0.08 * tau + 0.01)))


@always_inline
def time_left(days: Float32) -> Float32:
    return sqrt(max(days, 0) / 16)


@always_inline
def confidence(path: Int, s: Floats) -> Float32:
    """The confidence level a future's books are priced at: every second future's the chain's, the
    others' anywhere from LEAST_SURE to MOST_SURE, so that a price is known at each."""
    if path % 2 == 0:
        return 1 - s[unsafe_offset=TAIL]
    return LEAST_SURE * exp(log(MOST_SURE / LEAST_SURE) * uniform(path, 55, number(s, SEED)))


comptime LEAST_SURE = Float32(0.0003)
comptime MOST_SURE = Float32(0.3)


@always_inline
def asked(level: Float32) -> Float32:
    """A level as the nets see it."""
    return log(level * 50) / 3


@always_inline
def toll_inputs(tau: Float32, close: Float32, state: Float32, call: Float32, level: Float32) -> Inputs:
    var v = Inputs(fill=0)
    v[0] = tau
    v[1] = close
    v[2] = state
    v[3] = call
    v[4] = abs(close)
    v[5] = exp(-close * close / 2)
    v[6] = asked(level)
    return v^


@always_inline
def softplus(v: Float32) -> Float32:
    return max(v, 0) + log(1 + exp(-abs(v)))


comptime TOLL_START = Float32(-3)


@always_inline
def tolls(toll: Floats, tau: Float32, close: Float32, state: Float32, call: Float32, stock: Float32, level: Float32) -> Two:
    """What a book opened now still pays on average until its end: sold, and bought."""
    if tau <= 0:
        return Two(0, 0)
    var first = Layer(fill=0)
    var second = Layer(fill=0)
    var o = forward[TOLL_INPUTS, WIDEST](toll, 0, toll_inputs(tau, close, state, call, level), first, second)
    var size = Float32(0.01) * min(2 * tau, 1) * stock
    return Two(softplus(o.a + TOLL_START) * size, softplus(o.b + TOLL_START) * size)


def quote_today[width: Int](x: Int, y: Int, quotes: Floats, f: Floats, toll: Floats, s: Floats):
    """Contract y * ROW + x today: its worth, tolls, ask and bid, and their miss of the market's
    band in the contract's own spreads: squared to one spread, straight from there."""
    var m = y * ROW + x
    var count = number(s, CHAIN)
    if m >= count:
        return
    var c = CONTRACTS + m * CONTRACT
    var strike = s[unsafe_offset=c]
    var end = s[unsafe_offset=c + 1]
    var call = s[unsafe_offset=c + 3]
    var ratio = log(strike)
    var worth = worth_at(f, number(s, c + 2) * GRID, ratio, 0)
    if call < 0:
        worth += strike - 1
    var tau = time_left(end)
    var pay = tolls(toll, tau, closeness(tau, ratio), 0, call, 1, 1 - s[unsafe_offset=TAIL])
    var unit = s[unsafe_offset=c + 6]
    var q = m * QUOTE
    var slope = Float32(0)
    var loss = Float32(0)
    comptime for side in range(2):
        var price = worth + pay.a if side == 0 else worth - pay.b
        var off = max(price - s[unsafe_offset=c + 5], 0) - max(s[unsafe_offset=c + 4] - price, 0)
        off /= unit
        var far = abs(off)
        loss += off * off if far < 1 else 2 * far - 1
        slope += 2 * max(Float32(-1), min(Float32(1), off)) / unit
        quotes[unsafe_offset=q + 3 + side] = price
    if s[unsafe_offset=c + 7] > 0:
        slope = 0
        loss = 0
    quotes[unsafe_offset=q] = worth
    quotes[unsafe_offset=q + 1] = pay.a
    quotes[unsafe_offset=q + 2] = pay.b
    quotes[unsafe_offset=q + 5] = slope / Float32(count)
    quotes[unsafe_offset=q + 6] = loss


def seed_back[width: Int](x: Int, y: Int, back: Floats, quotes: Floats, s: Floats):
    """The loss's slope by today's grid of expiry y."""
    var v = Float32(0)
    if x // LEVELS == SCALES // 2:
        var level = x % LEVELS
        for m in range(number(s, CHAIN)):
            var c = CONTRACTS + m * CONTRACT
            if number(s, c + 2) == y:
                var p = log(s[unsafe_offset=c]) / LEVEL_STEP + Float32(LEVELS // 2)
                var a = floor(p)
                var j = level - Int(Int32(a)) + 1
                if j >= 0 and j < 4:
                    v += cubic(p - a, j) * quotes[unsafe_offset=m * QUOTE + 5]
    back[unsafe_offset=y * GRID + x] = v


def back_day[width: Int](x: Int, y: Int, back: Floats, table: Floats, s: Floats, day: Int32):
    """The slope by the grid of day `day`, from that of the day before: `worth_day`'s sums the
    other way."""
    var t = Int(day)
    var spans = number(s, SPANS)
    var state = x // LEVELS
    var level = x % LEVELS
    var before = ((t - 1) * spans + y) * GRID
    var v = Float32(0)
    if t < number(s, ENDS + y):
        var span = number(s, SPAN_OF + t - 1)
        for from_state in range(SCALES):
            var row = (span * SCALES + from_state) * ATOMS * TABLE
            for k in range(ATOMS):
                var r = row + k * TABLE
                var from_scale = number(table, r)
                var part = Float32(0)
                for i in range(4):
                    if held(from_scale + i, 0, SCALES - 1) == state:
                        part += table[unsafe_offset=r + 1 + i]
                if part != 0:
                    var from_level = level - number(table, r + 5)
                    var sum = Float32(0)
                    for j in range(4):
                        var l = from_level - j
                        if l >= EDGE and l <= LEVELS - 1 - EDGE:
                            sum += table[unsafe_offset=r + 6 + j] * back[unsafe_offset=before + from_state * LEVELS + l]
                    v += part * table[unsafe_offset=r + 14] * sum
    back[unsafe_offset=(t * spans + y) * GRID + x] = v


def gather_law[width: Int](x: Int, y: Int, back: Floats, f: Floats, table: Floats, s: Floats, law: Floats):
    """The slope by the weight of span y's atom at a scale (x = scale * ATOMS + atom), its
    martingale's mean held; and by that mean."""
    var spans = number(s, SPANS)
    var state = x // ATOMS
    var r = (y * ATOMS * SCALES + x) * TABLE
    var from_scale = number(table, r)
    var shift = number(table, r + 5)
    var by_weight = Float32(0)
    var by_place = Float32(0)
    for t in range(number(s, DAYS)):
        if number(s, SPAN_OF + t) != y:
            continue
        for e in range(spans):
            if t >= number(s, ENDS + e):
                continue
            var line = (t * spans + e) * GRID + state * LEVELS
            var next = ((t + 1) * spans + e) * GRID
            for level in range(EDGE, LEVELS - EDGE):
                var slope = back[unsafe_offset=line + level]
                if slope == 0:
                    continue
                var value = Float32(0)
                var place = Float32(0)
                for i in range(4):
                    var row = next + held(from_scale + i, 0, SCALES - 1) * LEVELS
                    var a = Float32(0)
                    var b = Float32(0)
                    for j in range(4):
                        var v = f[unsafe_offset=row + held(level + shift + j, 0, LEVELS - 1)]
                        a += table[unsafe_offset=r + 6 + j] * v
                        b += table[unsafe_offset=r + 10 + j] * v
                    value += table[unsafe_offset=r + 1 + i] * a
                    place += table[unsafe_offset=r + 1 + i] * b
                by_weight += slope * value
                by_place += slope * place
    var out = (y * ATOMS * SCALES + x) * 2
    law[unsafe_offset=out] = by_weight * table[unsafe_offset=r + 15]
    law[unsafe_offset=out + 1] = by_place * table[unsafe_offset=r + 14]


# --- futures


def draw_paths[width: Int](x: Int, y: Int, paths: Floats, s: Floats):
    """Future y * ROW + x, day by day: the stock over its forward, and the state of volatility."""
    var p = y * ROW + x
    var count = number(s, PATHS)
    if p >= count:
        return
    var stock = Float32(1)
    var state = Float32(0)
    paths[unsafe_offset=p * 2] = 1
    paths[unsafe_offset=p * 2 + 1] = 0
    for t in range(number(s, DAYS)):
        var span = number(s, SPAN_OF + t)
        var u = uniform(p, t, number(s, SEED))
        var mass = MASS + span * ATOMS
        var k = 0
        while k < ATOMS - 1 and s[unsafe_offset=mass + k] <= u:
            k += 1
        var scale = exp(state)
        var growth = Float32(0)
        var below = Float32(0)
        for j in range(ATOMS):
            var upto = s[unsafe_offset=mass + j]
            growth += (upto - below) * exp(scale * s[unsafe_offset=MOVES + j])
            below = upto
        var move = s[unsafe_offset=MOVES + k]
        stock *= exp(scale * move) / growth
        var e = move / s[unsafe_offset=UNITS + span]
        state = s[unsafe_offset=KEEP] * state + s[unsafe_offset=SWING] * (abs(e) - 0.798) + s[unsafe_offset=LEAN] * e
        state = max(-SCALE_END, min(SCALE_END, state))
        paths[unsafe_offset=((t + 1) * count + p) * 2] = stock
        paths[unsafe_offset=((t + 1) * count + p) * 2 + 1] = state


def look[width: Int](x: Int, y: Int, paths: Floats, f: Floats, toll: Floats, s: Floats):
    """Contract x on day and future y: its worth, the worth's slope by the stock, how near the
    money it is, and its tolls."""
    var seen = paths.unsafe_offset(SEEN)
    var count = number(s, CHAIN)
    var t = y // number(s, PATHS)
    var c = CONTRACTS + x * CONTRACT
    var strike = s[unsafe_offset=c]
    var call = s[unsafe_offset=c + 3]
    var stock = paths[unsafe_offset=y * 2]
    var state = paths[unsafe_offset=y * 2 + 1]
    var out = (y * count + x) * LOOK
    var line = (t * number(s, SPANS) + number(s, c + 2)) * GRID
    var over = Float32(t) >= s[unsafe_offset=c + 1]
    var ratio = log(strike / stock)
    var worth = Float32(0)
    var slope = Float32(0)
    comptime NUDGE = Float32(0.002)
    comptime for i in range(3):
        var step = 1 + Float32(i - 1) * NUDGE
        var price = stock * step
        var v = max(price - strike, 0) if over else worth_at(f, line, ratio - log(step), state) * price
        if call < 0:
            v += strike - price
        if i == 1:
            worth = v
        else:
            slope += Float32(i - 1) * v
    var tau = time_left(s[unsafe_offset=c + 1] - Float32(t))
    var close = closeness(tau, ratio)
    var pay = tolls(toll, tau, close, state, call, stock, confidence(y % number(s, PATHS), s))
    seen[unsafe_offset=out] = worth
    seen[unsafe_offset=out + 1] = slope / (2 * NUDGE * stock)
    seen[unsafe_offset=out + 2] = close
    seen[unsafe_offset=out + 3] = pay.a
    seen[unsafe_offset=out + 4] = pay.b


# --- books


@fieldwise_init
struct Book(TrivialRegisterPassable):
    var path: Int
    var contract: Int
    var side: Float32  # 1 sold, -1 bought.
    var opened: Int
    var end: Int


@always_inline
def book_of(n: Int, s: Floats) -> Book:
    """Book n of an iteration: every contract and side in turn, half of them opened today, the
    others on any day of the contract's life."""
    var seed = number(s, SEED)
    var groups = 2 * number(s, CHAIN)
    var shown = number(s, SHOWN)
    var group = (n + Int(Int32(uniform(7, 1, seed) * Float32(groups)))) % groups
    if shown >= 0:
        group = shown
    var contract = group // 2
    var end = number(s, CONTRACTS + contract * CONTRACT + 1)
    var opened = 0
    if shown < 0:
        opened = Int(Int32(max(2 * uniform(n, 77, seed) - 1, 0) * Float32(end - 1)))
    return Book(n % number(s, PATHS), contract, Float32(1 - 2 * (group % 2)), opened, end)


@always_inline
def like(s: Floats, contract: Int, j: Int) -> Int:
    return number(s, LIKE + contract * NEAR + j)


@always_inline
def option_inputs(
    s: Floats, seen: Floats, line: Int, book: Book, day: Int, j: Int, state: Float32, stock: Float32,
    amount: Float32, sum: Float32, slope: Float32,
) -> Inputs:
    """What the hedger sees of a book and of a contract it may trade for it."""
    var own = CONTRACTS + book.contract * CONTRACT
    var m = like(s, book.contract, j)
    var c = CONTRACTS + m * CONTRACT
    var v = Inputs(fill=0)
    var tau = time_left(s[unsafe_offset=own + 1] - Float32(day))
    var tau2 = time_left(s[unsafe_offset=c + 1] - Float32(day))
    var close = seen[unsafe_offset=line + book.contract * LOOK + 2]
    var close2 = seen[unsafe_offset=line + m * LOOK + 2]
    v[0] = tau
    v[1] = close
    v[2] = state
    v[3] = s[unsafe_offset=own + 3]
    v[4] = tau2
    v[5] = close2
    v[6] = s[unsafe_offset=c + 3]
    v[7] = book.side
    v[8] = amount
    v[9] = sum
    v[10] = 1 if j == 0 else 0
    v[11] = seen[unsafe_offset=line + m * LOOK + 3] / (stock * 0.01)
    v[12] = seen[unsafe_offset=line + m * LOOK + 4] / (stock * 0.01)
    v[13] = slope
    v[14] = abs(close2 - close) + abs(tau2 - tau)
    v[15] = asked(confidence(book.path, s))
    return v^


@always_inline
def stock_inputs(s: Floats, seen: Floats, line: Int, book: Book, day: Int, state: Float32, slope: Float32, amount: Float32, size: Float32) -> Inputs:
    var own = CONTRACTS + book.contract * CONTRACT
    var v = Inputs(fill=0)
    v[0] = time_left(s[unsafe_offset=own + 1] - Float32(day))
    v[1] = seen[unsafe_offset=line + book.contract * LOOK + 2]
    v[2] = state
    v[3] = s[unsafe_offset=own + 3]
    v[4] = slope
    v[5] = amount
    v[6] = book.side
    v[7] = size
    v[8] = asked(confidence(book.path, s))
    return v^


comptime PULL = Float32(0.1)
"""How hard a position its band leaves alone still pulls the band's middle while learning: with no
pull a hedger that never trades a contract never learns to."""
comptime PART = 2  # One book in so many teaches the hedger; all teach the toll.
comptime SOME = 4
comptime STAGES = 4
"""Of a book's decisions one in SOME counts in the net's slopes, SOME times: the same on average, and most of
the work is adding to those thousand words."""


@always_inline
def chance(book: Int, day: Int, j: Int, seed: Int) -> Float32:
    return SOME if uniform(book * 16 + j, day, seed) * SOME < 1 else 0


comptime HOLD = NEAR + 1  # A day's words of a book: its contracts and its stock.


def roll[width: Int](x: Int, y: Int, paths: Floats, s: Floats, hedge: Floats, holds: Floats, came: Floats):
    """Book n = y * ROW + x from its day to its contract's end. On the day it is opened it trades
    the stock alone; from the next day on also the contracts like its own and its own, at that
    day's quotes. A position moves only as far as the edge of the band the hedger names."""
    var seen = paths.unsafe_offset(SEEN)
    var n = y * ROW + x
    var books = number(s, BOOKS)
    if n >= books:
        return
    var book = book_of(n, s)
    var count = number(s, CHAIN)
    var futures = number(s, PATHS)
    var cost = s[unsafe_offset=COST]
    var first = Narrow(fill=0)
    var second = Narrow(fill=0)
    var off = Float32(0)
    var bill = Float32(0)
    var stock_held = Float32(0)
    for t in range(number(s, DAYS)):
        for j in range(HOLD):
            holds[unsafe_offset=(t * HOLD + j) * books + n] = 0
    for t in range(book.opened, book.end):
        var here = t * futures + book.path
        var line = here * count * LOOK
        var stock = paths[unsafe_offset=here * 2]
        var state = paths[unsafe_offset=here * 2 + 1]
        var after = paths[unsafe_offset=(here + futures) * 2]
        var next = line + futures * count * LOOK
        var own_slope = -book.side * seen[unsafe_offset=line + book.contract * LOOK + 1]
        var slope = own_slope
        var sum = Float32(0)
        if t > book.opened:
            for j in range(NEAR):
                var m = like(s, book.contract, j)
                if number(s, CONTRACTS + m * CONTRACT + 1) > t:
                    var h = holds[unsafe_offset=((t - 1) * HOLD + j) * books + n]
                    holds[unsafe_offset=(t * HOLD + j) * books + n] = h
                    slope += h * seen[unsafe_offset=line + m * LOOK + 1]
                    sum += h
            var before = slope
            for j in range(NEAR):
                var m = like(s, book.contract, j)
                if number(s, CONTRACTS + m * CONTRACT + 1) > t:
                    var at = (t * HOLD + j) * books + n
                    var h = holds[unsafe_offset=at]
                    var o = forward[INPUTS, WIDE](hedge, 0, option_inputs(s, seen, line, book, t, j, state, stock, h, sum, before), first, second)
                    var middle = tanh(o.a) * book.side
                    var band = 0.075 * (tanh(o.b - 1.5) + 1.02)
                    var new = min(max(h, middle - band), middle + band)
                    var turned = new - h
                    bill += max(turned, 0) * seen[unsafe_offset=line + m * LOOK + 3] + max(-turned, 0) * seen[unsafe_offset=line + m * LOOK + 4]
                    holds[unsafe_offset=at] = new
        slope = own_slope
        var size = Float32(0)
        for j in range(NEAR):
            var m = like(s, book.contract, j)
            var h = holds[unsafe_offset=(t * HOLD + j) * books + n]
            slope += h * seen[unsafe_offset=line + m * LOOK + 1]
            size += abs(h)
            off += h * (seen[unsafe_offset=next + m * LOOK] - seen[unsafe_offset=line + m * LOOK])
        var o = forward[STOCK_INPUTS, WIDE](hedge, OPTION_SIZE, stock_inputs(s, seen, line, book, t, state, slope, stock_held, size), first, second)
        var middle = 1.5 * tanh(o.a - slope)
        var band = 0.25 / (1 + exp(3 - o.b))
        var new = min(max(stock_held, middle - band), middle + band)
        bill += cost * abs(new - stock_held) * stock
        stock_held = new
        holds[unsafe_offset=(t * HOLD + NEAR) * books + n] = new
        off += new * (after - stock)
        off -= book.side * (seen[unsafe_offset=next + book.contract * LOOK] - seen[unsafe_offset=line + book.contract * LOOK])
    var last = book.end * futures + book.path
    for j in range(NEAR):
        var m = like(s, book.contract, j)
        if number(s, CONTRACTS + m * CONTRACT + 1) > book.end:
            var h = holds[unsafe_offset=((book.end - 1) * HOLD + j) * books + n]
            var at = (last * count + m) * LOOK
            bill += max(-h, 0) * seen[unsafe_offset=at + 3] + max(h, 0) * seen[unsafe_offset=at + 4]
    bill += cost * abs(stock_held) * paths[unsafe_offset=last * 2]
    came[unsafe_offset=n * OUT] = off
    came[unsafe_offset=n * OUT + 1] = bill
    came[unsafe_offset=n * OUT + 2] = Float32(book.contract * 2) + (Float32(0) if book.side > 0 else Float32(1))
    came[unsafe_offset=n * OUT + 3] = Float32(book.opened)


def count_books[width: Int](x: Int, y: Int, came: Floats, s: Floats):
    """Group y * ROW + x, a contract sold or bought: its books, their mean bill, and the mean
    square of what they were off by, kept over the iterations. The last group is all."""
    var groups = came.unsafe_offset(GROUPS)
    var g = y * ROW + x
    var all = 2 * number(s, CHAIN)
    if g > all:
        return
    var n = Float32(0)
    var squares = Float32(0)
    var bills = Float32(0)
    for b in range(number(s, BOOKS)):
        if g == all or number(came, b * OUT + 2) == g:
            var off = came[unsafe_offset=b * OUT]
            n += 1
            squares += off * off
            bills += came[unsafe_offset=b * OUT + 1]
    var least = max(n, 1)
    squares /= least
    var kept = groups[unsafe_offset=g * GROUP]
    if n > 0:
        kept = squares if s[unsafe_offset=FIRST] > 0 else kept + 0.1 * (squares - kept)
    groups[unsafe_offset=g * GROUP] = kept
    groups[unsafe_offset=g * GROUP + 1] = n
    groups[unsafe_offset=g * GROUP + 2] = bills / least
    groups[unsafe_offset=g * GROUP + 3] = squares


@always_inline
def shortfall(tail: Float32, level: Float32, bill: Float32, off: Float32) -> Float32:
    """A number whose mean over a contract's books is their expected shortfall, `level` where it should be. Two forms, equal on
    average since `off` is nothing on average: the outcomes beyond the level, or all but those short of it."""
    if tail < 0.5:
        return level + max(bill - off - level, 0) / tail
    return (bill - (1 - tail) * level + max(level - bill + off, 0)) / tail


@always_inline
def edge(toll: Floats, book: Book, paths: Floats, s: Floats, mut first: Layer, mut second: Layer) -> Two:
    """What a book opened now is out of pocket by at its confidence level, sold and bought: beyond it lie the TAIL's outcomes."""
    var here = (book.opened * number(s, PATHS) + book.path) * 2
    var stock = paths[unsafe_offset=here]
    var c = CONTRACTS + book.contract * CONTRACT
    var tau = time_left(s[unsafe_offset=c + 1] - Float32(book.opened))
    var close = closeness(tau, log(s[unsafe_offset=c] / stock))
    var o = forward[TOLL_INPUTS, WIDEST](toll, TOLL_SIZE, toll_inputs(tau, close, paths[unsafe_offset=here + 1], s[unsafe_offset=c + 3], confidence(book.path, s)), first, second)
    var size = Float32(0.01) * min(2 * tau, 1) * stock
    return Two(o.a * size, o.b * size)


def roll_back[width: Int](x: Int, y: Int, paths: Floats, s: Floats, hedge: Floats, holds: Floats, came: Floats, rows: Floats, stage: Int32, toll: Floats):
    """How the hedger's loss, a book's mean bill and RISK of its deviation, changes with the
    hedger's numbers, through every day's position and those it was decided from. The days go in STAGES, the last
    first, so that a picture need not wait for all of them; what one hands on lies behind `holds`."""
    var seen = paths.unsafe_offset(SEEN)
    var groups = came.unsafe_offset(GROUPS)
    var n = y * ROW + x
    var books = number(s, BOOKS)
    if n >= books // PART:
        return
    var book = book_of(n, s)
    var days = number(s, DAYS)
    var until = days - days * Int(stage) // STAGES
    var since = days - days * (Int(stage) + 1) // STAGES
    var carry = days * HOLD * books + n
    var count = number(s, CHAIN)
    var futures = number(s, PATHS)
    var cost = s[unsafe_offset=COST]
    var group = number(came, n * OUT + 2) * GROUP
    var wide = Layer(fill=0)
    var wider = Layer(fill=0)
    var at_level = edge(toll, book, paths, s, wide, wider)
    var out_by = came[unsafe_offset=n * OUT + 1] - came[unsafe_offset=n * OUT]
    var tail = 1 - confidence(book.path, s)
    # Only the outcomes beyond the level count, one over TAIL times each: the slope of the expected shortfall.
    var share = Float32(PART) / (groups[unsafe_offset=group + 1] * Float32(2 * count)) / tail
    var beyond = out_by > (at_level.a if book.side > 0 else at_level.b)
    # What the futures win and lose on a position is nothing on average: at a low level the mean is the bill's alone,
    # and only the few outcomes short of the level say more (`shortfall`).
    var by_off = (-share if beyond else 0) if tail < 0.5 else (0 if beyond else share)
    if not beyond:
        share = 0
    var first = Narrow(fill=0)
    var second = Narrow(fill=0)
    var back = Inputs(fill=0)
    var by_hold = Array[Float32, NEAR](fill=0)
    var last = book.end * futures + book.path
    for j in range(NEAR if stage == 0 else 0):
        var m = like(s, book.contract, j)
        if number(s, CONTRACTS + m * CONTRACT + 1) > book.end:
            var h = holds[unsafe_offset=((book.end - 1) * HOLD + j) * books + n]
            var at = (last * count + m) * LOOK
            if h > 0:
                by_hold[j & (NEAR - 1)] = share * seen[unsafe_offset=at + 4]
            elif h < 0:
                by_hold[j & (NEAR - 1)] = -share * seen[unsafe_offset=at + 3]
    var stock_held = holds[unsafe_offset=((book.end - 1) * HOLD + NEAR) * books + n]
    var seed = number(s, SEED)
    var by_stock = share * cost * paths[unsafe_offset=last * 2] * sign(stock_held)
    if stage == 0:
        for i in range(HEDGE_SIZE):
            rows[unsafe_offset=i * books + n] = 0
    else:
        by_stock = holds[unsafe_offset=carry + NEAR * books]
        for j in range(NEAR):
            by_hold[j & (NEAR - 1)] = holds[unsafe_offset=carry + j * books]
    until = min(until, book.end)
    for back_t in range(until - max(since, book.opened)):
        var t = until - 1 - back_t
        var here = t * futures + book.path
        var line = here * count * LOOK
        var next = line + futures * count * LOOK
        var stock = paths[unsafe_offset=here * 2]
        var state = paths[unsafe_offset=here * 2 + 1]
        var often = chance(n, t, NEAR, seed)
        # The day's moves.
        by_stock += by_off * (paths[unsafe_offset=(here + futures) * 2] - stock)
        var slope = -book.side * seen[unsafe_offset=line + book.contract * LOOK + 1]
        var size = Float32(0)
        for j in range(NEAR):
            var m = like(s, book.contract, j)
            if number(s, CONTRACTS + m * CONTRACT + 1) > t:
                by_hold[j & (NEAR - 1)] += by_off * (seen[unsafe_offset=next + m * LOOK] - seen[unsafe_offset=line + m * LOOK])
                var h = holds[unsafe_offset=(t * HOLD + j) * books + n]
                slope += h * seen[unsafe_offset=line + m * LOOK + 1]
                size += abs(h)
            else:
                by_hold[j & (NEAR - 1)] = 0
        # The stock's trade.
        var before = Float32(0)
        if t > book.opened:
            before = holds[unsafe_offset=((t - 1) * HOLD + NEAR) * books + n]
        var v = stock_inputs(s, seen, line, book, t, state, slope, before, size)
        var o = forward[STOCK_INPUTS, WIDE](hedge, OPTION_SIZE, v, first, second)
        var middle = 1.5 * tanh(o.a - slope)
        var band = 0.25 / (1 + exp(3 - o.b))
        var moved = Float32(0)  # Which way the band pushed the position: 1 up to its lower edge.
        if before < middle - band:
            moved = 1
        elif before > middle + band:
            moved = -1
        var paid = share * cost * stock * moved
        by_stock += paid
        var earlier = -paid
        var by_slope = Float32(0)
        var by_size = Float32(0)
        var bend = by_stock * 1.5 * (1 - (middle / 1.5) * (middle / 1.5))
        var by_band = -moved * by_stock * band * (1 - 4 * band)
        backward[STOCK_INPUTS, WIDE](hedge, OPTION_SIZE, v, first, second, Two(PULL * bend if moved == 0 else bend, by_band), rows, books, n, back, often)
        if moved == 0:
            earlier += by_stock
        else:
            by_slope = back[4] - bend
            by_size = back[7]
            earlier += back[5]
        by_stock = earlier
        for j in range(NEAR):
            var m = like(s, book.contract, j)
            if number(s, CONTRACTS + m * CONTRACT + 1) > t:
                by_hold[j & (NEAR - 1)] += by_slope * seen[unsafe_offset=line + m * LOOK + 1] + by_size * sign(holds[unsafe_offset=(t * HOLD + j) * books + n])
        if t == book.opened:
            break
        # The contracts' trades.
        slope = -book.side * seen[unsafe_offset=line + book.contract * LOOK + 1]
        var sum = Float32(0)
        for j in range(NEAR):
            var m = like(s, book.contract, j)
            if number(s, CONTRACTS + m * CONTRACT + 1) > t:
                var h = holds[unsafe_offset=((t - 1) * HOLD + j) * books + n]
                slope += h * seen[unsafe_offset=line + m * LOOK + 1]
                sum += h
        by_slope = 0
        var by_sum = Float32(0)
        for j in range(NEAR):
            var m = like(s, book.contract, j)
            if number(s, CONTRACTS + m * CONTRACT + 1) > t:
                var h = holds[unsafe_offset=((t - 1) * HOLD + j) * books + n]
                var turned = holds[unsafe_offset=(t * HOLD + j) * books + n] - h
                var price = Float32(0)
                if turned > 0:
                    price = share * seen[unsafe_offset=line + m * LOOK + 3]
                elif turned < 0:
                    price = -share * seen[unsafe_offset=line + m * LOOK + 4]
                var by_new = by_hold[j & (NEAR - 1)] + price
                var free = turned != 0
                var w = option_inputs(s, seen, line, book, t, j, state, stock, h, sum, slope)
                often = chance(n, t, j, seed)
                var a = forward[INPUTS, WIDE](hedge, 0, w, first, second)
                var up = tanh(a.a)
                var broad = tanh(a.b - 1.5)
                var by_middle = by_new * book.side * (1 - up * up)
                var by_band = (Float32(0) if not free else (-by_new if turned > 0 else by_new)) * 0.075 * (1 - broad * broad)
                backward[INPUTS, WIDE](hedge, 0, w, first, second, Two(by_middle if free else PULL * by_middle, by_band), rows, books, n, back, often)
                if free:
                    by_hold[j & (NEAR - 1)] = back[8] - price
                    by_sum += back[9]
                    by_slope += back[13]
        for j in range(NEAR):
            var m = like(s, book.contract, j)
            if number(s, CONTRACTS + m * CONTRACT + 1) > t:
                by_hold[j & (NEAR - 1)] += by_sum + by_slope * seen[unsafe_offset=line + m * LOOK + 1]
    holds[unsafe_offset=carry + NEAR * books] = by_stock
    for j in range(NEAR):
        holds[unsafe_offset=carry + j * books] = by_hold[j & (NEAR - 1)]


@always_inline
def sign(v: Float32) -> Float32:
    if v > 0:
        return 1
    if v < 0:
        return -1
    return 0


def teach[width: Int](x: Int, y: Int, paths: Floats, s: Floats, came: Floats, toll: Floats, rows: Floats):
    """The toll at each book's opening against the bill it then paid."""
    var groups = came.unsafe_offset(GROUPS)
    var n = y * ROW + x
    var books = number(s, BOOKS)
    if n >= books:
        return
    for i in range(TOLLS):
        rows[unsafe_offset=i * books + n] = 0
    var book = book_of(n, s)
    var here = (book.opened * number(s, PATHS) + book.path) * 2
    var stock = paths[unsafe_offset=here]
    var c = CONTRACTS + book.contract * CONTRACT
    var tau = time_left(s[unsafe_offset=c + 1] - Float32(book.opened))
    var close = closeness(tau, log(s[unsafe_offset=c] / stock))
    var v = toll_inputs(tau, close, paths[unsafe_offset=here + 1], s[unsafe_offset=c + 3], confidence(book.path, s))
    var first = Layer(fill=0)
    var second = Layer(fill=0)
    var back = Inputs(fill=0)
    var at_level = edge(toll, book, paths, s, first, second)
    var level = at_level.a if book.side > 0 else at_level.b
    var tail = 1 - confidence(book.path, s)
    var beyond = came[unsafe_offset=n * OUT + 1] - came[unsafe_offset=n * OUT] - level
    # The level: as many outcomes beyond it as TAIL says.
    var by_level = (1 - (1 / tail if beyond > 0 else 0)) * 0.01 * min(2 * tau, 1) * stock / Float32(books)
    backward[TOLL_INPUTS, WIDEST](toll, TOLL_SIZE, v, first, second, Two(by_level, 0) if book.side > 0 else Two(0, by_level), rows, books, n, back, 1)
    var o = forward[TOLL_INPUTS, WIDEST](toll, 0, v, first, second)
    var mine = (o.a if book.side > 0 else o.b) + TOLL_START
    var size = Float32(0.01) * min(2 * tau, 1) * stock
    var scale = groups[unsafe_offset=2 * number(s, CHAIN) * GROUP + 2] + 0.00005
    var off = (softplus(mine) * size - shortfall(tail, level, came[unsafe_offset=n * OUT + 1], came[unsafe_offset=n * OUT])) / scale
    var by = 2 * off / scale * size / (1 + exp(-mine)) / Float32(books)
    backward[TOLL_INPUTS, WIDEST](toll, 0, v, first, second, Two(by, 0) if book.side > 0 else Two(0, by), rows, books, n, back, 1)


comptime SHARES = 16


def shares[width: Int](x: Int, y: Int, rows: Floats, partly: Floats, s: Floats, size: Int32, books: Int32):
    """A sixteenth of a parameter's slopes over the books: a few threads adding thousands is slow."""
    var at = y * ROW + x
    var i = at // SHARES
    if i >= Int(size):
        return
    var each = number(s, BOOKS) // SHARES
    var first = at % SHARES * each
    var sum = Float32(0)
    for n in range(first, min(first + each, Int(books))):
        sum += rows[unsafe_offset=i * number(s, BOOKS) + n]
    partly[unsafe_offset=at] = sum


def total[width: Int](x: Int, y: Int, partly: Floats, sums: Floats, size: Int32):
    """Parameter y * ROW + x's slope, over the books."""
    var i = y * ROW + x
    if i >= Int(size):
        return
    var sum = Float32(0)
    for k in range(SHARES):
        sum += partly[unsafe_offset=i * SHARES + k]
    sums[unsafe_offset=i] = sum


def adam[width: Int](x: Int, y: Int, values: Floats, sums: Floats, moments: Floats, size: Int32, rate: Float32, step: Float32, most: Float32):
    """A step of Adam's, the whole slope no longer than `most`."""
    var i = y * ROW + x
    if i >= Int(size):
        return
    var squares = Float32(0)
    for j in range(Int(size) if most < 1e8 else 0):
        squares += sums[unsafe_offset=j] * sums[unsafe_offset=j]
    var g = sums[unsafe_offset=i] * min(Float32(1), most / (sqrt(squares) + 1e-12))
    var a = 0.9 * moments[unsafe_offset=2 * i] + 0.1 * g
    var b = 0.999 * moments[unsafe_offset=2 * i + 1] + 0.001 * g * g
    moments[unsafe_offset=2 * i] = a
    moments[unsafe_offset=2 * i + 1] = b
    values[unsafe_offset=i] -= rate * (a / (1 - exp(step * log(Float32(0.9))))) / (sqrt(b / (1 - exp(step * log(Float32(0.999))))) + 1e-8)


# --- for the screen

comptime CURVE_POINTS = 64
comptime CURVE_DAYS = 5  # From the contract's last day back to today.


def curves[width: Int](x: Int, y: Int, drawn: Floats, f: Floats, toll: Floats, s: Floats, chosen: Floats):
    """Bid and ask of contract `chosen[y // CURVE_DAYS]` on one of its days, by the stock:
    CURVE_POINTS prices from `chosen`'s lowest to its highest for that expiry."""
    var row = y // CURVE_DAYS
    var m = number(chosen, row * 3)
    var low = chosen[unsafe_offset=row * 3 + 1]
    var high = chosen[unsafe_offset=row * 3 + 2]
    var c = CONTRACTS + m * CONTRACT
    var strike = s[unsafe_offset=c]
    var call = s[unsafe_offset=c + 3]
    var end = number(s, c + 1)
    var t = end - end * (y % CURVE_DAYS) // (CURVE_DAYS - 1)
    var stock = low + (high - low) * Float32(x) / Float32(CURVE_POINTS - 1)
    var ratio = log(strike / stock)
    var worth = max(stock - strike, 0)
    if t < end:
        worth = worth_at(f, (t * number(s, SPANS) + number(s, c + 2)) * GRID, ratio, 0) * stock
    if call < 0:
        worth += strike - stock
    var tau = time_left(Float32(end - t))
    var pay = tolls(toll, tau, closeness(tau, ratio), 0, call, stock, 1 - s[unsafe_offset=TAIL])
    var at = (y * CURVE_POINTS + x) * 2
    drawn[unsafe_offset=at] = worth - pay.b
    drawn[unsafe_offset=at + 1] = worth + pay.a


comptime FOLLOWED = NEAR + 4  # Stock, state, NEAR contracts held, stock held, bill so far.


def follow[width: Int](x: Int, y: Int, drawn: Floats, paths: Floats, holds: Floats, s: Floats):
    """Day x of the first book: what it holds and what it has paid."""
    var seen = paths.unsafe_offset(SEEN)
    var book = book_of(0, s)
    var books = number(s, BOOKS)
    var futures = number(s, PATHS)
    var count = number(s, CHAIN)
    var at = x * FOLLOWED
    drawn[unsafe_offset=at] = paths[unsafe_offset=(x * futures + book.path) * 2]
    drawn[unsafe_offset=at + 1] = paths[unsafe_offset=(x * futures + book.path) * 2 + 1]
    var bill = Float32(0)
    for t in range(min(x, book.end) + 1):
        var here = t * futures + book.path
        var line = here * count * LOOK
        for j in range(HOLD):
            var now = holds[unsafe_offset=(t * HOLD + j) * books] if t < book.end else Float32(0)
            var before = holds[unsafe_offset=((t - 1) * HOLD + j) * books] if t > 0 else Float32(0)
            var turned = now - before
            if j == NEAR:
                bill += s[unsafe_offset=COST] * abs(turned) * paths[unsafe_offset=here * 2]
            else:
                # A contract that ends today is settled, not sold.
                var m = like(s, book.contract, j)
                if number(s, CONTRACTS + m * CONTRACT + 1) > t:
                    bill += max(turned, 0) * seen[unsafe_offset=line + m * LOOK + 3] + max(-turned, 0) * seen[unsafe_offset=line + m * LOOK + 4]
            if t == x:
                drawn[unsafe_offset=at + 2 + j] = now
    drawn[unsafe_offset=at + 3 + NEAR] = bill
