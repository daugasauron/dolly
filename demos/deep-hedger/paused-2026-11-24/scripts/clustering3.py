#!/usr/bin/env python3
"""clustering3.py NAME=HISTORY.json ...: the state's numbers read off the stock's own days by their clustering moments
instead of by likelihood (the owner's "pure" parameters, 07-25): keep, swing, lean and the days' degrees of freedom
chosen so that histories drawn from the equation have the stock's own autocorrelation of a day's size at 1, 5, 20 and
60 days, its leverage (a day's sign against the next ten days' sizes) and its excess kurtosis. Simulated moments with
common random numbers (a Student day from fixed normals, its chi-square by Wilson and Hilferty's cube). Then 40 fresh
draws of each fit against the stock's own moments, the untargeted ones among them. Pure Python; outside git."""
import math, os, random, statistics as st, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from clustering import MEAN_SIZE, acf, closes_of, corr, estimate, measures, simulate
from clustering2 import simplex

TARGETS = (("|r| acf 1", 0.03), ("|r| acf 5", 0.03), ("|r| acf 20", 0.03), ("|r| acf 60", 0.03), ("leverage 1-10", 0.1))


def quick(moved):
    size = [abs(x) for x in moved]
    m = st.mean(moved); v = st.mean((x - m) ** 2 for x in moved)
    out = {"|r| acf 1": acf(size, 1), "|r| acf 5": acf(size, 5), "|r| acf 20": acf(size, 20), "|r| acf 60": acf(size, 60),
           "leverage 1-10": sum(corr(moved[:-k], size[k:]) for k in range(1, 11))}
    out["kurtosis"] = math.log(st.mean((x - m) ** 4 for x in moved) / v ** 2)
    return out


def drawn_days(at, normals, level):
    keep = 1 / (1 + math.exp(-at[0])); swing, lean = at[1], at[2]; tails = 2.2 + math.exp(at[3])
    unit = math.sqrt((tails - 2) / tails); c = 2 / (9 * tails); root = math.sqrt(c)
    state = 0.0; out = []
    for z, u in normals:
        chi = max(1 - c + u * root, 0.05) ** 3  # chi-square over its degrees of freedom
        e = z / math.sqrt(chi) * unit
        out.append(level * math.exp(state) * e)
        state = max(-3.0, min(3.0, keep * state + swing * (abs(e) - MEAN_SIZE) + lean * e))
    return out


def main():
    for arg in sys.argv[1:]:
        name, path = arg.split("=", 1)
        closes = closes_of(path)
        moved = [math.log(b / a) for a, b in zip(closes, closes[1:])]
        mean = st.mean(moved); moved = [x - mean for x in moved]
        keep, swing, lean, level, tails = estimate(moved)
        own = quick(moved)
        rng = random.Random(7)
        runs = [[(rng.gauss(0, 1), rng.gauss(0, 1)) for _ in range(len(moved))] for _ in range(6)]
        def distance(at):
            if not (0 < at[1] < 1 and -1 < at[2] < 1 and at[0] < 9 and at[3] < 6): return 1e9  # a large day raises the next day's volatility
            got = [quick(drawn_days(at, normals, level)) for normals in runs]
            total = sum(((st.mean(g[key] for g in got) - own[key]) / scale) ** 2 for key, scale in TARGETS)
            return total + ((st.mean(g["kurtosis"] for g in got) - own["kurtosis"]) / 0.1) ** 2
        start = [math.log(keep / (1 - keep)), swing, lean, math.log(max(tails - 2.2, 0.2))]
        at, value = simplex(distance, start, 300, spread=0.2, stop=1e-4)
        at, value = simplex(distance, at, 300, spread=0.05, stop=1e-4)
        k = 1 / (1 + math.exp(-at[0])); nu = 2.2 + math.exp(at[3])
        print(f"{name}: by likelihood keep {keep:.3f} swing {swing:.3f} lean {lean:+.3f}, {tails:.1f} degrees of freedom; "
              f"by moments keep {k:.3f} (half gone in {math.log(.5) / math.log(k):.0f} days) swing {at[1]:.3f} lean {at[2]:+.3f}, {nu:.1f} degrees of freedom "
              f"(distance {value:.2f})", flush=True)
        fresh = random.Random(20261124)
        own_all = measures(moved)
        by_likelihood = [measures(simulate(len(moved), keep, swing, lean, level, tails, fresh)) for _ in range(40)]
        by_moments = [measures(simulate(len(moved), k, at[1], at[2], level, nu, fresh)) for _ in range(40)]
        def band(drawn, key, value):
            xs = sorted(d[key] for d in drawn if d[key] == d[key])
            lo, hi = xs[int(0.05 * len(xs))], xs[int(0.95 * len(xs)) - 1]
            return f"{st.mean(xs):+7.3f} ({lo:+.3f} to {hi:+.3f}){' ' if lo <= value <= hi else '*'}"
        for key, value in own_all.items():
            print(f"  {key:22} own {value:+7.3f}   likelihood {band(by_likelihood, key, value)}   moments {band(by_moments, key, value)}", flush=True)


if __name__ == "__main__": main()
