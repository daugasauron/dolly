#!/usr/bin/env python3
"""clustering2.py NAME=HISTORY.json ...: the volatility state with a second memory beside the first (a slow and a fast
one, each with its answer to a day's size and sign), read off the stock's own days by likelihood, against the one
memory of dh-gui: the likelihood each reaches, and the clustering moments of the days as they were against 40 drawn
histories of each. Pure Python; outside git."""
import math, os, random, statistics as st, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from clustering import MEAN_SIZE, closes_of, estimate, measures, simulate, unlikelihood


def unlikelihood2(moved, at):
    k1 = 1 / (1 + math.exp(-at[0])); w1, l1 = at[1], at[2]
    k2 = 1 / (1 + math.exp(-at[3])); w2, l2 = at[4], at[5]
    level = math.exp(at[6]); tails = 2 + math.exp(at[7])
    if not (2.05 < tails < 200): return 1e18
    a = b = total = 0.0; half = (tails + 1) / 2; scale = tails - 2
    for move in moved:
        s = a + b
        e = move / (level * math.exp(s))
        total += s + half * math.log(1 + e * e / scale)
        size = abs(e) - MEAN_SIZE
        a = max(-3.0, min(3.0, k1 * a + w1 * size + l1 * e))
        b = max(-3.0, min(3.0, k2 * b + w2 * size + l2 * e))
    return total + len(moved) * (at[6] + math.lgamma(tails / 2) - math.lgamma((tails + 1) / 2) + 0.5 * math.log(math.pi * (tails - 2)))


def simplex(f, start, steps, spread=0.3, stop=1e-7):
    n = len(start)
    points, values = [], []
    for i in range(n + 1):
        p = list(start)
        if i < n: p[i] += spread
        points.append(p); values.append(f(p))
    for _ in range(steps):
        order = sorted(range(n + 1), key=lambda i: values[i])
        best, worst = order[0], order[n]
        if values[worst] - values[best] < stop: break
        centre = [sum(points[order[i]][j] for i in range(n)) / n for j in range(n)]
        tried = [2 * centre[j] - points[worst][j] for j in range(n)]
        value = f(tried)
        if value < values[best]:
            further = [3 * centre[j] - 2 * points[worst][j] for j in range(n)]
            beyond = f(further)
            if beyond < value: tried, value = further, beyond
        elif value >= values[order[n - 1]]:
            tried = [(centre[j] + points[worst][j]) / 2 for j in range(n)]
            value = f(tried)
            if value >= values[worst]:
                for i in order[1:]:
                    points[i] = [(points[best][j] + points[i][j]) / 2 for j in range(n)]
                    values[i] = f(points[i])
                continue
        points[worst], values[worst] = tried, value
    i = min(range(n + 1), key=lambda i: values[i])
    return points[i], values[i]


def simulate2(n, at, rng):
    k1 = 1 / (1 + math.exp(-at[0])); w1, l1 = at[1], at[2]
    k2 = 1 / (1 + math.exp(-at[3])); w2, l2 = at[4], at[5]
    level = math.exp(at[6]); tails = 2 + math.exp(at[7])
    unit = math.sqrt((tails - 2) / tails); a = b = 0.0; out = []
    for _ in range(n):
        e = rng.gauss(0, 1) / math.sqrt(rng.gammavariate(tails / 2, 2) / tails) * unit
        out.append(level * math.exp(a + b) * e)
        size = abs(e) - MEAN_SIZE
        a = max(-3.0, min(3.0, k1 * a + w1 * size + l1 * e))
        b = max(-3.0, min(3.0, k2 * b + w2 * size + l2 * e))
    return out


def main():
    rng = random.Random(20261124)
    for arg in sys.argv[1:]:
        name, path = arg.split("=", 1)
        closes = closes_of(path)
        moved = [math.log(b / a) for a, b in zip(closes, closes[1:])]
        mean = st.mean(moved); moved = [x - mean for x in moved]
        keep, swing, lean, level, tails = estimate(moved)
        one = unlikelihood(moved, [math.log(keep / (1 - keep)), swing, lean, math.log(level), math.log(tails - 2)])
        f = lambda at: unlikelihood2(moved, at)
        # Two starts: the slow memory at 0.99 and the fast at 0.80, each answer a share of the one memory's.
        start = [math.log(0.99 / 0.01), swing / 2, lean / 2, math.log(0.8 / 0.2), swing, lean / 2, math.log(level), math.log(tails - 2)]
        at, two = simplex(f, start, 4000)
        at, two = simplex(f, at, 4000, spread=0.1)  # a restart from where it stopped
        k1, k2 = 1 / (1 + math.exp(-at[0])), 1 / (1 + math.exp(-at[3]))
        print(f"{name}: {len(moved)} days. One memory: keep {keep:.3f}, swing {swing:.3f}, lean {lean:+.3f}, {tails:.1f} degrees of freedom; "
              f"minus log-likelihood {one:.1f}", flush=True)
        print(f"  two: slow keep {k1:.4f} (half gone in {math.log(.5) / math.log(k1):.0f} days) swing {at[1]:.3f} lean {at[2]:+.3f}; "
              f"fast keep {k2:.3f} (half gone in {math.log(.5) / math.log(k2):.1f} days) swing {at[4]:.3f} lean {at[5]:+.3f}; "
              f"a usual day {100 * math.exp(at[6]):.2f}%, {2 + math.exp(at[7]):.1f} degrees of freedom; minus log-likelihood {two:.1f} "
              f"({one - two:.1f} better for 3 more numbers)", flush=True)
        own = measures(moved)
        drawn1 = [measures(simulate(len(moved), keep, swing, lean, level, tails, rng)) for _ in range(40)]
        drawn2 = [measures(simulate2(len(moved), at, rng)) for _ in range(40)]
        def band(drawn, key, value):
            xs = sorted(d[key] for d in drawn if d[key] == d[key])
            lo, hi = xs[int(0.05 * len(xs))], xs[int(0.95 * len(xs)) - 1]
            return f"{st.mean(xs):+7.3f} ({lo:+.3f} to {hi:+.3f}){' ' if lo <= value <= hi else '*'}"
        for key, value in own.items():
            print(f"  {key:22} own {value:+7.3f}   one {band(drawn1, key, value)}   two {band(drawn2, key, value)}", flush=True)


if __name__ == "__main__": main()
