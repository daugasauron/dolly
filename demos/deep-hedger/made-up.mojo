"""made-up OUT.chain STEPS NETS [practise]: a chain quoted by the model from futures written down here,
its hedger the practised one in NETS; prints the law's moves. With `practise`, from other futures, and
the hedger that learnt on them is kept in NETS: MADE-UP stays a chain it has never seen."""
from std.math import exp, log, sqrt
from std.sys import argv
from chain import Chain
from fit import Fit
from law import *
from tina.device import Device


def main() raises:
    var out_path = String(argv()[1])
    var steps = atol(argv()[2])
    var school = len(argv()) > 4
    var days: List[Int] = [2, 5, 9, 14, 21, 30, 42]
    var spot = 100.0
    var head = String("cost 5e-05 tick 0.0001\nstate 0.95 0.1 -0.05 0.0175\ndays")
    for d in days:
        head += String(" ", d)
    head += "\n"
    var text = head
    for e in range(len(days)):
        var wide = 0.026 * sqrt(Float64(days[e]))
        var gap = 1.0 if wide < 0.09 else (2.0 if wide < 0.14 else 2.5)
        for side in [1, -1]:
            for j in range(-3, 9):
                var strike = 100 + Float64(j if side > 0 else j - 5) * gap
                if abs(strike / 100 - 1) <= 2.2 * wide + 0.01:
                    text += String(strike / 100, " ", e, " ", side, " 0.01 0.014\n")
    with open("/tmp/hedger-blank.chain", "w") as file:
        file.write(text)
    var fit = Fit(Device(), Chain("/tmp/hedger-blank.chain"), 192, 3072, steps, 7)
    fit.level = 0.05 if school else 0.02
    fit.pace = 0
    if not school:
        fit.recall(String(argv()[3]))
    # Every day a calm body and longer tails, the lower one heavier; results come out between the 9th and the 14th day.
    var truth = List[Float64]()
    for i in range(len(days)):
        var body = 0.0125 if i != 3 else 0.014
        var down = 0.022 if i != 3 else 0.034
        var up = 0.012 if i != 3 else 0.026
        var share = 0.16 if i != 3 else 0.3
        if school:
            body = 0.018
            down = 0.02
            up = 0.02
            share = 0.1
        for k in range(ATOMS):
            var x = fit.moves[k]
            var spacing = sqrt(1 + (x / 0.01019) ** 2)
            var p = (1 - share) * exp(-0.5 * (x / body) ** 2) / body * 0.3989
            p += share * (0.6 * exp(x / down) / down if x < 0 else 0.4 * exp(-x / up) / up)
            truth.append(log(p * spacing + 1e-12))
    # No drift: lean the whole until the mean is none.
    for i in range(len(days)):
        for _ in range(200):
            var all = 0.0
            var mean = 0.0
            var square = 0.0
            for k in range(ATOMS):
                var w = exp(truth[i * ATOMS + k])
                all += w
                mean += w * fit.moves[k]
                square += w * fit.moves[k] ** 2
            for k in range(ATOMS):
                truth[i * ATOMS + k] -= mean / square * fit.moves[k]
    var sums = List[Float64](length=4, fill=0)
    for s in range(steps):
        fit.logits = truth.copy()
        fit.step()
        if s % 100 == 99:
            print(s + 1, "spread at 42 days", fit.quotes[len(fit.quotes) - 20].ask - fit.quotes[len(fit.quotes) - 20].bid, flush=True)
        for move in fit.moved():
            var v = Float64(move)
            sums[0] += 1
            sums[1] += v
            sums[2] += v * v
            sums[3] += v * v * v
    fit.logits = truth.copy()
    fit.price()
    fit.bring()
    var a = sums[1] / sums[0]
    var b = sums[2] / sums[0]
    var variance = b - a * a
    var lean = (sums[3] / sums[0] - 3 * a * b + 2 * a * a * a) / variance ** 1.5
    if school:
        fit.keep(String(argv()[3]))
    print("21 days", sqrt(variance), "lean", lean, "units", fit.units[0], fit.units[3])
    with open(out_path, "w") as file:
        file.write(head, "past 21 ", sqrt(variance), " ", lean, "\nmade")
        for unit in fit.units:
            file.write(" ", unit)
        file.write(" ", fit.level)
        file.write("\nname MADE-UP 100 \n")
        for m in range(len(fit.quotes)):
            var c = fit.chain.contracts[m]
            var bid = Int(Float64(fit.quotes[m].bid) * 10000)
            var ask = Int(Float64(fit.quotes[m].ask) * 10000) + 1
            if bid >= 3:
                file.write(Float64(Int(Float64(c.strike) * 10000 + 0.5)) / 10000, " ", c.expiry, " ", 1 if c.call else -1, " ", Float64(bid) / 10000, " ", Float64(ask) / 10000, "\n")
