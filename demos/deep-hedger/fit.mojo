"""The fit: from a chain's bids and asks to the law of futures under which hedging every contract
costs what the market quotes. `Fit.step` is an iteration; `law` has its kernels."""

from std.ffi import external_call
from std.math import exp, log, sqrt
from std.memory import bitcast

from chain import Chain
from law import *
from tina.device import Buffer, Device


@fieldwise_init
struct Quote(ImplicitlyCopyable, Movable):
    """The model's, over the forward."""

    var worth: Float32
    var bid: Float32
    var ask: Float32


def write_floats(path: String, values: List[Float32]) raises:
    with open(path, "w") as file:
        file.write_bytes(Span(unsafe_ptr=values.unsafe_ptr().bitcast[UInt8](), length=len(values) * 4))


def read_floats(path: String) raises -> List[Float32]:
    with open(path, "r") as file:
        var bytes = file.read_bytes()
        var values = List[Float32](length=len(bytes) // 4, fill=0)
        for i in range(len(values) * 4):
            values.unsafe_ptr().bitcast[UInt8]()[unsafe_offset=i] = bytes[i]
        return values^


def rename(old: String, new: String) raises:
    var from_ = String(old, "\0")
    var to = String(new, "\0")
    if external_call["rename", Int32](from_.unsafe_ptr(), to.unsafe_ptr()) != 0:
        raise Error(new, ": not written")


comptime AGAIN = 240  # Steps that quotes which moved are learnt for, at least.


struct Fit(Movable):
    var device: Device
    var chain: Chain
    var paths: Int
    var books: Int
    var days: Int
    var steps: Int
    var planned: Int  # The rates fall to a tenth over these many steps.
    var level: Float32  # The confidence level: a price is a book's mean outcome with so large a share, the luckiest, left out.
    var numbers: List[Float32]  # `S`.
    var moves: List[Float64]
    var logits: List[Float64]
    var weights: List[Float64]
    var units: List[Float64]
    var moments: List[Float64]
    var growths: List[Float32]
    var quotes: List[Quote]
    var roused: Int  # The step from which the pace counts: the quotes moved there.
    var own: List[Float32]  # The chain's bids and asks, once any moved.
    var left: List[Float32]  # `last` of when the first of them moved.
    var left_planned: Tuple[Int, Int]  # `roused` and `planned` of then.
    var loss: Float64
    var held_units: Bool
    var levels: List[Float32]  # Each expiry's own: `imply_levels`.
    var pace: Float32  # How much of the way to the quotes' level a step goes; 0: it is given.
    var s: Buffer
    var table: Buffer
    var worth: Buffer
    var back: Buffer
    var law: Buffer
    var quoted: Buffer
    var world: Buffer
    var holds: Buffer
    var out: Buffer
    var rows: Buffer
    var partly: Buffer
    var sums: Buffer
    var toll: Buffer
    var toll_moments: Buffer
    var hedge: Buffer
    var hedge_moments: Buffer
    var drawn: Buffer
    var chosen: Buffer
    var brought: Buffer  # What the program reads of a step, one after another: `bring`.
    var news: List[Float32]
    var seed: Int
    var stride: Float64  # How far the law goes in a step at first.
    var patience: Int  # Steps before the level is judged: the hedger has to know something.
    var alone: Int  # So many steps the futures learn alone, with a hedger that has practised: its own kernels take the card seconds to make, and the first picture comes before them.
    var watched: Int  # The day whose moves are read.
    var rows_drawn: Int  # `law.curves`' rows for the contracts of `chosen`; 0: none.

    def __init__(out self, var device: Device, var chain: Chain, paths: Int, books: Int, planned: Int, seed: Int) raises:
        var spans = len(chain.days)
        self.days = chain.days[spans - 1]
        self.paths = paths
        self.books = books
        self.steps = 0
        self.planned = planned
        self.roused = 0
        self.own = List[Float32]()
        self.left = List[Float32]()
        self.left_planned = (0, 0)
        self.level = 0.05
        self.loss = 0
        self.held_units = False
        self.levels = List[Float32](length=spans, fill=0)
        self.pace = 0.1
        self.numbers = List[Float32](length=NUMBERS, fill=0)
        self.moves = List[Float64]()
        self.logits = List[Float64]()
        self.weights = List[Float64](length=spans * ATOMS, fill=0)
        self.units = List[Float64](length=spans, fill=0)
        self.moments = List[Float64](length=spans * ATOMS * 2, fill=0)
        self.growths = List[Float32](length=spans * SCALES * ATOMS, fill=0)
        self.quotes = List[Quote](length=len(chain.contracts), fill=Quote(0, 0, 0))
        for k in range(ATOMS):
            var u = 3.68 * (2 * Float64(k) / (ATOMS - 1) - 1)
            self.moves.append(0.01019 * (exp(u) - exp(-u)) / 2)
        for _ in range(spans):
            for k in range(ATOMS):
                self.logits.append(self.usual(self.moves[k], Float64(chain.state[3])))
        self.s = device.buffer(NUMBERS)
        self.table = device.buffer(spans * SCALES * ATOMS * TABLE)
        self.worth = device.buffer((self.days + 1) * spans * GRID)
        self.back = device.buffer((self.days + 1) * spans * GRID)
        self.law = device.buffer(spans * SCALES * ATOMS * 2)
        self.quoted = device.buffer(256 * QUOTE)
        self.world = device.buffer(SEEN + (self.days + 1) * paths * len(chain.contracts) * LOOK)
        self.holds = device.buffer((self.days + 1) * HOLD * books)
        self.out = device.buffer(GROUPS + 513 * GROUP)
        self.rows = device.buffer(max(HEDGE_SIZE, TOLLS) * books)
        self.partly = device.buffer(max(HEDGE_SIZE, TOLLS) * SHARES)
        self.sums = device.buffer(max(HEDGE_SIZE, TOLLS))
        self.toll = device.buffer(TOLLS)
        self.toll_moments = device.buffer(TOLLS * 2)
        self.hedge = device.buffer(HEDGE_SIZE)
        self.hedge_moments = device.buffer(HEDGE_SIZE * 2)
        self.drawn = device.buffer(max(spans * 2 * CURVE_DAYS * CURVE_POINTS * 2, (self.days + 1) * FOLLOWED))
        self.chosen = device.buffer(spans * 6)
        self.brought = device.buffer(len(chain.contracts) * (QUOTE + 2 * GROUP) + spans * SCALES * ATOMS * 2 + paths * 2 + TOLL_SIZE + spans * 2 * CURVE_DAYS * CURVE_POINTS * 2 + 3 * (HEDGE_SIZE + TOLLS))
        self.news = List[Float32]()
        self.watched = min(chain.past_days, self.days)
        self.rows_drawn = 0
        self.seed = seed
        self.stride = 0.05
        self.patience = 60
        self.alone = 0
        var state = UInt64(seed)
        var toll = Self.net(TOLL_INPUTS, WIDEST, state)
        toll.extend(Self.net(TOLL_INPUTS, WIDEST, state))
        var hedge = Self.net(INPUTS, WIDE, state)
        hedge.extend(Self.net(STOCK_INPUTS, WIDE, state))
        self.device = device^
        self.chain = chain^
        self.put(self.toll, toll)
        self.put(self.hedge, hedge)
        self.lay_out()

    @staticmethod
    def usual(move: Float64, unit: Float64) -> Float64:
        """A normal day's logarithm at an atom, for the atoms' spacing."""
        var z = move / unit
        var spacing = sqrt(1 + (move / 0.01019) ** 2)
        return -0.5 * z * z + log(spacing)

    @staticmethod
    def net(inputs: Int, width: Int, mut state: UInt64) -> List[Float32]:
        var values = List[Float32]()
        def drawn(reach: Float64) {mut state} -> Float32:
            state = state * 6364136223846793005 + 1442695040888963407
            return Float32(reach * (2 * Float64((state >> 40) & 0xFFFFFF) / 16777216.0 - 1))
        for _ in range(inputs * width + width):
            values.append(drawn(1 / sqrt(Float64(inputs))))
        for _ in range(width * width + width):
            values.append(drawn(1 / sqrt(Float64(width))))
        for _ in range(2 * width):
            values.append(drawn(0.1 / sqrt(Float64(width))))
        values.append(0)
        values.append(0)
        return values^

    def put(self, buffer: Buffer, values: List[Float32]) raises:
        self.device.write(buffer, 0, values.unsafe_ptr().bitcast[UInt32]().as_imm(), len(values))

    def take(self, buffer: Buffer, at: Int, count: Int) raises -> List[Float32]:
        var values = List[Float32](length=count, fill=0)
        self.device.read(buffer, at, values.unsafe_ptr().bitcast[UInt32](), count)
        return values^

    def recall(mut self, path: String) raises:
        """The hedger and the toll as they were `kept`: how to hedge, nothing of any chain's futures."""
        self.stride = 0.3
        self.patience = 20
        self.alone = 3
        var values = read_floats(path)
        if len(values) != HEDGE_SIZE + TOLLS:
            raise Error(path, ": not this hedger's")
        self.put(self.hedge, List(Span(values)[:HEDGE_SIZE]))
        self.put(self.toll, List(Span(values)[HEDGE_SIZE:]))

    def keep(self, path: String) raises:
        var values = self.take(self.hedge, 0, HEDGE_SIZE)
        values.extend(self.take(self.toll, 0, TOLLS))
        write_floats(path, values)

    def last(self) -> List[Float32]:
        """What the last step left: all a fit goes on from."""
        var values: List[Float32] = [Float32(self.steps), self.level]
        values.extend(Span(self.levels))
        for v in self.logits:
            values.append(Float32(v))
        for v in self.moments:
            values.append(Float32(v))
        values.extend(Span(self.news)[self.learnt_at() :])
        return values^

    def save(self, path: String) raises:
        """The last step, whole or not at all: a graphics card can be lost at any time."""
        if not self.quotes[0].ask > 0:
            return
        var fresh = String(path, ".new")
        write_floats(fresh, self.last())
        rename(fresh, path)

    def go_on(mut self, path: String) raises:
        """From the step `save` kept, of the same chain; the futures and books may be fewer now."""
        var values = read_floats(path)
        if len(values) != 2 + len(self.levels) + 3 * len(self.logits) + 3 * (HEDGE_SIZE + TOLLS):
            raise Error(path, ": not this chain's")
        self.resume(values)

    def resume(mut self, values: List[Float32]) raises:
        """From what `last` gave."""
        var spans = len(self.levels)
        var nets = 2 + spans + 3 * len(self.logits)
        self.steps = Int(values[0])
        self.level = values[1]
        for i in range(spans):
            self.levels[i] = values[2 + i]
        for i in range(len(self.logits)):
            self.logits[i] = Float64(values[2 + spans + i])
        for i in range(len(self.moments)):
            self.moments[i] = Float64(values[2 + spans + len(self.logits) + i])
        var at = nets
        for part in [(self.hedge, HEDGE_SIZE), (self.toll, TOLLS), (self.hedge_moments, 2 * HEDGE_SIZE), (self.toll_moments, 2 * TOLLS)]:
            self.put(part[0], List(Span(values)[at : at + part[1]]))
            at += part[1]
        # What a report tells, without a step.
        self.price()
        self.hedge_books()
        self.bring()

    def lay_out(mut self):
        """The numbers that stay."""
        ref n = self.numbers
        var count = len(self.chain.contracts)
        n[PATHS] = Float32(self.paths)
        n[DAYS] = Float32(self.days)
        n[SPANS] = Float32(len(self.chain.days))
        n[CHAIN] = Float32(count)
        n[BOOKS] = Float32(self.books)
        n[COST] = self.chain.cost
        n[KEEP] = self.chain.state[0]
        n[SWING] = self.chain.state[1]
        n[LEAN] = self.chain.state[2]
        n[SHOWN] = -1
        var span = 0
        for e in range(len(self.chain.days)):
            n[ENDS + e] = Float32(self.chain.days[e])
        for t in range(self.days):
            while self.chain.days[span] <= t:
                span += 1
            n[SPAN_OF + t] = Float32(span)
        for k in range(ATOMS):
            n[MOVES + k] = Float32(self.moves[k])
        for m in range(count):
            var c = self.chain.contracts[m]
            var at = CONTRACTS + m * CONTRACT
            n[at] = c.strike
            n[at + 1] = Float32(self.chain.days[c.expiry])
            n[at + 2] = Float32(c.expiry)
            n[at + 3] = 1 if c.call else -1
            n[at + 4] = c.bid
            n[at + 5] = c.ask
            n[at + 6] = max(c.ask - c.bid, 3 * self.chain.tick)
            # The contracts most like it: by time left and closeness to the money, itself first.
            var tau = time_left(n[at + 1])
            var close = closeness(tau, log(c.strike))
            var taken = List[Bool](length=count, fill=False)
            for j in range(NEAR):
                var best = m
                var least = Float32(1e9)
                for o in range(count):
                    if taken[o]:
                        continue
                    var d = self.chain.contracts[o]
                    var tau2 = time_left(Float32(self.chain.days[d.expiry]))
                    var apart = abs(tau2 - tau) + abs(closeness(tau2, log(d.strike)) - close) + (Float32(0) if c.call == d.call else Float32(0.2))
                    if o == m:
                        apart = -1
                    if apart < least:
                        least = apart
                        best = o
                taken[best] = True
                n[LIKE + m * NEAR + j] = Float32(best)

    def requote(mut self, quotes: List[Float32]) raises:
        """Other bids and asks for the same contracts: the futures and the hedger go on from where they are,
        and with the chain's own again from where those were left."""
        if len(self.own) == 0:
            for c in self.chain.contracts:
                self.own.append(c.bid)
                self.own.append(c.ask)
        if len(self.left) == 0 and quotes != self.own and self.quotes[0].ask > 0:
            self.left = self.last()
            self.left_planned = (self.roused, self.planned)
        for m in range(min(len(self.chain.contracts), len(quotes) // 2)):
            self.chain.contracts[m].bid = quotes[2 * m]
            self.chain.contracts[m].ask = quotes[2 * m + 1]
            var at = CONTRACTS + m * CONTRACT
            self.numbers[at + 4] = quotes[2 * m]
            self.numbers[at + 5] = quotes[2 * m + 1]
            self.numbers[at + 6] = max(quotes[2 * m + 1] - quotes[2 * m], 3 * self.chain.tick)
        if quotes == self.own and len(self.left) > 0:
            self.roused, self.planned = self.left_planned
            var left = self.left^
            self.left = List[Float32]()
            self.resume(left)
            return
        self.roused = self.steps
        self.planned = max(self.planned, self.steps + AGAIN)

    def tabulate(mut self) raises:
        """The law's weights, usual moves and each span's day at each state of volatility."""
        var spans = len(self.chain.days)
        var table = List[Float32](length=spans * SCALES * ATOMS * TABLE, fill=0)
        for i in range(spans):
            var most = Float64(-1e30)
            for k in range(ATOMS):
                most = max(most, self.logits[i * ATOMS + k])
            var all = Float64(0)
            for k in range(ATOMS):
                self.weights[i * ATOMS + k] = exp(self.logits[i * ATOMS + k] - most)
                all += self.weights[i * ATOMS + k]
            var mean = Float64(0)
            var square = Float64(0)
            var mass = Float64(0)
            for k in range(ATOMS):
                self.weights[i * ATOMS + k] /= all
                var w = self.weights[i * ATOMS + k]
                mean += w * self.moves[k]
                square += w * self.moves[k] * self.moves[k]
                mass += w
                self.numbers[MASS + i * ATOMS + k] = Float32(mass)
            if not self.held_units:
                self.units[i] = sqrt(square - mean * mean)
            self.numbers[UNITS + i] = Float32(self.units[i])
            for state in range(SCALES):
                var before = (Float64(state) - SCALES // 2) * Float64(SCALE_STEP)
                var scale = exp(before)
                var growth = Float64(0)
                for k in range(ATOMS):
                    growth += self.weights[i * ATOMS + k] * exp(scale * self.moves[k])
                for k in range(ATOMS):
                    var e = self.moves[k] / self.units[i]
                    var after = Float64(self.chain.state[0]) * before + Float64(self.chain.state[1]) * (abs(e) - 0.798) + Float64(self.chain.state[2]) * e
                    after = max(-Float64(SCALE_END), min(Float64(SCALE_END), after))
                    var q = (after + Float64(SCALE_END)) / Float64(SCALE_STEP)
                    var a = max(0, min(SCALES - 2, Int(q)))
                    var r = scale * self.moves[k] - log(growth)
                    var p = -r / Float64(LEVEL_STEP)
                    var b = Int(p) if p >= 0 or Float64(Int(p)) == p else Int(p) - 1
                    var at = ((i * SCALES + state) * ATOMS + k) * TABLE
                    var f = Float32(p - Float64(b))
                    table[at] = Float32(a - 1)
                    table[at + 5] = Float32(b - 1)
                    for j in range(4):
                        table[at + 1 + j] = cubic(Float32(q - Float64(a)), j)
                        table[at + 6 + j] = cubic(f, j)
                    table[at + 10] = -(3 * f * f - 6 * f + 2) / 6
                    table[at + 11] = (3 * f * f - 4 * f - 1) / 2
                    table[at + 12] = -(3 * f * f - 2 * f - 2) / 2
                    table[at + 13] = (3 * f * f - 1) / 6
                    table[at + 14] = Float32(self.weights[i * ATOMS + k] * exp(r))
                    table[at + 15] = Float32(exp(r))
                    self.growths[(i * SCALES + state) * ATOMS + k] = Float32(exp(r))
        self.put(self.table, table)

    def lay_down(mut self) raises:
        """The step's numbers and today's quotes."""
        self.numbers[SEED] = Float32((self.steps * 7919 + self.seed * 104729 + 17) % 1000003)
        self.numbers[TAIL] = 1 - self.level
        self.numbers[FIRST] = 1 if self.steps == 0 else 0
        self.put(self.s, self.numbers)
        self.device.submit[quote_today, lanes=1](ROW, self.long(len(self.chain.contracts)), floats(self.quoted), floats(self.worth), floats(self.toll), floats(self.s))

    def price(mut self) raises:
        """The law's worth of the whole chain, every day from the last to today, and today's quotes."""
        self.tabulate()
        var spans = len(self.chain.days)
        self.put(self.s, self.numbers)
        for back in range(self.days + 1):
            self.device.submit[worth_day, lanes=1](GRID, spans, floats(self.worth), floats(self.table), floats(self.s), Int32(self.days - back))
        self.lay_down()

    @staticmethod
    def long(points: Int) -> Int:
        return (points + ROW - 1) // ROW

    def differentiate_law(mut self) raises:
        var spans = len(self.chain.days)
        self.device.submit[seed_back, lanes=1](GRID, spans, floats(self.back), floats(self.quoted), floats(self.s))
        for t in range(1, self.days):
            self.device.submit[back_day, lanes=1](GRID, spans, floats(self.back), floats(self.table), floats(self.s), Int32(t))
        self.device.submit[gather_law, lanes=1](SCALES * ATOMS, spans, floats(self.back), floats(self.worth), floats(self.table), floats(self.s), floats(self.law))

    # Where `news` has the law's slopes, the groups, the watched day's futures and the curves; the quotes first.
    def law_at(self) -> Int:
        return len(self.quotes) * QUOTE

    def groups_at(self) -> Int:
        return self.law_at() + len(self.chain.days) * SCALES * ATOMS * 2

    def toll_at(self) -> Int:
        return self.futures_at() + 2 * self.paths

    def futures_at(self) -> Int:
        return self.groups_at() + 2 * len(self.quotes) * GROUP

    def curves_at(self) -> Int:
        return self.toll_at() + TOLL_SIZE

    def learnt_at(self) -> Int:
        return self.curves_at() + self.rows_drawn * CURVE_POINTS * 2

    def bring(mut self) raises:
        """All a step is read for, in one go: a wait for the card is long beside its work."""
        self.device.copy(self.brought, 0, self.quoted, 0, self.law_at())
        self.device.copy(self.brought, self.law_at(), self.law, 0, self.groups_at() - self.law_at())
        self.device.copy(self.brought, self.groups_at(), self.out, GROUPS, self.futures_at() - self.groups_at())
        self.device.copy(self.brought, self.futures_at(), self.world, self.watched * self.paths * 2, 2 * self.paths)
        self.device.copy(self.brought, self.toll_at(), self.toll, 0, TOLL_SIZE)
        var count = self.rows_drawn * CURVE_POINTS * 2
        if count > 0:
            self.device.submit[curves, lanes=1](CURVE_POINTS, self.rows_drawn, floats(self.drawn), floats(self.worth), floats(self.toll), floats(self.s), floats(self.chosen))
            self.device.copy(self.brought, self.curves_at(), self.drawn, 0, count)
        # The nets and their moments, for `save`.
        var at = self.learnt_at()
        for part in [(self.hedge, HEDGE_SIZE), (self.toll, TOLLS), (self.hedge_moments, 2 * HEDGE_SIZE), (self.toll_moments, 2 * TOLLS)]:
            self.device.copy(self.brought, at, part[0], 0, part[1])
            at += part[1]
        self.news = self.take(self.brought, 0, at)
        self.read_quotes()

    def read_quotes(mut self) raises:
        ref q = self.news
        self.loss = 0
        for m in range(len(self.quotes)):
            self.quotes[m] = Quote(q[m * QUOTE], q[m * QUOTE + 4], q[m * QUOTE + 3])
            self.loss += Float64(q[m * QUOTE + 6]) / Float64(len(self.quotes))

    def law_slope(self) raises -> List[Float64]:
        """By the logits: the quotes' misses, and two things no quote speaks of: a day's mean move
        is none, and where nothing tells it otherwise a span's law stays near a normal one."""
        var spans = len(self.chain.days)
        ref by = self.news
        var base = self.law_at()
        var slope = List[Float64](length=spans * ATOMS, fill=0)
        for i in range(spans):
            var row = i * ATOMS
            for state in range(SCALES):
                var at = (i * SCALES + state) * ATOMS
                var by_growth = Float64(0)
                for k in range(ATOMS):
                    by_growth += Float64(by[base + (at + k) * 2 + 1]) / Float64(LEVEL_STEP) - self.weights[row + k] * Float64(by[base + (at + k) * 2])
                for k in range(ATOMS):
                    slope[row + k] += Float64(by[base + (at + k) * 2]) + Float64(self.growths[at + k]) * by_growth
            var mean = Float64(0)
            var all = Float64(0)
            for k in range(ATOMS):
                mean += self.weights[row + k] * self.moves[k]
                all += exp(self.usual(self.moves[k], self.units[i]))
            var middle = Float64(0)
            for k in range(ATOMS):
                slope[row + k] += 20 * mean / (self.units[i] ** 2) * self.moves[k]
                slope[row + k] += 0.1 / Float64(spans) * (log(self.weights[row + k] + 1e-12) - self.usual(self.moves[k], self.units[i]) + log(all))
                middle += self.weights[row + k] * slope[row + k]
            for k in range(ATOMS):
                slope[row + k] = self.weights[row + k] * (slope[row + k] - middle)
        return slope^

    def hedge_books(mut self) raises:
        """Futures, the chain on them, and the books' bills."""
        self.device.submit[draw_paths, lanes=1](ROW, self.long(self.paths), floats(self.world), floats(self.s))
        self.device.submit[look, lanes=1](len(self.chain.contracts), (self.days + 1) * self.paths, floats(self.world), floats(self.worth), floats(self.toll), floats(self.s))
        self.device.submit[roll, lanes=1](ROW, self.long(self.books), floats(self.world), floats(self.s), floats(self.hedge), floats(self.holds), floats(self.out))
        self.breathe()
        self.device.submit[count_books, lanes=1](ROW, self.long(2 * len(self.chain.contracts) + 1), floats(self.out), floats(self.s))

    def differentiate_hedge(mut self) raises:
        var taught = self.books // PART
        for stage in range(STAGES):
            self.device.submit[roll_back, lanes=1](ROW, self.long(taught), floats(self.world), floats(self.s), floats(self.hedge), floats(self.holds), floats(self.out), floats(self.rows), Int32(stage), floats(self.toll))
            self.breathe()
        self.add_up(HEDGE_SIZE, taught)

    def add_up(self, size: Int, books: Int) raises:
        self.device.submit[shares, lanes=1](ROW, self.long(size * SHARES), floats(self.rows), floats(self.partly), floats(self.s), Int32(size), Int32(books))
        self.device.submit[total, lanes=1](ROW, self.long(size), floats(self.partly), floats(self.sums), Int32(size))

    def breathe(self) raises:
        """The card is waited for: a picture between two pieces of a step need not wait for all of it."""
        self.device.synchronize()

    def imply_levels(mut self):
        """The level each contract out of the money implies: the one at which its spread is as wide
        as the market's. An expiry's is its middle one. The chain's, at which all is priced, is one
        that a tenth of them lie below: at most of the quotes hedging is then no dearer than quoted."""
        ref toll = self.news
        var base = self.toll_at()
        var all = List[Float32]()
        for e in range(len(self.chain.days)):
            var tau = time_left(Float32(self.chain.days[e]))
            var own = List[Float32]()
            for m in range(len(self.chain.contracts)):
                var c = self.chain.contracts[m]
                if c.expiry != e or (c.strike < 1) == c.call or self.numbers[CONTRACTS + m * CONTRACT + 7] > 0:
                    continue
                var low = log(LEAST_SURE)
                var high = log(MOST_SURE)
                for _ in range(9):
                    var middle = (low + high) / 2
                    var pay = tolls(Floats(unsafe_from_address=Int(toll.unsafe_ptr()) + 4 * base), tau, closeness(tau, log(c.strike)), 0, Float32(1 if c.call else -1), 1, exp(middle))
                    if pay.a + pay.b > c.ask - c.bid:
                        high = middle
                    else:
                        low = middle
                own.append((low + high) / 2)
            sort(own)
            if len(own) > 0:
                var middle = own[len(own) // 2]
                self.levels[e] = exp(middle if self.levels[e] <= 0 else log(self.levels[e]) + self.pace * (middle - log(self.levels[e])))
            all.extend(own^)
        sort(all)
        if len(all) > 0:
            self.level = exp(log(self.level) + self.pace * (all[len(all) // 10] - log(self.level)))

    def hide(mut self, expiry: Int):
        """The fit sees no quote of this expiry; its contracts are hedged like the others."""
        for m in range(len(self.chain.contracts)):
            if self.chain.contracts[m].expiry == expiry:
                self.numbers[CONTRACTS + m * CONTRACT + 7] = 1

    def learn_to_hedge(mut self, rate: Float64) raises:
        """The hedger's step, and the toll's."""
        self.differentiate_hedge()
        self.device.submit[adam, lanes=1](ROW, self.long(HEDGE_SIZE), floats(self.hedge), floats(self.sums), floats(self.hedge_moments), Int32(HEDGE_SIZE), Float32(0.003 * rate), Float32(self.steps - self.alone), Float32(1))
        for i in range(8):
            self.device.submit[teach, lanes=1](ROW, self.long(self.books), floats(self.world), floats(self.s), floats(self.out), floats(self.toll), floats(self.rows))
            self.add_up(TOLLS, self.books)
            self.device.submit[adam, lanes=1](ROW, self.long(TOLLS), floats(self.toll), floats(self.sums), floats(self.toll_moments), Int32(TOLLS), Float32(0.003 * rate), Float32((self.steps - self.alone - 1) * 8 + i + 1), Float32(1e9))

    def step(mut self) raises:
        self.price()
        self.differentiate_law()
        self.hedge_books()
        self.steps += 1
        var rate = max(0.1, 1 - Float64(self.steps - self.roused) / Float64(self.planned - self.roused))
        if self.steps > self.alone:
            self.learn_to_hedge(rate)
        self.bring()
        if self.steps > self.patience:
            self.imply_levels()
        var slope = self.law_slope()
        var first = 1 - 0.9 ** self.steps
        var second = 1 - 0.999 ** self.steps
        for i in range(len(slope)):
            self.moments[2 * i] = 0.9 * self.moments[2 * i] + 0.1 * slope[i]
            self.moments[2 * i + 1] = 0.999 * self.moments[2 * i + 1] + 0.001 * slope[i] * slope[i]
            self.logits[i] -= self.stride * rate * (self.moments[2 * i] / first) / (sqrt(self.moments[2 * i + 1] / second) + 1e-8)

    def inside(self) -> Float64:
        """The share of bids and asks within the market's."""
        var n = 0
        for m in range(len(self.quotes)):
            var c = self.chain.contracts[m]
            n += Int(self.quotes[m].ask <= c.ask and self.quotes[m].ask >= c.bid) + Int(self.quotes[m].bid <= c.ask and self.quotes[m].bid >= c.bid)
        return Float64(n) / Float64(2 * len(self.quotes))

    def off_by(self) -> List[Float32]:
        """What a sold book of each contract is off by at its end, one deviation."""
        var off = List[Float32]()
        for m in range(len(self.quotes)):
            off.append(sqrt(self.news[self.groups_at() + 2 * m * GROUP]))
        return off^

    def moved(self) -> List[Float32]:
        """The logarithm of each future's move from today to the watched day."""
        var moves = List[Float32]()
        for p in range(self.paths):
            moves.append(log(self.news[self.futures_at() + p * 2]))
        return moves^

    def draw_curves(mut self, chosen: List[Float32]) raises:
        """From now on also `law.curves` of the chosen contracts."""
        self.put(self.chosen, chosen)
        self.rows_drawn = len(chosen) // 3 * CURVE_DAYS

    def one_book(mut self, contract: Int, future: Int) raises -> List[Float32]:
        """`law.follow` of the contract sold today, through a future that stays the same one."""
        var kept = self.numbers.copy()
        self.numbers[SHOWN] = Float32(contract * 2)
        self.numbers[SEED] = Float32(500000 + future)
        self.numbers[PATHS] = 16
        self.numbers[BOOKS] = 16
        self.put(self.s, self.numbers)
        self.device.submit[draw_paths, lanes=1](ROW, 1, floats(self.world), floats(self.s))
        self.device.submit[look, lanes=1](len(self.quotes), (self.days + 1) * 16, floats(self.world), floats(self.worth), floats(self.toll), floats(self.s))
        self.device.submit[roll, lanes=1](ROW, 1, floats(self.world), floats(self.s), floats(self.hedge), floats(self.holds), floats(self.out))
        self.device.submit[follow, lanes=1](self.days + 1, 1, floats(self.drawn), floats(self.world), floats(self.holds), floats(self.s))
        self.numbers = kept^
        return self.take(self.drawn, 0, (self.days + 1) * FOLLOWED)
