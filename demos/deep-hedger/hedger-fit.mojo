"""hedger-fit CHAIN ASKED [STEPS [SEED [FUTURES BOOKS [NETS]]]]: the fit of a chain, a report a step
down stdout (`report`), its hedger as NETS (`Fit.keep`) left it or knowing nothing. It reads ASKED, a file, between steps: `show CONTRACT FUTURE`, `stop`, `go`, `end`; and ASKED.quotes, where there is one:
a number that is another each time, then every contract's bid and ask as they are now."""

from std.ffi import external_call
from std.math import sqrt
from std.os.path import exists
from std.sys import argv
from std.time import perf_counter_ns, sleep

from chain import Chain
from fit import Fit
from law import ATOMS, MASS, CURVE_DAYS, CURVE_POINTS, FOLLOWED
from report import *
from tina.device import Device


def asked(path: String) -> List[String]:
    var words = List[String]()
    try:
        with open(path, "r") as file:
            for word in file.read().split(" "):
                words.append(String(word.strip()))
    except:
        pass
    return words^


def send(values: List[Float32]) -> Bool:
    var bytes = values.unsafe_ptr().bitcast[UInt8]()
    var sent = 0
    while sent < len(values) * 4:
        var wrote = external_call["write", Int](Int32(1), bytes.unsafe_offset(sent), len(values) * 4 - sent)
        if wrote <= 0:
            return False
        sent += wrote
    return True


struct Shape(Movable):
    """How far the futures move and lean, kept over steps: a step has too few of them."""

    var weight: Float64
    var sums: List[Float64]

    def __init__(out self):
        self.weight = 0
        self.sums = List[Float64](length=3, fill=0)

    def add(mut self, moves: List[Float32]):
        self.weight = 0.98 * self.weight + Float64(len(moves))
        for k in range(3):
            self.sums[k] *= 0.98
        for move in moves:
            var v = Float64(move)
            self.sums[0] += v
            self.sums[1] += v * v
            self.sums[2] += v * v * v

    def told(self) -> Tuple[Float32, Float32]:
        var a = self.sums[0] / self.weight
        var b = self.sums[1] / self.weight
        var c = self.sums[2] / self.weight
        var variance = max(b - a * a, 1e-12)
        return (Float32(sqrt(variance)), Float32((c - 3 * a * b + 2 * a * a * a) / (variance * sqrt(variance))))


def main() raises:
    var arguments = argv()
    var chain = Chain(String(arguments[1]))
    var steps = atol(arguments[3]) if len(arguments) > 3 else 1200
    var seed = atol(arguments[4]) if len(arguments) > 4 else 1
    var futures = atol(arguments[5]) if len(arguments) > 5 else 192
    var books = atol(arguments[6]) if len(arguments) > 6 else 3072
    var ask = String(arguments[2])
    var spans = len(chain.days)
    var chosen = List[Float32]()
    for e in range(spans):
        for call in [True, False]:
            var range_ = chain.strikes(e)
            chosen.append(Float32(max(chain.nearest(e, call), 0)))
            chosen.append(range_[0])
            chosen.append(range_[1])
    var fit = Fit(Device(), chain^, futures, books, steps, seed)
    if len(arguments) > 7:
        fit.recall(String(arguments[7]))
    fit.draw_curves(chosen)
    var kept = String(arguments[8]) if len(arguments) > 8 else String()
    if kept and exists(kept):
        fit.go_on(kept)
    var shape = Shape()
    var shown = -1
    var future = 0
    var told = String()
    var quoted = String()
    while True:
        var began = perf_counter_ns()
        var words = asked(ask)
        var line = String(" ").join(words)
        var still = False
        if len(words) >= 3 and words[0] == "show":
            shown = atol(words[1])
            future = atol(words[2])
            still = len(words) > 3
        elif len(words) > 0:
            if words[0] == "end":
                return
            still = words[0] == "stop"
        var moved = asked(ask + ".quotes")
        if len(moved) > 2 * len(fit.quotes) and moved[0] != quoted:
            quoted = moved[0]
            var quotes = List[Float32]()
            for word in moved[1:]:
                quotes.append(Float32(atof(word)))
            fit.requote(quotes)
            if len(fit.left) == 0:  # The chain's own quotes again.
                shape = Shape()
        var stepping = not still and fit.steps < fit.planned
        if not stepping and line == told:
            sleep(0.05)
            continue
        told = line
        if stepping:
            fit.step()
            if kept:
                fit.save(kept)
            shape.add(fit.moved())
        var values = List[Float32](length=HEAD, fill=0)
        for w in fit.numbers[MASS : MASS + spans * ATOMS]:
            values.append(w)
        for unit in fit.units:
            values.append(Float32(unit))
        values.extend(Span(fit.levels))
        var off = fit.off_by()
        for m in range(len(fit.quotes)):
            values.append(fit.quotes[m].worth)
            values.append(fit.quotes[m].bid)
            values.append(fit.quotes[m].ask)
            values.append(off[m])
        values.extend(Span(fit.news)[fit.curves_at() : fit.learnt_at()])
        if shown >= 0:
            values.extend(fit.one_book(shown, future))
        var usual = shape.told()
        values[0] = MAGIC
        values[SIZE] = Float32(len(values))
        values[STEP] = Float32(fit.steps)
        values[PLANNED] = Float32(fit.planned)
        values[LEVEL] = fit.level
        values[SPANS_] = Float32(spans)
        values[COUNT] = Float32(len(fit.quotes))
        values[DAYS_] = Float32(fit.days)
        values[SHOWN_CONTRACT] = Float32(shown)
        values[USUAL] = usual[0]
        values[LEAN_] = usual[1]
        values[TOOK] = Float32(Float64(perf_counter_ns() - began) / 1e6)
        if not send(values):
            return
