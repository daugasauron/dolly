"""hedger: from an option chain's bids and asks to the futures of the stock under which hedging every
contract costs what the market quotes.

    hedger [NAME]                              its window: NAME's chain of CHAINS, else the first
    hedger --shot FILE.ppm WIDTH HEIGHT STEPS CHAIN [CONTRACT | @X,Y]    one picture after so many steps, no window

The fit is a program of its own (hedger-fit): a report a step comes down a pipe (`report`).
"""

from std.ffi import external_call
from std.math import erf, exp, log, sqrt
from std.os import getenv, listdir, makedirs, remove
from std.os.path import exists
from std.sys import argv
from std.time import perf_counter_ns

from aretha import Compositor, Draw, Rect
from tina import CLOSE, FRAME, KEY, POINTER, POLL_IN, PRESS, RELEASE, RESIZE, SHOWN, Ending, PollFd, Record, poll
from tina.device import Buffer, Device
from whitney.draw import DrawList
from whitney.text import Atlas, default_atlas
from whitney.window import Window

from chain import Chain, Contract
from fit import rename
from law import (
    ATOMS, CHAIN, CONTRACTS, CURVE_DAYS, CURVE_POINTS, DAYS, FOLLOWED, KEEP, LEAN, LEAST_SURE, LIKE, MASS, MOST_SURE, MOVES, NEAR, NUMBERS, PATHS, SEED,
    SPAN_OF, SPANS, SWING, TAIL, UNITS, draw_paths, floats,
)
from pictures import CURVE, FAN, NOWHERE, PANEL, fan, lines, lit, logarithms
from report import *

comptime CHAINS = "/usr/share/hedger"
comptime NETS = "/usr/share/hedger/SCHOOL.nets"
comptime ASKED = "/tmp/hedger/asked"
comptime STATE = "/tmp/hedger/state"
comptime STEPS = 400
comptime QUESTION = "Which futures of the stock make hedging cost what is quoted?"
comptime ASKED_SHORT = "Which futures make hedging cost what is quoted?"
comptime EXPLAINED = """An option pays if a stock ends above a price, a call, or below it, a put, on the option's last day.
Dealers quote a bid, at which they buy it from you, and an ask, at which they sell it to you.
Having sold one, a dealer buys and sells the stock and other options day by day, so that what they win there pays for what they owe. That is hedging. It costs, it never works out quite, and the two prices have to pay for both.
Nobody knows what the stock will do. So this page turns the question round: which futures make hedging every option cost just what is quoted?
On top are those futures. Below, each grey bar is an option, from bid to ask, as the swing a year it speaks of. Blue and orange are the page's own bid and ask; red is a miss.
It learns while you look, on your own graphics card, and each step practises on newly drawn futures; how to hedge it had practised before on other, made-up prices. Pull a bar up or down, and the futures learn again until hedging costs what you quote; its neighbours go along, since one odd price by itself is no market. Press a bar to see its hedge.
Its price is what a hedge costs on average when the luckiest outcomes are left out. How many are left out is one number for all options, the most at which at most one in ten comes out wider than quoted.
On one real day that was fewer than one in a hundred. The number moves with how well it hedges, and with the half cent a share that trading the stock is taken to cost.
A price inside the bar is no miss. An arrow at a row's edge is a price off its scale, often a bid so low that no swing gives it. The row called risk is how many each last day by itself would need left out to be as wide as quoted."""
comptime LAST = """There is no vega or theta: no volatility is put in, and a day passing is one more day of hedging.
This is what prices say, not advice."""
comptime CHECKED = "These quotes are made up: the program wrote them itself, from futures we gave it, so one can check what it finds. The white lines among the futures are how far the stock usually is from today's price: solid as found, dashed as given. This checks the method, not the market."
comptime RECENT = 10  # Steps the shown miss is the mean of: each step hedges newly drawn futures, so one step's jumps.
comptime FUTURES = 384  # Those drawn.
comptime YEAR = 252.0
comptime LOOKING = "Looking for the level at which most spreads are narrower"
comptime HANGS = Float32(0.002)  # A chain's level below it changed manyfold with the stock's assumed cost.


@always_inline
def colour(red: Int, green: Int, blue: Int) -> UInt32:
    return UInt32(red) | (UInt32(green) << 8) | (UInt32(blue) << 16) | 0xFF000000


comptime GROUND = colour(38, 38, 42)
comptime RULE = colour(58, 57, 54)
comptime YELLOW = colour(242, 212, 92)
comptime PLAIN = colour(205, 200, 180)
comptime DIM = colour(132, 128, 112)
comptime WHITE = colour(255, 255, 255)
comptime BID = colour(84, 168, 255)
comptime ASK = colour(255, 122, 62)
comptime MISS = colour(255, 70, 120)


comptime LEVELS_ROW = 4  # Of `panel`.


def percents(level: Float32) -> String:
    """No more digits than runs agree on: below half a percent they agree on none."""
    return String(fixed(Float64(level) * 100, 0), "%") if level >= 0.005 else String("under 0.5%")


def shade(c: UInt32, k: Float64) -> UInt32:
    """The colour that much of the way from the ground."""
    var out = UInt32(0xFF000000)
    for channel in range(3):
        var a = Float64((GROUND >> UInt32(8 * channel)) & 255)
        var b = Float64((c >> UInt32(8 * channel)) & 255)
        out |= UInt32(Int(a + (b - a) * k)) << UInt32(8 * channel)
    return out


def implied(price: Float64, strike: Float64, days: Int, call: Bool) -> Float64:
    """The volatility a year at which Black's formula gives the price (over the forward); 0 below
    what the contract is worth at once."""
    var least = max(1 - strike, 0.0) if call else max(strike - 1, 0.0)
    if price <= least + 1e-7:
        return 0
    var root = sqrt(Float64(days) / YEAR)
    var low = 0.0
    var high = 5.0
    for _ in range(32):
        var v = (low + high) / 2
        var d = (-log(strike) + v * v * root * root / 2) / (v * root)
        var a = 0.5 * (1 + erf(d / sqrt(2.0)))
        var b = 0.5 * (1 + erf((d - v * root) / sqrt(2.0)))
        var worth = a - strike * b
        if not call:
            worth += strike - 1
        if worth < price:
            low = v
        else:
            high = v
    return (low + high) / 2


def worth_at(v: Float64, strike: Float64, days: Int, call: Bool) -> Float64:
    """The price at which `implied` gives the volatility."""
    var least = max(1 - strike, 0.0) if call else max(strike - 1, 0.0)
    if v <= 0:
        return least
    var root = v * sqrt(Float64(days) / YEAR)
    var d = -log(strike) / root + root / 2
    var worth = 0.5 * (1 + erf(d / sqrt(2.0))) - strike * 0.5 * (1 + erf((d - root) / sqrt(2.0)))
    return max(worth if call else worth + strike - 1, least)


def fixed(v: Float64, places: Int) -> String:
    var scale = 1
    for _ in range(places):
        scale *= 10
    var n = Int(abs(v) * Float64(scale) + 0.5)
    var text = String("-") if v < 0 and n > 0 else String()
    text += String(n // scale)
    if places > 0:
        var rest = String(n % scale)
        while rest.byte_length() < places:
            rest = "0" + rest
        text += "." + rest
    return text


def dollars(v: Float64) -> String:
    """A spread: cents below a dollar."""
    return fixed(v * 100, 1) + "c" if v < 0.1 else (fixed(v * 100, 0) + "c" if v < 1 else "$" + fixed(v, 2))


def nearer(v: Float64, aim: Float64) -> Float64:
    """At once from or to a price that no swing gives."""
    return aim if v <= 0 or aim <= 0 else v + 0.3 * (aim - v)


def one(both: Tuple[Float64, Float64], side: Int) -> Float64:
    return both[0] if side == 0 else both[1]


struct Fitting(Movable):
    """hedger-fit, running, and its latest report."""

    var file: Int  # popen's.
    var fd: Int32
    var bytes: List[UInt8]
    var report: List[Float32]

    def __init__(out self):
        """Not yet running."""
        self.file = 0
        self.fd = -1
        self.bytes = List[UInt8]()
        self.report = List[Float32]()

    def __init__(out self, chain: String, small: Bool, kept: String = "") raises:
        """With a file to keep its last step in, it goes on from the one that is there."""
        makedirs("/tmp/hedger", exist_ok=True)
        Self.ask("go")
        if exists(ASKED + ".quotes"):
            remove(ASKED + ".quotes")
        var command = String("exec hedger-fit '", chain, "' ", ASKED, " ", STEPS, " 1", " 96 1536 " if small else " 192 3072 ", NETS, " ", kept, "\0")
        var mode = String("r\0")
        self.file = external_call["popen", Int](command.unsafe_ptr(), mode.unsafe_ptr())
        self.fd = external_call["fileno", Int32](self.file) if self.file != 0 else -1
        self.bytes = List[UInt8]()
        self.report = List[Float32]()

    @staticmethod
    def requote(contracts: List[Contract], version: Int) raises:
        """Every bid and ask as it is now, whole or not at all: it is read between two steps."""
        var line = String(version)
        for c in contracts:
            line += String(" ", c.bid, " ", c.ask)
        with open(ASKED + ".quotes.new", "w") as file:
            file.write(line)
        rename(ASKED + ".quotes.new", ASKED + ".quotes")

    @staticmethod
    def ask(line: String) raises:
        with open(ASKED, "w") as file:
            file.write(line)

    def read(mut self) -> Bool:
        """What has come; whether a report was whole."""
        var fresh = False
        for _ in range(64):
            var fds: List[PollFd] = [PollFd(self.fd, POLL_IN, 0)]
            try:
                _ = poll(Span(fds), 0)
            except:
                return fresh
            if fds[0].revents & POLL_IN == 0:
                return fresh
            var part = List[UInt8](length=65536, fill=0)
            var count = external_call["read", Int](self.fd, part.unsafe_ptr(), 65536)
            if count <= 0:
                self.end()
                return fresh
            self.bytes.extend(Span(part)[0:count])
            fresh = self.take() or fresh
        return fresh

    def take(mut self) -> Bool:
        var fresh = False
        while len(self.bytes) >= HEAD * 4:
            var size = Int(self.bytes.unsafe_ptr().bitcast[Float32]()[unsafe_offset=SIZE])
            if len(self.bytes) < size * 4:
                break
            var words = self.bytes.unsafe_ptr().bitcast[Float32]()
            self.report = List[Float32](length=size, fill=0)
            for i in range(size):
                self.report[i] = words[unsafe_offset=i]
            var rest = List[UInt8]()
            rest.extend(Span(self.bytes)[size * 4 :])
            self.bytes = rest^
            fresh = True
        return fresh

    def end(mut self):
        if self.file != 0:
            try:
                Self.ask("end")
            except:
                pass
            _ = external_call["pclose", Int32](self.file)
            self.file = 0
            self.fd = -1


@fieldwise_init
struct Box(ImplicitlyCopyable, Movable):
    var x: Float64
    var y: Float64
    var width: Float64
    var height: Float64

    def has(self, x: Float64, y: Float64) -> Bool:
        return x >= self.x and x < self.x + self.width and y >= self.y and y < self.y + self.height


struct Picture(Movable):
    """The screen of one chain: where everything lies, and its drawing."""

    var chain: Chain
    var explaining: Bool
    var page: Int  # Of the explanation: a small screen has several.
    var pages: Int
    var filling: Int  # The page being written.
    var room: Float64  # From a page's first line to its last.
    var width: Int
    var height: Int
    var unit: Float64  # A pixel of a 1920 by 1080 screen.
    var expiries: List[Int]  # Those with a column.
    var market: List[Tuple[Float64, Float64]]  # Each contract's bid and ask as volatilities.
    var model: List[Tuple[Float64, Float64]]  # The model's, as drawn: on their way to the last report's.
    var aimed: List[Tuple[Float64, Float64]]
    var low: Float64  # The volatilities at the panels' bottom and top.
    var high: Float64
    var numbers: Buffer
    var paths: Buffer
    var logs: Buffer
    var glow: Buffer
    var shown: Buffer  # `glow` as it is on the screen, on its way.
    var was: Buffer  # `glow` as it was before a quote was moved,
    var ghost: Bool  # where one was.
    var stale: Bool  # New futures, not yet in `glow`.
    var taken: Int  # Reports.
    var fading: Int  # Pictures until the futures are where they go.
    var fan_data: Buffer
    var data: Buffer
    var state: List[Float32]
    var curved: List[Float32]
    var text: Atlas
    var small: Atlas
    var large: Atlas
    var cell: Float64  # A letter's width.
    var chosen: Int  # The contract whose hedge is shown, or -1.
    var pointed: Int  # The contract under the pointer, or -1.
    var pointer: Tuple[Float64, Float64]  # Where it is, or left of everything.
    var stopped: Bool
    var pulled: Int  # The expiry whose quotes were moved last.
    var moved: Bool  # The quotes are no longer the chain's: the person moved some.
    var misses: List[Float64]  # The last `RECENT` steps', in dollars.
    var counted: Float32  # The step the last of them is of.
    var status: Float64  # Where the line of how the learning goes begins: a press on it stops the learning.

    def __init__(out self, var chain: Chain, mut compositor: Compositor, width: Int, height: Int, scale: Float64) raises:
        var device = compositor.device.copy()
        var days = chain.last()
        self.width = width
        self.height = height
        # A phone on its side has text one can read, and fewer expiries.
        self.unit = max(min(Float64(width) / 1920, Float64(height) / 1080), 0.62 * scale)
        if width < height:
            self.unit = max(Float64(width) / 560, 0.5)
        self.expiries = List[Int]()
        self.market = List[Tuple[Float64, Float64]]()
        self.model = List[Tuple[Float64, Float64]]()
        self.aimed = List[Tuple[Float64, Float64]]()
        self.low = 9
        self.high = 0
        for c in chain.contracts:
            var bid = implied(Float64(c.bid), Float64(c.strike), chain.days[c.expiry], c.call)
            var ask = implied(Float64(c.ask), Float64(c.strike), chain.days[c.expiry], c.call)
            self.market.append((bid, ask))
            self.model.append((0.0, 0.0))
            self.aimed.append((0.0, 0.0))
            if (c.strike > 0.99) == c.call and bid > 0:
                self.low = min(self.low, bid)
                self.high = max(self.high, ask)
        var room = 0.12 * (self.high - self.low)
        self.low = max(self.low - room, 0.0)
        self.high += room
        self.numbers = device.buffer(NUMBERS)
        self.paths = device.buffer((days + 1) * FUTURES * 2)
        self.logs = device.buffer((days + 1) * FUTURES * 2)
        self.glow = device.buffer(width * height // 2)
        self.shown = device.buffer(width * height // 2)
        self.was = device.buffer(width * height // 2)
        self.ghost = False
        self.taken = 0
        self.fading = 0
        self.stale = True
        self.fan_data = device.buffer(FAN + 8192)
        self.data = device.buffer(400000)
        self.curved = List[Float32]()
        self.state = List[Float32](length=NUMBERS, fill=0)
        self.state[PATHS] = FUTURES
        self.state[DAYS] = Float32(days)
        self.state[SPANS] = Float32(len(chain.days))
        self.state[SEED] = 5
        self.state[TAIL] = 1
        self.state[KEEP] = chain.state[0]
        self.state[SWING] = chain.state[1]
        self.state[LEAN] = chain.state[2]
        var span = 0
        for t in range(days):
            while chain.days[span] <= t:
                span += 1
            self.state[SPAN_OF + t] = Float32(span)
        for k in range(ATOMS):
            var u = 3.68 * (2 * Float64(k) / (ATOMS - 1) - 1)
            self.state[MOVES + k] = Float32(0.01019 * (exp(u) - exp(-u)) / 2)
        self.text = default_atlas(compositor, max(Int(21 * self.unit), 10))
        self.small = default_atlas(compositor, max(Int(18 * self.unit), 9))
        self.large = default_atlas(compositor, max(Int(31 * self.unit), 14))
        self.cell = Float64(self.text.glyph(compositor, ord("0")).advance) / 64
        self.chosen = -1
        self.pointed = -1
        self.pointer = (-1.0, -1.0)
        self.stopped = False
        self.pulled = 0
        self.moved = False
        self.misses = List[Float64]()
        self.counted = 0
        self.status = Float64(width)
        self.explaining = False
        self.page = 0
        self.pages = 1
        self.filling = 0
        self.room = 0
        self.chain = chain^
        self.lay_out()

    def lay_out(mut self):
        var fit = max(1, min(len(self.chain.days), Int(Float64(self.width) / ((200.0 if self.width >= self.height else 165.0) * self.unit))))
        self.expiries.clear()
        for i in range(fit):
            var e = len(self.chain.days) - 1 if fit == 1 else i * (len(self.chain.days) - 1) // (fit - 1)
            self.expiries.append(e)

    # Where things lie.

    def left(self) -> Float64:
        return 96 * self.unit

    def across(self) -> Float64:
        return (Float64(self.width) - self.left() - 20 * self.unit) / Float64(len(self.expiries))

    def rows(self) -> Tuple[Float64, Float64, Float64, Float64, Float64, Float64]:
        """The tops of the futures, the calls, the puts, the last row; its bottom; the top of the levels, over the calls."""
        var h = Float64(self.height)
        var top = 122 * self.unit
        var foot = h - 40 * self.unit
        var all = foot - top
        return (top, top + all * 0.43, top + all * 0.645, top + all * 0.86, foot, top + all * 0.36)

    def words_room(self, box: Box) -> Float64:
        """What the row of levels keeps free below them for a line of words, where that fits."""
        return 20 * self.unit if box.height > 70 * self.unit and Float64(self.width) > 1200 * self.unit else 0.0

    def level_y(self, box: Box, level: Float32) -> Float64:
        return box.y + (box.height - self.words_room(box)) * Float64(log(MOST_SURE / min(max(level, LEAST_SURE), MOST_SURE)) / log(MOST_SURE / LEAST_SURE))

    def panel(self, column: Int, row: Int) -> Box:
        var r = self.rows()
        var top = r[0]
        var bottom = r[5]
        if row == LEVELS_ROW:
            top = r[5]
            bottom = r[1]
        elif row == 1:
            top = r[1]
            bottom = r[2]
        elif row == 2:
            top = r[2]
            bottom = r[3] - 20 * self.unit  # The strikes' numbers.
        elif row == 3:
            top = r[3]
            bottom = r[4]
        return Box(self.left() + self.across() * Float64(column), top + 6 * self.unit, self.across(), bottom - top - 12 * self.unit)

    def strike_x(self, column: Int, strike: Float64) -> Float64:
        var ends = self.chain.strikes(self.expiries[column])
        var box = self.panel(column, 1)
        return box.x + 8 * self.unit + (box.width - 16 * self.unit) * (strike - Float64(ends[0])) / Float64(ends[1] - ends[0])

    def column_of(self, expiry: Int) -> Int:
        for column in range(len(self.expiries)):
            if self.expiries[column] == expiry:
                return column
        return 0

    def volatility_y(self, box: Box, v: Float64) -> Float64:
        return box.y + box.height * (self.high - v) / (self.high - self.low)

    def off_scale(self, v: Float64) -> Int:
        """-1 below the rows' scale or where no swing gives the price, 1 above it, else 0."""
        return -1 if v < self.low else Int(v > self.high)

    def arrow(self, mut list: DrawList, box: Box, middle: Float64, off: Int, further: Float64, c: UInt32):
        """At a row's edge: a price beyond it."""
        var u = max(self.unit, 0.6)
        for i in range(5):
            var from_edge = (further + Float64(i) * 1.5) * u
            var y = box.y + from_edge if off > 0 else box.y + box.height - from_edge - 1.5 * u
            var wide = (2 + 2 * Float64(i)) * u
            self.bar(list, middle - wide / 2, y, wide, 1.5 * u, c)

    def leaves(self, call: Bool) -> Bool:
        """Whether a row has a price beyond its scale."""
        for m in range(len(self.market)):
            if self.chain.contracts[m].call == call:
                for v in [self.market[m][0], self.market[m][1], self.aimed[m][0], self.aimed[m][1]]:
                    if self.off_scale(v) != 0:
                        return True
        return False

    def day_at(self, x: Float64) -> Float64:
        """The day at a pixel of the futures: a column an expiry, its days even within it."""
        var where = (x - self.left()) / self.across()
        var column = max(0, min(len(self.expiries) - 1, Int(where)))
        var from_ = Float64(self.chain.days[self.expiries[column - 1]]) if column > 0 else 0.0
        var to = Float64(self.chain.days[self.expiries[column]])
        return from_ + (to - from_) * (where - Float64(column))

    def contract_at(self, x: Float64, y: Float64) -> Int:
        for row in range(1, 3):
            for column in range(len(self.expiries)):
                if self.panel(column, row).has(x, y):
                    var best = -1
                    var least = Float64(1e9)
                    for m in range(len(self.chain.contracts)):
                        var c = self.chain.contracts[m]
                        if c.expiry == self.expiries[column] and c.call == (row == 1):
                            var off = abs(self.strike_x(column, Float64(c.strike)) - x)
                            if off < least:
                                least = off
                                best = m
                    return best
        return -1

    def pull(mut self, m: Int, by: Float64, from_: List[Tuple[Float64, Float64]]):
        """The contract's quotes, `from_` as volatilities, that much higher, and with them those beside it: a call and a put of
        one strike are one swing, and the further off a strike, the less it goes."""
        var held = self.chain.contracts[m]
        var ends = self.chain.strikes(held.expiry)
        var apart = Float64(ends[1] - ends[0]) / 4
        self.moved = True
        self.pulled = held.expiry
        for k in range(len(self.market)):
            var c = self.chain.contracts[k]
            if c.expiry != held.expiry:
                continue
            var off = Float64(c.strike - held.strike) / apart
            var add = by * exp(-0.5 * off * off)
            var days = self.chain.days[c.expiry]
            var bid = max(from_[k][0] + add, 0.0) if from_[k][0] > 0 else 0.0
            var ask = max(from_[k][1] + add, 0.02)
            self.market[k] = (bid, ask)
            self.chain.contracts[k].ask = Float32(worth_at(ask, Float64(c.strike), days, c.call))
            if bid > 0:
                self.chain.contracts[k].bid = Float32(worth_at(bid, Float64(c.strike), days, c.call))
        self.misses.clear()

    def against(self) -> Tuple[Int, Int]:
        """Two quotes no futures can meet both, the furthest apart: an earlier option bid above what a later one is asked
        for that pays at least as much whenever the earlier pays. Who holds the later one and sells the earlier keeps the
        difference: once the earlier has paid, the stock held to the later's day makes up for it, less two trades of the
        stock. (-1, -1): there are none."""
        var worst = (-1, -1)
        var most = 4 * self.chain.cost
        for m in range(len(self.chain.contracts)):
            var early = self.chain.contracts[m]
            for k in range(len(self.chain.contracts)):
                var late = self.chain.contracts[k]
                if late.expiry <= early.expiry or late.call != early.call or (late.strike > early.strike if late.call else late.strike < early.strike):
                    continue
                if early.bid - late.ask > most:
                    most = early.bid - late.ask
                    worst = (m, k)
        return worst

    def invites(self) -> Int:
        """The bar that says it can be pulled: of the last date, where the futures are widest, a put a little below today's price."""
        var e = self.expiries[len(self.expiries) - 1]
        var best = -1
        for m in range(len(self.chain.contracts)):
            var c = self.chain.contracts[m]
            if c.expiry == e and not c.call and self.off_scale(self.market[m][0]) == 0 and (best < 0 or abs(c.strike - 0.97) < abs(self.chain.contracts[best].strike - 0.97)):
                best = m
        return best

    # What came from the fit.

    def quoted_at(self, report: List[Float32]) -> Int:
        return HEAD + len(self.chain.days) * (ATOMS + 2)

    def take(mut self, report: List[Float32]):
        var spans = len(self.chain.days)
        # Every third step's futures: the picture moves on between them.
        self.stale = self.stale or self.taken % 3 == 0
        self.taken += 1
        if report[STEP] != self.counted:
            self.counted = report[STEP]
            self.misses.append(self.missed(report))
            if len(self.misses) > RECENT:
                _ = self.misses.pop(0)
        for i in range(spans * ATOMS):
            self.state[MASS + i] = report[HEAD + i]
        self.state[TAIL] = 1 - report[LEVEL]
        for i in range(spans):
            self.state[UNITS + i] = report[HEAD + spans * ATOMS + i]
        var at = self.quoted_at(report)
        for m in range(len(self.chain.contracts)):
            var c = self.chain.contracts[m]
            var days = self.chain.days[c.expiry]
            self.aimed[m] = (
                implied(Float64(report[at + m * QUOTED + 1]), Float64(c.strike), days, c.call),
                implied(Float64(report[at + m * QUOTED + 2]), Float64(c.strike), days, c.call),
            )
            if report[STEP] <= 1:
                self.model[m] = self.aimed[m]

    def glide(mut self) -> Bool:
        """The model's quotes a part of their way; whether they still move."""
        var moving = False
        for m in range(len(self.model)):
            var a = nearer(self.model[m][0], self.aimed[m][0])
            var b = nearer(self.model[m][1], self.aimed[m][1])
            moving = moving or abs(a - self.model[m][0]) + abs(b - self.model[m][1]) > 1e-5
            self.model[m] = (a, b)
        return moving

    # Drawing.

    def bar(self, mut list: DrawList, x: Float64, y: Float64, width: Float64, height: Float64, c: UInt32):
        list.rect(Rect(Int(x + 0.5), Int(y + 0.5), max(Int(width + 0.5), 1), max(Int(height + 0.5), 1)), c)

    def right_text(mut self, mut list: DrawList, mut compositor: Compositor, text: String, x: Float64, y: Float64, c: UInt32) raises:
        _ = list.text(self.text, compositor, text, Int(x - Float64(text.count_codepoints()) * self.cell), Int(y), c)

    def worst(self, report: List[Float32]) -> Tuple[Int, Float64, Float64]:
        """The expiry whose spreads the model misses most, its and the market's."""
        var out = (0, 1.0, 1.0)
        var least = 1e9
        for e in range(len(self.chain.days)):
            var s = self.spreads(report, e)
            if s[1] > 0 and s[0] / s[1] < least:
                least = s[0] / s[1]
                out = (e, s[0], s[1])
        return out

    def spreads(self, report: List[Float32], expiry: Int) -> Tuple[Float64, Float64]:
        """The middle one of the expiry's asks less bids, out of the money: the model's, the market's; dollars."""
        var at = self.quoted_at(report)
        var ours = List[Float64]()
        var theirs = List[Float64]()
        for m in range(len(self.chain.contracts)):
            var c = self.chain.contracts[m]
            if c.expiry == expiry and (c.strike > 0.99) == c.call:
                ours.append(Float64(report[at + m * QUOTED + 2] - report[at + m * QUOTED + 1]) * Float64(self.chain.spot))
                theirs.append(Float64(c.ask - c.bid) * Float64(self.chain.spot))
        if len(ours) == 0:
            return (0.0, 0.0)
        sort(ours)
        sort(theirs)
        return (ours[len(ours) // 2], theirs[len(theirs) // 2])

    def missed(self, report: List[Float32]) -> Float64:
        """How far the model's bids and asks lie outside the market's, on average; dollars."""
        var at = self.quoted_at(report)
        var sum = 0.0
        for m in range(len(self.chain.contracts)):
            var c = self.chain.contracts[m]
            for side in range(1, 3):
                var v = report[at + m * QUOTED + side]
                sum += Float64(max(c.bid - v, max(v - c.ask, 0)))
        return sum * Float64(self.chain.spot) / Float64(2 * len(self.chain.contracts))

    def recently(self) -> Float64:
        """The mean miss of the last steps, in dollars."""
        var sum = 0.0
        for miss in self.misses:
            sum += miss
        return sum / Float64(max(len(self.misses), 1))

    def inside(self, report: List[Float32], m: Int, side: Int) -> Bool:
        """Whether the model's bid (1) or ask (2) lies between the market's."""
        var c = self.chain.contracts[m]
        var v = report[self.quoted_at(report) + m * QUOTED + side]
        return v >= c.bid - 0.05 * self.chain.tick and v <= c.ask + 0.05 * self.chain.tick

    def draw(mut self, mut compositor: Compositor, report: List[Float32], names: List[String], name: String) raises:
        var u = self.unit
        var list = DrawList()
        list.rect(Rect(0, 0, self.width, self.height), GROUND)
        var rows = self.rows()
        var ready = len(report) > HEAD
        var portrait = self.width < self.height
        # The names, and what this is.
        var x = 24 * u
        for other in names:
            x = Float64(list.text(self.large, compositor, other, Int(x), Int(38 * u), YELLOW if other == name else DIM)) + 22 * u
        if self.moved:
            _ = list.text(self.text, compositor, "put the quotes back" if portrait else "you moved these quotes: press here to put them back", Int(x + (0.0 if portrait else 10 * u)), Int(36 * u), YELLOW)
        elif not portrait:
            _ = list.text(self.text, compositor, "one day's option quotes, made up from futures we know, to check what it finds" if self.made_up() else String("quotes of ", self.chain.day), Int(x + 10 * u), Int(36 * u), DIM)
        elif x + Float64(ASKED_SHORT.byte_length()) * self.cell < Float64(self.width) - 8 * u:
            _ = list.text(self.text, compositor, ASKED_SHORT, Int(x), Int(36 * u), PLAIN)
        if not portrait:
            _ = list.text(self.text, compositor, QUESTION, Int(24 * u), Int(70 * u), PLAIN)
        _ = list.text(self.text, compositor, "What is this?", Int(24 * u) + (0 if portrait else Int(Float64(QUESTION.byte_length() + 3) * self.cell)), Int(70 * u), YELLOW)
        if ready:
            var right = Float64(self.width) - 24 * u
            var step = Int(report[STEP])
            var how = String("done" if step >= Int(report[PLANNED]) else "learning", ": missed by " if portrait else ": quotes missed by ", fixed(self.recently() * 100, 1), "c, last " if portrait else "c on average, last ", String(len(self.misses), " steps") if len(self.misses) > 1 else String("step"))
            if len(self.misses) == 0:
                how = "learning"
            if self.stopped:
                how = "stopped: press here to go on"
            self.status = right - Float64(how.byte_length()) * self.cell
            self.right_text(list, compositor, how, right, 70 * u if portrait else 36 * u, YELLOW)
            if not portrait:
                var level = String(LOOKING)
                if self.made_up():
                    level = self.found(report)
                elif self.judged(report):
                    level = self.finding(report, right > 1500 * u)
                self.right_text(list, compositor, level, right, 70 * u, PLAIN)
        else:
            self.right_text(list, compositor, "getting ready to learn", Float64(self.width) - 24 * u, 70 * u if portrait else 36 * u, YELLOW)
        if self.explaining:
            self.explain(list, compositor, report)
            compositor.draw(list.draws, [Rect(0, 0, self.width, self.height)], list.triangles)
            return
        # Columns.
        var top = rows[0]
        for column in range(len(self.expiries)):
            var e = self.expiries[column]
            var box = self.panel(column, 0)
            self.bar(list, box.x + box.width - 1, top - 40 * u, 1, rows[4] - top + 40 * u, RULE)
            self.right_text(list, compositor, String("monthly, " if e in self.chain.monthly and not portrait and self.width > Int(1200 * u) else "", self.chain.days[e], " days"), box.x + box.width - 8 * u, top - 22 * u, YELLOW)
            if ready:
                var s = self.spreads(report, e)
                _ = list.text(self.small, compositor, String("spread ", dollars(s[0]), "" if portrait else ", market ", "" if portrait else dollars(s[1])), Int(box.x + 6 * u), Int(top - 2 * u), DIM)
        # The futures' levels.
        var reach = self.reach()
        for percent in [-20, -10, 0, 10, 20]:
            var v = log(1 + Float64(percent) / 100)
            var box = self.panel(0, 0)
            if v > reach[0] and v < reach[1] and (abs(percent) != 10 or box.height > 130 * u):
                var y = box.y + box.height * (reach[1] - v) / (reach[1] - reach[0])
                self.bar(list, self.left(), y, Float64(self.width) - self.left() - 20 * u, 1, RULE)
                self.right_text(list, compositor, String(100 + percent, "%"), self.left() - 8 * u, y + 7 * u, DIM)
        # A step of the futures is a day: a mark each.
        var steps = self.panel(0, 0)
        for column in range(len(self.expiries)):
            var from_ = self.chain.days[self.expiries[column - 1]] if column > 0 else 0
            var days = self.chain.days[self.expiries[column]] - from_
            for d in range(1, days):
                self.bar(list, steps.x + steps.width * (Float64(column) + Float64(d) / Float64(days)), steps.y, 1, steps.height, shade(RULE, 0.55))
        # Each expiry's own level, a step each, and the chain's through them all.
        var risk = self.panel(0, LEVELS_ROW)
        self.bar(list, 0, risk.y - 6 * u, Float64(self.width), 1, RULE)
        _ = list.text(self.text, compositor, "risk", Int(12 * u), Int(risk.y + 16 * u), YELLOW)
        if ready:
            var y = self.level_y(risk, report[LEVEL])
            if self.judged(report) and self.fits(report):
                self.bar(list, self.left(), y, self.across() * Float64(len(self.expiries)), max(u, 1), DIM)
                self.right_text(list, compositor, percents(report[LEVEL]).replace("under ", "<"), self.left() - 8 * u, min(max(y + 7 * u, risk.y + 38 * u), risk.y + risk.height), DIM)
            for column in range(len(self.expiries)):
                var level = self.own_level(report, self.expiries[column])
                if level <= 0:
                    continue
                var box = self.panel(column, LEVELS_ROW)
                y = self.level_y(box, level)
                self.bar(list, box.x, y - 1.5 * u, box.width, 3 * u, YELLOW)
                _ = list.text(self.text, compositor, percents(level), Int(box.x + 6 * u), Int(y + (20 * u if y < box.y + 20 * u else -7 * u)), YELLOW)
            if self.words_room(risk) > 0:
                var high = self.high_dates(report)
                _ = list.text(self.small, compositor, high if high else String("How many of the luckiest outcomes a price leaves out, for spreads as wide as quoted: one number should do for all dates"), Int(self.left() + 6 * u), Int(risk.y + risk.height - 5 * u), DIM)
        # Volatilities: the market's quotes as bars from bid to ask, the model's as marks on them.
        for row in range(1, 3):
            var side = self.panel(0, row)
            self.bar(list, 0, side.y - 6 * u, Float64(self.width), 1, RULE)
            _ = list.text(self.text, compositor, "calls" if row == 1 else "puts", Int(12 * u), Int(side.y + 20 * u), YELLOW)
            var free = 34 * u
            if side.height > 125 * u and self.leaves(row == 1):
                _ = list.text(self.small, compositor, "arrow:", Int(12 * u), Int(side.y + 42 * u), DIM)
                _ = list.text(self.small, compositor, "off scale", Int(12 * u), Int(side.y + 60 * u), DIM)
                free = 76 * u
            var step = 0.1 if self.high - self.low < 0.7 else 0.2
            var v = Float64(Int(self.low / step) + 1) * step
            while v < self.high:
                var y = self.volatility_y(side, v)
                if y > side.y + free:
                    self.right_text(list, compositor, String(Int(v * 100 + 0.5), "%"), self.left() - 8 * u, y + 7 * u, DIM)
                self.bar(list, self.left(), y, Float64(self.width) - self.left() - 20 * u, 1, shade(RULE, 0.55))
                v += step
        for column in range(len(self.expiries)):
            for m in range(len(self.chain.contracts)):
                var c = self.chain.contracts[m]
                if c.expiry != self.expiries[column]:
                    continue
                var box = self.panel(column, 1 if c.call else 2)
                var middle = self.strike_x(column, Float64(c.strike))
                var from_ = max(self.volatility_y(box, self.market[m][1]), box.y)
                var to = min(self.volatility_y(box, self.market[m][0]), box.y + box.height)
                var wide = max(9 * u, 4)
                # Brighter the more of it is traded, and the narrower: a wide bar says little.
                var weight = 0.5 if c.traded < 0 else 0.16 + 0.42 * min(log(1 + Float64(c.traded)) / log(20000.0), 1.0)
                if to - from_ > box.height * 0.3:
                    weight *= 0.5
                var chosen = m == self.chosen or m == self.pointed
                if to >= box.y and from_ <= box.y + box.height:
                    self.bar(list, middle - wide / 2, from_, wide, max(to - from_, 3), shade(YELLOW if chosen else PLAIN, 0.8 if chosen else weight))
                # Its two ends stay seen under the lines.
                comptime for k in range(2):
                    var c = shade(BID if k == 0 else ASK, 0.55)
                    var off = self.off_scale(self.market[m][k])
                    if off == 0:
                        self.bar(list, middle - wide / 2 - 3 * u, (to if k == 0 else from_) - 1, wide + 6 * u, max(2 * u, 1), c)
                    else:
                        self.arrow(list, box, middle, off, 0, c)
                if ready:
                    # A quote outside the market's: how far, from the bar's end to it.
                    comptime for k in range(2):
                        if not self.inside(report, m, k + 1):
                            var y = max(box.y, min(box.y + box.height, self.volatility_y(box, self.model[m][k])))
                            var end = from_ if y < from_ else to
                            if y < from_ or y > to:
                                self.bar(list, middle - wide / 2, min(y, end), wide, max(abs(y - end), 2), MISS)
                    comptime for k in range(2):
                        var off = self.off_scale(self.aimed[m][k])
                        if off != 0:
                            self.arrow(list, box, middle, off, 10, BID if k == 0 else ASK)
        # The strikes: a column's lowest and highest, and between them the stock's price.
        var letter = Float64(self.small.glyph(compositor, ord("0")).advance) / 64
        for column in range(len(self.expiries)):
            var box = self.panel(column, 2)
            var ends = self.chain.quoted_strikes(self.expiries[column])
            var y = Int(box.y + box.height + 17 * u)
            var free = box.x + 6 * u
            for k in range(3):
                var strike = Float64(ends[0]) if k == 0 else (Float64(ends[1]) if k == 1 else 1.0)
                var said = self.priced(strike)
                var wide = Float64(said.byte_length()) * letter
                var from_ = max(box.x + 6 * u, min(box.x + box.width - 6 * u - wide, self.strike_x(column, strike) - wide / 2))
                if k == 1:
                    free = from_ - 8 * u
                elif k == 2 and (from_ < box.x + 6 * u + Float64(self.priced(Float64(ends[0])).byte_length()) * letter + 8 * u or from_ + wide > free):
                    continue
                _ = list.text(self.small, compositor, said, Int(from_), y, PLAIN if k == 2 else DIM)
        # What the pictures are, where nothing else is.
        for row in range(3):
            var box = self.panel(0, row)
            if box.height > 110 * u:
                var says: String
                if row == 0:
                    says = String("blue, dashed: before you moved one" if self.moved else "solid: usual move found; dashed: the true one") if portrait else String("What the stock may do", " now that you moved a quote. Blue: what it might have done before. White: how far it usually gets, dashed before" if self.moved else ", as found so far. White: how far it usually gets, solid as found, dashed as the quotes were made")
                    if not self.made_up():
                        says = String("What the stock may do, as found so far")
                elif row == 1:
                    says = String("bars: quoted; lines: cost of hedging") if portrait else String("Each bar is an option, from its bid to its ask, in volatility. Lines: what hedging it costs, bought (blue) and sold (orange). Red: how far they miss")
                else:
                    says = String("drag a bar: the futures bend; tap: its hedge" if portrait else "Drag a bar up or down: the futures bend until hedging costs what you quote. Click it: its hedge, day by day")
                _ = list.text(self.small, compositor, says, Int(self.left() + 8 * u), Int(box.y + (box.height - 6 * u if row == 0 else 12 * u)), YELLOW if row == 2 and not self.moved else shade(PLAIN, 0.78))
        # Two of the moved quotes that no futures can meet both.
        var against = self.against() if self.moved else (-1, -1)
        if against[0] >= 0:
            var early = self.chain.contracts[against[0]]
            var late = self.chain.contracts[against[1]]
            var kind = " call" if early.call else " put"
            var first = String(self.chain.days[early.expiry], "-day ", fixed(Float64(early.strike * self.chain.spot), 0 if self.chain.spot > 50 else 1), kind)
            var second = String(self.chain.days[late.expiry], "-day ", fixed(Float64(late.strike * self.chain.spot), 0 if self.chain.spot > 50 else 1), kind if not portrait else String())
            var says = String("No futures fit: ", first, " above ", second) if portrait else String("No futures can meet both: the ", first, " costs more than the ", second)
            var box = self.panel(0, 0)
            _ = list.text(self.text, compositor, says, Int(self.left() + 8 * u), Int(box.y + box.height - 30 * u), YELLOW)
            for m in [against[0], against[1]]:
                var c = self.chain.contracts[m]
                if self.expiries[self.column_of(c.expiry)] != c.expiry:
                    continue  # A narrow screen leaves some expiries out.
                var row = self.panel(self.column_of(c.expiry), 1 if c.call else 2)
                var middle = self.strike_x(self.column_of(c.expiry), Float64(c.strike))
                var head = max(self.volatility_y(row, self.market[m][1]), row.y)
                var foot = min(self.volatility_y(row, self.market[m][0]), row.y + row.height)
                var wide = max(9 * u, 4) + 8 * u
                var thick = max(2 * u, 1)
                self.bar(list, middle - wide / 2, head - 4 * u, wide, thick, YELLOW)
                self.bar(list, middle - wide / 2, foot + 4 * u - thick, wide, thick, YELLOW)
                self.bar(list, middle - wide / 2, head - 4 * u, thick, foot - head + 8 * u, YELLOW)
                self.bar(list, middle + wide / 2 - thick, head - 4 * u, thick, foot - head + 8 * u, YELLOW)
        # Until one is moved, a bar shows that it can be.
        var invited = self.invites() if not self.moved and self.chosen < 0 else -1
        if invited >= 0:
            var c = self.chain.contracts[invited]
            var box = self.panel(self.column_of(c.expiry), 2)
            var middle = self.strike_x(self.column_of(c.expiry), Float64(c.strike))
            var top_ = self.volatility_y(box, self.market[invited][1])
            var foot_ = self.volatility_y(box, self.market[invited][0])
            var thick = max(u, 0.6)
            for i in range(7):
                var wide = (2 + 2 * Float64(i)) * thick
                self.bar(list, middle - wide / 2, top_ - (22 - Float64(i) * 1.5) * thick, wide, 1.5 * thick, YELLOW)
                self.bar(list, middle - wide / 2, foot_ + (22 - Float64(i) * 1.5) * thick, wide, 1.5 * thick, YELLOW)
        # The last row's words.
        var last = self.panel(0, 3)
        self.bar(list, 0, last.y - 6 * u, Float64(self.width), 1, RULE)
        # On a low screen only what the colours are.
        var first = 64 * u if last.height > 125 * u else 20 * u
        if self.chosen < 0:
            if last.height > 125 * u:
                self.words(list, compositor, ["price", "by stock:"], last, YELLOW)
            _ = list.text(self.small, compositor, "last day", Int(12 * u), Int(last.y + first), YELLOW)
            _ = list.text(self.small, compositor, "back to", Int(12 * u), Int(last.y + first + 22 * u), DIM)
            _ = list.text(self.small, compositor, "today", Int(12 * u), Int(last.y + first + 44 * u), ASK)
            if ready and last.height > 60 * u:
                for column in range(len(self.expiries)):
                    var dearest = self.dearest(report, self.expiries[column])
                    _ = list.text(self.small, compositor, dollars(dearest * Float64(self.chain.spot)), Int(self.panel(column, 3).x + 8 * u), Int(last.y + 14 * u), DIM)
        else:
            var c = self.chain.contracts[self.chosen]
            for k in range(3):
                var y = last.y + 18 * u + (last.height - 18 * u) * (1.15 - Float64(1 - k)) / 2.3
                self.bar(list, self.left(), y, self.across() * Float64(len(self.expiries)), 1, RULE)
                self.right_text(list, compositor, String(1 - k), Float64(self.width) - 24 * u, y - 4 * u, DIM)
            if last.height > 125 * u:
                self.words(list, compositor, ["hedge of", "one sold"], last, YELLOW)
            _ = list.text(self.small, compositor, "stock", Int(12 * u), Int(last.y + first), PLAIN)
            _ = list.text(self.small, compositor, "itself", Int(12 * u), Int(last.y + first + 22 * u), ASK)
            _ = list.text(self.small, compositor, "7 others", Int(12 * u), Int(last.y + first + 44 * u), BID)
            if ready and Int(report[SHOWN_CONTRACT]) == self.chosen:
                var at = self.followed_at(report)
                var end = self.chain.days[c.expiry]
                var line = String(self.named(self.chosen), ": along the red future its hedge pays ", dollars(Float64(report[at + end * FOLLOWED + 3 + NEAR]) * Float64(self.chain.spot)), ". Held for one sold: 1 is one contract, or one share for each share it is on.")
                if portrait:
                    line = String(self.named(self.chosen), ": its hedge pays ", dollars(Float64(report[at + end * FOLLOWED + 3 + NEAR]) * Float64(self.chain.spot)))
                _ = list.text(self.small, compositor, line, Int(self.left() + 8 * u), Int(last.y + 12 * u), PLAIN)
        # The foot: what is pointed at, else what is found and what is wrong.
        var foot = Float64(self.height) - 13 * u
        if ready:
            var line = String()
            var at = self.quoted_at(report)
            if self.pointed >= 0:
                var c = self.chain.contracts[self.pointed]
                var spot = Float64(self.chain.spot)
                line = String(self.named(self.pointed), "   market ", fixed(Float64(c.bid) * spot, 2), " to ", fixed(Float64(c.ask) * spot, 2), "   model ", fixed(Float64(report[at + self.pointed * QUOTED + 1]) * spot, 2), " to ", fixed(Float64(report[at + self.pointed * QUOTED + 2]) * spot, 2), "   click: its hedge")
                if portrait:
                    line = String(self.named(self.pointed), ": ", fixed(Float64(c.bid) * spot, 2), " to ", fixed(Float64(c.ask) * spot, 2), "; model ", fixed(Float64(report[at + self.pointed * QUOTED + 1]) * spot, 2), " to ", fixed(Float64(report[at + self.pointed * QUOTED + 2]) * spot, 2))
                _ = list.text(self.text, compositor, line, Int(24 * u), Int(foot), YELLOW)
            else:
                var worst = self.worst(report)
                line = String(
                    self.chain.past_days, "-day moves: futures ", fixed(Float64(report[USUAL]) * 100, 1), "%, lean ", fixed(Float64(report[LEAN_]), 1),
                    "; past 15 years ", fixed(Float64(self.chain.past_usual) * 100, 1), "%, lean ", fixed(Float64(self.chain.past_lean), 1),
                )
                if self.made_up():
                    line = self.found(report)
                elif portrait:
                    line = String(
                        self.chain.past_days, " days: ", fixed(Float64(report[USUAL]) * 100, 1), "%, lean ", fixed(Float64(report[LEAN_]), 1), "; past ",
                        fixed(Float64(self.chain.past_usual) * 100, 1), "%, ", fixed(Float64(self.chain.past_lean), 1),
                    )
                if portrait or not self.made_up():
                    _ = list.text(self.text, compositor, line, Int(24 * u), Int(foot), PLAIN)
                if not portrait:
                    var apart = String("At ", self.chain.days[worst[0]], " days hedging comes to ", dollars(worst[1]), "; bid and ask are ", dollars(worst[2]), " apart")
                    self.right_text(list, compositor, apart, Float64(self.width) - 24 * u, foot, DIM)
        else:
            _ = list.text(self.text, compositor, "The card is getting ready.", Int(24 * u), Int(foot), DIM)
        compositor.draw(list.draws, [Rect(0, 0, self.width, self.height)], list.triangles)
        if ready:
            self.light(compositor, report)
            self.read_off(compositor, report)

    def priced(self, v: Float64) -> String:
        """The stock's price or a strike, of today's price."""
        return "$" + fixed(v * Float64(self.chain.spot), 0 if self.chain.spot > 50 else 1)

    def dearest(self, report: List[Float32], expiry: Int) -> Float64:
        """The top of an expiry's prices in the last row, of the stock's price today."""
        var at = self.curves_at(report) + expiry * 2 * CURVE_DAYS * CURVE_POINTS * 2
        var highest = 1e-6
        for i in range(CURVE_POINTS * CURVE_DAYS * 4):
            highest = max(highest, Float64(report[at + i]))
        return highest

    def half(self, column: Int, k: Int) -> Box:
        """Where a column's last row has its call (0) or its put (1)."""
        var whole = self.panel(column, 3)
        return Box(whole.x + 6 * self.unit + (whole.width / 2 - 2 * self.unit) * Float64(k), whole.y, whole.width / 2 - 10 * self.unit, whole.height)

    def read_off(mut self, mut compositor: Compositor, report: List[Float32]) raises:
        """Both axes at the pointer: a thin line to each, and the number there."""
        var x = self.pointer[0]
        var y = self.pointer[1]
        var u = self.unit
        var wide = self.across() * Float64(len(self.expiries))
        if x < self.left() or x >= self.left() + wide:
            return
        var column = min(Int((x - self.left()) / self.across()), len(self.expiries) - 1)
        for row in range(4):
            var box = self.panel(column, row)
            if not box.has(x, y):
                continue
            var share = (y - box.y) / box.height  # From the top.
            var up: List[String]
            var along: String
            var from_x = self.left()  # Where the scale of `up` begins, and how far it goes.
            var far = wide
            if row == 0:
                var reach = self.reach()
                var stock = exp(reach[1] - share * (reach[1] - reach[0]))
                up = [self.priced(stock), fixed(stock * 100, 0) + "%"]
                along = "day " + fixed(self.day_at(x), 0)
            elif row < 3:
                var m = self.contract_at(x, y)
                if m < 0:
                    return
                up = [fixed((self.high - share * (self.high - self.low)) * 100, 1) + "%"]
                along = "strike " + self.priced(Float64(self.chain.contracts[m].strike))
                x = self.strike_x(column, Float64(self.chain.contracts[m].strike))
            elif self.chosen >= 0:
                var tall = box.height - 18 * u
                up = [fixed(1.15 - 2.3 * (y - box.y - 18 * u) / tall, 2)]
                along = "day " + fixed(self.day_at(x), 0)
            else:
                var half = self.half(column, 0 if x < self.half(column, 1).x else 1)
                var ends = self.chain.strikes(self.expiries[column])
                var stock = Float64(ends[0]) + Float64(ends[1] - ends[0]) * max(0.0, min(1.0, (x - half.x) / half.width))
                var worth = self.dearest(report, self.expiries[column]) * max(0.0, (box.height - 3 - (y - box.y)) / (box.height - 6))
                up = [dollars(worth * Float64(self.chain.spot))]
                from_x = box.x + (Float64(up[0].byte_length()) * self.cell + 14 * u)
                far = box.x + box.width - from_x
                along = "stock " + self.priced(stock)
            var list = DrawList()
            var thin = max(u, 1)
            self.bar(list, from_x, y, far, thin, DIM)
            self.bar(list, x, box.y, thin, box.height, DIM)
            var top = min(y - 11 * u, box.y + box.height - 24 * u * Float64(len(up)))
            for i in range(len(up)):
                var long = Float64(up[i].byte_length()) * self.cell
                self.bar(list, from_x - long - 14 * u, top + 24 * u * Float64(i), long + 12 * u, 24 * u, GROUND)
                self.right_text(list, compositor, up[i], from_x - 8 * u, top + (18 + 24 * Float64(i)) * u, YELLOW)
            var long = Float64(along.byte_length()) * self.cell + 12 * u
            var from_ = max(self.left(), min(self.left() + wide - long, x - long / 2))
            self.bar(list, from_, box.y + box.height - 4 * u, long, 24 * u, GROUND)
            _ = list.text(self.text, compositor, along, Int(from_ + 6 * u), Int(box.y + box.height + 14 * u), YELLOW)
            compositor.draw(list.draws, [Rect(0, 0, self.width, self.height)], list.triangles)
            return

    def found(self, report: List[Float32]) -> String:
        """For made-up quotes: the futures' usual move beside the one they were made from."""
        var now = fixed(Float64(report[USUAL]) * 100, 1)
        if self.moved:
            var days = self.chain.days[self.pulled]
            return String("Usual ", days, "-day move: ", fixed(self.gets(Float64(days), True) * 100, 1), "% before, now ", fixed(self.gets(Float64(days), False) * 100, 1), "%")
        return String("Usual ", self.chain.past_days, "-day move: found ", now, "%, true ", fixed(Float64(self.chain.past_usual) * 100, 1), "%")

    def judged(self, report: List[Float32]) -> Bool:
        """Whether the hedger has learnt enough for the levels to be sought: each expiry has one then."""
        return report[self.quoted_at(report) - 1] > 0

    def fits(self, report: List[Float32]) -> Bool:
        """Whether at the chain's level most spreads out of the money are narrower than the market's."""
        var at = self.quoted_at(report)
        var narrower = 0
        var all = 0
        for m in range(len(self.chain.contracts)):
            var c = self.chain.contracts[m]
            if (c.strike < 1) != c.call:
                all += 1
                narrower += 1 if report[at + m * QUOTED + 2] - report[at + m * QUOTED + 1] < c.ask - c.bid else 0
        return 2 * narrower > all

    def finding(self, report: List[Float32], long: Bool) -> String:
        """What the chain's level says, and that it hangs on the stock's assumed cost where it does."""
        var assumed = String(fixed(Float64(self.chain.cost * self.chain.spot) * 100, 1), "c")
        if not self.fits(report):
            if report[STEP] < report[PLANNED] and report[LEVEL] > 1.7 * LEAST_SURE:  # It has room to go down yet.
                return String(LOOKING)
            return String("No level fits (stock at " if report[STEP] >= report[PLANNED] else "So far no level fits (stock at ", assumed, ", assumed)")
        var level = percents(report[LEVEL])
        if report[LEVEL] < HANGS:
            return String("At ", level, ", with ", assumed, " assumed for the stock, most of its spreads are narrower than the market's") if long else String(level.replace("under", "Under"), " (stock at ", assumed, ", assumed): most spreads are narrower")
        return String("At ", level, " most of its spreads are narrower than the market's", ". To be as wide, each date needs its own level" if long and self.apart(report) else "")

    def weekly_stand_out(self, report: List[Float32]) -> Bool:
        """Whether the weekly expiries' levels are above the monthly ones' by more than runs differ."""
        var sums = [Float32(0), Float32(0)]
        var counts = [0, 0]
        for e in range(len(self.chain.days)):
            var kind = 1 if e in self.chain.monthly else 0
            sums[kind] += log(max(self.own_level(report, e), LEAST_SURE))
            counts[kind] += 1
        return counts[0] > 0 and counts[1] > 0 and sums[0] / Float32(counts[0]) - sums[1] / Float32(counts[1]) > log(Float32(1.5))

    def high_dates(self, report: List[Float32]) -> String:
        """What the row of the expiries' levels shows, where it shows anything."""
        if not self.judged(report) or not self.fits(report) or not self.apart(report):
            return ""
        return String("A high date is quoted wider than its neighbours for the same hedge risk", "; the weekly dates stand out against the monthly ones" if self.weekly_stand_out(report) else "")

    def own_level(self, report: List[Float32], expiry: Int) -> Float32:
        return report[self.quoted_at(report) - len(self.chain.days) + expiry]

    def apart(self, report: List[Float32]) -> Bool:
        """Whether the expiries' own levels differ by more than one's does from run to run: half as much again."""
        var least = MOST_SURE
        var most = LEAST_SURE
        for e in range(len(self.chain.days)):
            var level = self.own_level(report, e)
            least = min(least, level) if level > 0 else least
            most = max(most, level)
        return most > 1.5 * least

    def made_up(self) -> Bool:
        return len(self.chain.made) > 0

    def explained(mut self, open: Bool):
        """The explanation, from its first page, or the picture again."""
        self.explaining = open
        self.page = 0

    def written(mut self, mut list: DrawList, mut compositor: Compositor, text: String, left: Float64, y: Float64, c: UInt32) raises:
        """A line of the explanation, drawn if its page is the one shown."""
        self.pages = max(self.pages, self.filling + 1)
        if self.filling == self.page:
            _ = list.text(self.text, compositor, text, Int(left), Int(y), c)

    def below(mut self, y: Float64, step: Float64) -> Float64:
        """The next line's place: the next page's first where this one is full."""
        var top = 130 * self.unit
        if y + step <= top + self.room:
            return y + step
        self.filling += 1
        return top

    def prose(mut self, mut list: DrawList, mut compositor: Compositor, text: String, left: Float64, y: Float64, step: Float64, wide: Float64, c: UInt32) raises -> Float64:
        """A paragraph; where the next line would be."""
        var most = Int(wide / self.cell)
        var at = y
        var line = String()
        for word in text.split(" "):
            if line.byte_length() + 1 + word.byte_length() > most:
                self.written(list, compositor, line, left, at, c)
                at = self.below(at, step)
                line = String()
            line += String(" " if line else "", word)
        self.written(list, compositor, line, left, at, c)
        return self.below(at, step)

    def explain(mut self, mut list: DrawList, mut compositor: Compositor, report: List[Float32]) raises:
        """The page for somebody who has never seen an option."""
        var u = self.unit
        var top = 130 * u
        var beside = Float64(self.width) > 1500 * u and Float64(self.height) > 1000 * u
        var step = (30.0 if beside else 27.0) * u
        var foot = Float64(self.height) - 22 * u
        var left = 24 * u
        var wide = 1000 * u if beside else Float64(self.width) - 2 * left
        self.room = foot - 1.4 * step - top
        self.pages = 1
        self.filling = 0
        var y = top
        var judged = len(report) > HEAD and self.judged(report)
        # What a small screen has no room for beside its pictures.
        var now = String()
        if judged and self.words_room(self.panel(0, LEVELS_ROW)) == 0:
            var high = self.high_dates(report)
            now = String(self.chain.name, " now: ", self.finding(report, True), ".", String(" ", high, ".") if high else "")
        for paragraph in String(EXPLAINED, "\n", now, "\n" if now else "", LAST).split("\n"):
            y = self.prose(list, compositor, String(paragraph), left, y, step, wide, YELLOW if now and paragraph == now else PLAIN)
            if y > top:
                y += step * (0.6 if beside else 0.25)
        if self.made_up():
            if beside:
                left = 1080 * u
                wide = Float64(self.width) - left - 24 * u
                self.filling = 0
                y = top
            elif y + Float64(len(self.chain.days) + 5) * step > top + self.room:  # The table on one page.
                self.filling += 1
                y = top
            elif y > top:
                y = self.below(y, step)
            y = self.prose(list, compositor, CHECKED, left, y, step, wide, YELLOW)
            self.written(list, compositor, "days        a day's usual move, given    found so far", left, y, DIM)
            var first = 1
            for e in range(len(self.chain.days)):
                y = self.below(y, step)
                self.written(list, compositor, String(first, " to ", self.chain.days[e]), left, y, PLAIN)
                first = self.chain.days[e] + 1
                self.written(list, compositor, String(fixed(Float64(self.chain.made[e]) * 100, 2), "%"), left + 12 * self.cell, y, PLAIN)
                self.written(list, compositor, String(fixed(Float64(self.state[UNITS + e]) * 100, 2), "%"), left + 41 * self.cell, y, YELLOW)
            y = self.below(y, step)
            _ = self.prose(list, compositor, String("luckiest outcomes left out, given ", percents(self.chain.made[len(self.chain.days)]), ", found so far ", percents(1 - self.state[TAIL]) if judged else String("none yet")), left, y, step, wide, PLAIN)
        self.page = min(self.page, self.pages - 1)
        _ = list.text(self.text, compositor, String("Next page, ", self.page + 2, " of ", self.pages) if self.page + 1 < self.pages else String("Back to the picture"), Int(24 * u), Int(foot), YELLOW)

    def words(mut self, mut list: DrawList, mut compositor: Compositor, words: List[String], box: Box, c: UInt32) raises:
        for i in range(len(words)):
            _ = list.text(self.small, compositor, words[i], Int(12 * self.unit), Int(box.y + (18 + 22 * Float64(i)) * self.unit), c)

    def named(self, m: Int) -> String:
        var c = self.chain.contracts[m]
        return String(self.chain.days[c.expiry], " days, ", fixed(Float64(c.strike * self.chain.spot), 0 if self.chain.spot > 50 else 1), " call" if c.call else " put")

    def reach(self) -> Tuple[Float64, Float64]:
        """The futures' lowest and highest logarithm: the last expiry's strikes and a little more."""
        var ends = self.chain.strikes(len(self.chain.days) - 1)
        return (log(Float64(ends[0])) * 1.25, log(Float64(ends[1])) * 1.25)

    def curves_at(self, report: List[Float32]) -> Int:
        return self.quoted_at(report) + len(self.chain.contracts) * QUOTED

    def followed_at(self, report: List[Float32]) -> Int:
        return self.curves_at(report) + len(self.chain.days) * 2 * CURVE_DAYS * CURVE_POINTS * 2

    def light(mut self, mut compositor: Compositor, report: List[Float32]) raises:
        """The futures and the curves, by the card."""
        var device = compositor.device.copy()
        var u = self.unit
        var box = self.panel(0, 0)
        if self.moved and not self.ghost and self.taken > 0:
            self.ghost = True
            device.copy(self.was, 0, self.glow, 0, self.width * self.height // 2)
        var reach = self.reach()
        var wide = Int(self.across() * Float64(len(self.expiries)))
        if self.stale:
            self.stale = False
            self.fading = 20
            var data = List[Float32](length=FAN + wide + 1, fill=0)
            data[0] = Float32(self.width)
            data[1] = Float32(Int(self.left()))
            data[2] = Float32(Int(box.y))
            data[3] = Float32(box.height)
            data[4] = Float32(reach[0])
            data[5] = Float32(reach[1])
            data[6] = FUTURES
            data[7] = 0.11
            data[8] = Float32(self.chain.last())
            for x in range(wide + 1):
                data[FAN + x] = Float32(self.day_at(self.left() + Float64(x)))
            device.write(self.fan_data, 0, data.unsafe_ptr().bitcast[UInt32]().as_imm(), len(data))
            device.write(self.numbers, 0, self.state.unsafe_ptr().bitcast[UInt32]().as_imm(), len(self.state))
            device.submit[draw_paths, lanes=1](64, FUTURES // 64, floats(self.paths), floats(self.numbers))
            device.submit[logarithms, lanes=1](FUTURES, self.chain.last() + 1, floats(self.paths), floats(self.logs), Int32(FUTURES))
            device.submit[fan, lanes=1](wide, Int(box.height), floats(self.glow), floats(self.logs), floats(self.fan_data), Int32(wide))
        device.submit[lit, lanes=1](wide, Int(box.height), words_of(compositor.screen), floats(self.glow), floats(self.shown), floats(self.fan_data), Int32(wide), floats(self.was), Int32(self.ghost and self.chosen < 0))
        self.fading -= 1
        self.curved.clear()
        var panels = List[Tuple[Int, Int, Int]]()  # Where its words begin, its width and height.
        for row in range(1, 3):
            for column in range(len(self.expiries)):
                self.smile(panels, column, row)
        if self.chosen < 0:
            if self.made_up():
                self.usual(panels)
            for column in range(len(self.expiries)):
                self.prices(panels, report, column)
        elif Int(report[SHOWN_CONTRACT]) == self.chosen:
            self.hedge(panels, report)
        device.write(self.data, 0, self.curved.unsafe_ptr().bitcast[UInt32]().as_imm(), len(self.curved))
        for panel in panels:
            device.submit[lines, lanes=1](panel[1], panel[2], words_of(compositor.screen), floats(self.data), Int32(panel[0]))
        _ = u

    def begin(mut self, mut panels: List[Tuple[Int, Int, Int]], box: Box, points: Int, count: Int):
        panels.append((len(self.curved), Int(box.width), Int(box.height)))
        for v in [Float64(self.width), Float64(Int(box.x)), Float64(Int(box.y)), box.height, Float64(points), Float64(count), Float64(Int(box.width)), 0.0]:
            self.curved.append(Float32(v))

    def curve(mut self, c: UInt32, alpha: Float64, half: Float64, under: Float64):
        for v in [Float64(c & 255), Float64((c >> 8) & 255), Float64((c >> 16) & 255), alpha, half, under]:
            self.curved.append(Float32(v))

    def smile(mut self, mut panels: List[Tuple[Int, Int, Int]], column: Int, row: Int):
        """The model's bid and ask along an expiry's strikes, straight from one to the next."""
        comptime SAMPLES = 96
        var box = self.panel(column, row)
        var strikes = List[Int]()
        for m in range(len(self.chain.contracts)):
            var c = self.chain.contracts[m]
            if c.expiry == self.expiries[column] and c.call == (row == 1):
                strikes.append(m)
        self.begin(panels, box, SAMPLES, 2)
        for side in range(2):
            self.curve(BID if side == 0 else ASK, 1, 1.0 * max(self.unit, 0.7), 0)
            for i in range(SAMPLES):
                var x = box.x + Float64(i) / (SAMPLES - 1) * box.width
                var y = Float64(NOWHERE)
                for k in range(len(strikes) - 1):
                    var a = self.strike_x(column, Float64(self.chain.contracts[strikes[k]].strike))
                    var b = self.strike_x(column, Float64(self.chain.contracts[strikes[k + 1]].strike))
                    if x >= a and x <= b and one(self.aimed[strikes[k]], side) > 0 and one(self.aimed[strikes[k + 1]], side) > 0:
                        var v = one(self.model[strikes[k]], side) + (one(self.model[strikes[k + 1]], side) - one(self.model[strikes[k]], side)) * (x - a) / (b - a)
                        y = self.volatility_y(box, v) - Float64(Int(box.y))
                self.curved.append(Float32(y))

    def gets(self, day: Float64, given: Bool) -> Float64:
        """How far the stock usually is by the day from today's price: as found, or as the quotes were made."""
        var variance = 0.0
        var from_ = 0.0
        for e in range(len(self.chain.days)):
            var to = Float64(self.chain.days[e])
            var move = Float64(self.chain.made[e] if given else self.state[UNITS + e])
            variance += move * move * max(min(day, to) - from_, 0)
            from_ = to
        return sqrt(variance)

    def usual(mut self, mut panels: List[Tuple[Int, Int, Int]]):
        """How far the stock usually is from today's price, day by day: as found, and dashed as the quotes were made."""
        comptime SAMPLES = 700
        var box = self.panel(0, 0)
        var wide = self.across() * Float64(len(self.expiries))
        var reach = self.reach()
        self.begin(panels, Box(box.x, box.y, wide, box.height), SAMPLES, 4)
        for k in range(4):
            var given = k > 1
            self.curve(WHITE, 0.95 if given else 0.7, 1.0 * max(self.unit, 0.7), 0)
            for i in range(SAMPLES):
                var day = self.day_at(self.left() + wide * Float64(i) / (SAMPLES - 1) * 0.99999)
                var off = self.gets(day, given) * (1.0 if k % 2 == 0 else -1.0)
                self.curved.append(Float32(Float64(NOWHERE) if given and i % 14 > 6 else box.height * (reach[1] - off) / (reach[1] - reach[0])))

    def prices(mut self, mut panels: List[Tuple[Int, Int, Int]], report: List[Float32], column: Int):
        """A call's and a put's bid and ask by the stock, from their last day back to today."""
        var e = self.expiries[column]
        var at = self.curves_at(report)
        var highest = self.dearest(report, e)
        for k in range(2):
            var box = self.half(column, k)
            self.begin(panels, box, CURVE_POINTS, CURVE_DAYS * 2)
            for d in range(CURVE_DAYS):
                for side in range(2):
                    var first = d == 0
                    var last = d == CURVE_DAYS - 1
                    self.curve(YELLOW if first else (BID if side == 0 else ASK), 0.9 if first or last else 0.18 + 0.1 * Float64(d), 0.9 * max(self.unit, 0.7) if last else 0.5, 0)
                    for i in range(CURVE_POINTS):
                        var v = Float64(report[at + (((e * 2 + k) * CURVE_DAYS + d) * CURVE_POINTS + i) * 2 + side])
                        self.curved.append(Float32(box.height - 3 - (box.height - 6) * v / highest))

    def hedge(mut self, mut panels: List[Tuple[Int, Int, Int]], report: List[Float32]):
        """The chosen contract's future over the others, and what its hedge holds day by day."""
        comptime SAMPLES = 700
        var at = self.followed_at(report)
        var end = self.chain.days[self.chain.contracts[self.chosen].expiry]
        var top = self.panel(0, 0)
        var bottom = self.panel(0, 3)
        var wide = self.across() * Float64(len(self.expiries))
        var reach = self.reach()
        self.begin(panels, Box(top.x, top.y, wide, top.height), SAMPLES, 1)
        self.curve(MISS, 1, 1.3 * max(self.unit, 0.7), 0)
        for i in range(SAMPLES):
            var day = self.day_at(self.left() + wide * Float64(i) / (SAMPLES - 1) * 0.99999)
            var y = Float64(NOWHERE)
            if day <= Float64(end):
                var t = min(Int(day), end - 1)
                var a = log(Float64(report[at + t * FOLLOWED]))
                var b = log(Float64(report[at + (t + 1) * FOLLOWED]))
                y = top.height * (reach[1] - a - (b - a) * (day - Float64(t))) / (reach[1] - reach[0])
            self.curved.append(Float32(y))
        self.begin(panels, Box(bottom.x, bottom.y + 18 * self.unit, wide, bottom.height - 18 * self.unit), SAMPLES, 3)
        var tall = bottom.height - 18 * self.unit
        for k in range(3):
            self.curve(BID if k == 0 else (ASK if k == 1 else PLAIN), 1, 1.0 * max(self.unit, 0.7), 0.0)
            for i in range(SAMPLES):
                var day = self.day_at(self.left() + wide * Float64(i) / (SAMPLES - 1) * 0.99999)
                var y = Float64(NOWHERE)
                if day < Float64(end):
                    var row = at + Int(day) * FOLLOWED
                    var v = 0.0
                    if k == 0:
                        for j in range(1, NEAR):
                            v += abs(Float64(report[row + 2 + j]))
                    elif k == 1:
                        v = Float64(report[row + 2])
                    else:
                        v = Float64(report[row + 2 + NEAR])
                    y = tall * (1.15 - v) / 2.3
                self.curved.append(Float32(y))


from tina.device import Words, words as words_of


def write_picture(compositor: Compositor, path: String, width: Int, height: Int) raises:
    var pixels = List[UInt32](length=width * height, fill=0)
    compositor.device.read(compositor.screen, 0, pixels.unsafe_ptr(), width * height)
    var bytes = List[UInt8](capacity=width * height * 3)
    for pixel in pixels:
        bytes.append(UInt8(pixel & 255))
        bytes.append(UInt8((pixel >> 8) & 255))
        bytes.append(UInt8((pixel >> 16) & 255))
    with open(path, "w") as file:
        file.write(String("P6 ", width, " ", height, " 255\n"))
        file.write_bytes(Span(bytes))


def shot(arguments: List[String]) raises:
    var width = atol(arguments[2])
    var height = atol(arguments[3])
    var steps = atol(arguments[4])
    var compositor = Compositor(width, height, Device())
    var picture = Picture(Chain(arguments[5]), compositor, width, height, 1)
    var fitting = Fitting(arguments[5], False)
    if len(arguments) > 6 and arguments[6].startswith("?"):  # One more ? is one page on.
        picture.page = arguments[6].byte_length() - 1
        picture.explaining = True
    elif len(arguments) > 7:  # A quote pulled by so much volatility at that step, and as many steps as the last word says after it.
        while fitting.file != 0 and (len(fitting.report) == 0 or Int(fitting.report[STEP]) < steps):
            if fitting.read():
                picture.take(fitting.report)
        picture.draw(compositor, fitting.report, [picture.chain.name.copy()], picture.chain.name.copy())
        var from_ = picture.market.copy()
        picture.pull(picture.invites(), atof(arguments[6]), from_)
        Fitting.requote(picture.chain.contracts, 1)
        var began = steps
        steps += atol(arguments[7])
        while fitting.file != 0 and Int(fitting.report[STEP]) < steps - 1:
            if fitting.read():
                picture.take(fitting.report)
                if (Int(fitting.report[STEP]) - began) % 10 == 0:
                    print("after", Int(fitting.report[STEP]) - began, "missed", picture.missed(fitting.report) * 100, "usual", fitting.report[USUAL])
    elif len(arguments) > 6 and arguments[6].startswith("@"):  # The pointer at X,Y.
        var at = arguments[6].removeprefix("@").split(",")
        picture.pointer = (atof(at[0]), atof(at[1]))
        picture.pointed = picture.contract_at(picture.pointer[0], picture.pointer[1])
    elif len(arguments) > 6:
        picture.chosen = atol(arguments[6])
        fitting.ask(String("show ", picture.chosen, " 3"))
    while fitting.file != 0:
        if fitting.read():
            picture.take(fitting.report)
            if Int(fitting.report[STEP]) >= steps:
                break
    picture.model = picture.aimed.copy()
    fitting.end()
    var names: List[String] = [picture.chain.name.copy()]
    var began = perf_counter_ns()
    for _ in range(20):
        picture.draw(compositor, fitting.report, names, picture.chain.name.copy())
    compositor.device.synchronize()
    print("a picture", Float64(perf_counter_ns() - began) / 2e7, "ms; step", fitting.report[STEP], fitting.report[TOOK], "ms")
    write_picture(compositor, arguments[1], width, height)


def chains() raises -> List[String]:
    var names = List[String]()
    for file in listdir(CHAINS):
        if file.endswith(".chain"):
            names.append(String(file.removesuffix(".chain")))
    sort(names)
    return names^


def lost() -> Bool:
    """Whether the page's start script begins again after a lost graphics card."""
    return getenv("HEDGER_HALF") != ""


struct App(Movable):
    var window: Window
    var names: List[String]
    var name: String
    var picture: Picture
    var scale: Float64  # The screen's points to a CSS pixel.
    var fitting: Fitting
    var held: Int  # The contract under a pressed button or finger, or -1;
    var held_at: Float64  # where that went down,
    var pulled: Bool  # and whether it has moved the quotes since.
    var before: List[Tuple[Float64, Float64]]  # The quotes when it went down.
    var version: Int  # Of the quotes as moved,
    var sent: Int  # the last one the fit was given, and when.
    var sent_at: Int
    var future: Int
    var dirty: Bool
    var frames: Int
    var second: Int
    var rate: Int
    var pictures: Int  # Of the name before learning begins.
    var since: Int  # The first of them, in nanoseconds.
    var begun: Bool  # Learning: only once the quotes are seen, since its kernels hold the card for seconds.

    def __init__(out self, name: String) raises:
        self.names = chains()
        self.name = name if name else self.names[0]
        if lost() and not name and exists(STATE):
            with open(STATE, "r") as file:
                var was = String(file.read().split("\n")[0].removeprefix("name "))
                if was in self.names:
                    self.name = was
        self.window = Window("Hedger", 1280, 800)
        self.picture = Picture(Chain(Self.path(self.name)), self.window.compositor, 1280, 800, 1)
        self.scale = 1
        self.fitting = Fitting()
        self.held = -1
        self.held_at = 0
        self.pulled = False
        self.before = List[Tuple[Float64, Float64]]()
        self.version = 0
        self.sent = 0
        self.sent_at = 0
        self.future = 3
        self.dirty = True
        self.frames = 0
        self.second = 0
        self.rate = 0
        self.begun = False
        self.pictures = 0
        self.since = 0

    def begin(mut self) raises:
        if self.begun or self.pictures == 0:
            return
        # A frame's answer says that the manager took it, not that the card has shown it.
        if self.pictures < 4:
            self.dirty = True
        elif Int(perf_counter_ns()) - self.since > 1_000_000_000:
            self.begun = True
            var kept = String("/tmp/hedger/", self.name, ".kept")
            if not lost() and exists(kept):
                remove(kept)
            self.fitting = Fitting(Self.path(self.name), lost() or Float64(min(self.window.width(), self.window.height())) < 700 * self.scale, kept)
            self.sent = 0  # What was moved while it was not there yet.
            if self.picture.chosen >= 0 or self.picture.stopped:
                self.ask()

    @staticmethod
    def path(name: String) -> String:
        return String(CHAINS, "/", name, ".chain")

    def fresh(mut self) raises:
        """The picture anew: another size."""
        var chosen = self.picture.chosen
        var stopped = self.picture.stopped
        var explaining = self.picture.explaining
        var misses = self.picture.misses.copy()
        var counted = self.picture.counted
        var moved = self.picture.moved
        var pulled = self.picture.pulled
        var chain = Chain(Self.path(self.name))
        if moved:
            chain.contracts = self.picture.chain.contracts.copy()
        self.held = -1
        self.picture = Picture(chain^, self.window.compositor, self.window.width(), self.window.height(), self.scale)
        self.picture.chosen = chosen
        self.picture.stopped = stopped
        self.picture.explaining = explaining
        self.picture.misses = misses^
        self.picture.counted = counted
        self.picture.moved = moved
        self.picture.pulled = pulled
        if len(self.fitting.report) > 0:
            self.picture.take(self.fitting.report)
            self.picture.model = self.picture.aimed.copy()
        self.dirty = True

    def load(mut self, name: String) raises:
        self.fitting.end()
        self.name = name
        self.picture.chosen = -1
        self.picture.moved = False
        self.version = 0
        self.picture.stopped = False
        self.picture.misses.clear()
        self.picture.counted = 0
        self.picture.explained(False)
        self.fitting = Fitting()
        self.begun = False
        self.pictures = 0
        self.since = 0
        self.fresh()

    def ask(mut self) raises:
        var line = String("show ", self.picture.chosen, " ", self.future) if self.picture.chosen >= 0 else String("stop" if self.picture.stopped else "go")
        if self.picture.chosen >= 0 and self.picture.stopped:
            line += " stop"
        self.fitting.ask(line)
        self.dirty = True

    def press(mut self, x: Float64, y: Float64) raises:
        var u = self.picture.unit
        var portrait = self.window.width() < self.window.height()
        if x > self.picture.status - 8 * u and y >= (50.0 if portrait else 0.0) * u and y < (90.0 if portrait else 50.0) * u:
            self.stop()
            return
        if y < 50 * u:
            var at = 24 * u
            for name in self.names.copy():
                var wide = Float64(name.byte_length()) * 15.5 * u + 22 * u
                if x >= at - 8 * u and x < at + wide - 8 * u and name != self.name:
                    self.load(name)
                    return
                at += wide
            if self.picture.moved:
                self.put_back()
            return
        if self.picture.explaining or (y < 122 * u and x < 900 * u):
            if self.picture.explaining and self.picture.page + 1 < self.picture.pages:
                self.picture.page += 1
            else:
                self.picture.explained(not self.picture.explaining)
            self.dirty = True
            return
        var m = self.picture.contract_at(x, y)
        if m >= 0:  # What it is comes with the next moves: a pull, or a press.
            self.held = m
            self.held_at = y
            self.pulled = False
            self.before = self.picture.market.copy()
            return
        self.choose(m, y)

    def drag(mut self, y: Float64):
        """The bar held goes with the pointer."""
        if not self.pulled and abs(y - self.held_at) < 6 * max(self.picture.unit, self.scale):
            return
        self.pulled = True
        self.picture.pointed = self.held
        var box = self.picture.panel(0, 1 if self.picture.chain.contracts[self.held].call else 2)
        var by = (self.held_at - y) / box.height * (self.picture.high - self.picture.low)
        # As far as the row goes.
        var quote = self.before[self.held]
        by = max(self.picture.low + 0.01 - quote[1], min(self.picture.high - quote[1], by))
        self.picture.pull(self.held, by, self.before)
        self.version += 1
        self.dirty = True

    def drop(mut self, y: Float64) raises:
        if self.held >= 0 and not self.pulled:
            self.choose(self.held, y)
        self.held = -1
        self.picture.pointed = -1
        self.dirty = True

    def tell_quotes(mut self) raises:
        """The fit given the quotes as they are, ten times a second at most."""
        var now = Int(perf_counter_ns())
        if self.fitting.file != 0 and self.version != self.sent and now - self.sent_at > 100_000_000:
            Fitting.requote(self.picture.chain.contracts, self.version)
            self.sent = self.version
            self.sent_at = now

    def put_back(mut self) raises:
        """The chain's own quotes again; the futures go on from where those left them."""
        self.picture.chain = Chain(Self.path(self.name))
        self.picture.moved = False
        self.picture.ghost = False
        self.picture.misses.clear()
        for m in range(len(self.picture.market)):
            var c = self.picture.chain.contracts[m]
            var days = self.picture.chain.days[c.expiry]
            self.picture.market[m] = (implied(Float64(c.bid), Float64(c.strike), days, c.call), implied(Float64(c.ask), Float64(c.strike), days, c.call))
        self.version += 1
        self.dirty = True

    def choose(mut self, m: Int, y: Float64) raises:
        if m >= 0 and m != self.picture.chosen:
            self.picture.chosen = m
        elif self.picture.chosen >= 0 and m < 0 and y < self.picture.rows()[5]:
            self.future += 1
        else:
            self.picture.chosen = -1
        self.ask()

    def stop(mut self) raises:
        if len(self.fitting.report) > 0 and self.fitting.report[STEP] >= self.fitting.report[PLANNED]:
            return
        self.picture.stopped = not self.picture.stopped
        self.ask()

    def key(mut self, key: String) raises -> Bool:
        if key == "q":
            return False
        if key == " ":
            self.stop()
        elif key == "?" or (self.picture.explaining and key == "Escape"):
            self.picture.explained(not self.picture.explaining)
            self.dirty = True
        elif key == "Escape" or key == "Backspace":
            self.picture.chosen = -1
            self.ask()
        elif key == "r" and self.picture.moved:
            self.put_back()
        elif key == "n" and self.picture.chosen >= 0:
            self.future += 1
            self.ask()
        elif key == "Tab" or key == "ArrowRight" or key == "ArrowLeft":
            var step = 1 if key != "ArrowLeft" else len(self.names) - 1
            for i in range(len(self.names)):
                if self.names[i] == self.name:
                    var next = self.names[(i + step) % len(self.names)].copy()
                    self.load(next)
                    break
        return True

    def step(mut self) raises -> Bool:
        """A frame, where something moved."""
        self.tell_quotes()
        if self.fitting.file != 0:
            if self.fitting.read():
                self.picture.take(self.fitting.report)
                self.dirty = True
            if self.fitting.file == 0:
                raise Error("hedger-fit has ended")
        if len(self.fitting.report) > 0:
            self.dirty = self.picture.glide() or self.picture.fading > 0 or self.dirty
        if not self.dirty:
            return False
        self.dirty = False
        self.picture.draw(self.window.compositor, self.fitting.report, self.names, self.name)
        self.window.given.show(self.window.window, self.window.compositor.device, self.window.compositor.screen, [Rect(0, 0, self.window.width(), self.window.height())])
        self.frames += 1
        if not self.begun:
            self.window.compositor.device.synchronize()
            if self.pictures == 0:
                self.since = Int(perf_counter_ns())
            self.pictures += 1
        return True

    def tell(mut self) raises:
        """Once a second, for a test and a start after a loss: `STATE`."""
        var now = Int(perf_counter_ns()) // 1_000_000_000
        if now != self.second:
            self.second = now
            self.rate = self.frames
            self.frames = 0
            with open(STATE, "w") as file:
                file.write(String("name ", self.name, "\nframes ", self.rate, "\nstep ", self.fitting.report[STEP] if len(self.fitting.report) > 0 else Float32(0), "\ntook ", self.fitting.report[TOOK] if len(self.fitting.report) > 0 else Float32(0), "\nmissed ", self.picture.recently() * 100, "\nchosen ", self.picture.chosen, "\nmoved ", Int(self.picture.moved), "\nagainst ", self.picture.against()[0] if self.picture.moved else -1, "\nusual ", self.fitting.report[USUAL] * 100 if len(self.fitting.report) > 0 else Float32(0), "\n"))


def waited() raises:
    """Waits half a minute, or up to a key or a click on the terminal: its start script does so before it starts again.
    A finger's tap is not told to a program on the terminal; it opens the phone's keyboard."""
    var kept = List[UInt8](length=256, fill=0)  # More than a termios.
    _ = external_call["tcgetattr", Int32](Int32(0), kept.unsafe_ptr())
    var raw = kept.copy()
    external_call["cfmakeraw", NoneType](raw.unsafe_ptr())
    _ = external_call["tcsetattr", Int32](Int32(0), Int32(0), raw.unsafe_ptr())
    print("\033[?1000h\033[?1006h", end="", flush=True)
    var fds: List[PollFd] = [PollFd(0, POLL_IN, 0)]
    _ = poll(Span(fds), 30_000)
    print("\033[?1006l\033[?1000l", end="", flush=True)
    _ = external_call["tcsetattr", Int32](Int32(0), Int32(2), kept.unsafe_ptr())  # TCSAFLUSH: the rest of a tap goes.


def main() raises:
    var arguments = List[String]()
    for argument in argv()[1:]:
        arguments.append(String(argument))
    if arguments and arguments[0] == "--shot":
        shot(arguments)
        return
    if arguments and arguments[0] == "--wait":
        waited()
        return
    var ending = Ending()
    var app = App(arguments[0] if arguments else String())
    var records = List[Record]()
    var lifted = (-1.0, -1.0)
    var waiting = False
    var shown = True
    var running = True
    while running:
        var fds: List[PollFd] = [PollFd(app.window.descriptor(), POLL_IN, 0), PollFd(ending.descriptor(), POLL_IN, 0)]
        if app.fitting.fd >= 0 and not waiting:
            fds.append(PollFd(app.fitting.fd, POLL_IN, 0))
        var quiet = poll(Span(fds), 100 if waiting or not shown else (0 if app.dirty else 50)) == 0
        if quiet and not waiting and not app.dirty:
            app.begin()
        if fds[1].revents != 0:
            break
        if fds[0].revents & POLL_IN:
            records.clear()
            _ = app.window.read(records)
            for ref record in records:
                if record.type == FRAME:
                    waiting = False
                elif record.type == RESIZE:
                    app.window.resize(Int(record.x), Int(record.y))
                    if record.scale() > 0:
                        app.scale = Float64(record.scale()) / 1000
                    app.fresh()
                    app.pictures = 0
                    waiting = False
                elif record.type == POINTER:
                    # A finger comes as a mouse does: let go, it points at nothing until it is elsewhere.
                    var here = (Float64(record.x), Float64(record.y))
                    if record.action == RELEASE:
                        app.picture.pointer = (-1.0, -1.0)
                        lifted = here
                    elif record.action == PRESS or here[0] != lifted[0] or here[1] != lifted[1]:
                        app.picture.pointer = here
                    app.dirty = True
                    if record.action == PRESS:
                        app.press(Float64(record.x), Float64(record.y))
                    elif record.action == RELEASE:
                        app.drop(Float64(record.y))
                    elif app.held >= 0:
                        app.drag(Float64(record.y))
                    elif record.action != RELEASE:
                        var m = app.picture.contract_at(Float64(record.x), Float64(record.y))
                        app.picture.pointed = m
                elif record.type == KEY and record.action != RELEASE:
                    running = running and app.key(String(record.key()))
                elif record.type == SHOWN:
                    shown = record.action == 1
                elif record.type == CLOSE:
                    running = False
        if not waiting and shown:
            waiting = app.step()
        app.tell()
    app.fitting.end()
